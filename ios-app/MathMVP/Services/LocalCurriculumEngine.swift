import Foundation

struct LocalCurriculumEngine {
    private let skillOrder = ["counting_10", "number_line_20", "base10_intro", "array_groups"]
    private let allowedThemes = ["space", "animals", "nature", "adventure", "ocean", "robots", "music", "farm"]

    func nextActivity(for state: ProfileState, preferredTheme: String) -> CurriculumResponse {
        let chosenTheme = sanitizeTheme(preferredTheme)
        let weakestSkill = pickWeakestSkill(from: state)
        let mastery = state.mastery[weakestSkill] ?? 0.2
        let difficulty = mastery < 0.45 ? 1 : (mastery < 0.75 ? 2 : 3)

        let activity = buildActivity(skill: weakestSkill, theme: chosenTheme, difficulty: difficulty)
        return CurriculumResponse(source: "deterministic", activity: activity, reason: "offline_first_engine")
    }

    private func pickWeakestSkill(from state: ProfileState) -> String {
        var candidate = skillOrder[0]
        var weakest = state.mastery[candidate] ?? 0.2

        for skill in skillOrder {
            let value = state.mastery[skill] ?? 0.2
            if value < weakest {
                weakest = value
                candidate = skill
            }
        }

        return candidate
    }

    private func sanitizeTheme(_ raw: String) -> String {
        let normalized = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if allowedThemes.contains(normalized) {
            return normalized
        }
        return "space"
    }

    private func buildActivity(skill: String, theme: String, difficulty: Int) -> CurriculumActivity {
        switch skill {
        case "counting_10":
            let target = min(10, 4 + (difficulty * 2))
            return CurriculumActivity(
                activityType: .tenFrame,
                skill: skill,
                theme: theme,
                difficulty: difficulty,
                prompt: "Fill the ten-frame with \(target) counters.",
                parameters: ["target": target]
            )
        case "number_line_20":
            let target = min(20, 6 + (difficulty * 4))
            return CurriculumActivity(
                activityType: .numberLine,
                skill: skill,
                theme: theme,
                difficulty: difficulty,
                prompt: "Move the marker on the number line to \(target).",
                parameters: ["target": target]
            )
        case "base10_intro":
            let target = 11 + (difficulty * 7)
            return CurriculumActivity(
                activityType: .baseTenBlocks,
                skill: skill,
                theme: theme,
                difficulty: difficulty,
                prompt: "Build the number \(target) with tens and ones blocks.",
                parameters: ["target": target]
            )
        default:
            let rows = difficulty + 1
            let columns = difficulty + 2
            return CurriculumActivity(
                activityType: .arrays,
                skill: "array_groups",
                theme: theme,
                difficulty: difficulty,
                prompt: "Make an array with \(rows) rows and \(columns) columns.",
                parameters: ["rows": rows, "columns": columns]
            )
        }
    }
}
