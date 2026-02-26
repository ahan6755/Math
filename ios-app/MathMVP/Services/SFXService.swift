import AVFoundation
import Foundation
import UIKit

final class SFXService {
    static let shared = SFXService()

    private var players: [String: AVAudioPlayer] = [:]
    private let queue = DispatchQueue(label: "com.mathapp.sfx", qos: .userInitiated)

    private init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMemoryWarning),
            name: UIApplication.didReceiveMemoryWarningNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func preload(_ identifiers: [String]) {
        queue.async {
            identifiers.forEach { _ = self.player(for: $0) }
        }
    }

    func play(_ identifier: String) {
        queue.async {
            guard let player = self.player(for: identifier) else {
                AppLogger.assets.warning("missing sfx id=\(identifier)")
                return
            }
            player.currentTime = 0
            player.play()
        }
    }

    @objc private func handleMemoryWarning() {
        queue.async {
            self.players.removeAll()
            AppLogger.assets.info("sfx cache cleared due to memory pressure")
        }
    }

    private func player(for identifier: String) -> AVAudioPlayer? {
        if let cached = players[identifier] {
            return cached
        }

        guard let url = Bundle.main.url(forResource: identifier, withExtension: "wav", subdirectory: "SFX") else {
            return nil
        }

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.prepareToPlay()
            players[identifier] = player
            return player
        } catch {
            AppLogger.assets.error("sfx load failed id=\(identifier) error=\(error.localizedDescription)")
            return nil
        }
    }
}
