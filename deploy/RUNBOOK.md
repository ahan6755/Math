# RUNBOOK: K-3 Math App (Phase 2)

## 1) Prerequisites
- Unraid with Docker + Compose plugin enabled.
- Repository copied to NAS.
- iPad on the same LAN.
- Python 3.11 available for build tooling (`tools/`).

## 2) Prepare content + assets (required for Phase 2)
From repo root:

```bash
python tools/build_content.py --deterministic --spec-dir content/spec_v1 --output ios-app/MathMVP/Resources/Content/content_bundle_v1.0.0.json
python tools/ingest_assets.py --repo-root .
python tools/tests/run_content_tests.py
```

## 3) Start Ollama and pull model
From `deploy/`:

```bash
docker compose up -d ollama
docker compose exec ollama ollama pull llama3.1:8b
docker compose exec ollama ollama list
```

## 4) Start full stack
From `deploy/`:

```bash
docker compose up -d --build
```

Optional admin UI:

```bash
docker compose --profile admin up -d sqlite_admin
```

## 5) Apply backend migrations
From `backend/`:

```bash
alembic upgrade head
```

## 6) Verify backend endpoints

```bash
curl http://<NAS_IP>:8000/health
curl http://<NAS_IP>:8000/providers/status
```

Expected health response:

```json
{"status":"ok"}
```

## 7) Configure iOS app
In parent settings (PIN-gated):
- `Backend base URL`: `http://<NAS_IP>:8000`
- `Use mock backend`: `off` for NAS-backed provider orchestration
- `Video enable`, `time limits`, `theme`, and other controls as needed

## 8) Provider failover behavior (Phase 2)
- Provider order: `nas_ollama` -> `on_device` -> `deterministic`.
- Failover is silent; kid flow continues offline/local.
- Parent dashboard shows:
  - active provider
  - last switch reason
  - provider health/degraded status

## 9) Local analytics export (Phase 2)
- Parent dashboard includes `Export local analytics JSON`.
- Export file is written under iOS app support exports directory.
- Data remains local-only unless manually moved.

## 10) Troubleshooting
1. Backend unhealthy:
   - `docker compose logs -f backend`
   - confirm `APP_DATABASE_URL` and SQLite volume mounted.
2. Ollama unavailable:
   - `docker compose logs -f ollama`
   - confirm model exists via `ollama list`.
3. Provider stuck on deterministic:
   - check `/providers/status` for `last_switch_reason` and degraded providers.
4. Content/asset validation failures:
   - rerun `tools/build_content.py`, `tools/ingest_assets.py`, and `tools/tests/run_content_tests.py`.

## 11) Update flow
After backend/app/tooling changes:

```bash
docker compose up -d --build backend
```

Then re-run:

```bash
curl http://<NAS_IP>:8000/health
curl http://<NAS_IP>:8000/providers/status
```
