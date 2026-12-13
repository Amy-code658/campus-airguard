<!--Denormalizing latestReading onto zones/{zoneId}: When a student opens the Campus Map or Home screen, Flutter only needs to read 5 documents (zones) instead of scanning thousands of readings. That keeps the app instant and keeps Firestore costs near zero.
Why apiKeyHash in devices: We hash the device key with SHA-256 before storing it, just like passwords. Even if someone inspects the database, raw device secrets aren't exposed.
Why periodKey in challengeProgress: Storing "2026-12-13" (for daily) or "2026-W50" (for weekly) prevents users from claiming the same daily challenge twice in one day.-->

# Cloud Firestore Database Schema

## 1. `zones/{zoneId}`
Stores each monitored campus location and its **latest reading** for fast dashboard & map loading.

```json
{
  "name": "Main Gate",
  "category": "outdoor",
  "lat": 12.9716,
  "lng": 77.5946,
  "alertThresholdAqi": 150,
  "status": "online",
  "latestReading": {
    "pm25": 28.4,
    "pm10": 46.1,
    "co2Ppm": 435,
    "vocIndex": 110,
    "tempC": 27.6,
    "humidity": 58.2,
    "aqi": 85,
    "aqiCategory": "Moderate",
    "dominantPollutant": "pm25",
    "updatedAt": "Timestamp"
  }
}
```

## 2. `zones/{zoneId}/readings/{readingId}`
Historical time-series readings used to plot 24h / 7d trend charts.

```json
{
  "deviceId": "sim-node-01",
  "pm25": 28.4,
  "pm10": 46.1,
  "co2Ppm": 435,
  "vocIndex": 110,
  "tempC": 27.6,
  "humidity": 58.2,
  "aqi": 85,
  "aqiCategory": "Moderate",
  "timestamp": "Timestamp"
}
```

## 3. `devices/{deviceId}`
Registered virtual or physical sensor hardware. Never readable by normal mobile users.

```json
{
  "zoneId": "main_gate",
  "mode": "simulator",
  "apiKeyHash": "sha256_hex_string",
  "active": true,
  "lastSeenAt": "Timestamp"
}
```

## 4. `users/{uid}`
Student, vendor, or admin profile. `xp`, `level`, and `role` are server-managed only.

```json
{
  "fullName": "Amelia Johnson",
  "email": "amelia@college.edu",
  "department": "Computer Science",
  "hostel": "Block A",
  "xp": 1250,
  "level": 4,
  "co2SavedKg": 12.4,
  "currentStreak": 5,
  "badges": ["first_step", "eco_commuter"],
  "subscribedZones": ["main_gate", "central_library"],
  "role": "student",
  "createdAt": "Timestamp"
}
```

## 5. `challenges/{challengeId}` & `users/{uid}/challengeProgress/{challengeId}`
- `challenges/{challengeId}`: `{ "title", "description", "type", "targetValue", "xpReward", "co2ImpactKg", "frequency", "active" }`
- `challengeProgress/{challengeId}`: `{ "progress": 5000, "completed": true, "periodKey": "2026-12-13", "claimedAt": "Timestamp" }`

## 6. `xpLedger/{txId}`
Immutable log of every XP credit or debit (`{ "uid", "deltaXp", "reason", "refId", "createdAt" }`).

## 7. `rewards/{rewardId}` & `redemptions/{redemptionId}`
- `rewards/{rewardId}`: `{ "title", "description", "xpCost": 200, "stock": 50, "vendorName": "Campus Cafe", "active": true }`
- `redemptions/{redemptionId}`: `{ "uid", "rewardId", "rewardTitle", "voucherCode": "CAG-9F4A2B", "status": "active", "createdAt": "Timestamp", "usedAt": null }`