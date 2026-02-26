from datetime import UTC, datetime
from uuid import uuid4

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, SQLModel


class Profile(SQLModel, table=True):
    id: str = Field(default_factory=lambda: str(uuid4()), primary_key=True)
    name: str = Field(max_length=80, index=True)
    avatar: str = Field(default="🐼", max_length=8)
    parent_pin_hash: str = Field(default="", max_length=128)
    created_at: datetime = Field(default_factory=lambda: datetime.now(UTC), nullable=False)


class Attempt(SQLModel, table=True):
    id: str = Field(default_factory=lambda: str(uuid4()), primary_key=True)
    profile_id: str = Field(foreign_key="profile.id", index=True)
    activity_type: str = Field(max_length=50)
    skill: str = Field(max_length=50, index=True)
    correct: bool = Field(default=False)
    response_time_ms: int = Field(default=0, ge=0)
    created_at: datetime = Field(default_factory=lambda: datetime.now(UTC), nullable=False)


class MasteryState(SQLModel, table=True):
    __table_args__ = (UniqueConstraint("profile_id", "skill", name="uq_profile_skill"),)

    id: str = Field(default_factory=lambda: str(uuid4()), primary_key=True)
    profile_id: str = Field(foreign_key="profile.id", index=True)
    skill: str = Field(max_length=50, index=True)
    probability: float = Field(default=0.2, ge=0.0, le=0.99)
    attempts_count: int = Field(default=0, ge=0)
    last_updated_at: datetime = Field(default_factory=lambda: datetime.now(UTC), nullable=False)


class RewardLedger(SQLModel, table=True):
    id: str = Field(default_factory=lambda: str(uuid4()), primary_key=True)
    profile_id: str = Field(foreign_key="profile.id", index=True)
    reward_type: str = Field(max_length=32)
    reward_code: str = Field(max_length=64, index=True)
    amount: int = Field(default=0)
    metadata_json: str = Field(default="{}", max_length=1024)
    created_at: datetime = Field(default_factory=lambda: datetime.now(UTC), nullable=False)


class ProviderSwitchEvent(SQLModel, table=True):
    id: str = Field(default_factory=lambda: str(uuid4()), primary_key=True)
    provider_name: str = Field(max_length=40, index=True)
    reason: str = Field(max_length=160)
    status: str = Field(max_length=20, index=True)
    created_at: datetime = Field(default_factory=lambda: datetime.now(UTC), nullable=False)
