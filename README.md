# FC Trade Manager — Environment

**English** | [Português (BR)](README.pt-BR.md)

![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-17-4169E1?logo=postgresql&logoColor=white)
[![qa](https://github.com/fc-trade-manager/environment/actions/workflows/qa.yml/badge.svg)](https://github.com/fc-trade-manager/environment/actions/workflows/qa.yml)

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
- [Continuous integration (QA pipeline)](#continuous-integration-qa-pipeline)
- [Notes](#notes)
- [Related repositories](#related-repositories)

---

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Base environment: PostgreSQL 17, a one-off EF Core migration job, the API and the front end (`ui` profile) |
| `docker-compose.test.yml` | Test mode, layered over the base file: price simulation off and a 5-second alert interval |
| `scripts/` | Scripts used for the CI pipeline (one of them starts the stack in test mode and the other one generates price history) |
| `.github/` | QA workflow and Actions setup |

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

## Continuous integration (QA pipeline)

The `qa` workflow ([`.github/workflows/qa.yml`](.github/workflows/qa.yml)) runs the three automated suites against a fresh, throwaway environment on a GitHub-hosted runner. It lives in this repository because this is where the Compose files are: every suite needs the same environment, so the logic exists in one place.

### How it works

```text
Run workflow (manual)
   │
   ├── api   → Newman         (stack in test mode)
   ├── e2e   → Playwright     (stack in test mode + front end)
   └── perf  → k6             (stack in test mode)
   │
   └── summary (result of each suite)
```

The three jobs run in parallel. **Each job has its own stack**, so no suite sees data written by another. Prices are global in the application, so sharing one database would make the suites interfere with each other.

Every job does the same preparation, through the composite action [`setup-stack`](.github/actions/setup-stack/action.yml):

1. Checks out `backend`, `frontend`, `price-seed-script` and the repository of the suite, **side by side** (the Compose file builds from `../backend` and `../frontend`).
2. [`scripts/up-test-env.sh`](scripts/up-test-env.sh) starts the stack in test mode (`docker-compose.test.yml`), with the front end only for E2E, and waits until it is healthy.
3. [`scripts/load-prices.sh`](scripts/load-prices.sh) waits for the card catalog to be imported, generates a **fresh** price history with `price-seed-script` and loads it. The history is generated on every run, so the dates are always recent.

Then each job runs its suite:

| Job | Suite | What runs |
| --- | --- | --- |
| `api` | [api-testing](https://github.com/fc-trade-manager/api-testing) | `npm run test:seeded` (Newman) |
| `e2e` | [e2e-testing](https://github.com/fc-trade-manager/e2e-testing) | `npm test` (Chromium and the 360×800 mobile project) |
| `perf` | [performance-testing](https://github.com/fc-trade-manager/performance-testing) | `PREP`, the volume SQL, then PF-01, PF-02, PF-03 and PF-05 in sequence |

The PF-04 stress test is not part of the pipeline: on a shared runner of 2 vCPUs, the API, the database and k6 compete for the same CPU, so the breaking point it finds would say more about the runner than about the application.

### Running it

1. Open **Actions → qa → Run workflow**.
2. Choose the branch, tag or SHA of `backend` and `frontend` (default `main`).
3. Tick the suites to run: `run_api`, `run_e2e` and `run_perf`. Running one job at a time is useful for debugging; the `perf` job is the slowest (about 20 minutes).

### Results

- The **summary** job writes the result of each suite to the run summary.
- Reports are uploaded as artifacts and kept for 14 days: `api-reports`, `e2e-report` (HTML report, traces, videos and screenshots of failures) and `perf-reports` (JSON and HTML per scenario).
- If a job fails, the last 200 lines of the Compose logs are printed in the job log.
- The stack is always removed at the end (`down -v`), even when the job fails.

![pipeline](docs/img/pipeline.png)

### Design decisions

- **Thin YAML, logic in scripts.** The workflow only calls the scripts and the composite action. The same scripts would run in another CI system, which makes a later migration to Azure DevOps a matter of rewriting a small YAML file.
- **The seed waits for the catalog.** If the price history were loaded before the API imported the cards, the SQL would insert zero rows without any error. `load-prices.sh` polls the `Cards` table first.
- **Suites run on the runner, not inside containers.** The tests reach the stack through `localhost`. Inside the Compose network the API would be `http://api:8080`, but the front end has `localhost:5041` baked into its build for the browser.
- **A failing limit does not stop the other scenarios.** In the `perf` job each k6 scenario uses `if: ${{ !cancelled() }}`, so all reports are produced even if one threshold fails. The job still ends red.
- **Public repositories.** All repositories are public, so the checkouts need no token and the hosted runners are free.

### Performance limits on the runner

Results on a shared 2-vCPU runner are indicative, not absolute. If a p95 limit fails only because of the runner's CPU, the limits can be relaxed with the `T_READ` and `T_WRITE` variables in the `perf` job (see the comment in the workflow) without changing the test plan. Compare runs only against runs on the same kind of runner.

## Notes

- When you change `API_PORT`, rebuild the front end (`--build`): the API URL is baked into the build.
- The database is published on `127.0.0.1:5432`. If another PostgreSQL already uses that port, set `DB_PORT=5433`.
- Never use these default values outside local or CI environments.
- In a pipeline, run the tests on the runner against `localhost`. Inside the compose network the API is `http://api:8080`, but the front end has `localhost:5041` baked in for the browser.

## Related repositories

[backend](https://github.com/fc-trade-manager/backend) · [frontend](https://github.com/fc-trade-manager/frontend) · [docs](https://github.com/fc-trade-manager/docs) · [api-testing](https://github.com/fc-trade-manager/api-testing) · [e2e-testing](https://github.com/fc-trade-manager/e2e-testing) · [performance-testing](https://github.com/fc-trade-manager/performance-testing)
