from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session, select

from app.api.deps import get_curriculum_service
from app.core.database import get_session
from app.models.db import MasteryState, Profile
from app.models.schemas import CurriculumRequest, CurriculumResponse
from app.services.curriculum import CurriculumService

router = APIRouter(prefix="/curriculum", tags=["curriculum"])


@router.post("/next", response_model=CurriculumResponse)
def next_activity(
    payload: CurriculumRequest,
    session: Session = Depends(get_session),
    curriculum_service: CurriculumService = Depends(get_curriculum_service),
) -> CurriculumResponse:
    profile = session.get(Profile, payload.profile_id)
    if profile is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="profile_not_found")

    mastery_rows = session.exec(
        select(MasteryState).where(MasteryState.profile_id == payload.profile_id)
    ).all()
    mastery_map = {row.skill: row.probability for row in mastery_rows}

    return curriculum_service.choose_next(payload, mastery_map)
