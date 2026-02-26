from __future__ import annotations

from dataclasses import dataclass
from datetime import UTC, datetime
from threading import Lock
from typing import Protocol

from app.core.config import Settings
from app.models.schemas import AICurriculumOutput, CurriculumActivity, CurriculumRequest, CurriculumResponse
from app.services.ai_client import OllamaClient
from app.services.deterministic import DeterministicCurriculumEngine
from app.services.safety import SafetyFilter


class CurriculumProvider(Protocol):
    name: str

    def generate(
        self,
        request: CurriculumRequest,
        mastery_map: dict[str, float],
        safe_theme: str,
    ) -> CurriculumResponse:
        ...


class DeterministicProvider:
    name = "deterministic"

    def __init__(self, engine: DeterministicCurriculumEngine) -> None:
        self._engine = engine

    def generate(
        self,
        request: CurriculumRequest,
        mastery_map: dict[str, float],
        safe_theme: str,
    ) -> CurriculumResponse:
        activity = self._engine.next_activity(mastery_map, preferred_theme=safe_theme)
        return CurriculumResponse(source=self.name, activity=activity, reason="deterministic_policy")


class NASOllamaProvider:
    name = "nas_ollama"

    def __init__(self, ollama_client: OllamaClient, safety_filter: SafetyFilter) -> None:
        self._ollama_client = ollama_client
        self._safety_filter = safety_filter

    def generate(
        self,
        request: CurriculumRequest,
        mastery_map: dict[str, float],
        safe_theme: str,
    ) -> CurriculumResponse:
        compact_mastery = ", ".join(
            f"{skill}:{round(probability, 3)}" for skill, probability in sorted(mastery_map.items())
        )
        prompt = (
            "Return JSON only. No markdown, no prose outside JSON. "
            "Create one K-3 math activity using one manipulative: ten_frame, number_line, base_10_blocks, arrays. "
            "Schema keys: activity_type, skill, theme, difficulty, prompt, reason. "
            "difficulty must be integer 1..3. prompt <= 180 chars. "
            f"profile_id={request.profile_id}; preferred_theme={safe_theme}; mastery={compact_mastery or 'none'}"
        )

        ai_output = self._ollama_client.generate_json(prompt, AICurriculumOutput)
        candidate = CurriculumActivity(
            activity_type=ai_output.activity_type,
            skill=ai_output.skill,
            theme=self._safety_filter.sanitize_theme(ai_output.theme, default_theme=safe_theme),
            difficulty=ai_output.difficulty,
            prompt=ai_output.prompt,
        )

        safety_result = self._safety_filter.validate_activity(candidate)
        if not safety_result.safe:
            raise ValueError(f"nas_ollama_safety_reject:{safety_result.reason}")

        return CurriculumResponse(source=self.name, activity=candidate, reason=ai_output.reason)


class OnDeviceProvider:
    name = "on_device"

    _templates: dict[str, list[str]] = {
        "counting_10": [
            "Use a ten-frame to show {target}.",
            "Count out {target} objects and match them to the frame.",
        ],
        "number_line_20": [
            "Start at {start} and land on {target}.",
            "Hop from {start} to {target} on the number line.",
        ],
        "base10_intro": [
            "Build {target} using tens and ones.",
            "Show {target} with base-10 rods and units.",
        ],
        "array_groups": [
            "Create {rows} rows with {columns} in each row.",
            "Arrange dots into {rows} by {columns}.",
        ],
    }

    _hints: dict[str, str] = {
        "counting_10": "Touch each item once while counting.",
        "number_line_20": "Move one tick at a time unless told to skip count.",
        "base10_intro": "Tens first, then ones.",
        "array_groups": "Every row must have equal columns.",
    }

    def __init__(
        self,
        deterministic_provider: DeterministicProvider,
        safety_filter: SafetyFilter,
    ) -> None:
        self._deterministic_provider = deterministic_provider
        self._safety_filter = safety_filter

    def generate(
        self,
        request: CurriculumRequest,
        mastery_map: dict[str, float],
        safe_theme: str,
    ) -> CurriculumResponse:
        baseline = self._deterministic_provider.generate(request, mastery_map, safe_theme)
        skill = baseline.activity.skill
        template_options = self._templates.get(skill)

        if not template_options:
            return CurriculumResponse(
                source=self.name,
                activity=baseline.activity,
                reason="on_device_template_fallback",
            )

        difficulty = baseline.activity.difficulty
        template = template_options[(difficulty - 1) % len(template_options)]

        parameters = self._parameters_for_skill(skill, difficulty)
        prompt_core = template.format(**parameters)
        prompt = f"{prompt_core} Hint: {self._hints.get(skill, 'Try your best.')}"

        candidate = CurriculumActivity(
            activity_type=baseline.activity.activity_type,
            skill=skill,
            theme=safe_theme,
            difficulty=difficulty,
            prompt=prompt[:180],
        )

        safety_result = self._safety_filter.validate_activity(candidate)
        if not safety_result.safe:
            raise ValueError(f"on_device_safety_reject:{safety_result.reason}")

        return CurriculumResponse(
            source=self.name,
            activity=candidate,
            reason="on_device_policy_model",
        )

    @staticmethod
    def _parameters_for_skill(skill: str, difficulty: int) -> dict[str, int]:
        if skill == "counting_10":
            return {"target": min(10, 4 + difficulty * 2)}
        if skill == "number_line_20":
            start = max(0, difficulty - 1)
            return {"start": start, "target": min(20, 7 + difficulty * 4)}
        if skill == "base10_intro":
            return {"target": 12 + difficulty * 8}
        return {"rows": difficulty + 1, "columns": difficulty + 2}


@dataclass
class ProviderState:
    name: str
    status: str
    last_error: str | None
    last_checked_at: datetime | None


class ProviderStatusTracker:
    def __init__(self) -> None:
        self._lock = Lock()
        self._active_provider = "deterministic"
        self._last_switch_reason = "startup_default"
        self._last_switch_at = datetime.now(UTC)
        self._providers: dict[str, ProviderState] = {
            "nas_ollama": ProviderState(
                name="nas_ollama",
                status="unknown",
                last_error=None,
                last_checked_at=None,
            ),
            "on_device": ProviderState(
                name="on_device",
                status="unknown",
                last_error=None,
                last_checked_at=None,
            ),
            "deterministic": ProviderState(
                name="deterministic",
                status="healthy",
                last_error=None,
                last_checked_at=datetime.now(UTC),
            ),
        }

    def mark_disabled(self, provider_name: str, reason: str) -> None:
        with self._lock:
            state = self._providers[provider_name]
            state.status = "disabled"
            state.last_error = reason[:160]
            state.last_checked_at = datetime.now(UTC)

    def mark_success(self, provider_name: str, reason: str) -> None:
        with self._lock:
            state = self._providers[provider_name]
            state.status = "healthy"
            state.last_error = None
            state.last_checked_at = datetime.now(UTC)
            if self._active_provider != provider_name:
                self._active_provider = provider_name
                self._last_switch_reason = reason[:160]
                self._last_switch_at = datetime.now(UTC)

    def mark_failure(self, provider_name: str, reason: str) -> None:
        with self._lock:
            state = self._providers[provider_name]
            state.status = "degraded"
            state.last_error = reason[:160]
            state.last_checked_at = datetime.now(UTC)

    def snapshot(self) -> dict[str, object]:
        with self._lock:
            providers = [
                {
                    "name": state.name,
                    "status": state.status,
                    "last_error": state.last_error,
                    "last_checked_at": state.last_checked_at,
                }
                for _, state in sorted(self._providers.items(), key=lambda item: item[0])
            ]
            return {
                "active_provider": self._active_provider,
                "last_switch_reason": self._last_switch_reason,
                "last_switch_at": self._last_switch_at,
                "providers": providers,
            }


def build_provider_stack(
    settings: Settings,
    safety_filter: SafetyFilter,
    deterministic_engine: DeterministicCurriculumEngine,
    ollama_client: OllamaClient | None,
) -> tuple[list[CurriculumProvider], DeterministicProvider]:
    deterministic_provider = DeterministicProvider(engine=deterministic_engine)
    providers: list[CurriculumProvider] = []

    if settings.ollama_enabled and ollama_client is not None:
        providers.append(NASOllamaProvider(ollama_client=ollama_client, safety_filter=safety_filter))

    if settings.on_device_enabled:
        providers.append(
            OnDeviceProvider(
                deterministic_provider=deterministic_provider,
                safety_filter=safety_filter,
            )
        )

    providers.append(deterministic_provider)
    return providers, deterministic_provider
