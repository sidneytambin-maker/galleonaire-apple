import XCTest
@testable import GalleonaireCore

final class StudyPresentationTests: XCTestCase {
    private func playback(_ effects: [StudyPresentationEffect]) throws -> StudyPlayback {
        try XCTUnwrap(effects.compactMap { if case .play(let token) = $0 { return token }; return nil }.first)
    }
    func testCancelledFeedbackRecoversWithoutManualNextAndRejectsEveryStaleCallback() throws {
        var engine = try GameEngine(bank: .bundled())
        try engine.beginStudy(.all, seed: 73)
        var flow = StudyPresentation()
        let position = StudyPosition(engine.study!)
        XCTAssertEqual(flow.synchronize(engine.study, active: true, spoken: true), [.stop, .focusQuestion(position)])
        XCTAssertTrue(flow.synchronize(engine.study, active: true, spoken: true).isEmpty)
        XCTAssertTrue(engine.answerStudy(0, expected: position))
        let first = try playback(flow.synchronize(engine.study, active: true, spoken: true))
        let retry = try playback(flow.interrupted(first))
        XCTAssertNotEqual(first, retry)
        XCTAssertEqual(flow.phase, .feedback)
        XCTAssertTrue(flow.completed(first).isEmpty)
        XCTAssertTrue(flow.interrupted(first).isEmpty)
        XCTAssertEqual(flow.completed(retry), [.stop, .advance(position)])
        XCTAssertTrue(flow.completed(retry).isEmpty)
        XCTAssertTrue(flow.synchronize(engine.study, active: true, spoken: true).isEmpty)
        XCTAssertTrue(try engine.nextStudyQuestion(expected: position))
        let next = StudyPosition(engine.study!)
        XCTAssertEqual(flow.synchronize(engine.study, active: true, spoken: true), [.stop, .focusQuestion(next)])
        XCTAssertTrue(engine.answerStudy(0, expected: next))
        XCTAssertFalse(try engine.nextStudyQuestion(expected: position), "Old callbacks cannot consume a newly answered question")
        XCTAssertEqual(engine.study?.index, 1)
    }
    func testBackgroundExitAndVoiceOverChangesInvalidateSpeechAndVisualClocks() throws {
        var engine = try GameEngine(bank: .bundled())
        try engine.beginStudy(.movies, feedbackMode: .deferred, seed: 2)
        let position = StudyPosition(engine.study!)
        XCTAssertTrue(engine.answerStudy(0, expected: position))
        var flow = StudyPresentation()
        let visual = try playback(flow.synchronize(engine.study, active: true, spoken: false))
        let spoken = try playback(flow.synchronize(engine.study, active: true, spoken: true))
        XCTAssertTrue(flow.completed(visual).isEmpty)
        XCTAssertEqual(flow.synchronize(engine.study, active: false, spoken: true), [.stop])
        XCTAssertTrue(flow.completed(spoken).isEmpty)
        XCTAssertTrue(flow.interrupted(spoken).isEmpty)
        let restored = try playback(flow.synchronize(engine.study, active: true, spoken: true))
        _ = flow.exit()
        XCTAssertTrue(flow.completed(restored).isEmpty)
        XCTAssertTrue(flow.interrupted(restored).isEmpty)
        let reopened = try playback(flow.synchronize(engine.study, active: true, spoken: false))
        XCTAssertNotEqual(restored, reopened)
        XCTAssertEqual(flow.completed(reopened), [.stop, .advance(position)])
    }
    func testSustainedAlternatingAnswersAllBanksBothModesWithRestoreInterruptionsAndExactlyOneFocus() throws {
        let bank = try QuestionBank.bundled()
        for scope in StudyScope.allCases {
            for mode in StudyFeedbackMode.allCases {
                var engine = try GameEngine(bank: bank)
                try engine.beginStudy(scope, feedbackMode: mode, seed: 74)
                var flow = StudyPresentation()
                var stale: StudyPlayback?
                for index in 0..<24 {
                    let session = engine.study!, position = StudyPosition(session)
                    XCTAssertEqual(session.index, index)
                    XCTAssertEqual(flow.synchronize(session, active: true, spoken: true), [.stop, .focusQuestion(position)])
                    XCTAssertTrue(flow.synchronize(session, active: true, spoken: true).isEmpty)
                    let answer = (session.question.correctIndex + (index % 2)) % 4
                    XCTAssertTrue(engine.answerStudy(answer, expected: position))
                    XCTAssertFalse(engine.answerStudy(answer, expected: position))
                    var token = try playback(flow.synchronize(engine.study, active: true, spoken: true))
                    if let stale { XCTAssertTrue(flow.completed(stale).isEmpty); XCTAssertTrue(flow.interrupted(stale).isEmpty) }
                    if index % 3 == 0 { token = try playback(flow.interrupted(token)) }
                    if index % 5 == 0 {
                        _ = flow.exit()
                        XCTAssertTrue(flow.completed(token).isEmpty)
                        let saved = try JSONEncoder().encode(engine.archive)
                        engine = try GameEngine(bank: bank, archive: JSONDecoder().decode(GameArchive.self, from: saved))
                        token = try playback(flow.synchronize(engine.study, active: true, spoken: true))
                    }
                    if mode == .deferred {
                        XCTAssertEqual(engine.study?.feedbackText, "Answer recorded.")
                        XCTAssertEqual(engine.progress, PlayerProgress())
                    }
                    XCTAssertEqual(flow.completed(token), [.stop, .advance(position)])
                    XCTAssertTrue(try engine.nextStudyQuestion(expected: position))
                    XCTAssertFalse(try engine.nextStudyQuestion(expected: position))
                    stale = token
                }
                XCTAssertTrue(engine.finishStudy())
                XCTAssertFalse(engine.finishStudy())
                XCTAssertEqual(engine.progress.study.answers, AnswerRecord(answered: 24, correct: 12))
                try engine.validateArchive()
            }
        }
    }
    func testExhaustionAndReshuffleCannotAcceptOldAnswersOrPlayback() throws {
        var engine = try GameEngine(bank: .bundled())
        try engine.beginStudy(.book3, seed: 75)
        let first = StudyPosition(engine.study!)
        while engine.study!.index < engine.study!.deck.count - 1 {
            _ = engine.answerStudy(0, expected: StudyPosition(engine.study!))
            _ = try engine.nextStudyQuestion()
        }
        let final = StudyPosition(engine.study!)
        XCTAssertTrue(engine.answerStudy(0, expected: final))
        var flow = StudyPresentation()
        let token = try playback(flow.synchronize(engine.study, active: true, spoken: true))
        XCTAssertEqual(flow.completed(token), [.stop, .advance(final)])
        XCTAssertTrue(try engine.nextStudyQuestion(expected: final))
        XCTAssertEqual(flow.synchronize(engine.study, active: true, spoken: true), [.stop, .focusExhaustion(final)])
        XCTAssertTrue(flow.synchronize(engine.study, active: true, spoken: true).isEmpty)
        XCTAssertTrue(try engine.reshuffleStudy())
        XCTAssertFalse(engine.answerStudy(0, expected: first))
        XCTAssertFalse(engine.answerStudy(0, expected: final))
        XCTAssertTrue(flow.completed(token).isEmpty)
        XCTAssertEqual(flow.synchronize(engine.study, active: true, spoken: true), [.stop, .focusQuestion(StudyPosition(engine.study!))])
    }
}
