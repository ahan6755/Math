import pytest
from pydantic import ValidationError

from app.core.config import Settings
from app.models.schemas import (
    AICurriculumOutput,
    ActivityType,
    CurriculumActivity,
    CurriculumResponse,
    ProviderStatusRead,
)
from app.services.safety import SafetyFilter


def test_ai_schema_rejects_prompt_too_long() -> None:
    with pytest.raises(ValidationError):
        AICurriculumOutput(
            activity_type=ActivityType.TEN_FRAME,
            skill="counting_10",
            theme="space",
            difficulty=1,
            prompt="x" * 181,
            reason="too long",
        )


def test_ai_schema_accepts_valid_payload() -> None:
    payload = AICurriculumOutput(
        activity_type=ActivityType.NUMBER_LINE,
        skill="number_line_20",
        theme="nature",
        difficulty=2,
        prompt="Hop to 12 on the number line.",
        reason="low mastery",
    )
    assert payload.activity_type == ActivityType.NUMBER_LINE


def test_safety_filter_blocks_disallowed_theme_and_prompt_terms() -> None:
    settings = Settings(
        allowed_themes_csv="space,nature",
        blocked_terms_csv="violence,kill",
        ai_max_prompt_chars=120,
    )
    safety = SafetyFilter(settings)

    unsafe = CurriculumActivity(
        activity_type=ActivityType.ARRAYS,
        skill="array_groups",
        theme="space",
        difficulty=1,
        prompt="Use violence to solve the array.",
    )

    result = safety.validate_activity(unsafe)
    assert not result.safe
    assert result.reason == "blocked_terms_detected"

    assert safety.sanitize_theme("unknown", default_theme="nature") == "nature"


def test_curriculum_response_source_enum_includes_new_providers() -> None:
    response = CurriculumResponse(
        source="on_device",
        activity=CurriculumActivity(
            activity_type=ActivityType.TEN_FRAME,
            skill="counting_10",
            theme="space",
            difficulty=1,
            prompt="Fill with five counters.",
        ),
        reason="fallback",
    )
    assert response.source == "on_device"


def test_provider_status_schema_validates() -> None:
    payload = ProviderStatusRead.model_validate(
        {
            "active_provider": "deterministic",
            "last_switch_reason": "startup_default",
            "last_switch_at": "2026-01-01T00:00:00Z",
            "providers": [
                {
                    "name": "deterministic",
                    "status": "healthy",
                    "last_error": None,
                    "last_checked_at": "2026-01-01T00:00:00Z",
                }
            ],
        }
    )
    assert payload.active_provider == "deterministic"
