from functools import lru_cache

from app.core.config import get_settings
from app.services.ai_client import OllamaClient
from app.services.curriculum import CurriculumService
from app.services.deterministic import DeterministicCurriculumEngine
from app.services.mastery import BKTParameters, MasteryService
from app.services.providers import ProviderStatusTracker, build_provider_stack
from app.services.rewards import RewardService
from app.services.safety import SafetyFilter


@lru_cache
def get_mastery_service() -> MasteryService:
    settings = get_settings()
    params = BKTParameters(learn=settings.bkt_learn, guess=settings.bkt_guess, slip=settings.bkt_slip)
    return MasteryService(params=params)


@lru_cache
def get_reward_service() -> RewardService:
    return RewardService()


@lru_cache
def get_curriculum_service() -> CurriculumService:
    settings = get_settings()
    safety_filter = SafetyFilter(settings)
    deterministic = DeterministicCurriculumEngine()
    status_tracker = get_provider_status_tracker()
    ollama_client = (
        OllamaClient(
            base_url=settings.ollama_base_url,
            model=settings.ollama_model,
            timeout_seconds=settings.ollama_timeout_seconds,
            min_delay_seconds=settings.api_min_delay_seconds,
        )
        if settings.ollama_enabled
        else None
    )
    providers, _ = build_provider_stack(
        settings=settings,
        safety_filter=safety_filter,
        deterministic_engine=deterministic,
        ollama_client=ollama_client,
    )
    if not settings.ollama_enabled:
        status_tracker.mark_disabled("nas_ollama", "ollama_disabled")
    if not settings.on_device_enabled:
        status_tracker.mark_disabled("on_device", "on_device_disabled")
    return CurriculumService(
        safety_filter=safety_filter,
        providers=providers,
        status_tracker=status_tracker,
    )


@lru_cache
def get_provider_status_tracker() -> ProviderStatusTracker:
    return ProviderStatusTracker()


def reset_service_caches() -> None:
    get_mastery_service.cache_clear()
    get_reward_service.cache_clear()
    get_curriculum_service.cache_clear()
    get_provider_status_tracker.cache_clear()
