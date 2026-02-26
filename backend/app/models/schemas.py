from datetime import datetime
from enum import Enum

from pydantic import BaseModel, Field, field_validator


class ActivityType(str, Enum):
    TEN_FRAME = "ten_frame"
    NUMBER_LINE = "number_line"
    BASE_TEN_BLOCKS = "base_10_blocks"
    ARRAYS = "arrays"


class RewardType(str, Enum):
    XP = "xp"
    BADGE = "badge"
    COSMETIC = "cosmetic"


class ProfileCreate(BaseModel):
    name: str = Field(min_length=1, max_length=80)
    avatar: str = Field(default="🐼", min_length=1, max_length=8)
    parent_pin: str = Field(default="1234", min_length=4, max_length=12)


class ProfileUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=80)
    avatar: str | None = Field(default=None, min_length=1, max_length=8)


class ProfileRead(BaseModel):
    id: str
    name: str
    avatar: str
    created_at: datetime


class MasteryRead(BaseModel):
    skill: str
    probability: float = Field(ge=0.0, le=1.0)
    attempts_count: int = Field(ge=0)


class RewardEntryRead(BaseModel):
    id: str
    reward_type: RewardType
    reward_code: str
    amount: int
    metadata: dict[str, str | int | float | bool] = Field(default_factory=dict)
    created_at: datetime


class AttemptCreate(BaseModel):
    profile_id: str
    activity_type: ActivityType
    skill: str = Field(min_length=1, max_length=50)
    correct: bool
    response_time_ms: int = Field(default=0, ge=0, le=300_000)


class AttemptRead(BaseModel):
    id: str
    profile_id: str
    activity_type: ActivityType
    skill: str
    correct: bool
    response_time_ms: int
    created_at: datetime


class CurriculumActivity(BaseModel):
    activity_type: ActivityType
    skill: str = Field(min_length=1, max_length=50)
    theme: str = Field(min_length=1, max_length=30)
    difficulty: int = Field(ge=1, le=3)
    prompt: str = Field(min_length=1, max_length=180)


class CurriculumRequest(BaseModel):
    profile_id: str
    preferred_theme: str | None = Field(default=None, max_length=30)
    prefer_ai: bool = True


class CurriculumResponse(BaseModel):
    source: str = Field(pattern="^(nas_ollama|on_device|deterministic)$")
    activity: CurriculumActivity
    reason: str = Field(min_length=1, max_length=120)


class AttemptResult(BaseModel):
    attempt: AttemptRead
    mastery: MasteryRead
    rewards: list[RewardEntryRead]
    next_activity: CurriculumResponse


class AICurriculumOutput(BaseModel):
    activity_type: ActivityType
    skill: str = Field(min_length=1, max_length=50)
    theme: str = Field(min_length=1, max_length=30)
    difficulty: int = Field(ge=1, le=3)
    prompt: str = Field(min_length=1, max_length=180)
    reason: str = Field(min_length=1, max_length=120)

    @field_validator("theme")
    @classmethod
    def normalize_theme(cls, value: str) -> str:
        return value.strip().lower()


class ProviderStateRead(BaseModel):
    name: str
    status: str = Field(pattern="^(healthy|degraded|disabled|unknown)$")
    last_error: str | None = Field(default=None, max_length=160)
    last_checked_at: datetime | None = None


class ProviderStatusRead(BaseModel):
    active_provider: str
    last_switch_reason: str = Field(min_length=1, max_length=160)
    last_switch_at: datetime
    providers: list[ProviderStateRead]
