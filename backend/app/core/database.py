from collections.abc import Generator
from functools import lru_cache

from sqlmodel import SQLModel, Session, create_engine

from app.core.config import get_settings


@lru_cache
def get_engine():
    settings = get_settings()
    connect_args = {"check_same_thread": False} if settings.database_url.startswith("sqlite") else {}
    return create_engine(settings.database_url, connect_args=connect_args, pool_pre_ping=True)


def init_db() -> None:
    from app.models import db  # noqa: F401

    SQLModel.metadata.create_all(get_engine())


def get_session() -> Generator[Session, None, None]:
    with Session(get_engine()) as session:
        yield session


def reset_database_engine_cache() -> None:
    get_engine.cache_clear()
