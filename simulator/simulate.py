import argparse
from datetime import datetime, timezone
import json
import math
import os
from pathlib import Path
import random
import time

from dotenv import load_dotenv
import requests

ROOT_DIR = Path(__file__).resolve().parent.parent
ZONES_FILE = ROOT_DIR / "docs" / "campus-zones.seed.json"


def generate_reading(zone: dict, spike_zone: str | None) -> dict:
    now = datetime.now(timezone.utc)
    hour = now.hour + now.minute / 60.0
    zone_id = zone["zoneId"]
    category = zone["category"]

    # Smooth daily temperature & humidity curve
    temp_c = round(23.0 + 6.0 * math.sin((hour - 8) * math.pi / 12) + random.uniform(-0.4, 0.4), 1)
    humidity = round(max(30.0, min(90.0, 65.0 - 15.0 * math.sin((hour - 8) * math.pi / 12) + random.uniform(-2, 2))), 1)

    # Zone-specific air quality profile
    if zone_id == "main_gate":
        # Traffic rush-hour peaks around 9 AM and 5 PM
        rush = math.exp(-((hour - 9) ** 2) / 4) + math.exp(-((hour - 17) ** 2) / 4)
        pm25 = 16.0 + 22.0 * rush + random.uniform(-2.0, 3.0)
        co2_ppm = 420 + random.randint(0, 35)
    elif category == "indoor":
        # Lower dust indoors, but CO2 rises during occupied class hours (9 AM - 5 PM)
        occupied = 1.0 if 9 <= hour <= 17 else 0.1
        pm25 = 7.0 + random.uniform(0.5, 4.0)
        co2_ppm = int(430 + 680 * occupied + random.randint(-40, 80))
    else:
        # Parks / hostels / sports grounds
        pm25 = 8.5 + random.uniform(-1.5, 4.5)
        co2_ppm = 415 + random.randint(0, 25)

    # Optional manual spike mode to test unhealthy alerts on demand
    if spike_zone == zone_id:
        pm25 = round(random.uniform(75.0, 115.0), 1)
        pm10 = round(pm25 * 1.6 + random.uniform(5, 15), 1)
        co2_ppm = max(co2_ppm, 1450)
    else:
        pm25 = round(max(2.0, pm25), 1)
        pm10 = round(pm25 * random.uniform(1.4, 1.8), 1)

    return {
        "zoneId": zone_id,
        "pm25": pm25,
        "pm10": pm10,
        "co2Ppm": co2_ppm,
        "vocIndex": random.randint(85, 165) if spike_zone != zone_id else random.randint(240, 360),
        "tempC": temp_c,
        "humidity": humidity,
        "batteryMv": None if category == "indoor" else random.randint(3950, 4180),
        "rssiDbm": random.randint(-78, -52),
        "timestamp": now.isoformat().replace("+00:00", "Z"),
    }


def send_batch(zones: list[dict], ingest_url: str, api_key: str, spike_zone: str | None) -> None:
    for zone in zones:
        payload = generate_reading(zone, spike_zone)
        headers = {
            "Content-Type": "application/json",
            "x-device-id": zone["deviceId"],
            "x-device-key": api_key,
        }
        try:
            resp = requests.post(ingest_url, json=payload, headers=headers, timeout=10)
            if resp.status_code == 201:
                data = resp.json()
                print(
                    f"[{zone['zoneId']:16}] PM2.5={payload['pm25']:5.1f} "
                    f"CO2={payload['co2Ppm']:4d} -> AQI={data['aqi']:3d} ({data['aqiCategory']})"
                )
            else:
                print(f"[{zone['zoneId']:16}] ERROR {resp.status_code}: {resp.text}")
        except requests.RequestException as exc:
            print(f"[{zone['zoneId']:16}] Request failed: {exc}")


def main() -> None:
    load_dotenv(Path(__file__).resolve().parent / ".env")

    parser = argparse.ArgumentParser(description="Campus AirGuard Virtual Sensor Simulator")
    parser.add_argument("--once", action="store_true", help="Send one batch of readings and exit")
    parser.add_argument("--spike", type=str, default=None, help="Force a pollution spike on a zoneId (e.g. main_gate)")
    parser.add_argument("--interval", type=int, default=int(os.getenv("INTERVAL_SECONDS", "15")), help="Seconds between batches")
    args = parser.parse_args()

    ingest_url = os.getenv("INGEST_URL", "http://127.0.0.1:5001/demo-campus-airguard/us-central1/ingestTelemetry")
    api_key = os.getenv("DEVICE_API_KEY", "local-dev-sensor-key-change-me")
    zones = json.loads(ZONES_FILE.read_text(encoding="utf-8"))

    print(f"Target endpoint: {ingest_url}")
    if args.once:
        send_batch(zones, ingest_url, api_key, args.spike)
        return

    print(f"Streaming {len(zones)} virtual sensors every {args.interval}s (Ctrl+C to stop)...")
    while True:
        send_batch(zones, ingest_url, api_key, args.spike)
        print("-" * 70)
        time.sleep(args.interval)


if __name__ == "__main__":
    main()