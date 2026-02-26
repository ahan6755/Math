.PHONY: backend-install backend-test backend-run ios-generate content-build assets-build tools-test

backend-install:
	cd backend && python -m venv .venv && . .venv/bin/activate && pip install -e '.[dev]'

backend-test:
	cd backend && . .venv/bin/activate && pytest -q

backend-run:
	cd backend && . .venv/bin/activate && uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload

ios-generate:
	cd ios-app && xcodegen generate

content-build:
	python tools/build_content.py --deterministic --spec-dir content/spec_v1 --output ios-app/MathMVP/Resources/Content/content_bundle_v1.0.0.json

assets-build:
	python tools/ingest_assets.py --repo-root .

tools-test:
	python tools/tests/run_content_tests.py
