import Foundation
import SwiftUI

@MainActor
final class AppViewModel: ObservableObject {
    @Published var profiles: [ChildProfile] = []
    @Published var selectedProfileID: UUID?
    @Published var currentState: ProfileState = .empty(today: LocalStore.todayStamp())
    @Published var currentActivity: CurriculumActivity?
    @Published var activitySource: String = "deterministic"
    @Published var config: ParentConfig = .default
    @Published var statusMessage: String?
    @Published var isLoading: Bool = false
    @Published var themePacks: [ThemePack] = []
    @Published var activeMiniGame: MiniGameDefinition?
    @Published var activeMiniGameTask: CurriculumActivity?
    @Published var pendingAttemptCount: Int = 0
    @Published var providerStatus: ProviderStatusSnapshot = .unknown
    @Published var performance: PerformanceSnapshot = .initial

    private let store: LocalStore
    private let gameEngine = GameEngine()
    private let miniGameEngine = MiniGameEngine()
    private let curriculumCoordinator = CurriculumCoordinator()
    private let audioService = AudioService.shared
    private let themeRepository = ThemePackRepository()

    private var didBootstrap = false

    init(store: LocalStore? = nil) {
        if let store {
            self.store = store
        } else {
            do {
                self.store = try LocalStore()
            } catch {
                fatalError("Failed to initialize local store: \(error.localizedDescription)")
            }
        }
    }

    var selectedProfile: ChildProfile? {
        guard let selectedProfileID else {
            return nil
        }
        return profiles.first(where: { $0.id == selectedProfileID })
    }

    var timeLimitReached: Bool {
        gameEngine.timeLimitReached(state: currentState, config: config)
    }

    var badges: [RewardEntry] {
        currentState.rewardsLedger.filter { $0.kind == .badge }
    }

    var cosmetics: [RewardEntry] {
        currentState.rewardsLedger.filter { $0.kind == .cosmetic }
    }

    var xpToday: Int {
        if currentState.quest.dayStamp == LocalStore.todayStamp() {
            return currentState.quest.xpToday
        }
        return 0
    }

    var availableMiniGames: [MiniGameDefinition] {
        miniGameEngine.availableGames(for: currentState)
    }

    func bootstrapIfNeeded() async {
        guard !didBootstrap else {
            return
        }
        didBootstrap = true
        await bootstrap()
    }

    func bootstrap() async {
        isLoading = true
        defer { isLoading = false }

        do {
            config = try await store.loadConfig()
            profiles = try await store.loadProfiles()
            themePacks = themeRepository.loadThemePacks()
            if selectedProfileID == nil {
                selectedProfileID = profiles.first?.id
            }
            try await loadSelectedProfileState()
            await syncPendingAttempts()
            await refreshPendingAttemptCount()
            await refreshProviderStatus()
            PerformanceMonitor.shared.markStartupCompleted()
            refreshPerformanceSnapshot()
            await recordEvent(
                name: "app_bootstrap",
                profileID: selectedProfileID,
                payload: [
                    "profiles_count": "\(profiles.count)",
                    "schema_loaded": "true",
                ]
            )
        } catch {
            statusMessage = "Failed to load local data: \(error.localizedDescription)"
            AppLogger.app.error("bootstrap failure \(error.localizedDescription)")
        }
    }

    func selectProfile(_ profile: ChildProfile) {
        selectedProfileID = profile.id
        Task {
            do {
                try await loadSelectedProfileState()
                await recordEvent(
                    name: "profile_selected",
                    profileID: profile.id,
                    payload: ["profile_name": profile.name]
                )
            } catch {
                await MainActor.run {
                    self.statusMessage = "Failed loading profile state"
                }
            }
        }
    }

    func addProfile(name: String, avatar: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            statusMessage = "Profile name is required"
            return
        }

        let profile = ChildProfile(name: trimmed, avatar: avatar)
        Task {
            do {
                try await store.saveProfile(profile)
                try await store.saveState(.empty(today: LocalStore.todayStamp()), for: profile.id)
                let loadedProfiles = try await store.loadProfiles()
                await MainActor.run {
                    self.profiles = loadedProfiles
                    self.selectedProfileID = profile.id
                    self.statusMessage = nil
                }
                try await loadSelectedProfileState()
                await recordEvent(
                    name: "profile_created",
                    profileID: profile.id,
                    payload: ["profile_name": profile.name, "avatar": profile.avatar]
                )
            } catch {
                await MainActor.run {
                    self.statusMessage = "Could not save profile"
                }
            }
        }
    }

    func updateConfig(_ updated: ParentConfig) {
        config = updated
        Task {
            do {
                try await store.saveConfig(updated)
                await fetchNextActivity()
                await refreshProviderStatus()
                await recordEvent(
                    name: "config_updated",
                    profileID: selectedProfileID,
                    payload: [
                        "backend_url": updated.backendBaseURL,
                        "videos_enabled": "\(updated.videosEnabled)",
                        "time_limit_minutes": "\(updated.dailyTimeLimitMinutes)",
                    ]
                )
                await MainActor.run {
                    self.statusMessage = "Parent settings saved"
                }
            } catch {
                await MainActor.run {
                    self.statusMessage = "Failed to save settings"
                }
            }
        }
    }

    func verifyParentPIN(_ pin: String) -> Bool {
        let unlocked = pin == config.parentPIN
        if unlocked {
            audioService.playUnlockCue()
        }
        return unlocked
    }

    func fetchNextActivity() async {
        guard let profile = selectedProfile else {
            return
        }

        let response = await curriculumCoordinator.nextActivity(
            profileID: profile.id,
            state: currentState,
            config: config
        )

        currentActivity = response.activity
        activitySource = response.source
        AppLogger.curriculum.info("activity selected source=\(response.source) type=\(response.activity.activityType.rawValue)")
    }

    func startMiniGame(_ game: MiniGameDefinition) {
        activeMiniGame = game
        activeMiniGameTask = miniGameEngine.task(for: game, state: currentState, theme: config.preferredTheme)
    }

    func clearMiniGameSelection() {
        activeMiniGame = nil
        activeMiniGameTask = nil
    }

    func submitActivityResult(_ result: ActivityResult) async {
        guard let profile = selectedProfile,
              let activity = currentActivity else {
            return
        }

        let attempt = AttemptPayload(
            profileID: profile.id,
            activityType: activity.activityType,
            skill: activity.skill,
            correct: result.correct,
            responseTimeMs: Int(result.durationSeconds * 1000)
        )

        let gameUpdate = gameEngine.applyAttempt(to: currentState, attempt: attempt)
        currentState = gameUpdate.updatedState

        if result.correct {
            audioService.playSuccessCue()
        } else {
            audioService.playRetryCue()
        }

        do {
            try await store.saveState(currentState, for: profile.id)
        } catch {
            statusMessage = "Could not persist progress"
            AppLogger.persistence.error("state save failed \(error.localizedDescription)")
        }

        await syncAttempt(attempt)
        await fetchNextActivity()
        await recordEvent(
            name: "activity_completed",
            profileID: profile.id,
            payload: [
                "activity_type": activity.activityType.rawValue,
                "skill": activity.skill,
                "correct": "\(result.correct)",
            ]
        )
    }

    func submitMiniGameResult(_ result: ActivityResult) async {
        guard let profile = selectedProfile,
              let game = activeMiniGame,
              let task = activeMiniGameTask else {
            return
        }

        let attempt = AttemptPayload(
            profileID: profile.id,
            activityType: game.mappedActivityType,
            skill: task.skill,
            correct: result.correct,
            responseTimeMs: Int(result.durationSeconds * 1000)
        )

        var update = gameEngine.applyAttempt(to: currentState, attempt: attempt)
        var nextState = update.updatedState
        nextState.miniGamePlays[game.id, default: 0] += 1
        update = GameUpdate(updatedState: nextState, newlyAwarded: update.newlyAwarded, xpEarned: update.xpEarned)
        currentState = update.updatedState

        if result.correct {
            audioService.playSuccessCue()
        } else {
            audioService.playRetryCue()
        }

        do {
            try await store.saveState(currentState, for: profile.id)
        } catch {
            statusMessage = "Could not persist mini-game progress"
        }

        await syncAttempt(attempt)
        startMiniGame(game)
        await recordEvent(
            name: "mini_game_completed",
            profileID: profile.id,
            payload: [
                "game_id": game.id.rawValue,
                "skill": game.skill,
                "correct": "\(result.correct)",
            ]
        )
    }

    private func loadSelectedProfileState() async throws {
        guard let profile = selectedProfile else {
            currentState = .empty(today: LocalStore.todayStamp())
            currentActivity = nil
            return
        }

        currentState = try await store.loadState(for: profile.id)
        await fetchNextActivity()
    }

    private func syncAttempt(_ attempt: AttemptPayload) async {
        do {
            try await curriculumCoordinator.submitAttempt(attempt, config: config)
            AppLogger.network.info("attempt synced profile=\(attempt.profileID.uuidString)")
        } catch {
            do {
                try await store.enqueuePendingAttempt(attempt)
                statusMessage = "Saved offline. Sync will retry automatically."
            } catch {
                statusMessage = "Offline sync queue failed"
            }
            AppLogger.network.error("attempt sync failed \(error.localizedDescription)")
        }
        await refreshPendingAttemptCount()
        await refreshProviderStatus()
    }

    private func syncPendingAttempts() async {
        guard !config.useMockBackend else {
            return
        }

        do {
            let pending = try await store.pendingAttempts(limit: 200)
            guard !pending.isEmpty else {
                return
            }
            for attempt in pending {
                do {
                    try await curriculumCoordinator.submitAttempt(attempt, config: config)
                    try await store.removePendingAttempt(id: attempt.id)
                } catch {
                    AppLogger.network.warning("pending sync paused \(error.localizedDescription)")
                    break
                }
            }
        } catch {
            AppLogger.network.error("could not load pending attempts \(error.localizedDescription)")
        }
        await refreshPendingAttemptCount()
    }

    private func refreshPendingAttemptCount() async {
        do {
            let pending = try await store.pendingAttempts(limit: 500)
            pendingAttemptCount = pending.count
        } catch {
            pendingAttemptCount = 0
        }
    }

    private func refreshProviderStatus() async {
        providerStatus = await curriculumCoordinator.providerStatus(config: config)
        refreshPerformanceSnapshot()
    }

    func exportLocalAnalytics() async {
        do {
            let exportURL = try await store.exportAnalyticsJSON()
            statusMessage = "Analytics exported: \(exportURL.path)"
        } catch {
            statusMessage = "Analytics export failed"
            AppLogger.persistence.error("analytics export failed \(error.localizedDescription)")
        }
    }

    private func recordEvent(name: String, profileID: UUID?, payload: [String: String]) async {
        do {
            try await store.recordEvent(name: name, profileID: profileID, payload: payload)
        } catch {
            AppLogger.persistence.warning("event write failed name=\(name) error=\(error.localizedDescription)")
        }
    }

    func refreshPerformanceSnapshot() {
        performance = PerformanceMonitor.shared.snapshot()
    }
}
