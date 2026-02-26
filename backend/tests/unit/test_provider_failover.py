from __future__ import annotations

from app.models.schemas import ActivityType, CurriculumActivity, CurriculumRequest, CurriculumResponse
from app.services.curriculum import CurriculumService
from app.services.providers import ProviderStatusTracker
from app.services.safety import SafetyFilter
from app.core.config import Settings


class FailingProvider:
    name = "nas_ollama"

    def generate(self, request: CurriculumRequest, mastery_map: dict[str, float], safe_theme: str) -> CurriculumResponse:
        raise RuntimeError("simulated_nas_down")


class OnDeviceProviderStub:
    name = "on_device"

    def generate(self, request: CurriculumRequest, mastery_map: dict[str, float], safe_theme: str) -> CurriculumResponse:
        return CurriculumResponse(
            source="on_device",
            activity=CurriculumActivity(
                activity_type=ActivityType.TEN_FRAME,
                skill="counting_10",
                theme=safe_theme,
                difficulty=1,
                prompt="Use a ten-frame to show 5.",
            ),
            reason="on_device_policy_model",
        )


class DeterministicProviderStub:
    name = "deterministic"

    def generate(self, request: CurriculumRequest, mastery_map: dict[str, float], safe_theme: str) -> CurriculumResponse:
        return CurriculumResponse(
            source="deterministic",
            activity=CurriculumActivity(
                activity_type=ActivityType.NUMBER_LINE,
                skill="number_line_20",
                theme=safe_theme,
                difficulty=1,
                prompt="Hop to 7.",
            ),
            reason="deterministic_policy",
        )


def test_curriculum_service_falls_back_to_on_device() -> None:
    safety = SafetyFilter(Settings())
    tracker = ProviderStatusTracker()
    service = CurriculumService(
        safety_filter=safety,
        providers=[FailingProvider(), OnDeviceProviderStub(), DeterministicProviderStub()],
        status_tracker=tracker,
    )

    response = service.choose_next(
        CurriculumRequest(profile_id="kid-1", preferred_theme="space", prefer_ai=True),
        mastery_map={"counting_10": 0.2},
    )

    assert response.source == "on_device"
    status = service.provider_status()
    assert status["active_provider"] == "on_device"


def test_curriculum_service_uses_deterministic_when_ai_not_preferred() -> None:
    safety = SafetyFilter(Settings())
    tracker = ProviderStatusTracker()
    service = CurriculumService(
        safety_filter=safety,
        providers=[OnDeviceProviderStub(), DeterministicProviderStub()],
        status_tracker=tracker,
    )

    response = service.choose_next(
        CurriculumRequest(profile_id="kid-1", preferred_theme="space", prefer_ai=False),
        mastery_map={"counting_10": 0.2},
    )
    assert response.source == "deterministic"
