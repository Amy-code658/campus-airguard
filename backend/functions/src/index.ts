import { createHash, randomBytes, timingSafeEqual } from "node:crypto";
import { initializeApp } from "firebase-admin/app";
import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { HttpsError, onCall, onRequest } from "firebase-functions/v2/https";
import * as functionsV1 from "firebase-functions/v1";
import { calculateAqi } from "./aqi";
import { calculateLevel, getPeriodKey } from "./gamification";
initializeApp();
const db = getFirestore();

function sha256Hex(value: string): string {
  return createHash("sha256").update(value).digest("hex");
}

function safeEqualHex(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  return timingSafeEqual(Buffer.from(a, "utf8"), Buffer.from(b, "utf8"));
}

function isFiniteInRange(val: unknown, min: number, max: number): val is number {
  return typeof val === "number" && Number.isFinite(val) && val >= min && val <= max;
}

/**
 * HTTP POST endpoint called by BOTH the Python simulator (Phase 1)
 * and real ESP32 / LoRaWAN nodes (Phase 2).
 */
export const ingestTelemetry = onRequest(async (req, res) => {
  if (req.method !== "POST") {
    res.status(405).json({ error: "Method Not Allowed. Use POST." });
    return;
  }

  const deviceId = req.header("x-device-id")?.trim();
  const deviceKey = req.header("x-device-key")?.trim();

  if (!deviceId || !deviceKey) {
    res.status(401).json({ error: "Missing x-device-id or x-device-key header." });
    return;
  }

  // 1. Authenticate device against devices/{deviceId}
  const deviceRef = db.collection("devices").doc(deviceId);
  const deviceSnap = await deviceRef.get();
  if (!deviceSnap.exists) {
    res.status(401).json({ error: "Unknown device." });
    return;
  }

  const deviceData = deviceSnap.data()!;
  if (deviceData.active !== true || typeof deviceData.apiKeyHash !== "string") {
    res.status(403).json({ error: "Device is disabled or misconfigured." });
    return;
  }

  if (!safeEqualHex(sha256Hex(deviceKey), deviceData.apiKeyHash)) {
    res.status(401).json({ error: "Invalid device key." });
    return;
  }

  // 2. Validate telemetry payload (matches docs/telemetry-schema.md)
  const body = req.body ?? {};
  const { zoneId, pm25, pm10, co2Ppm, vocIndex, tempC, humidity, batteryMv, rssiDbm, timestamp } = body;

  if (typeof zoneId !== "string" || zoneId !== deviceData.zoneId) {
    res.status(400).json({ error: "zoneId does not match registered device zone." });
    return;
  }

  if (
    !isFiniteInRange(pm25, 0, 1000) ||
    !isFiniteInRange(pm10, 0, 2000) ||
    !isFiniteInRange(tempC, -20, 70) ||
    !isFiniteInRange(humidity, 0, 100)
  ) {
    res.status(400).json({ error: "Invalid pm25, pm10, tempC, or humidity range." });
    return;
  }

  const zoneRef = db.collection("zones").doc(zoneId);
  const zoneSnap = await zoneRef.get();
  if (!zoneSnap.exists) {
    res.status(404).json({ error: `Zone '${zoneId}' does not exist.` });
    return;
  }

  const parsedDate = typeof timestamp === "string" ? new Date(timestamp) : new Date();
  const readingTime = Number.isNaN(parsedDate.getTime())
    ? Timestamp.now()
    : Timestamp.fromDate(parsedDate);

  // 3. Compute AQI on the server
  const aqiResult = calculateAqi(pm25, pm10);

  const readingDoc = {
    deviceId,
    pm25,
    pm10,
    co2Ppm: isFiniteInRange(co2Ppm, 350, 10000) ? co2Ppm : null,
    vocIndex: isFiniteInRange(vocIndex, 1, 500) ? vocIndex : null,
    tempC,
    humidity,
    batteryMv: isFiniteInRange(batteryMv, 2500, 5500) ? batteryMv : null,
    rssiDbm: isFiniteInRange(rssiDbm, -130, 0) ? rssiDbm : null,
    aqi: aqiResult.aqi,
    aqiCategory: aqiResult.aqiCategory,
    dominantPollutant: aqiResult.dominantPollutant,
    timestamp: readingTime,
  };

  // 4. Atomic batch write: add time-series reading + update zone summary + device heartbeat
  const readingRef = zoneRef.collection("readings").doc();
  const batch = db.batch();

  batch.set(readingRef, readingDoc);
  batch.update(zoneRef, {
    status: "online",
    latestReading: {
      pm25,
      pm10,
      co2Ppm: readingDoc.co2Ppm,
      vocIndex: readingDoc.vocIndex,
      tempC,
      humidity,
      aqi: aqiResult.aqi,
      aqiCategory: aqiResult.aqiCategory,
      dominantPollutant: aqiResult.dominantPollutant,
      updatedAt: readingTime,
    },
  });
  batch.update(deviceRef, { lastSeenAt: FieldValue.serverTimestamp() });

  await batch.commit();

  // 5. Optional FCM Push Alert if zone crosses threshold
  const zoneData = zoneSnap.data()!;
  const threshold = typeof zoneData.alertThresholdAqi === "number" ? zoneData.alertThresholdAqi : 150;
  if (aqiResult.aqi >= threshold) {
    try {
      await getMessaging().send({
        topic: `zone_${zoneId}`,
        notification: {
          title: `Air Quality Alert: ${zoneData.name ?? zoneId}`,
          body: `AQI reached ${aqiResult.aqi} (${aqiResult.aqiCategory}). Consider avoiding this area.`,
        },
        data: { zoneId, aqi: String(aqiResult.aqi) },
      });
    } catch (err) {
      console.warn("FCM alert skipped (expected in local emulator):", err);
    }
  }

  res.status(201).json({
    ok: true,
    readingId: readingRef.id,
    ...aqiResult,
  });
});

/* Auth Trigger: Creates a default student profile whenever a user signs up.*/
export const onUserCreate = functionsV1.auth.user().onCreate(async (user) => {
  const userRef = db.collection("users").doc(user.uid);
  const existing = await userRef.get();
  if (!existing.exists) {
    await userRef.set({
      fullName: user.displayName || "Campus Student",
      email: user.email || "",
      department: "General",
      hostel: "Day Scholar",
      subscribedZones: [],
      xp: 0,
      level: 1,
      co2SavedKg: 0,
      currentStreak: 0,
      badges: [],
      role: "student",
      createdAt: FieldValue.serverTimestamp(),
    });
  }

  await db.collection("leaderboardEntries").doc(user.uid).set(
    {
      fullName: user.displayName || "Campus Student",
      department: "General",
      hostel: "Day Scholar",
      lifetimeXp: 0,
      level: 1,
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true }
  );
});

/*update server verified challenge completion and reward*/

export const claimChallenge = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in to claim challenges.");
  }

  const challengeId = request.data?.challengeId;
  if (typeof challengeId !== "string" || challengeId.trim().length === 0) {
    throw new HttpsError("invalid-argument", "challengeId is required.");
  }

  const challengeRef = db.collection("challenges").doc(challengeId.trim());
  const userRef = db.collection("users").doc(uid);
  const progressRef = userRef.collection("challengeProgress").doc(challengeId.trim());
  const leaderboardRef = db.collection("leaderboardEntries").doc(uid);
  const ledgerRef = db.collection("xpLedger").doc();

  const result = await db.runTransaction(async (tx) => {
    const [challengeSnap, userSnap, progressSnap, lbSnap] = await Promise.all([
      tx.get(challengeRef),
      tx.get(userRef),
      tx.get(progressRef),
      tx.get(leaderboardRef),
    ]);

    if (!challengeSnap.exists || challengeSnap.data()?.active !== true) {
      throw new HttpsError("not-found", "Challenge is unavailable.");
    }
    if (!userSnap.exists) {
      throw new HttpsError("failed-precondition", "User profile not found.");
    }

    const ch = challengeSnap.data()!;
    const userData = userSnap.data()!;
    const frequency = typeof ch.frequency === "string" ? ch.frequency : "daily";
    const periodKey = getPeriodKey(frequency);

    if (
      progressSnap.exists &&
      progressSnap.data()?.completed === true &&
      progressSnap.data()?.periodKey === periodKey
    ) {
      throw new HttpsError("already-exists", "Already claimed for this period!");
    }

    const xpReward = typeof ch.xpReward === "number" ? ch.xpReward : 50;
    const co2Impact = typeof ch.co2ImpactKg === "number" ? ch.co2ImpactKg : 0;

    const currentXp = typeof userData.xp === "number" ? userData.xp : 0;
    const currentCo2 = typeof userData.co2SavedKg === "number" ? userData.co2SavedKg : 0;
    const currentStreak = typeof userData.currentStreak === "number" ? userData.currentStreak : 0;
    const currentLifetimeXp =
      lbSnap.exists && typeof lbSnap.data()?.lifetimeXp === "number"
        ? lbSnap.data()!.lifetimeXp
        : currentXp;

    const newXp = currentXp + xpReward;
    const newLifetimeXp = currentLifetimeXp + xpReward;
    const newLevel = calculateLevel(newLifetimeXp);
    const newCo2 = Number((currentCo2 + co2Impact).toFixed(2));
    const newStreak = frequency === "daily" ? currentStreak + 1 : currentStreak;

    tx.update(userRef, {
      xp: newXp,
      level: newLevel,
      co2SavedKg: newCo2,
      currentStreak: newStreak,
    });

    tx.set(progressRef, {
      completed: true,
      progress: ch.targetValue ?? 1,
      periodKey,
      claimedAt: FieldValue.serverTimestamp(),
    });

    tx.set(ledgerRef, {
      uid,
      deltaXp: xpReward,
      reason: ch.title ?? challengeId,
      refId: challengeId,
      createdAt: FieldValue.serverTimestamp(),
    });

    tx.set(
      leaderboardRef,
      {
        fullName: userData.fullName ?? "Campus Student",
        department: userData.department ?? "General",
        hostel: userData.hostel ?? "Day Scholar",
        lifetimeXp: newLifetimeXp,
        level: newLevel,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );

    return { xpAwarded: xpReward, newXp, newLevel, periodKey };
  });

  return result;
});

/*Callable: Atomic XP deduction + QR voucher generation.*/
export const redeemReward = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in to redeem rewards.");
  }

  const rewardId = request.data?.rewardId;
  if (typeof rewardId !== "string" || rewardId.trim().length === 0) {
    throw new HttpsError("invalid-argument", "rewardId is required.");
  }

  const userRef = db.collection("users").doc(uid);
  const rewardRef = db.collection("rewards").doc(rewardId.trim());
  const redemptionRef = db.collection("redemptions").doc();
  const ledgerRef = db.collection("xpLedger").doc();

  const voucherCode = `CAG-${randomBytes(3).toString("hex").toUpperCase()}`;

  const result = await db.runTransaction(async (tx) => {
    const [userSnap, rewardSnap] = await Promise.all([
      tx.get(userRef),
      tx.get(rewardRef),
    ]);

    if (!userSnap.exists) {
      throw new HttpsError("failed-precondition", "User profile not found.");
    }
    if (!rewardSnap.exists || rewardSnap.data()?.active !== true) {
      throw new HttpsError("not-found", "Reward is unavailable.");
    }

    const userData = userSnap.data()!;
    const reward = rewardSnap.data()!;
    const xpCost = typeof reward.xpCost === "number" ? reward.xpCost : 0;
    const stock = typeof reward.stock === "number" ? reward.stock : 0;
    const currentXp = typeof userData.xp === "number" ? userData.xp : 0;

    if (stock <= 0) {
      throw new HttpsError("resource-exhausted", "This reward is out of stock.");
    }
    if (currentXp < xpCost) {
      throw new HttpsError("failed-precondition", `Need ${xpCost} GreenXP (you have ${currentXp}).`);
    }

    const remainingXp = currentXp - xpCost;
    tx.update(userRef, { xp: remainingXp });
    tx.update(rewardRef, { stock: stock - 1 });

    tx.set(redemptionRef, {
      uid,
      rewardId: rewardRef.id,
      rewardTitle: reward.title ?? "Campus Reward",
      vendorName: reward.vendorName ?? "Campus Partner",
      xpCost,
      voucherCode,
      status: "active",
      createdAt: FieldValue.serverTimestamp(),
      usedAt: null,
    });

    tx.set(ledgerRef, {
      uid,
      deltaXp: -xpCost,
      reason: `Redeemed: ${reward.title ?? rewardRef.id}`,
      refId: redemptionRef.id,
      createdAt: FieldValue.serverTimestamp(),
    });

    return {
      redemptionId: redemptionRef.id,
      voucherCode,
      remainingXp,
    };
  });

  return result;
});

/* Callable: Marks a QR voucher as used (vendor or admin only).*/
export const verifyVoucher = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Authentication required.");
  }

  const userSnap = await db.collection("users").doc(uid).get();
  const role = request.auth?.token?.role ?? userSnap.data()?.role;
  if (role !== "vendor" && role !== "admin") {
    throw new HttpsError("permission-denied", "Only vendors or admins can verify vouchers.");
  }

  const voucherCode = request.data?.voucherCode;
  if (typeof voucherCode !== "string" || voucherCode.trim().length === 0) {
    throw new HttpsError("invalid-argument", "voucherCode is required.");
  }

  const querySnap = await db
    .collection("redemptions")
    .where("voucherCode", "==", voucherCode.trim().toUpperCase())
    .limit(1)
    .get();

  if (querySnap.empty) {
    throw new HttpsError("not-found", "Voucher not found.");
  }

  const docSnap = querySnap.docs[0];
  if (docSnap.data().status !== "active") {
    throw new HttpsError("already-exists", "Voucher has already been used.");
  }

  await docSnap.ref.update({
    status: "used",
    usedAt: FieldValue.serverTimestamp(),
    verifiedBy: uid,
  });

  return { ok: true, rewardTitle: docSnap.data().rewardTitle };
});