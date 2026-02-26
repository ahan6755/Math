import json
from collections.abc import Iterable

from sqlmodel import Session, select

from app.models.db import RewardLedger
from app.models.schemas import RewardEntryRead, RewardType


class RewardService:
    BADGE_THRESHOLDS: list[tuple[str, int]] = [
        ("first_steps", 50),
        ("problem_solver", 150),
        ("math_champion", 300),
    ]
    COSMETIC_THRESHOLDS: list[tuple[str, int]] = [
        ("rocket_hat", 120),
        ("gold_star_trail", 260),
        ("nebula_frame", 400),
    ]

    def _total_xp(self, session: Session, profile_id: str) -> int:
        xp_rows = session.exec(
            select(RewardLedger).where(
                RewardLedger.profile_id == profile_id,
                RewardLedger.reward_type == RewardType.XP.value,
            )
        ).all()
        return sum(row.amount for row in xp_rows)

    def _existing_codes(self, session: Session, profile_id: str, reward_type: RewardType) -> set[str]:
        rows = session.exec(
            select(RewardLedger.reward_code).where(
                RewardLedger.profile_id == profile_id,
                RewardLedger.reward_type == reward_type.value,
            )
        ).all()
        return set(rows)

    def _new_reward(
        self,
        profile_id: str,
        reward_type: RewardType,
        reward_code: str,
        amount: int,
        metadata: dict[str, str | int | float | bool] | None = None,
    ) -> RewardLedger:
        return RewardLedger(
            profile_id=profile_id,
            reward_type=reward_type.value,
            reward_code=reward_code,
            amount=amount,
            metadata_json=json.dumps(metadata or {}),
        )

    def award_attempt(self, session: Session, profile_id: str, correct: bool) -> list[RewardLedger]:
        awarded: list[RewardLedger] = []
        prior_total_xp = self._total_xp(session, profile_id)

        xp_delta = 10 if correct else 4
        xp_reward = self._new_reward(
            profile_id=profile_id,
            reward_type=RewardType.XP,
            reward_code="attempt_xp",
            amount=xp_delta,
            metadata={"correct": correct},
        )
        session.add(xp_reward)
        awarded.append(xp_reward)

        total_xp = prior_total_xp + xp_delta

        existing_badges = self._existing_codes(session, profile_id, RewardType.BADGE)
        for badge_code, threshold in self.BADGE_THRESHOLDS:
            if total_xp >= threshold and badge_code not in existing_badges:
                badge = self._new_reward(
                    profile_id=profile_id,
                    reward_type=RewardType.BADGE,
                    reward_code=badge_code,
                    amount=1,
                    metadata={"xp_threshold": threshold},
                )
                session.add(badge)
                awarded.append(badge)

        existing_cosmetics = self._existing_codes(session, profile_id, RewardType.COSMETIC)
        for cosmetic_code, threshold in self.COSMETIC_THRESHOLDS:
            if total_xp >= threshold and cosmetic_code not in existing_cosmetics:
                cosmetic = self._new_reward(
                    profile_id=profile_id,
                    reward_type=RewardType.COSMETIC,
                    reward_code=cosmetic_code,
                    amount=1,
                    metadata={"xp_threshold": threshold, "earned_only": True},
                )
                session.add(cosmetic)
                awarded.append(cosmetic)

        return awarded

    @staticmethod
    def as_schema(entries: Iterable[RewardLedger]) -> list[RewardEntryRead]:
        items: list[RewardEntryRead] = []
        for entry in entries:
            metadata: dict[str, str | int | float | bool] = json.loads(entry.metadata_json or "{}")
            items.append(
                RewardEntryRead(
                    id=entry.id,
                    reward_type=entry.reward_type,
                    reward_code=entry.reward_code,
                    amount=entry.amount,
                    metadata=metadata,
                    created_at=entry.created_at,
                )
            )
        return items
