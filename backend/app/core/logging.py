import logging
from typing import Any

from pythonjsonlogger import jsonlogger


_LOGGING_CONFIGURED = False


def configure_logging(level: str = "INFO") -> None:
    global _LOGGING_CONFIGURED
    if _LOGGING_CONFIGURED:
        return

    root = logging.getLogger()
    root.setLevel(level.upper())

    handler = logging.StreamHandler()
    formatter = jsonlogger.JsonFormatter(
        "%(asctime)s %(levelname)s %(name)s %(message)s %(module)s %(funcName)s"
    )
    handler.setFormatter(formatter)

    root.handlers.clear()
    root.addHandler(handler)
    _LOGGING_CONFIGURED = True


def get_logger(name: str, **context: Any) -> logging.LoggerAdapter[Any]:
    logger = logging.getLogger(name)
    return logging.LoggerAdapter(logger, extra=context)
