#!/usr/bin/env python3
"""Validate and bundle content specs into a versioned iOS-ready JSON artifact."""

from __future__ import annotations

import argparse
import hashlib
import json
from dataclasses import asdict, dataclass
from datetime import UTC, datetime
from pathlib import Path
from random import Random
from typing import Any

ALLOWED_ACTIVITY_TYPES = {"ten_frame", "number_line", "base_10_blocks", "arrays"}
ALLOWED_VALIDATORS = {"exact_count", "landing_value", "base10_exact", "rows_columns_match"}


class ContentError(ValueError):
    """Raised on content validation failures."""


@dataclass(slots=True)
class ActivitySample:
    activity_id: str
    difficulty: int
    prompt: str
    parameters: dict[str, int]


class ContentBuilder:
    def __init__(self, spec_dir: Path, deterministic: bool = False) -> None:
        self.spec_dir = spec_dir
        self.deterministic = deterministic

        if deterministic:
            self.random = Random(7)
            self.generated_at = "2026-01-01T00:00:00+00:00"
        else:
            self.random = Random()
            self.generated_at = datetime.now(UTC).isoformat()

    def load(self) -> tuple[dict[str, Any], dict[str, Any]]:
        skills_path = self.spec_dir / "skills.json"
        activities_path = self.spec_dir / "activities.json"

        if not skills_path.exists() or not activities_path.exists():
            raise ContentError(f"Missing required spec files in {self.spec_dir}")

        with skills_path.open("r", encoding="utf-8") as file:
            skills_doc = json.load(file)

        with activities_path.open("r", encoding="utf-8") as file:
            activities_doc = json.load(file)

        return skills_doc, activities_doc

    def validate(self, skills_doc: dict[str, Any], activities_doc: dict[str, Any]) -> None:
        version = skills_doc.get("version")
        if not isinstance(version, str) or not version:
            raise ContentError("skills.json must define a non-empty version")

        skills = skills_doc.get("skills")
        activities = activities_doc.get("activities")
        if not isinstance(skills, list) or not skills:
            raise ContentError("skills.json must include a non-empty skills list")
        if not isinstance(activities, list) or not activities:
            raise ContentError("activities.json must include a non-empty activities list")

        skill_ids: set[str] = set()
        for skill in skills:
            self._validate_skill(skill)
            skill_id = skill["id"]
            if skill_id in skill_ids:
                raise ContentError(f"duplicate skill id: {skill_id}")
            skill_ids.add(skill_id)

        for skill in skills:
            for prerequisite in skill["prerequisites"]:
                if prerequisite not in skill_ids:
                    raise ContentError(
                        f"skill {skill['id']} prerequisite not found: {prerequisite}"
                    )

        self._validate_prerequisite_graph(skills)

        activity_ids: set[str] = set()
        activity_by_id: dict[str, dict[str, Any]] = {}
        for activity in activities:
            self._validate_activity(activity, skill_ids)
            activity_id = activity["id"]
            if activity_id in activity_ids:
                raise ContentError(f"duplicate activity id: {activity_id}")
            activity_ids.add(activity_id)
            activity_by_id[activity_id] = activity

        for skill in skills:
            declared = skill["activities"]
            if not declared:
                raise ContentError(f"skill {skill['id']} must list at least one activity")
            for activity_id in declared:
                if activity_id not in activity_by_id:
                    raise ContentError(
                        f"skill {skill['id']} references unknown activity id {activity_id}"
                    )
                activity = activity_by_id[activity_id]
                if activity["skill"] != skill["id"]:
                    raise ContentError(
                        f"activity {activity_id} mapped to {activity['skill']} but listed under {skill['id']}"
                    )

        self._run_generator_qa(activities)

    def build_bundle(self, skills_doc: dict[str, Any], activities_doc: dict[str, Any]) -> dict[str, Any]:
        self.validate(skills_doc, activities_doc)

        skills = sorted(skills_doc["skills"], key=lambda item: item["id"])
        activities = sorted(activities_doc["activities"], key=lambda item: item["id"])

        qa_samples = [
            asdict(sample)
            for activity in activities
            for sample in self._make_samples(activity, per_difficulty=2)
        ]

        payload = {
            "bundle_version": skills_doc["version"],
            "generated_at": self.generated_at,
            "hash": self._content_hash(skills, activities),
            "skills": skills,
            "activities": activities,
            "qa_samples": qa_samples,
        }
        return payload

    def _validate_skill(self, skill: dict[str, Any]) -> None:
        required = {"id", "label", "prerequisites", "difficulty_band", "activities", "hints", "misconceptions"}
        missing = required - set(skill.keys())
        if missing:
            raise ContentError(f"skill missing fields: {sorted(missing)}")

        self._validate_id(skill["id"], "skill")
        self._validate_non_empty_string(skill["label"], "skill.label")

        prerequisites = skill["prerequisites"]
        if not isinstance(prerequisites, list):
            raise ContentError("skill.prerequisites must be a list")

        difficulty_band = skill["difficulty_band"]
        self._validate_difficulty_range(difficulty_band, field="skill.difficulty_band")

        activities = skill["activities"]
        if not isinstance(activities, list):
            raise ContentError("skill.activities must be a list")
        for activity_id in activities:
            self._validate_id(activity_id, "activity_reference")

        self._validate_string_list(skill["hints"], "skill.hints")
        self._validate_string_list(skill["misconceptions"], "skill.misconceptions")

    def _validate_activity(self, activity: dict[str, Any], skill_ids: set[str]) -> None:
        required = {"id", "activity_type", "skill", "difficulty", "generator", "validator", "hints", "misconceptions"}
        missing = required - set(activity.keys())
        if missing:
            raise ContentError(f"activity missing fields: {sorted(missing)}")

        self._validate_id(activity["id"], "activity")

        activity_type = activity["activity_type"]
        if activity_type not in ALLOWED_ACTIVITY_TYPES:
            raise ContentError(f"unsupported activity_type: {activity_type}")

        skill_id = activity["skill"]
        if skill_id not in skill_ids:
            raise ContentError(f"activity {activity['id']} references unknown skill {skill_id}")

        self._validate_difficulty_range(activity["difficulty"], field=f"activity.{activity['id']}.difficulty")

        generator = activity["generator"]
        if not isinstance(generator, dict):
            raise ContentError(f"activity {activity['id']} generator must be object")
        template = generator.get("template")
        self._validate_non_empty_string(template, f"activity.{activity['id']}.generator.template")
        if len(template) > 180:
            raise ContentError(f"activity {activity['id']} template exceeds 180 chars")

        params = generator.get("params")
        if not isinstance(params, dict) or not params:
            raise ContentError(f"activity {activity['id']} generator.params must be non-empty object")

        for param_name, param_config in params.items():
            self._validate_id(param_name, f"activity.{activity['id']}.param")
            if not isinstance(param_config, dict):
                raise ContentError(f"activity {activity['id']} param {param_name} must be object")
            if param_config.get("type") != "int":
                raise ContentError(f"activity {activity['id']} param {param_name} type must be int")
            by_difficulty = param_config.get("by_difficulty")
            if not isinstance(by_difficulty, dict) or not by_difficulty:
                raise ContentError(
                    f"activity {activity['id']} param {param_name} by_difficulty must be object"
                )
            for difficulty_key, range_value in by_difficulty.items():
                if difficulty_key not in {"1", "2", "3"}:
                    raise ContentError(
                        f"activity {activity['id']} param {param_name} has invalid difficulty key {difficulty_key}"
                    )
                self._validate_int_pair(
                    range_value,
                    field=f"activity.{activity['id']}.param.{param_name}.by_difficulty.{difficulty_key}",
                )

        validator = activity["validator"]
        if not isinstance(validator, dict):
            raise ContentError(f"activity {activity['id']} validator must be object")
        kind = validator.get("kind")
        if kind not in ALLOWED_VALIDATORS:
            raise ContentError(f"activity {activity['id']} has unsupported validator kind {kind}")
        self._validate_non_empty_string(validator.get("field"), f"activity.{activity['id']}.validator.field")

        self._validate_string_list(activity["hints"], f"activity.{activity['id']}.hints")
        self._validate_string_list(activity["misconceptions"], f"activity.{activity['id']}.misconceptions")

    def _run_generator_qa(self, activities: list[dict[str, Any]]) -> None:
        for activity in activities:
            min_difficulty, max_difficulty = activity["difficulty"]
            for difficulty in range(min_difficulty, max_difficulty + 1):
                samples = self._make_samples(activity, per_difficulty=3, explicit_difficulty=difficulty)
                for sample in samples:
                    if len(sample.prompt) > 180:
                        raise ContentError(
                            f"generated prompt too long for {activity['id']} difficulty {difficulty}"
                        )
                    for placeholder in activity["generator"]["params"].keys():
                        if placeholder not in sample.parameters:
                            raise ContentError(
                                f"generated sample missing parameter {placeholder} for {activity['id']}"
                            )

    def _make_samples(
        self,
        activity: dict[str, Any],
        per_difficulty: int,
        explicit_difficulty: int | None = None,
    ) -> list[ActivitySample]:
        samples: list[ActivitySample] = []
        min_difficulty, max_difficulty = activity["difficulty"]

        difficulties = (
            [explicit_difficulty]
            if explicit_difficulty is not None
            else list(range(min_difficulty, max_difficulty + 1))
        )

        for difficulty in difficulties:
            for _ in range(per_difficulty):
                parameters = self._generate_params(activity["generator"]["params"], difficulty)
                prompt = activity["generator"]["template"].format(**parameters)
                samples.append(
                    ActivitySample(
                        activity_id=activity["id"],
                        difficulty=difficulty,
                        prompt=prompt,
                        parameters=parameters,
                    )
                )

        return samples

    def _generate_params(self, params: dict[str, Any], difficulty: int) -> dict[str, int]:
        generated: dict[str, int] = {}
        for key, config in params.items():
            range_values = config["by_difficulty"].get(str(difficulty))
            if range_values is None:
                # Fall back to nearest defined difficulty range.
                available = sorted(int(item) for item in config["by_difficulty"].keys())
                nearest = min(available, key=lambda value: abs(value - difficulty))
                range_values = config["by_difficulty"][str(nearest)]

            low, high = range_values
            if key == "target" and "start" in generated:
                low = max(low, generated["start"] + 1)
            generated[key] = self.random.randint(low, high)

        return generated

    def _validate_prerequisite_graph(self, skills: list[dict[str, Any]]) -> None:
        graph = {skill["id"]: list(skill["prerequisites"]) for skill in skills}
        visiting: set[str] = set()
        visited: set[str] = set()

        def dfs(node: str) -> None:
            if node in visited:
                return
            if node in visiting:
                raise ContentError(f"cycle detected in prerequisites at {node}")

            visiting.add(node)
            for next_node in graph[node]:
                dfs(next_node)
            visiting.remove(node)
            visited.add(node)

        for node in graph:
            dfs(node)

    def _content_hash(self, skills: list[dict[str, Any]], activities: list[dict[str, Any]]) -> str:
        payload = json.dumps({"skills": skills, "activities": activities}, sort_keys=True).encode("utf-8")
        return hashlib.sha256(payload).hexdigest()

    @staticmethod
    def _validate_id(value: Any, field: str) -> None:
        if not isinstance(value, str) or not value:
            raise ContentError(f"{field} id must be non-empty string")
        if any(char.isspace() for char in value):
            raise ContentError(f"{field} id cannot contain spaces: {value}")

    @staticmethod
    def _validate_non_empty_string(value: Any, field: str) -> None:
        if not isinstance(value, str) or not value.strip():
            raise ContentError(f"{field} must be a non-empty string")

    @staticmethod
    def _validate_difficulty_range(value: Any, field: str) -> None:
        ContentBuilder._validate_int_pair(value, field)
        low, high = value
        if low < 1 or high > 3 or low > high:
            raise ContentError(f"{field} must stay within [1,3] and be ascending")

    @staticmethod
    def _validate_int_pair(value: Any, field: str) -> None:
        if (
            not isinstance(value, list)
            or len(value) != 2
            or not isinstance(value[0], int)
            or not isinstance(value[1], int)
        ):
            raise ContentError(f"{field} must be [int, int]")
        if value[0] > value[1]:
            raise ContentError(f"{field} must be ascending")

    @staticmethod
    def _validate_string_list(value: Any, field: str) -> None:
        if not isinstance(value, list) or not value:
            raise ContentError(f"{field} must be non-empty list")
        for item in value:
            if not isinstance(item, str) or not item.strip():
                raise ContentError(f"{field} contains invalid string item")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Validate and bundle skill/activity content specs")
    parser.add_argument(
        "--spec-dir",
        type=Path,
        default=Path("content/spec_v1"),
        help="Directory containing skills.json and activities.json",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("ios-app/MathMVP/Resources/Content/content_bundle_v1.0.0.json"),
        help="Path for generated bundle JSON",
    )
    parser.add_argument(
        "--deterministic",
        action="store_true",
        help="Use deterministic randomness/timestamp for reproducible snapshots",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    builder = ContentBuilder(spec_dir=args.spec_dir, deterministic=args.deterministic)
    skills_doc, activities_doc = builder.load()
    bundle = builder.build_bundle(skills_doc, activities_doc)

    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("w", encoding="utf-8") as file:
        json.dump(bundle, file, indent=2, sort_keys=True)
        file.write("\n")

    latest = args.output.parent / "content_bundle_latest.json"
    with latest.open("w", encoding="utf-8") as file:
        json.dump(bundle, file, indent=2, sort_keys=True)
        file.write("\n")

    print(
        f"content bundle built version={bundle['bundle_version']} "
        f"activities={len(bundle['activities'])} skills={len(bundle['skills'])} output={args.output}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
