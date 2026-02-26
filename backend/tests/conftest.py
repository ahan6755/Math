from pathlib import Path

import pytest
from fastapi.testclient import TestClient


@pytest.fixture
def client(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> TestClient:
    db_path = tmp_path / "test_math_app.db"
    monkeypatch.setenv("APP_DATABASE_URL", f"sqlite:///{db_path}")
    monkeypatch.setenv("APP_OLLAMA_ENABLED", "false")

    from app.api.deps import reset_service_caches
    from app.core.config import get_settings
    from app.core.database import reset_database_engine_cache

    get_settings.cache_clear()
    reset_database_engine_cache()
    reset_service_caches()

    from app.main import create_app

    app = create_app()
    with TestClient(app) as test_client:
        yield test_client

    get_settings.cache_clear()
    reset_database_engine_cache()
    reset_service_caches()
