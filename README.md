# K-3 Math App (Phase 1 MVP)

Monorepo containing:
- `backend/`: FastAPI backend with SQLite, curriculum engine, mastery model, rewards ledger, and Ollama JSON-only integration.
- `ios-app/`: SwiftUI iOS app with offline-first learning activities, profiles, parent gate, local persistence, and game loop.
- `deploy/`: Docker Compose stack and Unraid-focused runbook.
- `content/` + `assets/`: Phase 2 authoring specs, theme packs, and generated app bundles.
- `tools/`: content/asset validation and codegen scripts with snapshot tests.

## Quick Start

### Backend
```bash
cd backend
python -m venv .venv
source .venv/bin/activate
pip install -e '.[dev]'
cp .env.example .env
pytest
uvicorn app.main:app --reload
```

### iOS
```bash
cd ios-app
xcodegen generate
open MathMVP.xcodeproj
```

### Deploy
```bash
cd deploy
docker compose up -d --build
```

### Phase 2 Tooling
```bash
python tools/build_content.py --deterministic --spec-dir content/spec_v1 --output ios-app/MathMVP/Resources/Content/content_bundle_v1.0.0.json
python tools/ingest_assets.py --repo-root .
python tools/tests/run_content_tests.py
```
