<!--explains why sensors do not compute aqi themselves(computing aqi in one place on server guarantees mobile app,web admin and alerts always agree) and why batteryMv and rssiDbm are optional(future outdoor solar ESP32 nodes can send it without changing the schema)-->


# Telemetry Ingestion Schema (Hardware & Simulator Contract)

All air quality nodes (virtual simulator in Phase 1, physical ESP32/LoRaWAN nodes in Phase 2) send telemetry using this exact HTTP contract.

## Endpoint

`POST /ingestTelemetry`

### Required Headers
- `Content-Type: application/json`
- `x-device-id: <deviceId>` (e.g., `sim-node-01`)
- `x-device-key: <secretApiKey>`

## Request Body (JSON)

```json
{
  "zoneId": "main_gate",
  "pm25": 28.4,
  "pm10": 46.1,
  "co2Ppm": 435,
  "vocIndex": 110,
  "tempC": 27.6,
  "humidity": 58.2,
  "batteryMv": 4120,
  "rssiDbm": -64,
  "timestamp": "2026-12-13T15:00:00Z"
}
```

## Field Specification

| Field | Type | Unit | Required | Valid Range | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `zoneId` | string | — | Yes | Registered zone ID | Campus location of the node |
| `pm25` | number | ug/m3 | Yes | `0` – `1000` | Fine particulate matter (used for AQI) |
| `pm10` | number | ug/m3 | Yes | `0` – `2000` | Coarse particulate matter |
| `co2Ppm` | number | ppm | No | `350` – `10000` | Primarily for indoor classrooms/labs |
| `vocIndex` | number | index | No | `1` – `500` | Sensirion VOC index (`100` = baseline) |
| `tempC` | number | deg C | Yes | `-20` – `70` | Ambient temperature |
| `humidity` | number | % RH | Yes | `0` – `100` | Relative humidity (for PM compensation) |
| `batteryMv` | number | mV | No | `2500` – `5500` | Hardware health (`null` for USB/mains) |
| `rssiDbm` | number | dBm | No | `-130` – `0` | Wi-Fi / LoRa signal strength |
| `timestamp` | string | ISO-8601 | No | Valid UTC time | Server fills current time if omitted |

## Server-Computed Fields (Do NOT Send from Device)

The backend (`ingestTelemetry`) automatically computes and attaches:
- `aqi` (integer `0–500` using US EPA PM2.5 / PM10 breakpoints)
- `aqiCategory` (`"Good" | "Moderate" | "Unhealthy for Sensitive" | "Unhealthy" | "Very Unhealthy" | "Hazardous"`)
- `dominantPollutant` (`"pm25" | "pm10"`)