from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session, select

from app.api.deps import get_curriculum_service, get_mastery_service, get_reward_service
from app.core.database import get_session
from app.models.db import Attempt, MasteryState, Profile
from app.models.schemas import AttemptCreate, AttemptRead, AttemptResult, CurriculumRequest, MasteryRead
from app.services.curriculum import CurriculumService
from app.services.mastery import MasteryService
from app.services.rewards import RewardService

router = APIRouter(prefix="/attempts", tags=["attempts"])


@router.post("", response_model=AttemptResult, status_code=status.HTTP_201_CREATED)
def record_attempt(
    payload: AttemptCreate,
    session: Session = Depends(get_session),
    mastery_service: MasteryService = Depends(get_mastery_service),
    reward_service: RewardService = Depends(get_reward_service),
    curriculum_service: CurriculumService = Depends(get_curriculum_service),
) -> AttemptResult:
    profile = session.get(Profile, payload.profile_id)
    if profile is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="profile_not_found")

    attempt = Attempt(
        profile_id=payload.profile_id,
        activity_type=payload.activity_type.value,
        skill=payload.skill,
        correct=payload.correct,
        response_time_ms=payload.response_time_ms,
    )
    session.add(attempt)

    mastery_state = session.exec(
        select(MasteryState).where(
            MasteryState.profile_id == payload.profile_id,
            MasteryState.skill == payload.skill,
        )
    ).first()

    updated_mastery = mastery_service.apply_attempt(
        mastery_state,
        profile_id=payload.profile_id,
        skill=payload.skill,
        correct=payload.correct,
    )
    session.add(updated_mastery)

    awarded = reward_service.award_attempt(session, payload.profile_id, payload.correct)

    session.commit()
    session.refresh(attempt)
    session.refresh(updated_mastery)
    for reward in awarded:
        session.refresh(reward)

    mastery_rows = session.exec(
        select(MasteryState).where(MasteryState.profile_id == payload.profile_id)
    ).all()
    next_activity = curriculum_service.choose_next(
        CurriculumRequest(profile_id=payload.profile_id, prefer_ai=True),
        {row.skill: row.probability for row in mastery_rows},
    )

    return AttemptResult(
        attempt=AttemptRead(
            id=attempt.id,
            profile_id=attempt.profile_id,
            activity_type=attempt.activity_type,
            skill=attempt.skill,
            correct=attempt.correct,
            response_time_ms=attempt.response_time_ms,
            created_at=attempt.created_at,
        ),
        mastery=MasteryRead(
            skill=updated_mastery.skill,
            probability=updated_mastery.probability,
            attempts_count=updated_mastery.attempts_count,
        ),
        rewards=reward_service.as_schema(awarded),
        next_activity=next_activity,
    )
