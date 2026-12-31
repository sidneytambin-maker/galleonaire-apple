import SwiftUI
import AVFoundation
import GalleonaireCore
import OSLog
#if os(iOS)
import UIKit
import Accessibility
#else
import WatchKit
#endif

struct StudyFocusRequest: Equatable {
    let position: StudyPosition
    let exhausted: Bool
    let serial: UInt64
}

/// One adapter for the shared transition machine. Question reading belongs to
/// VoiceOver focus. Each feedback completion belongs to one playback generation,
/// including retries and consecutive identical neutral confirmations.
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
    private var announcementObserver: NSObjectProtocol?
    private var postedAt: ContinuousClock.Instant?
    private var postedText: String?
    private var retried: StudyPosition?
    private var leadIn: (position: StudyPosition, text: String)?
    // One native focus reading. There is no announcement completion boundary
    // between the source and question where activation speech could resume.
    private func prefix(for current: StudySession) -> String? {
        guard let leadIn, leadIn.position.session == current.id,
              leadIn.position.cycle == current.cycle else { return nil }
        if current.awaitingReshuffle {
            guard StudyPosition(current) == leadIn.position else { return nil }
        } else {
            guard current.selectedAnswer == nil, current.index == leadIn.position.index + 1 else { return nil }
        }
        return leadIn.text
    }
    func heading(_ title: String, for current: StudySession) -> String {
        guard let text = prefix(for: current) else { return title }
        let separator = text.last.map { ".!?".contains($0) } == true ? " " : ". "
        return text + separator + title
    }
    func leftHeading(_ position: StudyPosition, exhausted: Bool) {
        // A swipe back should read only the question. The preceding feedback
        // card remains available separately. Ignore departure from an old item.
        guard let session, StudyPosition(session) == position,
              session.awaitingReshuffle == exhausted, prefix(for: session) != nil else { return }
        objectWillChange.send()
        leadIn = nil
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
        #if os(iOS)
        if let announcementObserver { NotificationCenter.default.removeObserver(announcementObserver) }
        #endif
    }
    func enter() { visible = true }
    func synchronize(_ session: StudySession?, active: Bool, voiceOver: Bool, advance: @escaping (StudyPosition) -> Void) {
        self.session = session; self.active = active && visible; self.advance = advance
        #if DEBUG
        let testSpeech = ProcessInfo.processInfo.arguments.contains("--ui-testing") && ProcessInfo.processInfo.arguments.contains("--study-speech-driver")
        #if os(iOS)
        spoken = voiceOver || testSpeech || simulateVoiceOver
        #else
        spoken = voiceOver || testSpeech
        #endif
        #else
        spoken = voiceOver
        #endif
        apply(flow.synchronize(session, active: self.active, spoken: spoken))
    }
    func exit() {
        #if os(iOS)
        retried = nil
        leadIn = nil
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
            #if os(iOS)
            leadIn = nil
            #if DEBUG
            if Self.voiceOverRunning || simulateVoiceOver {
                presentVoiceOverFeedback(text, for: playback)
                return
            }
            #else
            // Only VoiceOver speaks feedback on a user's iPhone or iPad.
            // No independent synthesizer can change the user's voice on retry.
            presentVoiceOverFeedback(text, for: playback)
            return
            #endif
            #endif
            #if os(watchOS) || DEBUG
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
            #endif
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
    #if DEBUG
    private var simulateVoiceOver: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("--ui-testing") && args.contains("--study-voiceover-smoke") && !Self.voiceOverRunning
    }
    #endif

    private func presentVoiceOverFeedback(_ text: String, for playback: StudyPlayback) {
        // Let SwiftUI commit the selection and feedback card before speaking.
        // Never post from inside the button activation or its onChange transaction.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.active, self.visible, self.token == playback else { return }
            #if DEBUG
            if self.simulateVoiceOver && ProcessInfo.processInfo.arguments.contains("--study-locked-snapshot") {
                self.log.notice("locked-snapshot index=\(playback.position.index)")
                return
            }
            #endif
            if self.session?.feedbackMode == .immediate {
                // Advance the saved occurrence exactly once. VoiceOver reads the
                // whole result and destination as one label, in its own voice.
                self.leadIn = (playback.position, text)
                self.log.notice("joined-heading index=\(playback.position.index) generation=\(playback.generation)")
                self.apply(self.flow.completed(playback))
            } else {
                self.announce(text, for: playback)
            }
        }
    }

    private func announce(_ text: String, for playback: StudyPlayback) {
        let center = NotificationCenter.default
        announcementObserver = center.addObserver(
            forName: UIAccessibility.announcementDidFinishNotification, object: nil, queue: .main
        ) { [weak self] event in
            let value = event.userInfo?[UIAccessibility.announcementStringValueUserInfoKey]
            guard ((value as? NSAttributedString)?.string ?? value as? String) == text,
                  let finished = event.userInfo?[UIAccessibility.announcementWasSuccessfulUserInfoKey] as? Bool
            else { return }
            Task { @MainActor [weak self] in
                guard let self, self.active, self.visible, self.token == playback,
                      let posted = self.postedAt, self.postedText == text else { return }
                // A synchronous acknowledgement cannot represent the reading of a
                // whole explanation. Reject it, never advance on an estimated timer.
                let elapsed = posted.duration(to: .now)
                let premature = elapsed < .seconds(Double(text.split(whereSeparator: \.isWhitespace).count) / 30)
                self.log.notice("voice-return index=\(playback.position.index) success=\(finished) premature=\(premature)")
                if finished && !premature {
                    self.apply(self.flow.completed(playback))
                } else {
                    self.recoverSpeech(playback)
                }
            }
        }
        var announcement = AttributedString(text)
        announcement.accessibilitySpeechAnnouncementPriority = .high
        postedAt = .now
        postedText = text
        #if DEBUG
        if simulateVoiceOver {
            // Exercise the interruption path once. A success must come from
            // AVSpeechSynthesizer.didFinish after speaking the actual content.
            if playback.position.index == 1 && retried != playback.position {
                simulatorCompletion(false)
                return
            }
            let driver = AVSpeechSynthesizer()
            driver.delegate = self
            driver.usesApplicationAudioSession = false
            synthesizer = driver
            let speech = AVSpeechUtterance(string: String(announcement.characters))
            assert(speech.speechString == session?.feedbackText)
            if session?.feedbackMode == .deferred { assert(speech.speechString == "Answer recorded.") }
            speech.prefersAssistiveTechnologySettings = true
            utterance = speech
            driver.speak(speech)
            return
        }
        #endif
        guard Self.voiceOverRunning else {
            if let advance { synchronize(session, active: active, voiceOver: false, advance: advance) }
            return
        }
        AccessibilityNotification.Announcement(announcement).post()
    }

    #if DEBUG
    private func simulatorCompletion(_ success: Bool) {
        guard let postedText else { return }
        NotificationCenter.default.post(name: UIAccessibility.announcementDidFinishNotification, object: nil,
            userInfo: [UIAccessibility.announcementStringValueUserInfoKey: postedText,
                       UIAccessibility.announcementWasSuccessfulUserInfoKey: success])
    }
    #endif

    private func recoverSpeech(_ playback: StudyPlayback) {
        guard self.token == playback, active, visible, let session,
              StudyPosition(session) == playback.position else { return }
        if retried != playback.position {
            retried = playback.position
            apply(flow.interrupted(playback))
        } else {
            log.notice("speech-focus-recovery index=\(playback.position.index)")
            if spoken {
                leadIn = (playback.position, session.feedbackText)
            }
            apply(flow.completed(playback))
        }
    }
    #endif
    private func stopDriver() {
        #if os(iOS)
        postedAt = nil; postedText = nil
        if let announcementObserver {
            NotificationCenter.default.removeObserver(announcementObserver)
            self.announcementObserver = nil
        }
        #endif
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
            #if os(iOS) && DEBUG
            if self.simulateVoiceOver {
                assert(self.postedText == utterance.speechString && self.postedText == self.session?.feedbackText)
                self.simulatorCompletion(true)
                return
            }
            #endif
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
