import Foundation

public struct Question: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let level: Int
    public let difficulty: Int
    public let category: String
    public let text: String
    public let answers: [String]
    public let correctIndex: Int
    public let explanation: String
    public let source: String
    public var sourceURL: String? = nil
    public var factKey: String? = nil
    public var libraryCategory: LibraryCategory? = nil
}

public enum GameError: Error, LocalizedError, Equatable {
    case invalidBank(String), invalidSave, noQuestion
    public var errorDescription: String? {
        switch self {
        case .invalidBank(let reason): return "The question pack could not be loaded: \(reason)."
        case .invalidSave: return "The saved game could not be restored. It has been kept for recovery."
        case .noQuestion: return "No unused question is available at this level."
        }
    }
}

public struct QuestionBank: Codable, Sendable {
    public let schemaVersion: Int
    public var contentRevision: Int? = nil
    public var previousLevels: [String: Int]? = nil
    public let ladder: [Int]
    public let questions: [Question]
    public static let prizeLadder = [100, 200, 300, 500, 1000, 2000, 4000, 8000, 16000, 32000, 64000, 125000, 250000, 500000, 1000000]

    public static func bundled() throws -> Self {
        guard let url = Bundle.module.url(forResource: "questions", withExtension: "json") else {
            throw GameError.invalidBank("missing resource")
        }
        let original = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        let library = try LibraryBank.bundled()
        let bank = Self(schemaVersion: original.schemaVersion, contentRevision: 3,
                        previousLevels: original.previousLevels, ladder: original.ladder,
                        questions: library.questions)
        try bank.validate()
        return bank
    }

    /// Content shipped before the library audit, used only to freeze a legacy active question.
    public static func legacyQuestion(_ id: String) throws -> Question? {
        guard let url = Bundle.module.url(forResource: "questions", withExtension: "json"),
              let examURL = Bundle.module.url(forResource: "exam-bank", withExtension: "json") else { return nil }
        let original = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        let exam = try JSONDecoder().decode(ExamBank.self, from: Data(contentsOf: examURL))
        return exam.classicCorrections?.first { $0.id == id } ?? original.question(id) ?? exam.items.first { $0.id == id }?.question
    }

    public func question(_ id: String) -> Question? { questions.first { $0.id == id } }

    public func validate() throws {
        guard schemaVersion == 1, ladder == Self.prizeLadder else { throw GameError.invalidBank("unsupported rules") }
        var ids = Set<String>(), texts = Set<String>()
        func normalize(_ value: String) -> String {
            value.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        }
        for q in questions {
            let answers = q.answers.map(normalize)
            guard !q.id.isEmpty, ids.insert(q.id).inserted,
                  !normalize(q.text).isEmpty, texts.insert(normalize(q.text)).inserted,
                  (1...15).contains(q.level), (1...15).contains(q.difficulty),
                  answers.count == 4, Set(answers).count == 4, answers.allSatisfy({ !$0.isEmpty }),
                  (0...3).contains(q.correctIndex), !q.explanation.isEmpty, !q.source.isEmpty
            else { throw GameError.invalidBank(q.id) }
        }
        for level in 1...15 where questions.filter({ $0.level == level }).count < 2 {
            throw GameError.invalidBank("level \(level) needs at least two questions")
        }
    }
}
