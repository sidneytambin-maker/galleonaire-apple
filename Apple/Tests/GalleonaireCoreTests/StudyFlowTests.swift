import XCTest
@testable import GalleonaireCore

final class StudyFlowTests: XCTestCase {
    func testDeferredStudyAndInterleavedClassicPreserveChronologicalOverallStreaks() throws {
        let bank = try QuestionBank.bundled()
        var engine = try GameEngine(bank: bank)
        try engine.beginStudy(.book2, feedbackMode: .deferred, seed: 8)
        for _ in 0..<2 {
            let question = engine.study!.question
            XCTAssertTrue(engine.answerStudy(question.correctIndex, questionID: question.id))
            XCTAssertTrue(try engine.nextStudyQuestion())
        }
        try engine.newGame(seed: 9)
        let classic = engine.question!
        XCTAssertTrue(engine.answer((classic.correctIndex + 1) % 4))
        XCTAssertEqual(engine.progress.overall.answers, AnswerRecord(answered: 1, correct: 0))
        let data = try JSONEncoder().encode(engine.archive)
        engine = try GameEngine(bank: bank, archive: JSONDecoder().decode(GameArchive.self, from: data))
        let last = engine.study!.question
        XCTAssertTrue(engine.answerStudy(last.correctIndex, questionID: last.id))
        XCTAssertEqual(engine.progress.study.answers.answered, 0)
        XCTAssertTrue(engine.finishStudy())
        XCTAssertEqual(engine.progress.overall.answers, AnswerRecord(answered: 4, correct: 3))
        XCTAssertEqual(engine.progress.overall.currentStreak, 1)
        XCTAssertEqual(engine.progress.overall.bestStreak, 2)
        XCTAssertEqual(engine.progress.study.currentStreak, 3)
        XCTAssertEqual(engine.progress.classic.answers, AnswerRecord(answered: 1, correct: 0))
        try engine.validateArchive()
    }
    func testEveryScopeAndFeedbackModeSavesWithoutDuplicatesAndFinishesExactlyOnce() throws {
        let bank = try QuestionBank.bundled()
        for scope in StudyScope.allCases {
            for mode in StudyFeedbackMode.allCases {
                var engine = try GameEngine(bank: bank)
                try engine.beginStudy(scope, feedbackMode: mode, seed: 75)
                let count = bank.questions.filter { scope.category == nil || $0.libraryCategory == scope.category }.count
                XCTAssertEqual(engine.study?.deck.count, count)
                let first = try XCTUnwrap(engine.study?.question)
                XCTAssertTrue(engine.answerStudy(first.correctIndex, questionID: first.id))
                XCTAssertFalse(engine.answerStudy(first.correctIndex, questionID: first.id))
                XCTAssertEqual(engine.progress.study.answers.answered, mode == .immediate ? 1 : 0)
                XCTAssertEqual(engine.progress.overall.bestStreak, mode == .immediate ? 1 : 0)
                let saved = try JSONEncoder().encode(engine.archive)
                engine = try GameEngine(bank: bank, archive: JSONDecoder().decode(GameArchive.self, from: saved))
                XCTAssertEqual(engine.study?.feedbackMode, mode)
                XCTAssertFalse(engine.answerStudy(first.correctIndex, questionID: first.id))
                XCTAssertTrue(try engine.nextStudyQuestion())
                let second = try XCTUnwrap(engine.study?.question)
                XCTAssertNotEqual(first.id, second.id)
                XCTAssertFalse(engine.answerStudy(first.correctIndex, questionID: first.id))
                XCTAssertTrue(engine.answerStudy((second.correctIndex + 1) % 4, questionID: second.id))
                XCTAssertEqual(engine.study?.details?.history.count, 2)
                if mode == .deferred {
                    XCTAssertEqual(engine.study?.feedbackText, "Answer recorded.")
                    XCTAssertEqual(engine.progress, PlayerProgress())
                    XCTAssertTrue((engine.archive.studyResults ?? []).isEmpty)
                } else {
                    XCTAssertTrue(engine.study!.feedbackText.contains(second.source))
                    XCTAssertTrue(engine.study!.feedbackText.contains(second.explanation))
                    XCTAssertTrue(engine.study!.feedbackText.contains(second.answers[second.correctIndex]))
                }
                XCTAssertTrue(engine.finishStudy()); XCTAssertFalse(engine.finishStudy())
                XCTAssertEqual(engine.progress.study.answers, AnswerRecord(answered: 2, correct: 1))
                XCTAssertEqual(engine.progress.studySessionsCompleted, 1)
                let result = try XCTUnwrap(engine.archive.studyResults?.last)
                XCTAssertNil(result.details.deferredProgress)
                XCTAssertEqual(result.uniqueAttempted, 2)
                XCTAssertEqual(result.details.bankCount, count)
                XCTAssertEqual(result.details.bestStreak, 1)
                XCTAssertEqual(result.missed.count, 1)
                XCTAssertEqual(result.missed.first?.question, second)
                XCTAssertEqual(engine.progress.classic.answers.answered, 0)
                try engine.validateArchive()
            }
        }
    }

    func testAllBanksExhaustBeforeExplicitReshuffleInBothModes() throws {
        let bank = try QuestionBank.bundled()
        for scope in StudyScope.allCases {
            for mode in StudyFeedbackMode.allCases {
                var engine = try GameEngine(bank: bank)
                try engine.beginStudy(scope, feedbackMode: mode, seed: 92)
                let count = engine.study!.deck.count
                var seen = Set<String>()
                for index in 0..<count {
                    let session = engine.study!
                    XCTAssertTrue(seen.insert(session.question.id).inserted)
                    XCTAssertFalse(session.awaitingReshuffle)
                    XCTAssertTrue(engine.answerStudy(session.question.correctIndex, questionID: session.question.id))
                    XCTAssertTrue(try engine.nextStudyQuestion())
                    XCTAssertEqual(engine.study?.cycle, 1)
                    XCTAssertEqual(engine.study?.awaitingReshuffle, index == count - 1)
                }
                XCTAssertEqual(seen.count, count)
                let exhausted = engine.study!
                XCTAssertFalse(try engine.nextStudyQuestion())
                XCTAssertEqual(exhausted, engine.study)
                XCTAssertTrue(try engine.reshuffleStudy())
                XCTAssertFalse(try engine.reshuffleStudy())
                XCTAssertEqual(engine.study?.cycle, 2)
                XCTAssertNotEqual(engine.study?.question.id, exhausted.question.id)
                XCTAssertEqual(Set(engine.study!.deck), seen)
                XCTAssertEqual(engine.study?.uniqueAttempted, count)
                XCTAssertTrue(engine.finishStudy())
                XCTAssertEqual(engine.progress.study.answers, AnswerRecord(answered: count, correct: count))
                try engine.validateArchive()
            }
        }
    }

    func testBuild68SessionMigrationRetainsSelectionAndPreviouslyCreditedStatistics() throws {
        let bank = try QuestionBank.bundled()
        var engine = try GameEngine(bank: bank)
        try engine.beginStudy(.book6, seed: 44)
        let first = engine.study!.question
        XCTAssertTrue(engine.answerStudy(first.correctIndex, questionID: first.id))
        var legacy = engine.archive
        legacy.study?.details = nil; legacy.studyResults = nil
        let data = try JSONEncoder().encode(legacy)
        var migrated = try GameEngine(bank: bank, archive: JSONDecoder().decode(GameArchive.self, from: data))
        XCTAssertEqual(migrated.study?.selectedAnswer, first.correctIndex)
        XCTAssertEqual(migrated.study?.feedbackMode, .immediate)
        XCTAssertTrue(try migrated.nextStudyQuestion())
        XCTAssertTrue(migrated.finishStudy())
        XCTAssertEqual(migrated.progress.study.answers, AnswerRecord(answered: 1, correct: 1))
        XCTAssertEqual(migrated.archive.studyResults?.last?.answers.correct, 1)
        try migrated.validateArchive()
    }

    func testFreshStudyRetainsDeferredResultAndDirectClassicClearsCategoryRestriction() throws {
        let bank = try QuestionBank.bundled()
        var engine = try GameEngine(bank: bank)
        try engine.newGame(category: .book6, seed: 1)
        try engine.newGame(category: nil, seed: 2)
        XCTAssertNil(engine.game?.libraryCategory)
        try engine.beginStudy(.book3, feedbackMode: .deferred, seed: 3)
        let old = engine.study!
        XCTAssertTrue(engine.answerStudy(old.question.correctIndex, questionID: old.question.id))
        try engine.beginStudy(.movies, feedbackMode: .immediate, seed: 4)
        XCTAssertEqual(engine.archive.studyResults?.last?.id, old.id)
        XCTAssertEqual(engine.progress.study.answers.correct, 1)
        XCTAssertEqual(engine.study?.answers.answered, 0)
        try engine.validateArchive()
    }
}
