import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

enum LocalStoreError: Error {
    case openDatabase(String)
    case prepare(String)
    case execute(String)
    case decode(String)
    case encode(String)
}

struct AnalyticsEvent: Codable, Identifiable, Equatable {
    let id: UUID
    let name: String
    let profileID: UUID?
    let payload: [String: String]
    let createdAt: Date
}

actor LocalStore {
    private static let targetSchemaVersion = 3

    private let databaseURL: URL
    private var database: OpaquePointer?

    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init(filename: String = "mathmvp.sqlite3") throws {
        let supportDir = try LocalStore.makeSupportDirectory()
        databaseURL = supportDir.appendingPathComponent(filename)

        var handle: OpaquePointer?
        if sqlite3_open(databaseURL.path, &handle) != SQLITE_OK {
            let message = LocalStore.sqliteError(for: handle)
            sqlite3_close(handle)
            throw LocalStoreError.openDatabase(message)
        }

        database = handle
        sqlite3_busy_timeout(handle, 5_000)

        try LocalStore.initializeSchema(on: handle)
        try LocalStore.seedProfilesIfNeeded(on: handle)
        try LocalStore.seedConfigIfNeeded(on: handle)
    }

    deinit {
        if let database {
            sqlite3_close(database)
        }
    }

    func loadProfiles() throws -> [ChildProfile] {
        let statement = try prepare(sql: "SELECT profile_json FROM profiles")
        defer { sqlite3_finalize(statement) }

        var profiles: [ChildProfile] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let text = sqlite3_column_text(statement, 0) else {
                continue
            }
            let json = String(cString: text)
            guard let data = json.data(using: .utf8) else {
                continue
            }
            do {
                profiles.append(try decoder.decode(ChildProfile.self, from: data))
            } catch {
                AppLogger.persistence.error("failed to decode profile json: \(error.localizedDescription)")
            }
        }

        return profiles.sorted(by: { $0.createdAt < $1.createdAt })
    }

    func saveProfile(_ profile: ChildProfile) throws {
        let json = try encode(profile)
        let sql = """
            INSERT INTO profiles (id, profile_json)
            VALUES (?, ?)
            ON CONFLICT(id) DO UPDATE SET profile_json = excluded.profile_json
        """
        let statement = try prepare(sql: sql)
        defer { sqlite3_finalize(statement) }

        bindText(profile.id.uuidString, at: 1, to: statement)
        bindText(json, at: 2, to: statement)

        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw LocalStoreError.execute(lastSQLError())
        }
    }

    func loadConfig() throws -> ParentConfig {
        let statement = try prepare(sql: "SELECT config_json FROM config WHERE id = 1")
        defer { sqlite3_finalize(statement) }

        guard sqlite3_step(statement) == SQLITE_ROW,
              let text = sqlite3_column_text(statement, 0) else {
            let fallback = ParentConfig.default
            try saveConfig(fallback)
            return fallback
        }

        let json = String(cString: text)
        guard let data = json.data(using: .utf8) else {
            throw LocalStoreError.decode("Config JSON encoding invalid")
        }

        return try decoder.decode(ParentConfig.self, from: data)
    }

    func saveConfig(_ config: ParentConfig) throws {
        let json = try encode(config)
        let sql = """
            INSERT INTO config (id, config_json)
            VALUES (1, ?)
            ON CONFLICT(id) DO UPDATE SET config_json = excluded.config_json
        """
        let statement = try prepare(sql: sql)
        defer { sqlite3_finalize(statement) }

        bindText(json, at: 1, to: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw LocalStoreError.execute(lastSQLError())
        }
    }

    func loadState(for profileID: UUID) throws -> ProfileState {
        let statement = try prepare(sql: "SELECT state_json FROM profile_state WHERE profile_id = ?")
        defer { sqlite3_finalize(statement) }

        bindText(profileID.uuidString, at: 1, to: statement)

        guard sqlite3_step(statement) == SQLITE_ROW,
              let text = sqlite3_column_text(statement, 0) else {
            let empty = ProfileState.empty(today: LocalStore.todayStamp())
            try saveState(empty, for: profileID)
            return empty
        }

        let json = String(cString: text)
        guard let data = json.data(using: .utf8) else {
            throw LocalStoreError.decode("State JSON encoding invalid")
        }

        return try decoder.decode(ProfileState.self, from: data)
    }

    func saveState(_ state: ProfileState, for profileID: UUID) throws {
        let json = try encode(state)
        let sql = """
            INSERT INTO profile_state (profile_id, state_json, updated_at)
            VALUES (?, ?, ?)
            ON CONFLICT(profile_id) DO UPDATE
            SET state_json = excluded.state_json,
                updated_at = excluded.updated_at
        """
        let statement = try prepare(sql: sql)
        defer { sqlite3_finalize(statement) }

        bindText(profileID.uuidString, at: 1, to: statement)
        bindText(json, at: 2, to: statement)
        sqlite3_bind_double(statement, 3, Date().timeIntervalSince1970)

        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw LocalStoreError.execute(lastSQLError())
        }
    }

    func enqueuePendingAttempt(_ attempt: AttemptPayload) throws {
        let json = try encode(attempt)
        let sql = """
            INSERT INTO pending_attempts (id, payload_json, created_at)
            VALUES (?, ?, ?)
            ON CONFLICT(id) DO NOTHING
        """
        let statement = try prepare(sql: sql)
        defer { sqlite3_finalize(statement) }

        bindText(attempt.id.uuidString, at: 1, to: statement)
        bindText(json, at: 2, to: statement)
        sqlite3_bind_double(statement, 3, attempt.createdAt.timeIntervalSince1970)

        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw LocalStoreError.execute(lastSQLError())
        }
    }

    func pendingAttempts(limit: Int = 100) throws -> [AttemptPayload] {
        let statement = try prepare(
            sql: "SELECT payload_json FROM pending_attempts ORDER BY created_at ASC LIMIT ?"
        )
        defer { sqlite3_finalize(statement) }

        sqlite3_bind_int(statement, 1, Int32(limit))

        var attempts: [AttemptPayload] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let text = sqlite3_column_text(statement, 0) else {
                continue
            }
            let json = String(cString: text)
            guard let data = json.data(using: .utf8) else {
                continue
            }
            do {
                attempts.append(try decoder.decode(AttemptPayload.self, from: data))
            } catch {
                AppLogger.persistence.error("failed to decode pending attempt: \(error.localizedDescription)")
            }
        }

        return attempts
    }

    func removePendingAttempt(id: UUID) throws {
        let statement = try prepare(sql: "DELETE FROM pending_attempts WHERE id = ?")
        defer { sqlite3_finalize(statement) }

        bindText(id.uuidString, at: 1, to: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw LocalStoreError.execute(lastSQLError())
        }
    }

    func recordEvent(name: String, profileID: UUID?, payload: [String: String]) throws {
        let event = AnalyticsEvent(
            id: UUID(),
            name: name,
            profileID: profileID,
            payload: payload,
            createdAt: Date()
        )
        let json = try encode(event.payload)

        let statement = try prepare(
            sql: """
                INSERT INTO event_stream (id, event_name, profile_id, payload_json, created_at)
                VALUES (?, ?, ?, ?, ?)
            """
        )
        defer { sqlite3_finalize(statement) }

        bindText(event.id.uuidString, at: 1, to: statement)
        bindText(event.name, at: 2, to: statement)
        if let profileID = event.profileID {
            bindText(profileID.uuidString, at: 3, to: statement)
        } else {
            sqlite3_bind_null(statement, 3)
        }
        bindText(json, at: 4, to: statement)
        sqlite3_bind_double(statement, 5, event.createdAt.timeIntervalSince1970)

        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw LocalStoreError.execute(lastSQLError())
        }
    }

    func analyticsEvents(limit: Int = 2000) throws -> [AnalyticsEvent] {
        let statement = try prepare(
            sql: """
                SELECT id, event_name, profile_id, payload_json, created_at
                FROM event_stream
                ORDER BY created_at ASC
                LIMIT ?
            """
        )
        defer { sqlite3_finalize(statement) }

        sqlite3_bind_int(statement, 1, Int32(limit))

        var events: [AnalyticsEvent] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard
                let idText = sqlite3_column_text(statement, 0),
                let nameText = sqlite3_column_text(statement, 1),
                let payloadText = sqlite3_column_text(statement, 3)
            else {
                continue
            }

            let idString = String(cString: idText)
            let name = String(cString: nameText)
            let payloadJSON = String(cString: payloadText)
            let createdAt = Date(timeIntervalSince1970: sqlite3_column_double(statement, 4))

            let profileID: UUID?
            if let profileText = sqlite3_column_text(statement, 2) {
                profileID = UUID(uuidString: String(cString: profileText))
            } else {
                profileID = nil
            }

            guard
                let eventID = UUID(uuidString: idString),
                let payloadData = payloadJSON.data(using: .utf8),
                let payload = try? decoder.decode([String: String].self, from: payloadData)
            else {
                continue
            }

            events.append(
                AnalyticsEvent(
                    id: eventID,
                    name: name,
                    profileID: profileID,
                    payload: payload,
                    createdAt: createdAt
                )
            )
        }

        return events
    }

    func exportAnalyticsJSON() throws -> URL {
        let events = try analyticsEvents(limit: 10_000)
        let outputData = try encoder.encode(events)

        let exportsDir = try LocalStore.makeExportsDirectory()
        let timestamp = Int(Date().timeIntervalSince1970)
        let outputURL = exportsDir.appendingPathComponent("analytics_export_\(timestamp).json")
        try outputData.write(to: outputURL, options: [.atomic])
        return outputURL
    }

    func schemaVersion() throws -> Int {
        guard let database else {
            throw LocalStoreError.openDatabase("Database handle unavailable")
        }
        return try LocalStore.userVersion(on: database)
    }

    private static func initializeSchema(on database: OpaquePointer?) throws {
        guard let database else {
            throw LocalStoreError.openDatabase("Database handle unavailable")
        }

        let currentVersion = try userVersion(on: database)
        if currentVersion < 1 {
            try createBaseTables(on: database)
            try setUserVersion(1, on: database)
        }

        if currentVersion < 2 {
            try migrateToV2(on: database)
            try setUserVersion(2, on: database)
        }

        if currentVersion < 3 {
            try migrateToV3(on: database)
            try setUserVersion(3, on: database)
        }

        let finalVersion = try userVersion(on: database)
        if finalVersion != targetSchemaVersion {
            throw LocalStoreError.execute("Unexpected schema version \(finalVersion)")
        }
    }

    private static func createBaseTables(on database: OpaquePointer) throws {
        try exec(
            sql: """
                CREATE TABLE IF NOT EXISTS profiles (
                    id TEXT PRIMARY KEY,
                    profile_json TEXT NOT NULL
                )
            """,
            on: database
        )

        try exec(
            sql: """
                CREATE TABLE IF NOT EXISTS profile_state (
                    profile_id TEXT PRIMARY KEY,
                    state_json TEXT NOT NULL,
                    updated_at REAL NOT NULL
                )
            """,
            on: database
        )

        try exec(
            sql: """
                CREATE TABLE IF NOT EXISTS config (
                    id INTEGER PRIMARY KEY CHECK (id = 1),
                    config_json TEXT NOT NULL
                )
            """,
            on: database
        )

        try exec(
            sql: """
                CREATE TABLE IF NOT EXISTS pending_attempts (
                    id TEXT PRIMARY KEY,
                    payload_json TEXT NOT NULL,
                    created_at REAL NOT NULL
                )
            """,
            on: database
        )
    }

    private static func migrateToV2(on database: OpaquePointer) throws {
        try exec(
            sql: """
                CREATE TABLE IF NOT EXISTS event_stream (
                    id TEXT PRIMARY KEY,
                    event_name TEXT NOT NULL,
                    profile_id TEXT,
                    payload_json TEXT NOT NULL,
                    created_at REAL NOT NULL
                )
            """,
            on: database
        )
    }

    private static func migrateToV3(on database: OpaquePointer) throws {
        try exec(
            sql: "CREATE INDEX IF NOT EXISTS idx_pending_attempts_created_at ON pending_attempts(created_at)",
            on: database
        )
        try exec(
            sql: "CREATE INDEX IF NOT EXISTS idx_event_stream_created_at ON event_stream(created_at)",
            on: database
        )
    }

    private static func seedProfilesIfNeeded(on database: OpaquePointer) throws {
        let countStatement = try prepare(sql: "SELECT COUNT(*) FROM profiles", on: database)
        defer { sqlite3_finalize(countStatement) }

        guard sqlite3_step(countStatement) == SQLITE_ROW else {
            throw LocalStoreError.execute(sqliteError(for: database))
        }

        let count = Int(sqlite3_column_int(countStatement, 0))
        guard count == 0 else {
            return
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        let defaults = [
            ChildProfile(name: "Ava", avatar: "🦊"),
            ChildProfile(name: "Leo", avatar: "🐼"),
        ]
        for profile in defaults {
            let profileJSON = try String(data: encoder.encode(profile), encoding: .utf8).unwrap()
            let stateJSON = try String(
                data: encoder.encode(ProfileState.empty(today: LocalStore.todayStamp())),
                encoding: .utf8
            ).unwrap()

            let profileInsert = try prepare(
                sql: "INSERT INTO profiles (id, profile_json) VALUES (?, ?)",
                on: database
            )
            defer { sqlite3_finalize(profileInsert) }
            sqlite3_bind_text(profileInsert, 1, profile.id.uuidString, -1, sqliteTransient)
            sqlite3_bind_text(profileInsert, 2, profileJSON, -1, sqliteTransient)
            guard sqlite3_step(profileInsert) == SQLITE_DONE else {
                throw LocalStoreError.execute(sqliteError(for: database))
            }

            let stateInsert = try prepare(
                sql: "INSERT INTO profile_state (profile_id, state_json, updated_at) VALUES (?, ?, ?)",
                on: database
            )
            defer { sqlite3_finalize(stateInsert) }
            sqlite3_bind_text(stateInsert, 1, profile.id.uuidString, -1, sqliteTransient)
            sqlite3_bind_text(stateInsert, 2, stateJSON, -1, sqliteTransient)
            sqlite3_bind_double(stateInsert, 3, Date().timeIntervalSince1970)
            guard sqlite3_step(stateInsert) == SQLITE_DONE else {
                throw LocalStoreError.execute(sqliteError(for: database))
            }
        }
    }

    private static func seedConfigIfNeeded(on database: OpaquePointer) throws {
        let countStatement = try prepare(sql: "SELECT COUNT(*) FROM config", on: database)
        defer { sqlite3_finalize(countStatement) }

        guard sqlite3_step(countStatement) == SQLITE_ROW else {
            throw LocalStoreError.execute(sqliteError(for: database))
        }

        let count = Int(sqlite3_column_int(countStatement, 0))
        if count == 0 {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let configJSON = try String(data: encoder.encode(ParentConfig.default), encoding: .utf8).unwrap()

            let insert = try prepare(
                sql: "INSERT INTO config (id, config_json) VALUES (1, ?)",
                on: database
            )
            defer { sqlite3_finalize(insert) }
            sqlite3_bind_text(insert, 1, configJSON, -1, sqliteTransient)
            guard sqlite3_step(insert) == SQLITE_DONE else {
                throw LocalStoreError.execute(sqliteError(for: database))
            }
        }
    }

    private func prepare(sql: String) throws -> OpaquePointer {
        guard let database else {
            throw LocalStoreError.openDatabase("Database handle unavailable")
        }
        return try LocalStore.prepare(sql: sql, on: database)
    }

    private static func prepare(sql: String, on database: OpaquePointer) throws -> OpaquePointer {
        var statement: OpaquePointer?
        if sqlite3_prepare_v2(database, sql, -1, &statement, nil) != SQLITE_OK {
            throw LocalStoreError.prepare(sqliteError(for: database))
        }
        guard let statement else {
            throw LocalStoreError.prepare("Unable to prepare SQL statement")
        }
        return statement
    }

    private static func exec(sql: String, on database: OpaquePointer) throws {
        if sqlite3_exec(database, sql, nil, nil, nil) != SQLITE_OK {
            throw LocalStoreError.execute(sqliteError(for: database))
        }
    }

    private static func userVersion(on database: OpaquePointer) throws -> Int {
        let statement = try prepare(sql: "PRAGMA user_version", on: database)
        defer { sqlite3_finalize(statement) }

        guard sqlite3_step(statement) == SQLITE_ROW else {
            throw LocalStoreError.execute(sqliteError(for: database))
        }
        return Int(sqlite3_column_int(statement, 0))
    }

    private static func setUserVersion(_ version: Int, on database: OpaquePointer) throws {
        try exec(sql: "PRAGMA user_version = \(version)", on: database)
    }

    private func bindText(_ value: String, at index: Int32, to statement: OpaquePointer) {
        sqlite3_bind_text(statement, index, value, -1, sqliteTransient)
    }

    private func encode<T: Encodable>(_ value: T) throws -> String {
        do {
            let data = try encoder.encode(value)
            guard let json = String(data: data, encoding: .utf8) else {
                throw LocalStoreError.encode("UTF-8 conversion failed")
            }
            return json
        } catch {
            throw LocalStoreError.encode(error.localizedDescription)
        }
    }

    private func lastSQLError() -> String {
        guard let database else {
            return "Unknown SQLite error"
        }
        return LocalStore.sqliteError(for: database)
    }

    private static func sqliteError(for database: OpaquePointer?) -> String {
        guard let database, let error = sqlite3_errmsg(database) else {
            return "Unknown SQLite error"
        }
        return String(cString: error)
    }

    private static func makeSupportDirectory() throws -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let path = base.appendingPathComponent("MathMVP", isDirectory: true)
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
        return path
    }

    private static func makeExportsDirectory() throws -> URL {
        let support = try makeSupportDirectory()
        let exports = support.appendingPathComponent("Exports", isDirectory: true)
        try FileManager.default.createDirectory(at: exports, withIntermediateDirectories: true)
        return exports
    }

    static func todayStamp(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        return formatter.string(from: date)
    }
}

private extension Optional where Wrapped == String {
    func unwrap() throws -> String {
        guard let value = self else {
            throw LocalStoreError.encode("UTF-8 conversion failed")
        }
        return value
    }
}
