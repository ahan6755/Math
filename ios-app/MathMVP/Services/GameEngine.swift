import Foundation

struct GameEngine {
    private let badgeThresholds: [(code: String, xp: Int)] = [
        ("first_steps", 50),
        ("problem_solver", 150),
        ("math_champion", 300),
    ]

    private let cosmeticThresholds: [(code: String, xp: Int)] = [
        ("rocket_hat", 120),
        ("gold_star_trail", 260),
        ("nebula_frame", 400),
    ]
    private let collectibleThresholds: [(id: String, title: String, description: String, xp: Int)] = [
        ("star_fragment", "Star Fragment", "Awarded for reaching 100 XP.", 100),
        ("galaxy_medal", "Galaxy Medal", "Awarded for reaching 220 XP.", 220),
        ("ocean_orb", "Ocean Orb", "Awarded for reaching 380 XP.", 380),
    ]

    func applyAttempt(to state: ProfileState, attempt: AttemptPayload) -> GameUpdate {
        var updated = state
        var newRewards: [RewardEntry] = []

        let today = LocalStore.todayStamp()
        if updated.quest.dayStamp != today {
            if updated.quest.isComplete {
                updated.quest.streakDays += 1
            } else {
                updated.quest.streakDays = 0
            }
            updated.quest.dayStamp = today
            updated.quest.xpToday = 0
            updated.secondsSpentToday = 0
            updated.lastSessionDay = today
        }

        let xpEarned = attempt.correct ? 10 : 4
        updated.totalXP += xpEarned
        updated.quest.xpToday += xpEarned
        updated.secondsSpentToday += max(0, attempt.responseTimeMs / 1000)

        let prior = updated.mastery[attempt.skill] ?? 0.2
        let posterior = masteryPosterior(prior: prior, correct: attempt.correct)
        updated.mastery[attempt.skill] = posterior
        updated.attemptsBySkill[attempt.skill, default: 0] += 1

        let xpLedger = RewardEntry(kind: .xp, code: "attempt_xp", amount: xpEarned)
        updated.rewardsLedger.append(xpLedger)
        newRewards.append(xpLedger)

        let existingBadges = Set(updated.rewardsLedger.filter { $0.kind == .badge }.map(\.code))
        for threshold in badgeThresholds where updated.totalXP >= threshold.xp {
            guard !existingBadges.contains(threshold.code) else {
                continue
            }
            let badge = RewardEntry(
                kind: .badge,
                code: threshold.code,
                amount: 1,
                metadata: ["threshold": "\(threshold.xp)"]
            )
            updated.rewardsLedger.append(badge)
            newRewards.append(badge)
        }

        for threshold in cosmeticThresholds where updated.totalXP >= threshold.xp {
            guard !updated.unlockedCosmetics.contains(threshold.code) else {
                continue
            }
            updated.unlockedCosmetics.insert(threshold.code)
            let cosmetic = RewardEntry(
                kind: .cosmetic,
                code: threshold.code,
                amount: 1,
                metadata: ["threshold": "\(threshold.xp)", "earned_only": "true"]
            )
            updated.rewardsLedger.append(cosmetic)
            newRewards.append(cosmetic)
        }

        applyQuestLineProgress(state: &updated)
        applyCollectibleUnlocks(state: &updated)
        unlockAdvancedMiniGames(state: &updated)

        AppLogger.game.info("attempt processed xp=\(xpEarned) total_xp=\(updated.totalXP)")
        return GameUpdate(updatedState: updated, newlyAwarded: newRewards, xpEarned: xpEarned)
    }

    func timeLimitReached(state: ProfileState, config: ParentConfig) -> Bool {
        let allowedSeconds = max(0, config.dailyTimeLimitMinutes) * 60
        return updatedSecondsForDay(state: state) >= allowedSeconds
    }

    private func updatedSecondsForDay(state: ProfileState) -> Int {
        let today = LocalStore.todayStamp()
        if state.lastSessionDay == today {
            return state.secondsSpentToday
        }
        return 0
    }

    private func masteryPosterior(prior: Double, correct: Bool) -> Double {
        let boundedPrior = min(max(prior, 0.05), 0.99)
        let delta = correct ? (1.0 - boundedPrior) * 0.18 : -(boundedPrior * 0.12)
        let posterior = boundedPrior + delta
        return min(max(posterior, 0.05), 0.99)
    }

    private func applyQuestLineProgress(state: inout ProfileState) {
        guard !state.questLines.isEmpty else {
            return
        }

        let milestoneSkills = ["counting_10", "number_line_20", "base10_intro", "array_groups"]
        let completed = milestoneSkills.filter { (state.mastery[$0] ?? 0) >= 0.6 }.count

        for index in state.questLines.indices {
            if state.questLines[index].id == "core_path" {
                state.questLines[index].totalStages = milestoneSkills.count
                state.questLines[index].completedStages = min(completed, milestoneSkills.count)
            }
        }
    }

    private func applyCollectibleUnlocks(state: inout ProfileState) {
        let existing = Set(state.collectibles.map(\.id))
        for collectible in collectibleThresholds where state.totalXP >= collectible.xp {
            guard !existing.contains(collectible.id) else {
                continue
            }
            state.collectibles.append(
                CollectibleItem(
                    id: collectible.id,
                    title: collectible.title,
                    description: collectible.description,
                    unlockedAtXP: collectible.xp,
                    unlockedAt: Date()
                )
            )
        }
        state.collectibles.sort(by: { $0.unlockedAtXP < $1.unlockedAtXP })
    }

    private func unlockAdvancedMiniGames(state: inout ProfileState) {
        if (state.mastery["array_groups"] ?? 0) >= 0.55 {
            state.unlockedMiniGames.insert(.patternBridge)
        }
        if (state.mastery["number_line_20"] ?? 0) >= 0.65 {
            state.unlockedMiniGames.insert(.skipCountSafari)
        }
    }
}
