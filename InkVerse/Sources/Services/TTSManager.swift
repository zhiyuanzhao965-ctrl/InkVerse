import AVFoundation
import Foundation
import Observation

@Observable
@MainActor
final class TTSManager: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = TTSManager()

    var isSpeaking: Bool = false
    var isPaused: Bool = false
    var rate: Float = 0.52 // AVSpeechUtteranceDefaultSpeechRate (~0.5)

    private let synthesizer = AVSpeechSynthesizer()
    private var onFinishHandler: (() -> Void)?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(text: String, onFinish: (() -> Void)? = nil) {
        stop()
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        onFinishHandler = onFinish
        let utterance = AVSpeechUtterance(string: cleaned)
        utterance.rate = min(max(rate, 0.35), 0.72)

        // Simple heuristic: Chinese characters -> zh-CN, otherwise en-US
        let hasChinese = cleaned.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        utterance.voice = AVSpeechSynthesisVoice(language: hasChinese ? "zh-CN" : "en-US")

        isSpeaking = true
        isPaused = false
        synthesizer.speak(utterance)
    }

    func togglePause() {
        if synthesizer.isPaused {
            synthesizer.continueSpeaking()
            isPaused = false
        } else if synthesizer.isSpeaking {
            synthesizer.pauseSpeaking(at: .immediate)
            isPaused = true
        }
    }

    func stop() {
        onFinishHandler = nil
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
        isPaused = false
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            let callback = self.onFinishHandler
            self.isSpeaking = false
            self.isPaused = false
            self.onFinishHandler = nil
            callback?()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
            self.isPaused = false
        }
    }
}
