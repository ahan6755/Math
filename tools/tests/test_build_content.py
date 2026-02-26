from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

from tools.build_content import ContentBuilder, ContentError


REPO_ROOT = Path(__file__).resolve().parents[2]
SPEC_DIR = REPO_ROOT / "content" / "spec_v1"
SNAPSHOT_PATH = REPO_ROOT / "tools" / "tests" / "snapshots" / "content_bundle_v1.snapshot.json"


class ContentBuilderTests(unittest.TestCase):
    def test_builds_bundle_and_matches_snapshot(self) -> None:
        builder = ContentBuilder(spec_dir=SPEC_DIR, deterministic=True)
        skills_doc, activities_doc = builder.load()
        bundle = builder.build_bundle(skills_doc, activities_doc)

        snapshot = json.loads(SNAPSHOT_PATH.read_text(encoding="utf-8"))
        self.assertEqual(bundle, snapshot)

    def test_detects_missing_prerequisite(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            temp_path = Path(temp_dir)
            skills = json.loads((SPEC_DIR / "skills.json").read_text(encoding="utf-8"))
            activities = json.loads((SPEC_DIR / "activities.json").read_text(encoding="utf-8"))

            skills["skills"][1]["prerequisites"] = ["unknown_skill"]

            (temp_path / "skills.json").write_text(json.dumps(skills), encoding="utf-8")
            (temp_path / "activities.json").write_text(json.dumps(activities), encoding="utf-8")

            builder = ContentBuilder(spec_dir=temp_path, deterministic=True)
            skills_doc, activities_doc = builder.load()

            with self.assertRaises(ContentError):
                builder.validate(skills_doc, activities_doc)

    def test_generator_qa_prompts_within_limits(self) -> None:
        builder = ContentBuilder(spec_dir=SPEC_DIR, deterministic=True)
        skills_doc, activities_doc = builder.load()
        builder.validate(skills_doc, activities_doc)

        for activity in activities_doc["activities"]:
            samples = builder._make_samples(activity, per_difficulty=2)  # noqa: SLF001
            self.assertGreaterEqual(len(samples), 2)
            for sample in samples:
                self.assertLessEqual(len(sample.prompt), 180)
                self.assertTrue(sample.parameters)


if __name__ == "__main__":
    unittest.main()
