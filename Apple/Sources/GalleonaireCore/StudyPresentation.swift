import Foundation

/// Identity of one question occurrence, including reshuffles and restored sessions.
public struct StudyPosition: Hashable, Sendable {
    public let session: UUID
    public let cycle: Int
    public let index: Int
    public let question: String
    public init(_ session: StudySession) {
        self.session = session.id; cycle = session.cycle
        index = session.index; question = session.question.id
    }
}

public struct StudyPlayback: Equatable, Sendable {
    public let position: StudyPosition
    public let generation: UInt64
}

public enum StudyPresentationEffect: Equatable, Sendable {
    case stop
    case focusQuestion(StudyPosition)
    case focusExhaustion(StudyPosition)
    case play(StudyPlayback)
    case advance(StudyPosition)
}

/// The single progression authority. The adapter supplies real speech completion
/// (or a cancellable visual reading clock); it never guesses speech duration.
public struct StudyPresentation: Sendable {
    public enum Phase: String, Sendable { case idle, question, feedback, suspended, advancing, exhausted }
    public private(set) var phase: Phase = .idle
    public private(set) var playback: StudyPlayback?
    private var position: StudyPosition?
    private var generation: UInt64 = 0
    private var active = false
    private var spoken = false
    public init() {}

    public mutating func synchronize(_ session: StudySession?, active: Bool, spoken: Bool) -> [StudyPresentationEffect] {
        guard let session else { return exit() }
        let next = StudyPosition(session)
        let changed = position != next
        let resumed = !self.active && active
        let speechChanged = self.spoken != spoken
        self.active = active; self.spoken = spoken
        if changed { position = next; playback = nil; phase = .idle }
        guard active else {
            guard phase != .suspended else { return [] }
            playback = nil; phase = .suspended
            return [.stop]
        }
        if session.awaitingReshuffle {
            guard phase != .exhausted else { return [] }
            playback = nil; phase = .exhausted
            return [.stop, .focusExhaustion(next)]
        }
        if session.selectedAnswer == nil {
            guard phase != .question || changed || resumed || (speechChanged && spoken) else { return [] }
            playback = nil; phase = .question
            return [.stop, .focusQuestion(next)]
        }
        // A duplicate store publication cannot replay feedback or advance twice.
        if phase == .advancing && !changed && !resumed { return [] }
        if phase == .feedback && !changed && !speechChanged { return [] }
        return start(next)
    }

    public mutating func completed(_ token: StudyPlayback) -> [StudyPresentationEffect] {
        guard active, phase == .feedback, playback == token else { return [] }
        playback = nil; phase = .advancing
        return [.stop, .advance(token.position)]
    }

    public mutating func interrupted(_ token: StudyPlayback) -> [StudyPresentationEffect] {
        guard active, phase == .feedback, playback == token else { return [] }
        // Unexpected cancellation recovers automatically; stale stop callbacks are ignored.
        return start(token.position)
    }

    public mutating func exit() -> [StudyPresentationEffect] {
        active = false; position = nil; playback = nil; phase = .idle
        return [.stop]
    }

    private mutating func start(_ position: StudyPosition) -> [StudyPresentationEffect] {
        generation &+= 1
        let token = StudyPlayback(position: position, generation: generation)
        playback = token; phase = .feedback
        return [.stop, .play(token)]
    }
}

extension GameEngine {
    @discardableResult public mutating func answerStudy(_ answer: Int, expected: StudyPosition, at now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let study, StudyPosition(study) == expected else { return false }
        return answerStudy(answer, questionID: expected.question, at: now, calendar: calendar)
    }
    /// Compare the complete occurrence before mutating, even if a delayed callback
    /// arrives after another question has already been answered.
    @discardableResult public mutating func nextStudyQuestion(expected: StudyPosition) throws -> Bool {
        guard let study, StudyPosition(study) == expected else { return false }
        return try nextStudyQuestion()
    }
}
