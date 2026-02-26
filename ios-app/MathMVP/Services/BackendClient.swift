import Foundation

enum BackendClientError: Error {
    case invalidBaseURL
    case invalidResponse
    case httpStatus(Int, String)
    case decoding(String)
}

protocol BackendClientProtocol {
    func nextActivity(profileID: UUID, mastery: [String: Double], preferredTheme: String?) async throws -> CurriculumResponse
    func submitAttempt(_ attempt: AttemptPayload) async throws
    func providerStatus() async throws -> ProviderStatusSnapshot
}

final class MockBackendClient: BackendClientProtocol {
    private let localEngine = LocalCurriculumEngine()

    func nextActivity(
        profileID: UUID,
        mastery: [String: Double],
        preferredTheme: String?
    ) async throws -> CurriculumResponse {
        var state = ProfileState.empty(today: LocalStore.todayStamp())
        state.mastery = mastery
        return localEngine.nextActivity(for: state, preferredTheme: preferredTheme ?? "space")
    }

    func submitAttempt(_ attempt: AttemptPayload) async throws {
        _ = attempt
    }

    func providerStatus() async throws -> ProviderStatusSnapshot {
        ProviderStatusSnapshot.unknown
    }
}

actor RequestRateLimiter {
    private var lastRequestAt: UInt64 = 0

    func wait(minDelaySeconds: TimeInterval) async {
        let now = DispatchTime.now().uptimeNanoseconds
        let minimum = UInt64(minDelaySeconds * 1_000_000_000)

        if lastRequestAt > 0 {
            let elapsed = now - lastRequestAt
            if elapsed < minimum {
                try? await Task.sleep(nanoseconds: minimum - elapsed)
            }
        }

        lastRequestAt = DispatchTime.now().uptimeNanoseconds
    }
}

final class RealBackendClient: BackendClientProtocol {
    private let baseURL: URL
    private let session: URLSession
    private let limiter = RequestRateLimiter()
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init(baseURL: URL) {
        self.baseURL = baseURL
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 10
        self.session = URLSession(configuration: config)
    }

    func nextActivity(
        profileID: UUID,
        mastery: [String: Double],
        preferredTheme: String?
    ) async throws -> CurriculumResponse {
        struct NextRequest: Encodable {
            let profileID: String
            let preferredTheme: String?
            let preferAI: Bool

            enum CodingKeys: String, CodingKey {
                case profileID = "profile_id"
                case preferredTheme = "preferred_theme"
                case preferAI = "prefer_ai"
            }
        }

        let request = NextRequest(
            profileID: profileID.uuidString,
            preferredTheme: preferredTheme,
            preferAI: true
        )

        let remote: RemoteCurriculumResponse = try await send(
            path: "/curriculum/next",
            body: request
        )

        return remote.toDomain()
    }

    func submitAttempt(_ attempt: AttemptPayload) async throws {
        struct AttemptRequest: Encodable {
            let profileID: String
            let activityType: String
            let skill: String
            let correct: Bool
            let responseTimeMs: Int

            enum CodingKeys: String, CodingKey {
                case profileID = "profile_id"
                case activityType = "activity_type"
                case skill
                case correct
                case responseTimeMs = "response_time_ms"
            }
        }

        struct AttemptResponse: Decodable {
            let attempt: RemoteAttemptRecord
        }

        let request = AttemptRequest(
            profileID: attempt.profileID.uuidString,
            activityType: attempt.activityType.rawValue,
            skill: attempt.skill,
            correct: attempt.correct,
            responseTimeMs: attempt.responseTimeMs
        )

        let _: AttemptResponse = try await send(path: "/attempts", body: request)
    }

    func providerStatus() async throws -> ProviderStatusSnapshot {
        struct RemoteProviderStatus: Decodable {
            let activeProvider: String
            let lastSwitchReason: String
            let lastSwitchAt: Date
            let providers: [RemoteProviderHealth]

            enum CodingKeys: String, CodingKey {
                case activeProvider = "active_provider"
                case lastSwitchReason = "last_switch_reason"
                case lastSwitchAt = "last_switch_at"
                case providers
            }

            func toDomain() -> ProviderStatusSnapshot {
                ProviderStatusSnapshot(
                    activeProvider: activeProvider,
                    lastSwitchReason: lastSwitchReason,
                    lastSwitchAt: lastSwitchAt,
                    providers: providers.map(\.toDomain)
                )
            }
        }

        struct RemoteProviderHealth: Decodable {
            let name: String
            let status: String
            let lastError: String?
            let lastCheckedAt: Date?

            enum CodingKeys: String, CodingKey {
                case name
                case status
                case lastError = "last_error"
                case lastCheckedAt = "last_checked_at"
            }

            var toDomain: ProviderHealth {
                ProviderHealth(
                    id: name,
                    status: status,
                    lastError: lastError,
                    lastCheckedAt: lastCheckedAt
                )
            }
        }

        let remote: RemoteProviderStatus = try await sendGet(path: "/providers/status")
        return remote.toDomain()
    }

    private func send<Request: Encodable, Response: Decodable>(
        path: String,
        body: Request,
        retryCount: Int = 3
    ) async throws -> Response {
        let targetURL = baseURL.appendingPathComponent(path)
        var lastError: Error = BackendClientError.invalidResponse

        for attemptIndex in 0..<retryCount {
            do {
                await limiter.wait(minDelaySeconds: 1.0)

                var request = URLRequest(url: targetURL)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try JSONEncoder().encode(body)
                request.timeoutInterval = 8

                let (data, response) = try await session.data(for: request)
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw BackendClientError.invalidResponse
                }

                guard (200..<300).contains(httpResponse.statusCode) else {
                    let bodyString = String(data: data, encoding: .utf8) ?? ""
                    throw BackendClientError.httpStatus(httpResponse.statusCode, bodyString)
                }

                do {
                    return try decoder.decode(Response.self, from: data)
                } catch {
                    throw BackendClientError.decoding(error.localizedDescription)
                }
            } catch {
                lastError = error
                if attemptIndex == retryCount - 1 {
                    break
                }
                let delaySeconds = UInt64(pow(2.0, Double(attemptIndex)) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: delaySeconds)
            }
        }

        throw lastError
    }

    private func sendGet<Response: Decodable>(
        path: String,
        retryCount: Int = 3
    ) async throws -> Response {
        let targetURL = baseURL.appendingPathComponent(path)
        var lastError: Error = BackendClientError.invalidResponse

        for attemptIndex in 0..<retryCount {
            do {
                await limiter.wait(minDelaySeconds: 1.0)

                var request = URLRequest(url: targetURL)
                request.httpMethod = "GET"
                request.timeoutInterval = 8

                let (data, response) = try await session.data(for: request)
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw BackendClientError.invalidResponse
                }
                guard (200..<300).contains(httpResponse.statusCode) else {
                    let bodyString = String(data: data, encoding: .utf8) ?? ""
                    throw BackendClientError.httpStatus(httpResponse.statusCode, bodyString)
                }
                return try decoder.decode(Response.self, from: data)
            } catch {
                lastError = error
                if attemptIndex == retryCount - 1 {
                    break
                }
                let delaySeconds = UInt64(pow(2.0, Double(attemptIndex)) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: delaySeconds)
            }
        }
        throw lastError
    }
}

private struct RemoteCurriculumResponse: Decodable {
    let source: String
    let activity: RemoteCurriculumActivity
    let reason: String

    func toDomain() -> CurriculumResponse {
        CurriculumResponse(
            source: source,
            activity: activity.toDomain(),
            reason: reason
        )
    }
}

private struct RemoteCurriculumActivity: Decodable {
    let activityType: String
    let skill: String
    let theme: String
    let difficulty: Int
    let prompt: String

    enum CodingKeys: String, CodingKey {
        case activityType = "activity_type"
        case skill
        case theme
        case difficulty
        case prompt
    }

    func toDomain() -> CurriculumActivity {
        CurriculumActivity(
            activityType: ActivityType(rawValue: activityType) ?? .tenFrame,
            skill: skill,
            theme: theme,
            difficulty: difficulty,
            prompt: prompt,
            parameters: [:]
        )
    }
}

private struct RemoteAttemptRecord: Decodable {
    let id: String
}
