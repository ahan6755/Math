import Foundation

enum AssetCatalog {
    enum Sprite {
        static let avatarBadgeAnimals = "avatar_badge_animals"
        static let avatarBadgeNature = "avatar_badge_nature"
        static let avatarBadgeOcean = "avatar_badge_ocean"
        static let avatarBadgeSpace = "avatar_badge_space"
    }

    enum Lottie {
        static let celebrationBurst = "celebration_burst"
        static let progressGlow = "progress_glow"
    }

    enum SFX {
        static let sfxRetry = "sfx_retry"
        static let sfxSuccess = "sfx_success"
        static let sfxUnlock = "sfx_unlock"
    }

    struct ThemePack: Decodable, Equatable {
        let id: String
        let displayName: String
        let primaryHex: String
        let accentHex: String
        let assets: [String: String]

        enum CodingKeys: String, CodingKey {
            case id
            case displayName = "display_name"
            case primaryHex = "primary_hex"
            case accentHex = "accent_hex"
            case assets
        }
    }

    static let bundledManifestPath = "Generated/asset_manifest_bundle.json"

    static let availableThemes: [String] = [
        "animals",
        "nature",
        "ocean",
        "space",
    ]
}
