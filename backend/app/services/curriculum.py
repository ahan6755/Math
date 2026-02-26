from __future__ import annotations

from collections.abc import Mapping

from app.core.logging import get_logger
from app.models.schemas import CurriculumRequest, CurriculumResponse
from app.services.providers import CurriculumProvider, ProviderStatusTracker
from app.services.safety import SafetyFilter


class CurriculumService:
    def __init__(
        self,
        safety_filter: SafetyFilter,
        providers: list[CurriculumProvider],
        status_tracker: ProviderStatusTracker,
    ) -> None:
        self._safety_filter = safety_filter
        self._providers = providers
        self._status_tracker = status_tracker
        self._logger = get_logger("services.curriculum")

    def choose_next(
        self,
        request: CurriculumRequest,
        mastery_map: Mapping[str, float],
    ) -> CurriculumResponse:
        safe_theme = self._safety_filter.sanitize_theme(request.preferred_theme, default_theme="space")
        mastery = dict(mastery_map)

        if not request.prefer_ai:
            deterministic = self._invoke_provider("deterministic", request, mastery, safe_theme)
            self._status_tracker.mark_success("deterministic", "prefer_ai_disabled")
            return deterministic

        failure_messages: list[str] = []
        for provider in self._providers:
            if provider.name == "deterministic":
                continue

            try:
                response = provider.generate(request, mastery, safe_theme)
                self._status_tracker.mark_success(provider.name, "provider_selected")
                return response
            except Exception as exc:  # noqa: BLE001
                error_message = f"{provider.name}:{str(exc)}"
                failure_messages.append(error_message)
                self._status_tracker.mark_failure(provider.name, error_message)
                self._logger.warning(
                    "provider_failure",
                    extra={"provider": provider.name, "error": str(exc)},
                )

        deterministic_reason = (
            "silent_failover:" + "|".join(failure_messages)
            if failure_messages
            else "deterministic_policy"
        )
        deterministic = self._invoke_provider("deterministic", request, mastery, safe_theme)
        deterministic.reason = deterministic_reason[:120]
        self._status_tracker.mark_success("deterministic", deterministic.reason)
        return deterministic

    def provider_status(self) -> dict[str, object]:
        return self._status_tracker.snapshot()

    def _invoke_provider(
        self,
        provider_name: str,
        request: CurriculumRequest,
        mastery: dict[str, float],
        safe_theme: str,
    ) -> CurriculumResponse:
        for provider in self._providers:
            if provider.name == provider_name:
                return provider.generate(request, mastery, safe_theme)
        raise RuntimeError(f"provider_not_found:{provider_name}")
