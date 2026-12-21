# Campus AirGuard

A campus-wide air quality monitoring and eco-gamification platform.
Built **software-first** with a virtual campus sensor simulator so the cloud backend and mobile app work end-to-end before physical ESP32/LoRaWAN nodes are deployed.

## Repository Structure

- `mobile/` — Flutter mobile app (Riverpod, GoRouter, Live AQI, Map, Challenges, Rewards)
- `backend/` — Firebase Cloud Functions (TypeScript) & Firestore security rules
- `simulator/` — Python virtual campus sensor generator (hardware-compatible JSON schema)
- `admin/` — Campus admin web console
- `docs/` — Architecture diagrams, telemetry schemas, and setup guides

## Branching Workflow

- `main` — Stable releases
- `dev` — Active integration branch
- `feat/*` / `chore/*` / `fix/*` — Feature branches merged via Pull Request