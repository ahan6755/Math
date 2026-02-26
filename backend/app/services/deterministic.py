from collections.abc import Mapping

from app.models.schemas import ActivityType, CurriculumActivity


class DeterministicCurriculumEngine:
    _skill_to_activity: dict[str, ActivityType] = {
        "counting_10": ActivityType.TEN_FRAME,
        "number_line_20": ActivityType.NUMBER_LINE,
        "base10_intro": ActivityType.BASE_TEN_BLOCKS,
        "array_groups": ActivityType.ARRAYS,
    }

    _prompt_templates: dict[str, str] = {
        "counting_10": "Use a ten-frame to show {target}. Explain your count out loud.",
        "number_line_20": "Hop on the number line to reach {target} from {start}.",
        "base10_intro": "Build {target} using tens and ones blocks.",
        "array_groups": "Create an array with {rows} rows and {cols} columns.",
    }

    def next_activity(
        self,
        mastery: Mapping[str, float],
        preferred_theme: str,
    ) -> CurriculumActivity:
        if not mastery:
            skill = "counting_10"
        else:
            skill = min(mastery, key=mastery.get)
            if skill not in self._skill_to_activity:
                skill = "counting_10"

        probability = mastery.get(skill, 0.2)
        difficulty = 1 if probability < 0.45 else 2 if probability < 0.75 else 3

        prompt = self._build_prompt(skill, difficulty)
        return CurriculumActivity(
            activity_type=self._skill_to_activity[skill],
            skill=skill,
            theme=preferred_theme,
            difficulty=difficulty,
            prompt=prompt,
        )

    def _build_prompt(self, skill: str, difficulty: int) -> str:
        if skill == "counting_10":
            target = 5 + (difficulty * 2)
            return self._prompt_templates[skill].format(target=target)
        if skill == "number_line_20":
            start = difficulty - 1
            target = 7 + (difficulty * 3)
            return self._prompt_templates[skill].format(start=start, target=target)
        if skill == "base10_intro":
            target = 12 + (difficulty * 6)
            return self._prompt_templates[skill].format(target=target)
        rows = difficulty + 1
        cols = difficulty + 2
        return self._prompt_templates["array_groups"].format(rows=rows, cols=cols)
