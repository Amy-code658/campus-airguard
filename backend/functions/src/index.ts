import { createHash, timingSafeEqual } from "node:crypto";
import { initializeApp } from "firebase-admin/app";
import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { onRequest } from "firebase-functions/v2/https";
import * as functionsV1 from "firebase-functions/v1";
import { calculateAqi } from "./aqi";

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

/**
 * Auth Trigger: Creates a default student profile whenever a user signs up.
 */
export const onUserCreate = functionsV1.auth.user().onCreate(async (user) => {
  const userRef = db.collection("users").doc(user.uid);
  const existing = await userRef.get();
  if (existing.exists) return;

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
});