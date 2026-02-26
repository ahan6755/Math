import time
from uuid import uuid4

from fastapi import FastAPI, Request

from app.api.routes_attempts import router as attempts_router
from app.api.routes_curriculum import router as curriculum_router
from app.api.routes_health import router as health_router
from app.api.routes_providers import router as providers_router
from app.api.routes_profiles import router as profiles_router
from app.core.config import get_settings
from app.core.database import init_db
from app.core.logging import configure_logging, get_logger


def create_app() -> FastAPI:
    settings = get_settings()
    configure_logging(settings.log_level)
    logger = get_logger("app.main", app_name=settings.app_name)

    app = FastAPI(title=settings.app_name)

    @app.middleware("http")
    async def log_requests(request: Request, call_next):  # type: ignore[no-untyped-def]
        start = time.perf_counter()
        request_id = str(uuid4())
        try:
            response = await call_next(request)
            status_code = response.status_code
        except Exception:
            elapsed_ms = round((time.perf_counter() - start) * 1000, 2)
            logger.exception(
                "request_failed",
                extra={
                    "request_id": request_id,
                    "path": request.url.path,
                    "method": request.method,
                    "duration_ms": elapsed_ms,
                },
            )
            raise

        elapsed_ms = round((time.perf_counter() - start) * 1000, 2)
        logger.info(
            "request_complete",
            extra={
                "request_id": request_id,
                "path": request.url.path,
                "method": request.method,
                "status_code": status_code,
                "duration_ms": elapsed_ms,
            },
        )
        response.headers["X-Request-ID"] = request_id
        return response

    @app.on_event("startup")
    def on_startup() -> None:
        init_db()
        logger.info("startup_complete")

    app.include_router(health_router)
    app.include_router(profiles_router)
    app.include_router(attempts_router)
    app.include_router(curriculum_router)
    app.include_router(providers_router)
    return app


app = create_app()
