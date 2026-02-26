from dataclasses import dataclass
from datetime import UTC, datetime

from app.models.db import MasteryState


@dataclass(frozen=True)
class BKTParameters:
    learn: float = 0.12
    guess: float = 0.2
    slip: float = 0.1


class MasteryService:
    def __init__(self, params: BKTParameters | None = None) -> None:
        self.params = params or BKTParameters()

    def update_probability(self, prior: float, correct: bool) -> float:
        prior = min(max(prior, 0.01), 0.99)

        if correct:
            numerator = prior * (1 - self.params.slip)
            denominator = numerator + ((1 - prior) * self.params.guess)
        else:
            numerator = prior * self.params.slip
            denominator = numerator + ((1 - prior) * (1 - self.params.guess))

        posterior = numerator / denominator if denominator > 0 else prior
        posterior = posterior + ((1 - posterior) * self.params.learn)
        return round(min(max(posterior, 0.01), 0.99), 4)

    def apply_attempt(self, state: MasteryState | None, profile_id: str, skill: str, correct: bool) -> MasteryState:
        current = state or MasteryState(profile_id=profile_id, skill=skill, probability=0.2, attempts_count=0)
        current.probability = self.update_probability(current.probability, correct)
        current.attempts_count += 1
        current.last_updated_at = datetime.now(UTC)
        return current
