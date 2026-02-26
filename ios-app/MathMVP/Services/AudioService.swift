import AVFoundation
import Foundation

final class AudioService {
    static let shared = AudioService()

    private let synthesizer = AVSpeechSynthesizer()
    private let sfx = SFXService.shared

    private init() {
        sfx.preload([AssetCatalog.SFX.sfxSuccess, AssetCatalog.SFX.sfxRetry, AssetCatalog.SFX.sfxUnlock])
    }

    func playSuccessCue() {
        sfx.play(AssetCatalog.SFX.sfxSuccess)
        speak(L10n.tr("sfx.success"))
    }

    func playRetryCue() {
        sfx.play(AssetCatalog.SFX.sfxRetry)
        speak(L10n.tr("sfx.retry"))
    }

    func playUnlockCue() {
        sfx.play(AssetCatalog.SFX.sfxUnlock)
        speak(L10n.tr("sfx.unlock"))
    }

    private func speak(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.45
        utterance.pitchMultiplier = 1.05
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        synthesizer.speak(utterance)
    }
}
