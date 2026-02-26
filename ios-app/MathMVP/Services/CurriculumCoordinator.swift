import Foundation

final class CurriculumCoordinator {
    private let localEngine = LocalCurriculumEngine()
    private var cachedBackendURL: String = ""
    private var cachedBackendClient: RealBackendClient?
    private var activityCache: [String: (response: CurriculumResponse, cachedAt: Date)] = [:]
    private let cacheTTL: TimeInterval = 45

    func nextActivity(
        profileID: UUID,
        state: ProfileState,
        config: ParentConfig
    ) async -> CurriculumResponse {
        let fallback = localEngine.nextActivity(for: state, preferredTheme: config.preferredTheme)

        guard !config.useMockBackend else {
            return fallback
        }

        do {
            let cacheKey = makeCacheKey(profileID: profileID, state: state, theme: config.preferredTheme)
            if let cached = activityCache[cacheKey], Date().timeIntervalSince(cached.cachedAt) <= cacheTTL {
                return cached.response
            }

            let client = try resolveRealClient(baseURL: config.backendBaseURL)
            let remote = try await client.nextActivity(
                profileID: profileID,
                mastery: state.mastery,
                preferredTheme: config.preferredTheme
            )
            activityCache[cacheKey] = (response: remote, cachedAt: Date())
            return remote
        } catch {
            AppLogger.curriculum.error("remote curriculum failed fallback=deterministic error=\(error.localizedDescription)")
            return CurriculumResponse(
                source: "deterministic",
                activity: fallback.activity,
                reason: "backend_unavailable_fallback"
            )
        }
    }

    func submitAttempt(_ attempt: AttemptPayload, config: ParentConfig) async throws {
        guard !config.useMockBackend else {
            return
        }

        let client = try resolveRealClient(baseURL: config.backendBaseURL)
        try await client.submitAttempt(attempt)
    }

    func providerStatus(config: ParentConfig) async -> ProviderStatusSnapshot {
        guard !config.useMockBackend else {
            return ProviderStatusSnapshot(
                activeProvider: "deterministic",
                lastSwitchReason: "mock_backend_enabled",
                lastSwitchAt: Date(),
                providers: [
                    ProviderHealth(id: "deterministic", status: "healthy", lastError: nil, lastCheckedAt: Date()),
                    ProviderHealth(id: "nas_ollama", status: "disabled", lastError: "mock backend", lastCheckedAt: Date()),
                    ProviderHealth(id: "on_device", status: "healthy", lastError: nil, lastCheckedAt: Date()),
                ]
            )
        }

        do {
            let client = try resolveRealClient(baseURL: config.backendBaseURL)
            return try await client.providerStatus()
        } catch {
            AppLogger.network.warning("provider status fallback error=\(error.localizedDescription)")
            return ProviderStatusSnapshot(
                activeProvider: "deterministic",
                lastSwitchReason: "status_unavailable_backend_down",
                lastSwitchAt: Date(),
                providers: [
                    ProviderHealth(id: "deterministic", status: "healthy", lastError: nil, lastCheckedAt: Date()),
                    ProviderHealth(id: "nas_ollama", status: "degraded", lastError: error.localizedDescription, lastCheckedAt: Date()),
                    ProviderHealth(id: "on_device", status: "healthy", lastError: nil, lastCheckedAt: Date()),
                ]
            )
        }
    }

    private func resolveRealClient(baseURL: String) throws -> RealBackendClient {
        guard let url = URL(string: baseURL),
              let scheme = url.scheme,
              ["http", "https"].contains(scheme) else {
            throw BackendClientError.invalidBaseURL
        }

        if baseURL == cachedBackendURL, let cachedBackendClient {
            return cachedBackendClient
        }

        let client = RealBackendClient(baseURL: url)
        cachedBackendURL = baseURL
        cachedBackendClient = client
        activityCache.removeAll()
        return client
    }

    private func makeCacheKey(profileID: UUID, state: ProfileState, theme: String) -> String {
        let masteryPart = state.mastery
            .sorted(by: { $0.key < $1.key })
            .map { "\($0.key):\(String(format: "%.3f", $0.value))" }
            .joined(separator: ",")
        return "\(profileID.uuidString)|\(theme)|\(masteryPart)"
    }
}
