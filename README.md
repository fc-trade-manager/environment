# FC Trade Manager — Environment

**English** | [Português (BR)](README.pt-BR.md)

![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-17-4169E1?logo=postgresql&logoColor=white)

Docker Compose setup for [FC Trade Manager](https://github.com/fc-trade-manager/backend): it starts the database, the API and, optionally, the front end. It is used for local development and for the automated tests (API, E2E and performance).

> **Unofficial fan project.** It is not affiliated with, endorsed by or connected to Electronic Arts. All data is fictional.

---

## Table of contents

- [Files](#files)
- [Prerequisites](#prerequisites)
- [Commands](#commands)
- [Which mode to use](#which-mode-to-use)
- [Loading the data](#loading-the-data)
- [Database access](#database-access)
- [Variables](#variables)
- [Notes](#notes)
- [Related repositories](#related-repositories)

---

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Base environment: PostgreSQL 17, a one-off EF Core migration job, the API and the front end (`ui` profile) |
| `docker-compose.test.yml` | Test mode, layered over the base file: price simulation off and a 5-second alert interval |

## Prerequisites

- Docker with Compose v2.
- The `backend` and `frontend` repositories cloned next to this one:

```text
fc-trade-manager/
├── backend/
├── frontend/
└── environment/   <- this repository
```

No `.env` file is needed: the defaults are throwaway values for local and test use only.

## Commands

Run them inside the `environment` folder.

| Goal | Command |
| --- | --- |
| Database + API | `docker compose up -d --build --wait` |
| Database + API + front end | `docker compose --profile ui up -d --build --wait` |
| Test mode (API / k6) | `docker compose -f docker-compose.yml -f docker-compose.test.yml up -d --build --wait` |
| Test mode + front end (E2E) | `docker compose -f docker-compose.yml -f docker-compose.test.yml --profile ui up -d --build --wait` |
| Status | `docker compose ps` |
| API logs | `docker compose logs -f api` |
| Restart only the API | `docker compose restart api` |
| Rebuild after a code change | `docker compose up -d --build api` |
| Stop (keeps the database) | `docker compose down` |
| Stop and wipe the database | `docker compose down -v` |

With the environment up: API at `http://localhost:5041`, front end at `http://localhost:5173`, PostgreSQL at `127.0.0.1:5432`.

![docker](docs/img/docker.png)

## Which mode to use

| Use | Mode |
| --- | --- |
| Development and demo | Base (simulation on, alerts every 60 s) |
| API tests (Newman) | Test |
| E2E (Playwright) | Test + `--profile ui` |
| Performance (k6) | Test |

In test mode the simulation is off, so no automatic price changes the 24h variation or fires alerts, and the 5-second interval avoids waiting a minute for alerts.

## Loading the data

The card catalog (`cards.csv`) is imported when the API starts. The price history is loaded separately with the [price seed script](https://github.com/fc-trade-manager/price-seed-script). After `down -v` the database is empty again, so repeat these steps:

```powershell
# 1) start everything; the API imports the catalog
docker compose --profile ui up -d --build --wait

# 2) import the price history (PowerShell does not support "<")
Get-Content price_seed.sql -Raw | docker exec -i fc-trade-manager-db-1 psql -U postgres -d fctrademanager

# 3) base mode only: restart the API so the simulation continues from the last seeded price
docker compose restart api
```

In test mode the simulation is off, so step 3 is not needed. Regenerate `price_seed.sql` if it is old: the history ends on the day it was generated, and an old seed leaves the 24h variation and the sparklines wrong.

## Database access

```bash
docker compose exec db psql -U postgres -d fctrademanager
```

To run an SQL file from another folder, pipe it to the container: `Get-Content file.sql -Raw | docker exec -i fc-trade-manager-db-1 psql -U postgres -d fctrademanager`.

## Variables

Every value can be overridden from the shell, for example `API_PORT=5050 docker compose up -d` (PowerShell: `$env:API_PORT=5050; docker compose up -d`).

| Variable | Default |
| --- | --- |
| `API_PORT` | `5041` |
| `WEB_PORT` | `5173` |
| `DB_PORT` | `5432` |
| `POSTGRES_DB` / `POSTGRES_USER` / `POSTGRES_PASSWORD` | `fctrademanager` / `postgres` / `postgres` |
| `JWT_SECRET` | development secret (at least 32 bytes) |
| `API_ENVIRONMENT` | `Production` |
| `PRICE_SIMULATION_ENABLED` | `true` |
| `PRICE_ALERT_INTERVAL_SECONDS` | `60` |

## Notes

- When you change `API_PORT`, rebuild the front end (`--build`): the API URL is baked into the build.
- The database is published on `127.0.0.1:5432`. If another PostgreSQL already uses that port, set `DB_PORT=5433`.
- Never use these default values outside local or CI environments.
- In a pipeline, run the tests on the runner against `localhost`. Inside the compose network the API is `http://api:8080`, but the front end has `localhost:5041` baked in for the browser.

## Related repositories

[backend](https://github.com/fc-trade-manager/backend) · [frontend](https://github.com/fc-trade-manager/frontend) · [docs](https://github.com/fc-trade-manager/docs) · [api-testing](https://github.com/fc-trade-manager/api-testing) · [e2e-testing](https://github.com/fc-trade-manager/e2e-testing) · [performance-testing](https://github.com/fc-trade-manager/performance-testing)
