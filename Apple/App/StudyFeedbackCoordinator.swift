import SwiftUI
import AVFoundation
#if os(iOS)
import UIKit
#else
import WatchKit
#endif

/// Owns only presentation callbacks. Answers are already durably saved by GameStore.
/// iOS uses VoiceOver's actual completion event. Watch uses speech synthesis with
/// the assistive technology's voice/rate and its actual delegate completion.
@MainActor final class StudyFeedbackCoordinator: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var paused = false
    private var completion: (() -> Void)?
    private var observer: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?
    private var visualTask: Task<Void, Never>?
    private var utterance: AVSpeechUtterance?
    private let synthesizer = AVSpeechSynthesizer()
    private var message = ""
    private var generation = UUID()

    static var voiceOverRunning: Bool {
        #if os(iOS)
        UIAccessibility.isVoiceOverRunning
        #else
        WKAccessibilityIsVoiceOverRunning()
        #endif
    }
    override init() {
        super.init()
        synthesizer.delegate = self
        synthesizer.usesApplicationAudioSession = false
    }
    func play(_ text: String, completion: @escaping () -> Void) {
        cancel()
        message = text; self.completion = completion
        let token = generation
        interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.pause() }
        }
        guard Self.voiceOverRunning else {
            // A reading allowance proportional to the actual visible feedback, never
            // used to infer VoiceOver completion. Pause remains available throughout.
            let seconds = max(2.5, Double(text.split(whereSeparator: \.isWhitespace).count) / 2.5)
            visualTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled, let self, self.generation == token else { return }
                self.finish()
            }
            return
        }
        #if os(iOS)
        observer = NotificationCenter.default.addObserver(forName: UIAccessibility.announcementDidFinishNotification, object: nil, queue: .main) { [weak self] notification in
            let spoken = notification.userInfo?[UIAccessibility.announcementStringValueUserInfoKey] as? String
            let success = notification.userInfo?[UIAccessibility.announcementWasSuccessfulUserInfoKey] as? Bool ?? false
            Task { @MainActor in
                guard let self, self.generation == token, spoken == self.message else { return }
                if success { self.finish() } else { self.pause() }
            }
        }
        let announcement = NSAttributedString(string: text, attributes: [.accessibilitySpeechQueueAnnouncement: true])
        UIAccessibility.post(notification: .announcement, argument: announcement)
        #else
        let speech = AVSpeechUtterance(string: text)
        speech.prefersAssistiveTechnologySettings = true
        utterance = speech
        synthesizer.speak(speech)
        #endif
    }
    func pause() {
        guard completion != nil else { return }
        paused = true
        visualTask?.cancel(); visualTask = nil
        utterance = nil
        synthesizer.stopSpeaking(at: .immediate)
    }
    func cancel() {
        generation = UUID(); completion = nil; paused = false
        visualTask?.cancel(); visualTask = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }; observer = nil
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }; interruptionObserver = nil
        utterance = nil; synthesizer.stopSpeaking(at: .immediate)
    }
    private func finish() {
        guard !paused, let callback = completion else { return }
        cancel(); callback()
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            guard let self, self.utterance === utterance else { return }
            self.finish()
        }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            guard let self, self.utterance === utterance else { return }
            self.pause()
        }
    }
}
