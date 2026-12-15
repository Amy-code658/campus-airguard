import hashlib
import json
import os
from pathlib import Path

from dotenv import load_dotenv
from google.auth.credentials import AnonymousCredentials
from google.cloud import firestore

ROOT_DIR = Path(__file__).resolve().parent.parent
ZONES_FILE = ROOT_DIR / "docs" / "campus-zones.seed.json"


def get_firestore_client() -> firestore.Client:
    project_id = os.getenv("PROJECT_ID", "demo-campus-airguard")
    emulator_host = os.getenv("FIRESTORE_EMULATOR_HOST")

    if emulator_host:
        # AnonymousCredentials lets us talk to the local emulator with zero cloud keys
        return firestore.Client(project=project_id, credentials=AnonymousCredentials())

    return firestore.Client(project=project_id)


def sha256_hex(value: str) -> str:
    return hashlib.sha256(value.encode("utf-8")).hexdigest()


def seed_zones_and_devices(db: firestore.Client, api_key_hash: str) -> None:
    zones = json.loads(ZONES_FILE.read_text(encoding="utf-8"))

    for z in zones:
        zone_id = z["zoneId"]
        device_id = z["deviceId"]

        db.collection("zones").document(zone_id).set(
            {
                "name": z["name"],
                "category": z["category"],
                "lat": z["lat"],
                "lng": z["lng"],
                "alertThresholdAqi": z["alertThresholdAqi"],
                "status": "offline",
            },
            merge=True,
        )

        db.collection("devices").document(device_id).set(
            {
                "zoneId": zone_id,
                "mode": "simulator",
                "apiKeyHash": api_key_hash,
                "active": True,
            },
            merge=True,
        )
        print(f"Seeded zone '{zone_id}' + device '{device_id}'")


def seed_challenges(db: firestore.Client) -> None:
    challenges = [
        {
            "id": "walk_5000_steps",
            "title": "Walk 5,000 Steps Today",
            "description": "Skip the campus shuttle and walk between classes.",
            "type": "steps",
            "targetValue": 5000,
            "xpReward": 60,
            "co2ImpactKg": 0.8,
            "frequency": "daily",
            "active": True,
        },
        {
            "id": "cycle_to_campus",
            "title": "Cycle Stand Check-In",
            "description": "Scan the QR code at any campus cycle parking stand.",
            "type": "checkin_qr",
            "targetValue": 1,
            "xpReward": 100,
            "co2ImpactKg": 1.6,
            "frequency": "daily",
            "active": True,
        },
        {
            "id": "refill_bottle",
            "title": "Zero-Plastic Refill",
            "description": "Scan the QR at a campus water refill station.",
            "type": "checkin_qr",
            "targetValue": 1,
            "xpReward": 40,
            "co2ImpactKg": 0.3,
            "frequency": "daily",
            "active": True,
        },
        {
            "id": "air_quality_quiz",
            "title": "Weekly Clean-Air Quiz",
            "description": "Learn what PM2.5 and indoor CO2 levels mean.",
            "type": "quiz",
            "targetValue": 1,
            "xpReward": 80,
            "co2ImpactKg": 0.0,
            "frequency": "weekly",
            "active": True,
        },
    ]

    for ch in challenges:
        ch_id = ch.pop("id")
        db.collection("challenges").document(ch_id).set(ch, merge=True)
    print(f"Seeded {len(challenges)} challenges")


def seed_rewards(db: firestore.Client) -> None:
    rewards = [
        {
            "id": "campus_cafe_coupon",
            "title": "Campus Cafe 20% Off Coupon",
            "description": "Redeemable at the Main Campus Coffee Counter.",
            "xpCost": 200,
            "stock": 50,
            "vendorName": "Campus Cafe",
            "active": True,
        },
        {
            "id": "library_print_credit",
            "title": "25 Free Library Print Pages",
            "description": "Show voucher QR at the Central Library desk.",
            "xpCost": 350,
            "stock": 40,
            "vendorName": "Central Library",
            "active": True,
        },
        {
            "id": "free_event_pass",
            "title": "Campus Eco-Fest Priority Pass",
            "description": "Free entry pass for upcoming campus sustainability events.",
            "xpCost": 600,
            "stock": 25,
            "vendorName": "Student Council",
            "active": True,
        },
    ]

    for rw in rewards:
        rw_id = rw.pop("id")
        db.collection("rewards").document(rw_id).set(rw, merge=True)
    print(f"Seeded {len(rewards)} rewards")


def main() -> None:
    load_dotenv(Path(__file__).resolve().parent / ".env")
    api_key = os.getenv("DEVICE_API_KEY", "local-dev-sensor-key-change-me")
    db = get_firestore_client()

    seed_zones_and_devices(db, sha256_hex(api_key))
    seed_challenges(db)
    seed_rewards(db)
    print("Database seeding complete!")


if __name__ == "__main__":
    main()