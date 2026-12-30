import SwiftUI
import AVFoundation
import GalleonaireCore
import OSLog
#if os(iOS)
import UIKit
#else
import WatchKit
#endif

struct StudyFocusRequest: Equatable {
    let position: StudyPosition
    let exhausted: Bool
    let serial: UInt64
}

/// One adapter for the shared transition machine. Question reading belongs to
/// VoiceOver focus; only answer feedback uses the speech driver. Utterance object
/// identity, not repeated announcement text, identifies its completion.
@MainActor final class StudyFeedbackCoordinator: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var focusRequest: StudyFocusRequest?
    private var flow = StudyPresentation()
    private var session: StudySession?
    private var visible = false
    private var active = false
    private var spoken = false
    private var advance: ((StudyPosition) -> Void)?
    private var clockTask: Task<Void, Never>?
    private var utterance: AVSpeechUtterance?
    private var token: StudyPlayback?
    private var synthesizer: AVSpeechSynthesizer?
    private var focusSerial: UInt64 = 0
    #if os(iOS)
    private var retried: StudyPosition?
    private var recovery: (position: StudyPosition, text: String)?
    // When speech services twice fail to start, read the saved feedback as
    // part of the next focus event. Never send a competing announcement.
    func heading(_ title: String, for current: StudySession) -> String {
        guard let recovery, current.selectedAnswer == nil || current.awaitingReshuffle,
              recovery.position.session == current.id, recovery.position.cycle == current.cycle,
              current.index == recovery.position.index + 1 ||
                (current.awaitingReshuffle && current.index == recovery.position.index)
        else { return title }
        return recovery.text + " " + title
    }
    #endif
    private let log = Logger(subsystem: "com.sidneytambin.galleonaire.study", category: "transition")
    private var focusObserver: NSObjectProtocol?

    static var voiceOverRunning: Bool {
        #if os(iOS)
        UIAccessibility.isVoiceOverRunning
        #else
        WKAccessibilityIsVoiceOverRunning()
        #endif
    }
    override init() {
        super.init()
        #if os(iOS)
        focusObserver = NotificationCenter.default.addObserver(forName: UIAccessibility.elementFocusedNotification, object: nil, queue: .main) { [weak self] notification in
            let identifier = (notification.userInfo?[UIAccessibility.focusedElementUserInfoKey] as? UIAccessibilityIdentification)?.accessibilityIdentifier ?? "unidentified"
            Task { @MainActor [weak self] in
                guard let self, self.visible else { return }
                self.log.notice("observed-focus element=\(identifier, privacy: .public) voiceOver=\(Self.voiceOverRunning)")
            }
        }
        #endif
    }
    deinit {
        if let focusObserver { NotificationCenter.default.removeObserver(focusObserver) }
    }
    func enter() { visible = true }
    func synchronize(_ session: StudySession?, active: Bool, voiceOver: Bool, advance: @escaping (StudyPosition) -> Void) {
        self.session = session; self.active = active && visible; self.advance = advance
        #if DEBUG
        let testSpeech = ProcessInfo.processInfo.arguments.contains("--ui-testing") && ProcessInfo.processInfo.arguments.contains("--study-speech-driver")
        spoken = voiceOver || testSpeech
        #else
        spoken = voiceOver
        #endif
        apply(flow.synchronize(session, active: self.active, spoken: spoken))
    }
    func exit() {
        #if os(iOS)
        retried = nil
        recovery = nil
        #endif
        visible = false; active = false; advance = nil; focusRequest = nil
        apply(flow.exit())
    }
    func focusApplied(_ request: StudyFocusRequest) {
        log.notice("requested-focus session=\(request.position.session.uuidString, privacy: .public) index=\(request.position.index) cycle=\(request.position.cycle) exhausted=\(request.exhausted) serial=\(request.serial) voiceOver=\(Self.voiceOverRunning)")
    }
    private func apply(_ effects: [StudyPresentationEffect]) {
        for effect in effects {
            switch effect {
            case .stop: stopDriver()
            case .focusQuestion(let position): requestFocus(position, exhausted: false)
            case .focusExhaustion(let position): requestFocus(position, exhausted: true)
            case .play(let playback): play(playback)
            case .advance(let position):
                guard active, visible, let session, StudyPosition(session) == position else { continue }
                log.notice("advance session=\(position.session.uuidString, privacy: .public) index=\(position.index) cycle=\(position.cycle)")
                advance?(position)
            }
        }
    }
    private func requestFocus(_ position: StudyPosition, exhausted: Bool) {
        focusSerial &+= 1
        focusRequest = StudyFocusRequest(position: position, exhausted: exhausted, serial: focusSerial)
    }
    private func play(_ playback: StudyPlayback) {
        guard active, visible, let session, StudyPosition(session) == playback.position else { return }
        token = playback
        let text = session.feedbackText
        log.notice("feedback-start session=\(playback.position.session.uuidString, privacy: .public) index=\(playback.position.index) generation=\(playback.generation) spoken=\(self.spoken) deferred=\(session.feedbackMode == .deferred)")
        if spoken {
            // An utterance owns its speech driver. Do not send stop commands to
            // an idle/completed driver and then reuse its asynchronous queue.
            let driver = AVSpeechSynthesizer()
            driver.delegate = self
            driver.usesApplicationAudioSession = false
            synthesizer = driver
            let speech = AVSpeechUtterance(string: text)
            speech.prefersAssistiveTechnologySettings = true
            utterance = speech
            #if os(iOS)
            recovery = nil
            // Limit silent startup only. didStart disarms this task, so
            // speech rate, pauses and long references have no time limit.
            clockTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(12))
                guard !Task.isCancelled, let self, self.token == playback,
                      self.active, self.visible else { return }
                self.log.notice("speech-no-start index=\(playback.position.index) generation=\(playback.generation)")
                self.recoverSpeech(playback)
            }
            #if DEBUG
            if playback.position.index == 5 && session.feedbackMode == .immediate &&
                ProcessInfo.processInfo.arguments.contains("--study-inject-missing-start") &&
                ProcessInfo.processInfo.arguments.contains("--ui-testing") { return }
            #endif
            #endif
            driver.speak(speech)
        } else {
            let seconds = max(2.5, Double(text.split(whereSeparator: \.isWhitespace).count) / 2.5)
            clockTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled, let self, self.token == playback else { return }
                self.apply(self.flow.completed(playback))
            }
        }
    }
    #if os(iOS)
    private func recoverSpeech(_ playback: StudyPlayback) {
        guard self.token == playback, active, visible, let session,
              StudyPosition(session) == playback.position else { return }
        if retried != playback.position {
            retried = playback.position
            apply(flow.interrupted(playback))
        } else {
            log.notice("speech-focus-recovery index=\(playback.position.index)")
            if spoken {
                recovery = (playback.position, session.feedbackText)
            }
            apply(flow.completed(playback))
        }
    }
    #endif
    private func stopDriver() {
        // Invalidate before stopping: the resulting asynchronous didCancel is stale.
        let driver = synthesizer
        synthesizer = nil
        driver?.delegate = nil
        token = nil; utterance = nil
        clockTask?.cancel(); clockTask = nil
        driver?.stopSpeaking(at: .immediate)
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            guard let self, self.utterance === utterance, let token = self.token else { return }
            #if os(iOS)
            self.clockTask?.cancel()
            self.clockTask = nil
            #endif
            self.log.notice("speech-started session=\(token.position.session.uuidString, privacy: .public) index=\(token.position.index) generation=\(token.generation)")
        }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            guard let self, self.utterance === utterance, let token = self.token else { return }
            self.log.notice("speech-finished session=\(token.position.session.uuidString, privacy: .public) index=\(token.position.index) generation=\(token.generation)")
            // Completion already ended the utterance; there is nothing to stop.
            self.synthesizer?.delegate = nil
            self.synthesizer = nil
            self.apply(self.flow.completed(token))
        }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            guard let self, self.utterance === utterance, let token = self.token else { return }
            self.log.notice("speech-interrupted session=\(token.position.session.uuidString, privacy: .public) index=\(token.position.index) generation=\(token.generation)")
            #if os(iOS)
            self.recoverSpeech(token)
            #else
            self.apply(self.flow.interrupted(token))
            #endif
        }
    }
}
