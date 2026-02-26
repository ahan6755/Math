from fastapi import APIRouter, Depends

from app.api.deps import get_curriculum_service
from app.models.schemas import ProviderStatusRead
from app.services.curriculum import CurriculumService

router = APIRouter(prefix="/providers", tags=["providers"])


@router.get("/status", response_model=ProviderStatusRead)
def provider_status(curriculum_service: CurriculumService = Depends(get_curriculum_service)) -> ProviderStatusRead:
    return ProviderStatusRead.model_validate(curriculum_service.provider_status())
