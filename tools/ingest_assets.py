#!/usr/bin/env python3
"""Validate asset manifest/theme packs and generate Swift constants + runtime bundle."""

from __future__ import annotations

import argparse
import json
import re
import struct
import wave
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Any

NAME_PATTERN = re.compile(r"^[a-z0-9_]+$")
ASSET_TYPES = {"sprite", "lottie", "sfx"}


class AssetError(ValueError):
    """Raised when asset manifest ingestion fails."""


@dataclass(slots=True)
class SpriteMeta:
    width: int
    height: int


@dataclass(slots=True)
class LottieMeta:
    width: int
    height: int
    frames: int


@dataclass(slots=True)
class SFXMeta:
    duration_seconds: float
    sample_rate: int


class AssetIngestor:
    def __init__(self, repo_root: Path, manifest_path: Path) -> None:
        self.repo_root = repo_root
        self.manifest_path = manifest_path

    def load_manifest(self) -> dict[str, Any]:
        if not self.manifest_path.exists():
            raise AssetError(f"asset manifest missing: {self.manifest_path}")
        with self.manifest_path.open("r", encoding="utf-8") as file:
            return json.load(file)

    def validate_and_collect(self, manifest: dict[str, Any]) -> dict[str, Any]:
        self._validate_required_fields(manifest)

        theme_pack_ids = manifest["theme_packs"]
        if len(set(theme_pack_ids)) != len(theme_pack_ids):
            raise AssetError("theme_packs contains duplicates")

        assets = manifest["assets"]
        asset_ids: set[str] = set()
        validated_assets: list[dict[str, Any]] = []

        for asset in assets:
            validated = self._validate_asset(asset, manifest, theme_pack_ids)
            asset_id = validated["id"]
            if asset_id in asset_ids:
                raise AssetError(f"duplicate asset id: {asset_id}")
            asset_ids.add(asset_id)
            validated_assets.append(validated)

        themes: list[dict[str, Any]] = []
        for theme_id in theme_pack_ids:
            theme_path = self.repo_root / "assets" / "themes" / theme_id / "theme.json"
            if not theme_path.exists():
                raise AssetError(f"theme pack missing file: {theme_path}")
            with theme_path.open("r", encoding="utf-8") as file:
                theme_doc = json.load(file)
            self._validate_theme(theme_doc, theme_id, asset_ids)
            themes.append(theme_doc)

        validated_assets.sort(key=lambda item: item["id"])
        themes.sort(key=lambda item: item["id"])

        return {
            "version": manifest["version"],
            "naming_convention": manifest["naming_convention"],
            "assets": validated_assets,
            "themes": themes,
        }

    def generate_swift(self, payload: dict[str, Any], output_path: Path) -> None:
        assets = payload["assets"]
        themes = payload["themes"]

        grouped: dict[str, list[dict[str, Any]]] = {"sprite": [], "lottie": [], "sfx": []}
        for asset in assets:
            grouped[asset["type"]].append(asset)

        lines: list[str] = [
            "import Foundation",
            "",
            "enum AssetCatalog {",
            "    enum Sprite {",
        ]
        for item in grouped["sprite"]:
            lines.append(f'        static let {self._camel(item["id"])} = "{item["id"]}"')
        lines.extend([
            "    }",
            "",
            "    enum Lottie {",
        ])
        for item in grouped["lottie"]:
            lines.append(f'        static let {self._camel(item["id"])} = "{item["id"]}"')
        lines.extend([
            "    }",
            "",
            "    enum SFX {",
        ])
        for item in grouped["sfx"]:
            lines.append(f'        static let {self._camel(item["id"])} = "{item["id"]}"')

        lines.extend([
            "    }",
            "",
            "    struct ThemePack: Decodable, Equatable {",
            "        let id: String",
            "        let displayName: String",
            "        let primaryHex: String",
            "        let accentHex: String",
            "        let assets: [String: String]",
            "",
            "        enum CodingKeys: String, CodingKey {",
            "            case id",
            "            case displayName = \"display_name\"",
            "            case primaryHex = \"primary_hex\"",
            "            case accentHex = \"accent_hex\"",
            "            case assets",
            "        }",
            "    }",
            "",
            "    static let bundledManifestPath = \"Generated/asset_manifest_bundle.json\"",
            "",
            "    static let availableThemes: [String] = [",
        ])

        for theme in themes:
            lines.append(f'        "{theme["id"]}",')
        lines.extend([
            "    ]",
            "}",
            "",
        ])

        output_path.parent.mkdir(parents=True, exist_ok=True)
        output_path.write_text("\n".join(lines), encoding="utf-8")

    def write_bundle_json(self, payload: dict[str, Any], output_path: Path) -> None:
        output_path.parent.mkdir(parents=True, exist_ok=True)
        with output_path.open("w", encoding="utf-8") as file:
            json.dump(payload, file, indent=2, sort_keys=True)
            file.write("\n")

    def _validate_required_fields(self, manifest: dict[str, Any]) -> None:
        required = {
            "version",
            "naming_convention",
            "image_rules",
            "lottie_rules",
            "sfx_rules",
            "assets",
            "theme_packs",
        }
        missing = required - set(manifest.keys())
        if missing:
            raise AssetError(f"manifest missing fields: {sorted(missing)}")
        if manifest["naming_convention"] != "lower_snake_case":
            raise AssetError("naming_convention must be lower_snake_case")

    def _validate_asset(
        self,
        asset: dict[str, Any],
        manifest: dict[str, Any],
        theme_pack_ids: list[str],
    ) -> dict[str, Any]:
        required = {"id", "type", "path", "theme"}
        missing = required - set(asset.keys())
        if missing:
            raise AssetError(f"asset missing fields: {sorted(missing)}")

        asset_id = asset["id"]
        if not isinstance(asset_id, str) or not NAME_PATTERN.match(asset_id):
            raise AssetError(f"invalid asset id naming: {asset_id}")

        asset_type = asset["type"]
        if asset_type not in ASSET_TYPES:
            raise AssetError(f"unsupported asset type {asset_type}")

        theme = asset["theme"]
        if theme != "global" and theme not in theme_pack_ids:
            raise AssetError(f"asset {asset_id} uses unknown theme {theme}")

        rel_path = Path(asset["path"])
        full_path = self.repo_root / rel_path
        if not full_path.exists():
            raise AssetError(f"asset file missing: {rel_path}")

        metadata: dict[str, Any]
        if asset_type == "sprite":
            metadata = asdict(self._validate_sprite(full_path, manifest["image_rules"]))
        elif asset_type == "lottie":
            metadata = asdict(self._validate_lottie(full_path, manifest["lottie_rules"]))
        else:
            metadata = asdict(self._validate_sfx(full_path, manifest["sfx_rules"]))

        return {
            "id": asset_id,
            "type": asset_type,
            "theme": theme,
            "path": str(rel_path),
            "metadata": metadata,
        }

    def _validate_theme(self, theme_doc: dict[str, Any], expected_id: str, asset_ids: set[str]) -> None:
        required = {"id", "display_name", "primary_hex", "accent_hex", "assets"}
        missing = required - set(theme_doc.keys())
        if missing:
            raise AssetError(f"theme {expected_id} missing fields: {sorted(missing)}")

        if theme_doc["id"] != expected_id:
            raise AssetError(f"theme file id mismatch {theme_doc['id']} != {expected_id}")

        if not re.match(r"^#[0-9A-Fa-f]{6}$", theme_doc["primary_hex"]):
            raise AssetError(f"theme {expected_id} primary_hex must be #RRGGBB")
        if not re.match(r"^#[0-9A-Fa-f]{6}$", theme_doc["accent_hex"]):
            raise AssetError(f"theme {expected_id} accent_hex must be #RRGGBB")

        assets = theme_doc["assets"]
        if not isinstance(assets, dict) or not assets:
            raise AssetError(f"theme {expected_id} assets must be non-empty object")

        for _, asset_id in assets.items():
            if asset_id not in asset_ids:
                raise AssetError(f"theme {expected_id} references unknown asset {asset_id}")

    def _validate_sprite(self, path: Path, rules: dict[str, Any]) -> SpriteMeta:
        if path.suffix.lower() != ".png":
            raise AssetError(f"sprite {path} must be .png")

        data = path.read_bytes()
        if data[:8] != b"\x89PNG\r\n\x1a\n":
            raise AssetError(f"sprite {path} invalid PNG signature")
        width, height = struct.unpack(">II", data[16:24])

        if not (rules["min_width"] <= width <= rules["max_width"]):
            raise AssetError(f"sprite {path} width out of range")
        if not (rules["min_height"] <= height <= rules["max_height"]):
            raise AssetError(f"sprite {path} height out of range")

        return SpriteMeta(width=width, height=height)

    def _validate_lottie(self, path: Path, rules: dict[str, Any]) -> LottieMeta:
        if path.suffix.lower() != ".json":
            raise AssetError(f"lottie {path} must be .json")

        payload = json.loads(path.read_text(encoding="utf-8"))
        required = {"w", "h", "ip", "op", "fr"}
        missing = required - set(payload.keys())
        if missing:
            raise AssetError(f"lottie {path} missing fields: {sorted(missing)}")

        width = int(payload["w"])
        height = int(payload["h"])
        frames = int(payload["op"] - payload["ip"])

        if width <= 0 or height <= 0:
            raise AssetError(f"lottie {path} invalid dimensions")
        if width > rules["max_width"] or height > rules["max_height"]:
            raise AssetError(f"lottie {path} dimensions exceed max")
        if frames > rules["max_duration_frames"]:
            raise AssetError(f"lottie {path} frame count exceeds max")

        return LottieMeta(width=width, height=height, frames=frames)

    def _validate_sfx(self, path: Path, rules: dict[str, Any]) -> SFXMeta:
        allowed_ext = {ext.lower() for ext in rules["allowed_extensions"]}
        if path.suffix.lower() not in allowed_ext:
            raise AssetError(f"sfx {path} extension not allowed")

        with wave.open(str(path), "rb") as wav:
            sample_rate = wav.getframerate()
            frame_count = wav.getnframes()

        duration = frame_count / float(sample_rate)
        if duration > float(rules["max_duration_seconds"]):
            raise AssetError(f"sfx {path} duration exceeds max")
        if sample_rate > int(rules["max_sample_rate"]):
            raise AssetError(f"sfx {path} sample rate exceeds max")

        return SFXMeta(duration_seconds=round(duration, 4), sample_rate=sample_rate)

    @staticmethod
    def _camel(identifier: str) -> str:
        parts = identifier.split("_")
        return parts[0] + "".join(item.capitalize() for item in parts[1:])


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Validate asset manifest and generate Swift constants")
    parser.add_argument(
        "--repo-root",
        type=Path,
        default=Path("."),
        help="Repository root path",
    )
    parser.add_argument(
        "--manifest",
        type=Path,
        default=Path("assets/manifest.json"),
        help="Asset manifest path",
    )
    parser.add_argument(
        "--swift-output",
        type=Path,
        default=Path("ios-app/MathMVP/Resources/Generated/AssetCatalog.swift"),
        help="Swift constants output path",
    )
    parser.add_argument(
        "--bundle-output",
        type=Path,
        default=Path("ios-app/MathMVP/Resources/Generated/asset_manifest_bundle.json"),
        help="Generated validated manifest output path",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    repo_root = args.repo_root.resolve()
    manifest_path = (repo_root / args.manifest).resolve()

    ingestor = AssetIngestor(repo_root=repo_root, manifest_path=manifest_path)
    manifest = ingestor.load_manifest()
    payload = ingestor.validate_and_collect(manifest)

    swift_output = (repo_root / args.swift_output).resolve()
    bundle_output = (repo_root / args.bundle_output).resolve()

    ingestor.generate_swift(payload, swift_output)
    ingestor.write_bundle_json(payload, bundle_output)

    print(
        f"asset ingest complete version={payload['version']} "
        f"assets={len(payload['assets'])} themes={len(payload['themes'])}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
