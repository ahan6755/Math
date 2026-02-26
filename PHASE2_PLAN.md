# Phase 2 Plan and Upgrade Summary

## Scope
Phase 2 was implemented as five incremental PR-sized change sets while preserving Phase 1 behavior.

## PR1: Content Scale-Up + Authoring
- Added versioned content specs:
  - `content/spec_v1/skills.json`
  - `content/spec_v1/activities.json`
- Added `tools/build_content.py`:
  - Validates prerequisites, difficulty bands, generators, validators, hints, misconceptions.
  - Runs generator QA (prompt length + parameter checks).
  - Bundles deterministic iOS artifact at:
    - `ios-app/MathMVP/Resources/Content/content_bundle_v1.0.0.json`
- Added tests and snapshots:
  - `tools/tests/test_build_content.py`
  - `tools/tests/snapshots/content_bundle_v1.snapshot.json`

## PR2: Art/Animation Pipeline
- Added asset manifest and theme packs:
  - `assets/manifest.json`
  - `assets/themes/*/theme.json`
- Added ingest/codegen tool:
  - `tools/ingest_assets.py`
  - Validates file presence, naming, dimensions/frames/duration.
  - Generates:
    - `ios-app/MathMVP/Resources/Generated/AssetCatalog.swift`
    - `ios-app/MathMVP/Resources/Generated/asset_manifest_bundle.json`
- Added runtime improvements:
  - `LottieAnimationCache` with low-memory purge.
  - `SFXService` with preload/cache and low-memory purge.
- Added localization scaffolding:
  - `ios-app/MathMVP/Resources/en.lproj/Localizable.strings`
  - `ios-app/MathMVP/Resources/es.lproj/Localizable.strings`

## PR3: More Games + Meta Progression
- Added mini-game engine and 6 mini-game definitions:
  - `ios-app/MathMVP/Services/MiniGameEngine.swift`
- Added mini-game UI and play loop:
  - `ios-app/MathMVP/Views/Game/MiniGamesView.swift`
- Extended profile meta progression:
  - Quest lines
  - Collectibles
  - Mastery-tied mini-game unlocks
- Added parent dashboard enhancements:
  - `ios-app/MathMVP/Views/Game/ParentDashboardView.swift`

## PR4: Provider Abstraction + On-Device Hybrid Fallback
- Added provider architecture in backend:
  - NAS Ollama provider (primary)
  - On-device hybrid provider (policy + templates + hint selector)
  - Deterministic provider (always available)
- Added silent failover + status tracker:
  - `backend/app/services/providers.py`
  - `backend/app/services/curriculum.py`
- Added provider status endpoint:
  - `GET /providers/status`
- Added iOS parent dashboard provider visibility:
  - Active provider
  - Last switch reason
  - Provider health state list

## PR5: Migrations + Local Analytics Export + Performance
- Added backend migration:
  - `backend/alembic/versions/0002_provider_switch_events.py`
- Added iOS local schema versioning/migrations in `LocalStore`:
  - `PRAGMA user_version`
  - Event stream table + indexes
- Added local-only analytics event stream + export:
  - `recordEvent(...)`
  - `exportAnalyticsJSON()`
  - Parent dashboard export action
- Added performance budgets/monitoring:
  - `ios-app/MathMVP/Services/PerformanceMonitor.swift`
  - Startup, memory, FPS snapshots shown in parent dashboard
- Added caching improvement:
  - Curriculum response TTL cache in `CurriculumCoordinator`

## Upgrade Steps
1. Regenerate content bundle and validate:
   - `python tools/build_content.py --deterministic --spec-dir content/spec_v1 --output ios-app/MathMVP/Resources/Content/content_bundle_v1.0.0.json`
2. Validate and regenerate asset code/bundle:
   - `python tools/ingest_assets.py --repo-root .`
3. Run tool QA tests:
   - `python tools/tests/run_content_tests.py`
4. Apply backend migrations:
   - `cd backend && alembic upgrade head`
5. Restart backend and verify provider status endpoint:
   - `curl http://<NAS_IP>:8000/providers/status`
6. Launch iOS app, enter parent dashboard, verify:
   - Provider status populated
   - Performance section visible
   - Analytics export succeeds
