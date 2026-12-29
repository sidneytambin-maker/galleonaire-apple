import Foundation

public enum StudyFeedbackMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case immediate, deferred
    public var id: String { rawValue }
    public var name: String { self == .immediate ? "Immediate feedback" : "Results at the end" }
}

public struct StudyAnswer: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public let question: Question
    public let selectedAnswer: Int
    public let date: Date
    public let timeZone: String
    public var correct: Bool { selectedAnswer == question.correctIndex }
    public var isValid: Bool { question.answers.count == 4 && (0..<4).contains(selectedAnswer) && (0..<4).contains(question.correctIndex) }
}

public struct StudyDetails: Codable, Equatable, Sendable {
    public let feedbackMode: StudyFeedbackMode
    public var bankCount: Int
    public var history: [StudyAnswer] = []
    public var currentStreak = 0
    public var bestStreak = 0
    public var awaitingReshuffle = false
    /// Private scoring state follows the real order when Classic is played between
    /// deferred Study answers. It is published to statistics only on Finish.
    public var deferredProgress: PlayerProgress? = nil
    public var isValid: Bool {
        bankCount > 0 && currentStreak >= 0 && bestStreak >= currentStreak &&
        bestStreak <= history.filter(\.correct).count && history.allSatisfy(\.isValid) &&
        Set(history.map(\.id)).count == history.count && (deferredProgress?.isValid ?? true)
    }
}

public struct StudyResult: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let scope: StudyScope
    public let answers: AnswerRecord
    public let details: StudyDetails
    public let completedAt: Date
    public var missed: [StudyAnswer] { details.history.filter { !$0.correct } }
    public var uniqueAttempted: Int { Set(details.history.map { $0.question.id }).count }
    public init(session: StudySession, completedAt: Date = Date()) {
        id = session.id; scope = session.scope; answers = session.answers
        var finished = session.details ?? StudyDetails(feedbackMode: .immediate, bankCount: session.deck.count)
        finished.deferredProgress = nil
        details = finished
        self.completedAt = completedAt
    }
    public var isValid: Bool { answers.isValid && details.isValid && answers.answered >= details.history.count }
}
