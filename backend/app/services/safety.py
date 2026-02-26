from dataclasses import dataclass

from app.core.config import Settings
from app.models.schemas import CurriculumActivity


@dataclass(frozen=True)
class SafetyResult:
    safe: bool
    reason: str


class SafetyFilter:
    def __init__(self, settings: Settings) -> None:
        self._allowed_themes = settings.allowed_themes
        self._blocked_terms = settings.blocked_terms
        self._max_prompt_chars = settings.ai_max_prompt_chars

    def sanitize_theme(self, theme: str | None, default_theme: str = "space") -> str:
        if not theme:
            return default_theme
        normalized = theme.strip().lower()
        return normalized if normalized in self._allowed_themes else default_theme

    def _contains_blocked_terms(self, text: str) -> bool:
        normalized = text.lower()
        return any(term in normalized for term in self._blocked_terms)

    def validate_activity(self, activity: CurriculumActivity) -> SafetyResult:
        if activity.theme.lower() not in self._allowed_themes:
            return SafetyResult(False, "theme_not_allowlisted")

        if len(activity.prompt) > self._max_prompt_chars:
            return SafetyResult(False, "prompt_too_long")

        if self._contains_blocked_terms(activity.prompt) or self._contains_blocked_terms(activity.skill):
            return SafetyResult(False, "blocked_terms_detected")

        return SafetyResult(True, "ok")
