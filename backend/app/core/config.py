from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_prefix="APP_", env_file=".env", extra="ignore")

    app_name: str = "math-app-backend"
    environment: str = "development"
    log_level: str = "INFO"

    database_url: str = "sqlite:///./data/math_app.db"

    ollama_enabled: bool = True
    ollama_base_url: str = "http://ollama:11434"
    ollama_model: str = "llama3.1:8b"
    ollama_timeout_seconds: float = 10.0
    api_min_delay_seconds: float = 1.0
    on_device_enabled: bool = True

    ai_max_prompt_chars: int = 180
    allowed_themes_csv: str = "space,animals,nature,adventure,ocean,music,robots,farm,castle,sports"
    blocked_terms_csv: str = "violence,sexual,drugs,politics,religion,weapon,kill,abuse,profanity"

    bkt_learn: float = 0.12
    bkt_guess: float = 0.2
    bkt_slip: float = 0.1

    @property
    def allowed_themes(self) -> set[str]:
        return {value.strip().lower() for value in self.allowed_themes_csv.split(",") if value.strip()}

    @property
    def blocked_terms(self) -> set[str]:
        return {value.strip().lower() for value in self.blocked_terms_csv.split(",") if value.strip()}


@lru_cache
def get_settings() -> Settings:
    return Settings()
