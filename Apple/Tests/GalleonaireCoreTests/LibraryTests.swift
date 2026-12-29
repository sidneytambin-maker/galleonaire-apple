import XCTest
@testable import GalleonaireCore

final class LibraryTests: XCTestCase {
    func testEveryCategorySupportsFifteenLevelsAndSwapWithoutCrossingBanks() throws {
        let bank = try QuestionBank.bundled()
        XCTAssertEqual(bank.questions.count, 2000)
        XCTAssertEqual(Set(bank.questions.map(\.id)).count, 2000)
        XCTAssertTrue(bank.questions.allSatisfy { $0.libraryCategory != nil })
        XCTAssertTrue(bank.questions.filter { $0.id.hasPrefix("lib_") }.allSatisfy { TopicPerformance.subject(questionID: $0.id) != nil })
        XCTAssertEqual(TopicPerformance.subject(questionID: "ga_02_64"), .characters)
        for category in LibraryCategory.allCases {
            for level in 1...15 {
                XCTAssertGreaterThanOrEqual(bank.questions.filter { $0.libraryCategory == category && $0.level == level }.count, 2)
            }
            var engine = try GameEngine(bank: bank)
            try engine.newGame(category: category, seed: 913)
            var seen = Set<String>()
            for level in 1...15 {
                let q = try XCTUnwrap(engine.question)
                XCTAssertEqual(q.libraryCategory, category); XCTAssertEqual(q.level, level)
                XCTAssertTrue(seen.insert(q.id).inserted)
                if level == 8 {
                    XCTAssertTrue(try engine.use(.freePass))
                    let swapped = try XCTUnwrap(engine.question)
                    XCTAssertEqual(swapped.libraryCategory, category)
                    XCTAssertTrue(seen.insert(swapped.id).inserted)
                }
                _ = try engine.answerAndAdvance(engine.question!.correctIndex, questionID: engine.question!.id)
            }
            XCTAssertEqual(engine.game?.phase, .won)
            XCTAssertEqual(engine.archive.statistics?.currentWinningStreak, 1)
            try engine.validateArchive()
        }
    }
    func testShortCategoryNeverFallsBackToAnotherBank() throws {
        let original = try QuestionBank.bundled()
        let bank = QuestionBank(schemaVersion: 1, ladder: original.ladder,
            questions: original.questions.filter { $0.libraryCategory != .book1 || $0.level != 15 })
        var engine = try GameEngine(bank: bank)
        XCTAssertThrowsError(try engine.newGame(category: .book1, seed: 1))
        XCTAssertNil(engine.game)
    }
    func testStudyContinuesAfterWrongAnswersAndExhaustsBankBeforeRepeating() throws {
        let bank = try QuestionBank.bundled()
        var engine = try GameEngine(bank: bank)
        try engine.beginStudy(.book6, seed: 87)
        let count = bank.questions.filter { $0.libraryCategory == .book6 }.count
        var seen = Set<String>()
        for _ in 0..<count {
            let session = try XCTUnwrap(engine.study)
            XCTAssertEqual(session.question.libraryCategory, .book6)
            XCTAssertTrue(seen.insert(session.question.id).inserted)
            XCTAssertTrue(engine.answerStudy((session.question.correctIndex + 1) % 4, questionID: session.question.id))
            XCTAssertFalse(engine.answerStudy(session.question.correctIndex, questionID: session.question.id))
            XCTAssertTrue(try engine.nextStudyQuestion())
        }
        XCTAssertEqual(engine.study?.cycle, 1); XCTAssertEqual(engine.study?.index, count - 1)
        XCTAssertEqual(engine.study?.awaitingReshuffle, true)
        XCTAssertFalse(try engine.nextStudyQuestion())
        XCTAssertTrue(try engine.reshuffleStudy())
        XCTAssertEqual(engine.study?.cycle, 2); XCTAssertEqual(engine.study?.index, 0)
        XCTAssertEqual(engine.progress.study.answers, AnswerRecord(answered: count, correct: 0))
        XCTAssertEqual(engine.progress.practice, count)
        XCTAssertNil(engine.archive.statistics)
        XCTAssertTrue(engine.finishStudy()); XCTAssertFalse(engine.finishStudy())
        XCTAssertEqual(engine.progress.studySessionsCompleted, 1)
        try engine.beginStudy(.all, seed: 87)
        XCTAssertEqual(engine.study?.deck.count, 2000)
        XCTAssertEqual(engine.progress.studySessionsCompleted, 1)
        try engine.validateArchive()
    }
    func testStudyAndClassicRestoreSnapshotsWithFixedAnswerOrder() throws {
        let bank = try QuestionBank.bundled()
        var engine = try GameEngine(bank: bank)
        try engine.newGame(category: .book2, seed: 27)
        try engine.beginStudy(.series, seed: 28)
        let q = try XCTUnwrap(engine.study?.question)
        XCTAssertTrue(engine.answerStudy(q.correctIndex, questionID: q.id))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let persistence = GamePersistence(directory: folder)
        try persistence.save(engine.archive)
        let changedIDs = Set([q.id, engine.question!.id])
        let revisedQuestions = bank.questions.map { question -> Question in
            guard changedIDs.contains(question.id) else { return question }
            return Question(id: question.id, level: question.level, difficulty: question.difficulty,
                category: question.category, text: "Updated edition: " + question.text,
                answers: question.answers, correctIndex: question.correctIndex,
                explanation: "Updated explanation", source: question.source,
                sourceURL: question.sourceURL, factKey: question.factKey, libraryCategory: question.libraryCategory)
        }
        let revised = QuestionBank(schemaVersion: 1, ladder: bank.ladder, questions: revisedQuestions)
        var recovered = try GameEngine(bank: revised, archive: persistence.load())
        XCTAssertEqual(recovered.study, engine.study)
        XCTAssertEqual(recovered.question, engine.question)
        XCTAssertFalse(recovered.answerStudy(q.correctIndex, questionID: q.id))
        XCTAssertTrue(try recovered.nextStudyQuestion())
        XCTAssertNotEqual(recovered.study?.question.id, q.id)
        XCTAssertEqual(recovered.progress.classic.answers.answered, 0)
        XCTAssertEqual(recovered.progress.study.answers.correct, 1)
    }
    func testLegacyTotalsSurviveAndNewModesRemainSeparate() throws {
        let bank = try QuestionBank.bundled()
        var legacy = GameStatistics()
        legacy.record(question: bank.questions[0], correct: true)
        var archive = GameArchive(); archive.statistics = legacy; archive.highScore = 32000
        var engine = try GameEngine(bank: bank, archive: archive)
        try engine.beginStudy(.book1, seed: 20)
        XCTAssertTrue(engine.answerStudy(engine.study!.question.correctIndex, questionID: engine.study!.question.id))
        XCTAssertEqual(engine.progress.overall.answers, AnswerRecord(answered: 2, correct: 2))
        XCTAssertEqual(engine.progress.classic.answers, legacy.answers)
        XCTAssertTrue(engine.progress.classic.categories.isEmpty)
        XCTAssertEqual(engine.archive.statistics, legacy)
        XCTAssertEqual(engine.archive.highScore, 32000)
        try engine.validateArchive()
    }
    func testDailyStreaksMasteryAndIncorrectAnswers() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/London"))
        func day(_ day: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: 12))!
        }
        let q = try QuestionBank.bundled().questions[0]
        var p = PlayerProgress()
        for dayNumber in [28, 29, 29, 30] { p.record(q, correct: true, studying: true, at: day(dayNumber), calendar: calendar) }
        XCTAssertEqual(p.mastered, 1); XCTAssertEqual(p.overall.currentStreak, 4)
        XCTAssertEqual(p.overall.dailyStreak(at: day(31), calendar: calendar).current, 3)
        XCTAssertEqual(p.overall.dailyStreak(at: day(32), calendar: calendar).current, 0)
        XCTAssertEqual(p.overall.dailyStreak(at: day(32), calendar: calendar).longest, 3)
        p.record(q, correct: false, studying: false, at: day(32), calendar: calendar)
        XCTAssertEqual(p.mastered, 0); XCTAssertEqual(p.practice, 1)
        XCTAssertEqual(p.overall.currentStreak, 0); XCTAssertEqual(p.overall.bestStreak, 4)
        XCTAssertEqual(p.study.currentStreak, 4); XCTAssertEqual(p.classic.answers.correct, 0)
        XCTAssertTrue(p.isValid)
    }
    func testLegacyActiveQuestionIsFrozenThroughEditorialMigration() throws {
        let bank = try QuestionBank.bundled()
        var engine = try GameEngine(bank: bank)
        try engine.newGame(seed: 29)
        var old = engine.archive
        old.questionContentRevision = 2; old.game?.questionSnapshot = nil
        let original = try XCTUnwrap(QuestionBank.legacyQuestion(old.game!.questionID))
        let migrated = try old.migratingQuestionHistory(to: bank)
        XCTAssertEqual(migrated.questionContentRevision, 3)
        XCTAssertEqual(migrated.game?.questionSnapshot?.text, original.text)
        XCTAssertEqual(migrated.game?.answerOrder, old.game?.answerOrder)
        try GameEngine(bank: bank, archive: migrated).validateArchive()
    }
    func testClassicWinningStreakEndsOnRestartWithoutBankingPrize() throws {
        var engine = try GameEngine(bank: .bundled())
        for seed in 1...2 {
            try engine.newGame(category: .book3, seed: UInt64(seed))
            for _ in 1...15 { _ = try engine.answerAndAdvance(engine.question!.correctIndex, questionID: engine.question!.id) }
        }
        XCTAssertEqual(engine.archive.statistics?.currentWinningStreak, 2)
        try engine.newGame(category: .book3, seed: 3)
        try engine.newGame(category: .book3, seed: 4)
        XCTAssertEqual(engine.archive.statistics?.currentWinningStreak, 0)
        XCTAssertEqual(engine.archive.statistics?.longestWinningStreak, 2)
        XCTAssertEqual(engine.archive.statistics?.gamesFinished, 2)
    }
}
