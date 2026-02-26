from fastapi import APIRouter
from sqlalchemy import text
from sqlmodel import Session

from app.core.database import get_engine

router = APIRouter(tags=["health"])


@router.get("/health")
def health() -> dict[str, str]:
    with Session(get_engine()) as session:
        session.exec(text("SELECT 1"))
    return {"status": "ok"}
