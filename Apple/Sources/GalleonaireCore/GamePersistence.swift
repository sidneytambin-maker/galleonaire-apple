import Foundation

public struct GamePersistence {
    public let directory: URL
    public init(directory: URL) { self.directory = directory }
    public func load() throws -> GameArchive {
        let url = directory.appendingPathComponent("game.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return GameArchive() }
        return try JSONDecoder().decode(GameArchive.self, from: Data(contentsOf: url))
    }
    public func save(_ archive: GameArchive) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoded = try JSONEncoder().encode(archive)
        try encoded.write(to: directory.appendingPathComponent("game.json"), options: .atomic)
    }
    public func preserveUnreadableSave() throws {
        let original = directory.appendingPathComponent("game.json")
        if FileManager.default.fileExists(atPath: original.path) {
            try FileManager.default.copyItem(at: original, to: directory.appendingPathComponent("recovery-\(UUID().uuidString).json"))
        }
    }
}


extension GameArchive {
    /// Preserve achievements and active content while moving seen IDs to reviewed prize levels.
    public func migratingQuestionHistory(to bank: QuestionBank) throws -> GameArchive {
        if questionContentRevision == bank.contentRevision { return self }
        guard [2, 3].contains(bank.contentRevision ?? -1),
              questionContentRevision == nil || (questionContentRevision == 2 && bank.contentRevision == 3),
              let previousLevels = bank.previousLevels else { throw GameError.invalidSave }
        var migrated = self
        migrated.recent = [:]
        var seen = Set<String>()
        for oldLevel in recent.keys.sorted() {
            guard (1...15).contains(oldLevel) else { throw GameError.invalidSave }
            for id in recent[oldLevel, default: []] {
                guard let question = bank.question(id),
                      (questionContentRevision == nil ? previousLevels[id] : question.level) == oldLevel,
                      seen.insert(id).inserted else { throw GameError.invalidSave }
                migrated.recent[question.level, default: []].append(id)
            }
        }
        if var active = migrated.game, active.questionSnapshot == nil {
            guard let q = try QuestionBank.legacyQuestion(active.questionID) else { throw GameError.invalidSave }
            // A pre-regrading question keeps its original prize level for this saved turn.
            active.questionSnapshot = Question(id: q.id, level: active.level, difficulty: q.difficulty,
                category: q.category, text: q.text, answers: q.answers, correctIndex: q.correctIndex,
                explanation: q.explanation, source: q.source, sourceURL: q.sourceURL, factKey: q.factKey)
            migrated.game = active
        }
        migrated.questionContentRevision = bank.contentRevision
        return migrated
    }
}
