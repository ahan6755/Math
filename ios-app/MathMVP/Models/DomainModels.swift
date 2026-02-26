import Foundation

enum ActivityType: String, Codable, CaseIterable, Identifiable {
    case tenFrame = "ten_frame"
    case numberLine = "number_line"
    case baseTenBlocks = "base_10_blocks"
    case arrays = "arrays"

    var id: String { rawValue }
}

enum RewardKind: String, Codable, CaseIterable {
    case xp
    case badge
    case cosmetic
}

struct ChildProfile: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String
    var avatar: String
    let createdAt: Date

    init(id: UUID = UUID(), name: String, avatar: String, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.avatar = avatar
        self.createdAt = createdAt
    }
}

struct ParentConfig: Codable, Equatable {
    var backendBaseURL: String
    var videosEnabled: Bool
    var dailyTimeLimitMinutes: Int
    var parentPIN: String
    var reducedMotion: Bool
    var preferredTheme: String
    var useMockBackend: Bool

    static let `default` = ParentConfig(
        backendBaseURL: "http://127.0.0.1:8000",
        videosEnabled: false,
        dailyTimeLimitMinutes: 30,
        parentPIN: "1234",
        reducedMotion: false,
        preferredTheme: "space",
        useMockBackend: false
    )
}

struct CurriculumActivity: Codable, Identifiable, Equatable {
    let id: UUID
    let activityType: ActivityType
    let skill: String
    let theme: String
    let difficulty: Int
    let prompt: String
    let parameters: [String: Int]

    init(
        id: UUID = UUID(),
        activityType: ActivityType,
        skill: String,
        theme: String,
        difficulty: Int,
        prompt: String,
        parameters: [String: Int] = [:]
    ) {
        self.id = id
        self.activityType = activityType
        self.skill = skill
        self.theme = theme
        self.difficulty = difficulty
        self.prompt = prompt
        self.parameters = parameters
    }
}

struct CurriculumResponse: Codable, Equatable {
    let source: String
    let activity: CurriculumActivity
    let reason: String
}

struct RewardEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let kind: RewardKind
    let code: String
    let amount: Int
    let metadata: [String: String]
    let createdAt: Date

    init(
        id: UUID = UUID(),
        kind: RewardKind,
        code: String,
        amount: Int,
        metadata: [String: String] = [:],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.code = code
        self.amount = amount
        self.metadata = metadata
        self.createdAt = createdAt
    }
}

struct QuestProgress: Codable, Equatable {
    var dayStamp: String
    var xpToday: Int
    var dailyGoal: Int
    var streakDays: Int

    var isComplete: Bool {
        xpToday >= dailyGoal
    }

    static func fresh(today: String, goal: Int = 120) -> QuestProgress {
        QuestProgress(dayStamp: today, xpToday: 0, dailyGoal: goal, streakDays: 0)
    }
}

enum MiniGameType: String, Codable, CaseIterable, Identifiable {
    case bubbleBurst = "bubble_burst"
    case numberDash = "number_dash"
    case blockForge = "block_forge"
    case arrayGarden = "array_garden"
    case patternBridge = "pattern_bridge"
    case skipCountSafari = "skip_count_safari"

    var id: String { rawValue }
}

struct MiniGameDefinition: Identifiable, Equatable {
    let id: MiniGameType
    let title: String
    let description: String
    let skill: String
    let mappedActivityType: ActivityType
    let requiredMastery: Double
}

struct QuestLineProgress: Codable, Equatable {
    var id: String
    var title: String
    var totalStages: Int
    var completedStages: Int

    var isComplete: Bool {
        completedStages >= totalStages
    }
}

struct CollectibleItem: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let description: String
    let unlockedAtXP: Int
    let unlockedAt: Date
}

struct ProfileState: Codable, Equatable {
    var mastery: [String: Double]
    var attemptsBySkill: [String: Int]
    var totalXP: Int
    var rewardsLedger: [RewardEntry]
    var unlockedCosmetics: Set<String>
    var quest: QuestProgress
    var secondsSpentToday: Int
    var lastSessionDay: String
    var questLines: [QuestLineProgress]
    var collectibles: [CollectibleItem]
    var unlockedMiniGames: Set<MiniGameType>
    var miniGamePlays: [MiniGameType: Int]

    static func empty(today: String) -> ProfileState {
        ProfileState(
            mastery: [:],
            attemptsBySkill: [:],
            totalXP: 0,
            rewardsLedger: [],
            unlockedCosmetics: [],
            quest: .fresh(today: today),
            secondsSpentToday: 0,
            lastSessionDay: today,
            questLines: [
                QuestLineProgress(
                    id: "core_path",
                    title: "Core Explorer",
                    totalStages: 4,
                    completedStages: 0
                )
            ],
            collectibles: [],
            unlockedMiniGames: [.bubbleBurst, .numberDash, .blockForge, .arrayGarden],
            miniGamePlays: [:]
        )
    }

    enum CodingKeys: String, CodingKey {
        case mastery
        case attemptsBySkill
        case totalXP
        case rewardsLedger
        case unlockedCosmetics
        case quest
        case secondsSpentToday
        case lastSessionDay
        case questLines
        case collectibles
        case unlockedMiniGames
        case miniGamePlays
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let today = LocalStore.todayStamp()

        mastery = try container.decodeIfPresent([String: Double].self, forKey: .mastery) ?? [:]
        attemptsBySkill = try container.decodeIfPresent([String: Int].self, forKey: .attemptsBySkill) ?? [:]
        totalXP = try container.decodeIfPresent(Int.self, forKey: .totalXP) ?? 0
        rewardsLedger = try container.decodeIfPresent([RewardEntry].self, forKey: .rewardsLedger) ?? []
        unlockedCosmetics = try container.decodeIfPresent(Set<String>.self, forKey: .unlockedCosmetics) ?? []
        quest = try container.decodeIfPresent(QuestProgress.self, forKey: .quest) ?? .fresh(today: today)
        secondsSpentToday = try container.decodeIfPresent(Int.self, forKey: .secondsSpentToday) ?? 0
        lastSessionDay = try container.decodeIfPresent(String.self, forKey: .lastSessionDay) ?? today
        questLines = try container.decodeIfPresent([QuestLineProgress].self, forKey: .questLines) ?? [
            QuestLineProgress(id: "core_path", title: "Core Explorer", totalStages: 4, completedStages: 0),
        ]
        collectibles = try container.decodeIfPresent([CollectibleItem].self, forKey: .collectibles) ?? []
        unlockedMiniGames = try container.decodeIfPresent(Set<MiniGameType>.self, forKey: .unlockedMiniGames)
            ?? [.bubbleBurst, .numberDash, .blockForge, .arrayGarden]
        miniGamePlays = try container.decodeIfPresent([MiniGameType: Int].self, forKey: .miniGamePlays) ?? [:]
    }

    init(
        mastery: [String: Double],
        attemptsBySkill: [String: Int],
        totalXP: Int,
        rewardsLedger: [RewardEntry],
        unlockedCosmetics: Set<String>,
        quest: QuestProgress,
        secondsSpentToday: Int,
        lastSessionDay: String,
        questLines: [QuestLineProgress],
        collectibles: [CollectibleItem],
        unlockedMiniGames: Set<MiniGameType>,
        miniGamePlays: [MiniGameType: Int]
    ) {
        self.mastery = mastery
        self.attemptsBySkill = attemptsBySkill
        self.totalXP = totalXP
        self.rewardsLedger = rewardsLedger
        self.unlockedCosmetics = unlockedCosmetics
        self.quest = quest
        self.secondsSpentToday = secondsSpentToday
        self.lastSessionDay = lastSessionDay
        self.questLines = questLines
        self.collectibles = collectibles
        self.unlockedMiniGames = unlockedMiniGames
        self.miniGamePlays = miniGamePlays
    }
}

struct AttemptPayload: Codable, Identifiable {
    let id: UUID
    let profileID: UUID
    let activityType: ActivityType
    let skill: String
    let correct: Bool
    let responseTimeMs: Int
    let createdAt: Date

    init(
        id: UUID = UUID(),
        profileID: UUID,
        activityType: ActivityType,
        skill: String,
        correct: Bool,
        responseTimeMs: Int,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.profileID = profileID
        self.activityType = activityType
        self.skill = skill
        self.correct = correct
        self.responseTimeMs = responseTimeMs
        self.createdAt = createdAt
    }
}

struct ActivityResult {
    let correct: Bool
    let durationSeconds: TimeInterval
}

struct GameUpdate {
    let updatedState: ProfileState
    let newlyAwarded: [RewardEntry]
    let xpEarned: Int
}

struct ProviderHealth: Codable, Equatable, Identifiable {
    let id: String
    let status: String
    let lastError: String?
    let lastCheckedAt: Date?
}

struct ProviderStatusSnapshot: Codable, Equatable {
    let activeProvider: String
    let lastSwitchReason: String
    let lastSwitchAt: Date
    let providers: [ProviderHealth]

    static let unknown = ProviderStatusSnapshot(
        activeProvider: "deterministic",
        lastSwitchReason: "not_loaded",
        lastSwitchAt: Date(),
        providers: [
            ProviderHealth(id: "deterministic", status: "unknown", lastError: nil, lastCheckedAt: nil),
            ProviderHealth(id: "nas_ollama", status: "unknown", lastError: nil, lastCheckedAt: nil),
            ProviderHealth(id: "on_device", status: "unknown", lastError: nil, lastCheckedAt: nil),
        ]
    )
}
