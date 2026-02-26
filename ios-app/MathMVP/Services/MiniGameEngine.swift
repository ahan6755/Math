import Foundation

struct MiniGameEngine {
    static let catalog: [MiniGameDefinition] = [
        MiniGameDefinition(
            id: .bubbleBurst,
            title: "Bubble Burst",
            description: "Pop the correct number of bubbles.",
            skill: "counting_10",
            mappedActivityType: .tenFrame,
            requiredMastery: 0.0
        ),
        MiniGameDefinition(
            id: .numberDash,
            title: "Number Dash",
            description: "Race the marker to the target number.",
            skill: "number_line_20",
            mappedActivityType: .numberLine,
            requiredMastery: 0.0
        ),
        MiniGameDefinition(
            id: .blockForge,
            title: "Block Forge",
            description: "Forge the target using tens and ones.",
            skill: "base10_intro",
            mappedActivityType: .baseTenBlocks,
            requiredMastery: 0.0
        ),
        MiniGameDefinition(
            id: .arrayGarden,
            title: "Array Garden",
            description: "Grow equal rows and columns.",
            skill: "array_groups",
            mappedActivityType: .arrays,
            requiredMastery: 0.0
        ),
        MiniGameDefinition(
            id: .patternBridge,
            title: "Pattern Bridge",
            description: "Cross by solving higher-difficulty patterns.",
            skill: "array_groups",
            mappedActivityType: .arrays,
            requiredMastery: 0.55
        ),
        MiniGameDefinition(
            id: .skipCountSafari,
            title: "Skip-Count Safari",
            description: "Reach numbers using skip-count jumps.",
            skill: "number_line_20",
            mappedActivityType: .numberLine,
            requiredMastery: 0.65
        ),
    ]

    func availableGames(for state: ProfileState) -> [MiniGameDefinition] {
        let unlockedByMastery = MiniGameEngine.catalog.filter { game in
            let mastery = state.mastery[game.skill] ?? 0.2
            return mastery >= game.requiredMastery
        }

        return unlockedByMastery.filter { game in
            state.unlockedMiniGames.contains(game.id)
                || game.requiredMastery == 0
        }
    }

    func adaptiveDifficulty(for game: MiniGameDefinition, state: ProfileState) -> Int {
        let mastery = state.mastery[game.skill] ?? 0.2
        if mastery < 0.45 {
            return 1
        }
        if mastery < 0.75 {
            return 2
        }
        return 3
    }

    func task(for game: MiniGameDefinition, state: ProfileState, theme: String) -> CurriculumActivity {
        let difficulty = adaptiveDifficulty(for: game, state: state)
        switch game.id {
        case .bubbleBurst:
            let target = min(10, 3 + difficulty * 2)
            return CurriculumActivity(
                activityType: .tenFrame,
                skill: game.skill,
                theme: theme,
                difficulty: difficulty,
                prompt: "Pop exactly \(target) bubbles.",
                parameters: ["target": target]
            )
        case .numberDash:
            let target = min(20, 5 + difficulty * 4)
            return CurriculumActivity(
                activityType: .numberLine,
                skill: game.skill,
                theme: theme,
                difficulty: difficulty,
                prompt: "Dash to \(target) on the number line.",
                parameters: ["target": target]
            )
        case .blockForge:
            let target = 14 + difficulty * 8
            return CurriculumActivity(
                activityType: .baseTenBlocks,
                skill: game.skill,
                theme: theme,
                difficulty: difficulty,
                prompt: "Forge the number \(target) with base-10 blocks.",
                parameters: ["target": target]
            )
        case .arrayGarden:
            let rows = difficulty + 1
            let columns = difficulty + 2
            return CurriculumActivity(
                activityType: .arrays,
                skill: game.skill,
                theme: theme,
                difficulty: difficulty,
                prompt: "Grow \(rows) rows with \(columns) flowers each.",
                parameters: ["rows": rows, "columns": columns]
            )
        case .patternBridge:
            let rows = difficulty + 2
            let columns = difficulty + 3
            return CurriculumActivity(
                activityType: .arrays,
                skill: game.skill,
                theme: theme,
                difficulty: difficulty,
                prompt: "Build a bridge array of \(rows) x \(columns).",
                parameters: ["rows": rows, "columns": columns]
            )
        case .skipCountSafari:
            let target = min(20, 8 + difficulty * 4)
            return CurriculumActivity(
                activityType: .numberLine,
                skill: game.skill,
                theme: theme,
                difficulty: difficulty,
                prompt: "Use skip-count jumps to land on \(target).",
                parameters: ["target": target]
            )
        }
    }
}
