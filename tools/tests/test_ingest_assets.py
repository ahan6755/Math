from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

from tools.ingest_assets import AssetError, AssetIngestor


REPO_ROOT = Path(__file__).resolve().parents[2]
MANIFEST_PATH = REPO_ROOT / "assets" / "manifest.json"
BUNDLE_SNAPSHOT = REPO_ROOT / "tools" / "tests" / "snapshots" / "asset_manifest_bundle.snapshot.json"
SWIFT_SNAPSHOT = REPO_ROOT / "tools" / "tests" / "snapshots" / "asset_catalog.snapshot.swift"


class AssetIngestTests(unittest.TestCase):
    def test_ingest_matches_snapshots(self) -> None:
        ingestor = AssetIngestor(repo_root=REPO_ROOT, manifest_path=MANIFEST_PATH)
        manifest = ingestor.load_manifest()
        payload = ingestor.validate_and_collect(manifest)

        with tempfile.TemporaryDirectory() as temp_dir:
            temp_path = Path(temp_dir)
            swift_output = temp_path / "AssetCatalog.swift"
            bundle_output = temp_path / "asset_manifest_bundle.json"

            ingestor.generate_swift(payload, swift_output)
            ingestor.write_bundle_json(payload, bundle_output)

            self.assertEqual(
                bundle_output.read_text(encoding="utf-8"),
                BUNDLE_SNAPSHOT.read_text(encoding="utf-8"),
            )
            self.assertEqual(
                swift_output.read_text(encoding="utf-8"),
                SWIFT_SNAPSHOT.read_text(encoding="utf-8"),
            )

    def test_invalid_asset_naming_fails(self) -> None:
        ingestor = AssetIngestor(repo_root=REPO_ROOT, manifest_path=MANIFEST_PATH)
        manifest = ingestor.load_manifest()
        bad_manifest = json.loads(json.dumps(manifest))
        bad_manifest["assets"][0]["id"] = "Invalid-Name"

        with self.assertRaises(AssetError):
            ingestor.validate_and_collect(bad_manifest)


if __name__ == "__main__":
    unittest.main()
