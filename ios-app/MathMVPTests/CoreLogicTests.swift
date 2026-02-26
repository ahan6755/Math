import XCTest
@testable import MathMVP

final class CoreLogicTests: XCTestCase {
    func testGameEngineAwardsXPAndBadge() {
        let engine = GameEngine()
        var state = ProfileState.empty(today: LocalStore.todayStamp())

        for _ in 0..<5 {
            let attempt = AttemptPayload(
                profileID: UUID(),
                activityType: .tenFrame,
                skill: "counting_10",
                correct: true,
                responseTimeMs: 1000
            )
            state = engine.applyAttempt(to: state, attempt: attempt).updatedState
        }

        XCTAssertEqual(state.totalXP, 50)
        XCTAssertTrue(state.rewardsLedger.contains(where: { $0.kind == .badge && $0.code == "first_steps" }))
    }

    func testLocalCurriculumReturnsDeterministicFallback() {
        let engine = LocalCurriculumEngine()
        var state = ProfileState.empty(today: LocalStore.todayStamp())
        state.mastery = ["counting_10": 0.8, "number_line_20": 0.25]

        let response = engine.nextActivity(for: state, preferredTheme: "space")
        XCTAssertEqual(response.source, "deterministic")
        XCTAssertEqual(response.activity.skill, "number_line_20")
    }

    func testGameEngineUnlocksCollectiblesAndAdvancedMiniGames() {
        let engine = GameEngine()
        var state = ProfileState.empty(today: LocalStore.todayStamp())

        state.mastery["array_groups"] = 0.6
        state.mastery["number_line_20"] = 0.7

        for _ in 0..<10 {
            let attempt = AttemptPayload(
                profileID: UUID(),
                activityType: .arrays,
                skill: "array_groups",
                correct: true,
                responseTimeMs: 1200
            )
            state = engine.applyAttempt(to: state, attempt: attempt).updatedState
        }

        XCTAssertTrue(state.totalXP >= 100)
        XCTAssertTrue(state.collectibles.contains(where: { $0.id == "star_fragment" }))
        XCTAssertTrue(state.unlockedMiniGames.contains(.patternBridge))
        XCTAssertTrue(state.unlockedMiniGames.contains(.skipCountSafari))
    }

    func testMiniGameEngineAdaptiveDifficulty() {
        let engine = MiniGameEngine()
        var state = ProfileState.empty(today: LocalStore.todayStamp())
        state.mastery["number_line_20"] = 0.82

        let game = MiniGameEngine.catalog.first(where: { $0.id == .numberDash })!
        let difficulty = engine.adaptiveDifficulty(for: game, state: state)
        let task = engine.task(for: game, state: state, theme: "space")

        XCTAssertEqual(difficulty, 3)
        XCTAssertEqual(task.activityType, .numberLine)
        XCTAssertTrue((task.parameters["target"] ?? 0) >= 12)
    }
}
