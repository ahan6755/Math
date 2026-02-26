import Foundation

struct ThemePack: Decodable, Equatable, Identifiable {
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

struct ThemeManifest: Decodable {
    let version: String
    let themes: [ThemePack]
}

final class ThemePackRepository {
    func loadThemePacks() -> [ThemePack] {
        guard let url = Bundle.main.url(
            forResource: "asset_manifest_bundle",
            withExtension: "json",
            subdirectory: "Generated"
        ) else {
            return []
        }

        do {
            let data = try Data(contentsOf: url)
            let manifest = try JSONDecoder().decode(ThemeManifest.self, from: data)
            return manifest.themes
        } catch {
            AppLogger.assets.error("theme manifest load failed error=\(error.localizedDescription)")
            return []
        }
    }
}
