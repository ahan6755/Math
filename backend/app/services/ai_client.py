import json
import threading
import time
from typing import Any

import httpx
from pydantic import BaseModel, ValidationError
from tenacity import retry, retry_if_exception_type, stop_after_attempt, wait_exponential

from app.core.logging import get_logger


class OllamaClient:
    def __init__(
        self,
        base_url: str,
        model: str,
        timeout_seconds: float,
        min_delay_seconds: float,
    ) -> None:
        self._client = httpx.Client(base_url=base_url.rstrip("/"), timeout=timeout_seconds)
        self._model = model
        self._min_delay_seconds = min_delay_seconds
        self._last_call_at = 0.0
        self._lock = threading.Lock()
        self._logger = get_logger("services.ai_client")

    def _throttle(self) -> None:
        with self._lock:
            now = time.monotonic()
            elapsed = now - self._last_call_at
            if elapsed < self._min_delay_seconds:
                time.sleep(self._min_delay_seconds - elapsed)
            self._last_call_at = time.monotonic()

    @retry(
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=1, min=1, max=8),
        retry=retry_if_exception_type((httpx.HTTPError, ValueError, ValidationError)),
        reraise=True,
    )
    def generate_json(self, prompt: str, schema: type[BaseModel]) -> BaseModel:
        self._throttle()

        payload: dict[str, Any] = {
            "model": self._model,
            "prompt": prompt,
            "format": "json",
            "stream": False,
        }

        response = self._client.post("/api/generate", json=payload)
        response.raise_for_status()

        body = response.json()
        raw_response = body.get("response")
        if not raw_response:
            raise ValueError("Ollama response missing 'response' field")

        if isinstance(raw_response, dict):
            parsed = raw_response
        elif isinstance(raw_response, str):
            try:
                parsed = json.loads(raw_response)
            except json.JSONDecodeError as exc:
                self._logger.warning("non_json_ai_response", extra={"error": str(exc)})
                raise ValueError("AI output was not strict JSON") from exc
        else:
            raise ValueError("AI output type was invalid")

        return schema.model_validate(parsed)
