import Foundation
import OSLog

enum AppLogger {
    static let subsystem = "com.mathapp.mathmvp"

    static let app = Logger(subsystem: subsystem, category: "app")
    static let persistence = Logger(subsystem: subsystem, category: "persistence")
    static let network = Logger(subsystem: subsystem, category: "network")
    static let curriculum = Logger(subsystem: subsystem, category: "curriculum")
    static let game = Logger(subsystem: subsystem, category: "game")
    static let assets = Logger(subsystem: subsystem, category: "assets")
}
