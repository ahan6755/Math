from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session, select

from app.core.database import get_session
from app.models.db import MasteryState, Profile, RewardLedger
from app.models.schemas import MasteryRead, ProfileCreate, ProfileRead, ProfileUpdate, RewardEntryRead
from app.services.rewards import RewardService

router = APIRouter(prefix="/profiles", tags=["profiles"])


def _hash_pin(pin: str) -> str:
    # Not intended as auth-grade security; this is a local parent gate helper value.
    return f"pin::{abs(hash(pin))}"


@router.post("", response_model=ProfileRead, status_code=status.HTTP_201_CREATED)
def create_profile(payload: ProfileCreate, session: Session = Depends(get_session)) -> ProfileRead:
    profile = Profile(name=payload.name.strip(), avatar=payload.avatar, parent_pin_hash=_hash_pin(payload.parent_pin))
    session.add(profile)
    session.commit()
    session.refresh(profile)
    return ProfileRead.model_validate(profile, from_attributes=True)


@router.get("", response_model=list[ProfileRead])
def list_profiles(session: Session = Depends(get_session)) -> list[ProfileRead]:
    profiles = session.exec(select(Profile).order_by(Profile.created_at)).all()
    return [ProfileRead.model_validate(profile, from_attributes=True) for profile in profiles]


@router.patch("/{profile_id}", response_model=ProfileRead)
def update_profile(
    profile_id: str,
    payload: ProfileUpdate,
    session: Session = Depends(get_session),
) -> ProfileRead:
    profile = session.get(Profile, profile_id)
    if profile is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="profile_not_found")

    update_fields = payload.model_dump(exclude_unset=True)
    for key, value in update_fields.items():
        setattr(profile, key, value)

    session.add(profile)
    session.commit()
    session.refresh(profile)
    return ProfileRead.model_validate(profile, from_attributes=True)


@router.get("/{profile_id}/mastery", response_model=list[MasteryRead])
def get_mastery(profile_id: str, session: Session = Depends(get_session)) -> list[MasteryRead]:
    profile = session.get(Profile, profile_id)
    if profile is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="profile_not_found")

    rows = session.exec(
        select(MasteryState)
        .where(MasteryState.profile_id == profile_id)
        .order_by(MasteryState.skill)
    ).all()
    return [
        MasteryRead(skill=row.skill, probability=row.probability, attempts_count=row.attempts_count)
        for row in rows
    ]


@router.get("/{profile_id}/rewards", response_model=list[RewardEntryRead])
def get_rewards(profile_id: str, session: Session = Depends(get_session)) -> list[RewardEntryRead]:
    profile = session.get(Profile, profile_id)
    if profile is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="profile_not_found")

    rows = session.exec(
        select(RewardLedger)
        .where(RewardLedger.profile_id == profile_id)
        .order_by(RewardLedger.created_at)
    ).all()
    return RewardService.as_schema(rows)
