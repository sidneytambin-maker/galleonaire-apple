import XCTest
import GalleonaireCore

final class GalleonaireWatchUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset-test-game"]
        if self.name.contains("testLibraryStudyResumeAndFinish") { app.launchArguments += ["--study-speech-driver"] }
        app.launch()
    }
    func testLibraryStudyResumeAndFinish() throws {
        tap(app.buttons["newGame"])
        capture("library-category-cards")
        tap(element("category-book1")); tap(element("chooseStudy"))
        XCTAssertTrue(element("studySpoilerNotice").exists)
        tap(element("beginStudy"))
        XCTAssertTrue(element("studyQuestion").waitForExistence(timeout: 5))
        let bank = try QuestionBank.bundled()
        let first = element("studyQuestion").label
        let question = try XCTUnwrap(bank.questions.first { first.hasSuffix($0.text) })
        XCTAssertEqual(question.libraryCategory, .book1)
        let wrong = try XCTUnwrap((0..<4).first { index in
            app.buttons["studyAnswer\(index)"].label != question.answers[question.correctIndex]
        })
        tap(element("studyAnswer\(wrong)"))
        XCTAssertTrue(element("studyFeedback").waitForExistence(timeout: 5))
        XCTAssertTrue(element("studyFeedback").label.contains(question.answers[question.correctIndex]))
        capture("study-answer-feedback")
        let advanced = NSPredicate { [unowned self] _, _ in
            let next = self.element("studyQuestion")
            return next.exists && next.label != first && self.element("studyAnswer0").exists
        }
        expectation(for: advanced, evaluatedWith: nil)
        waitForExpectations(timeout: 60)
        let second = element("studyQuestion").label
        XCTAssertNotEqual(first, second)
        let answers = (0..<4).map { app.buttons["studyAnswer\($0)"].label }
        tap(element("closeLibrary"))
        app.terminate(); app.launchArguments = ["--ui-testing", "--study-speech-driver"]; app.launch()
        tap(element("resumeStudy"))
        XCTAssertEqual(element("studyQuestion").label, second)
        XCTAssertEqual((0..<4).map { app.buttons["studyAnswer\($0)"].label }, answers)
        let next = try XCTUnwrap(bank.questions.first { second.hasSuffix($0.text) })
        let correct = try XCTUnwrap((0..<4).first { answers[$0] == next.answers[next.correctIndex] })
        tap(element("studyAnswer\(correct)"))
        XCTAssertTrue(element("studyFeedback").label.contains("Correct."))
        tap(element("finishStudy"))
        XCTAssertTrue(element("studyResult").waitForExistence(timeout: 5))
        XCTAssertTrue(element("studyResult").label.contains("1 correct. 1 incorrect. 50 percent accuracy."))
        tap(app.buttons["Done"])
        tap(app.buttons["tab-statistics"])
        reveal(element("overallAccuracy"))
        XCTAssertTrue(element("overallAccuracy").label.contains("1 correct out of 2 answered"))
        capture("library-study-statistics")
    }
    func testPremiumStudyDeferredResumeAndExhaustion() throws {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-test-game", "--study-fixture-deferred"]
        app.launch()
        XCTAssertEqual(element("gameHeading").label, "Galleonaire. Master the magic. Make your mark.")
        XCTAssertEqual(element("directClassic").label, "Classic Galleonaire")
        XCTAssertEqual(element("newGame").label, "Book and Film Quizzes")
        XCTAssertEqual(element("examMode").label, "Wizarding Exams")
        tap(element("resumeStudy"))
        let bank = try QuestionBank.bundled()
        let first = element("studyQuestion").label
        let q = try XCTUnwrap(bank.questions.first { first.hasSuffix($0.text) })
        let correct = try XCTUnwrap((0..<4).first { app.buttons["studyAnswer\($0)"].label == q.answers[q.correctIndex] })
        tap(element("studyAnswer\(correct)"))
        let nextReady = NSPredicate { [unowned self] _, _ in
            self.element("studyAnswer0").exists && self.element("studyQuestion").label != first
        }
        expectation(for: nextReady, evaluatedWith: nil)
        waitForExpectations(timeout: 60)
        XCTAssertFalse(element("studyFeedback").exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "percent accuracy")).firstMatch.exists)
        let saved = element("studyQuestion").label
        capture("study-deferred-neutral-progress")
        tap(element("closeStudy"))
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        tap(element("resumeStudy"))
        XCTAssertEqual(element("studyQuestion").label, saved)
        tap(element("finishStudy"))
        XCTAssertTrue(element("studyResult").label.contains("1 correct. 0 incorrect. 100 percent accuracy."))
        XCTAssertTrue(element("studyResult").label.contains("Unique questions attempted: 1 of \(bank.questions.count.formatted())"))
        capture("study-deferred-finished-results")

        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-test-game", "--study-fixture-last"]
        app.launch(); tap(element("resumeStudy"))
        let last = element("studyQuestion").label
        let lastQuestion = try XCTUnwrap(bank.questions.first { last.hasSuffix($0.text) })
        let lastAnswer = try XCTUnwrap((0..<4).first { app.buttons["studyAnswer\($0)"].label == lastQuestion.answers[lastQuestion.correctIndex] })
        tap(element("studyAnswer\(lastAnswer)"))
        XCTAssertTrue(element("reshuffleStudy").waitForExistence(timeout: 60))
        XCTAssertFalse(element("studyAnswer0").exists)
        capture("study-explicit-bank-exhaustion")
        tap(element("reshuffleStudy"))
        XCTAssertTrue(element("studyAnswer0").waitForExistence(timeout: 5))
        XCTAssertNotEqual(element("studyQuestion").label, last)
        XCTAssertTrue(element("studyQuestion").label.hasPrefix("Question 1 of \(bank.questions.filter { $0.libraryCategory == .book6 }.count)."))
        tap(element("finishStudy"))
        XCTAssertTrue(element("studyResult").label.contains("\(bank.questions.filter { $0.libraryCategory == .book6 }.count) correct. 0 incorrect."))
    }

    private func startClassic() {
        tap(element("directClassic"))
    }
    func testAStudySpeechSettingsAndRecovery() throws {
        // This exercises real AVSpeechSynthesizer callbacks, NOT physical VoiceOver.
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-test-game", "--study-speech-driver"]
        app.launch()
        let bank = try QuestionBank.bundled()
        let runs: [(String, Bool, Int)] = [("book3", false, 6), ("all", true, 4), ("movies", false, 2), ("series", true, 2)]
        for (scope, deferred, count) in runs {
            tap(app.buttons["tab-settings"])
            let preference = element(deferred ? "studyFeedback-deferred" : "studyFeedback-immediate")
            tap(preference)
            XCTAssertTrue(preference.isSelected)
            app.terminate(); app.launchArguments = ["--ui-testing", "--study-speech-driver"]; app.launch()
            tap(app.buttons["tab-settings"])
            let restoredPreference = app.buttons[deferred ? "studyFeedback-deferred" : "studyFeedback-immediate"]
            XCTAssertTrue(reveal(restoredPreference))
            XCTAssertTrue(restoredPreference.isSelected, "Global preference must persist through restart")
            tap(app.buttons["tab-game"])
            tap(element("newGame")); tap(element(scope == "all" ? "studyAll" : "category-" + scope)); tap(element("chooseStudy")); tap(element("beginStudy"))
            XCTAssertTrue(element("studyQuestion").waitForExistence(timeout: 10))
            recordStudyControls("question-" + scope)
            var seen = Set<String>()
            for index in 0..<count {
                let heading = element("studyQuestion").label
                XCTAssertTrue(heading.hasPrefix("Question \(index + 1) of "))
                XCTAssertTrue(seen.insert(heading).inserted)
                let question = try XCTUnwrap(bank.questions.first { heading.hasSuffix($0.text) })
                let wantCorrect = index % 2 == 0
                let answer = try XCTUnwrap((0..<4).first { candidate in
                    (app.buttons["studyAnswer\(candidate)"].label == question.answers[question.correctIndex]) == wantCorrect
                })
                if index == 0 {
                    reveal(element("studyAnswer\(answer)")); element("studyAnswer\(answer)").doubleTap()
                } else { tap(element("studyAnswer\(answer)")) }
                // Every transition is automatic. There is no Next fallback in this test.
                XCTAssertFalse(app.buttons["Next Question"].exists)
                if index == 0 {
                    capture("study-repair-" + scope + (deferred ? "-neutral" : "-feedback"))
                    recordStudyControls("feedback-" + scope)
                    if element("studyFeedback").exists && deferred { XCTAssertEqual(element("studyFeedback").label, "Answer recorded.") }
                }
                if index == 2 {
                    // Exit during feedback, then resume the same saved session.
                    tap(element("closeLibrary"))
                    app.terminate(); app.launchArguments = ["--ui-testing", "--study-speech-driver"]; app.launch()
                    tap(element("resumeStudy"))
                }
                let next = NSPredicate { [unowned self] _, _ in
                    self.element("studyQuestion").label.hasPrefix("Question \(index + 2) of ") && !self.element("studyFeedback").exists
                }
                expectation(for: next, evaluatedWith: nil)
                waitForExpectations(timeout: 90)
                XCTAssertTrue(element("studyProgress").label.hasPrefix("\(index + 1) answered"), "Answer and statistics must be recorded exactly once")
                if deferred {
                    XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "percent accuracy")).firstMatch.exists)
                    XCTAssertFalse(app.staticTexts["Correct"].exists)
                    XCTAssertFalse(app.staticTexts["Incorrect"].exists)
                }
            }
            tap(element("finishStudy"))
            XCTAssertTrue(element("studyResult").waitForExistence(timeout: 10))
            XCTAssertTrue(element("studyResult").label.contains("\(count / 2) correct. \(count / 2) incorrect. 50 percent accuracy."))
            capture("study-repair-" + scope + "-results")
            tap(element("studyMissedReview"))
            XCTAssertEqual(element("studyMissedReview").value as? String, "Expanded", "Review must expand from one activation")
            let filter = app.switches["studyReviewFilter"]
            reveal(filter)
            XCTAssertTrue(filter.exists)
            let control = filter.switches.firstMatch
            tap(control.exists ? control : filter)
            XCTAssertEqual(filter.value as? String, "1")
            XCTAssertEqual(app.buttons.matching(identifier: "studyMissedReview").count, 1)
            tap(app.buttons["Done"])
            // Fresh Library route returns to its category menu; resumed route closes.
            if element("closeLibrary").exists { tap(element("closeLibrary")) }
        }
    }

    private func recordStudyControls(_ state: String) {
        for index in 0..<4 { XCTAssertEqual(app.buttons.matching(identifier: "studyAnswer\(index)").count, 1) }
        XCTAssertEqual(app.buttons.matching(identifier: "finishStudy").count, 1)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Save and Close")).count, 1)
        XCTAssertFalse(element("studyPause").exists)
        XCTAssertFalse(app.buttons["Next Question"].exists)
        XCTAssertFalse(app.buttons["Continue"].exists)
        let attachment = XCTAttachment(string: app.debugDescription)
        attachment.name = "study-control-inventory-" + state
        attachment.lifetime = .keepAlways; add(attachment)
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    @discardableResult private func reveal(_ element: XCUIElement) -> Bool {
        _ = element.waitForExistence(timeout: 2)
        if element.exists, element.isHittable,
           element.identifier.hasPrefix("tab-") || ["Save and Close", "Finish", "Save and resume later", "Close Book and Film Quizzes", "Close", "Done"].contains(element.label) { return true }
        // The key window can be only the scroll indicator. Keep drags above the fixed tabs.
        let window = app.windows.allElementsBoundByIndex.max {
            $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height
        }!
        for attempt in 0..<25 {
            let navigation = app.navigationBars.firstMatch
            let top = navigation.exists ? navigation.frame.maxY : window.frame.minY + 40
            let tab = app.buttons["tab-game"]
            // A native last row can end exactly at the tab boundary and cannot scroll farther.
            let finish = app.buttons["finishStudy"]
            let done = app.buttons["Done"]
            let bottom = finish.exists && finish.isHittable ? finish.frame.minY - 4
                : done.exists && done.isHittable ? done.frame.minY - 4
                : tab.exists && tab.isHittable ? tab.frame.minY : window.frame.maxY - 12
            let fitsViewport = element.exists && element.frame.height <= bottom - top
            let visible = element.exists && (fitsViewport
                ? element.frame.minY >= top && element.frame.maxY <= bottom
                : element.frame.midY >= top && element.frame.midY <= bottom)
            if element.exists, element.isHittable, visible {
                return true
            }
            let upward = element.exists && (fitsViewport ? element.frame.minY < top : element.frame.midY < top)
            print("Watch scroll \(attempt): target \(element.exists ? element.frame.debugDescription : "not yet materialized")")
            // watchOS sliders capture drags across their row, including the side gutter.
            // Begin outside their vertical touch area so this gesture scrolls the list.
            let sliderFrames = app.sliders.allElementsBoundByIndex.filter(\.exists).map { $0.frame.insetBy(dx: 0, dy: -12) }
            let candidates = stride(from: upward ? top + 14 : bottom - 8,
                                    through: upward ? bottom - 8 : top + 14,
                                    by: upward ? 8.0 : -8.0)
            guard let startY = candidates.first(where: { y in !sliderFrames.contains { y >= $0.minY && y <= $0.maxY } }) else {
                XCTFail("No scroll gesture area outside the visible sliders")
                return false
            }
            let limitY = upward ? bottom - 4 : top + 4
            let distance = element.exists ? min(abs(limitY - startY), max(24, abs(element.frame.midY - (top + bottom) / 2) + 10)) : abs(limitY - startY)
            let start = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: window.frame.width / 2, dy: startY - window.frame.minY))
            let end = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: window.frame.width / 2, dy: startY + (upward ? distance : -distance) - window.frame.minY))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: XCUIGestureVelocity(120), thenHoldForDuration: 0.3)
        }
        XCTFail("Watch control is not reachable: \(element)\n\(app.debugDescription)")
        return false
    }
    private func tap(_ element: XCUIElement) { if reveal(element) { element.tap() } }
    override func tearDownWithError() throws {
        capture("watch-final-state")
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "watch-accessibility-tree"; tree.lifetime = .keepAlways; add(tree)
    }
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testSupportedModelClassicExamAndStatisticsSmoke() {
        startClassic()
        XCTAssertTrue(element("questionText").exists)
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-test-game", "--exam-fixture-ready", "--legacy-statistics"]
        app.launch()
        tap(element("resumeExam"))
        XCTAssertTrue(element("examQuestion").label.hasPrefix("Question 20 of 20"))
        tap(element("examAnswer0")); tap(element("submitExam")); tap(app.buttons["Submit Saved Answers"])
        XCTAssertTrue(element("examResult").waitForExistence(timeout: 5))
        XCTAssertTrue(element("examResult").label.contains("Outstanding. Pass"))
        capture("model-watch-exam-result")
        // watchOS 27 exposes its toolbar wrapper and the contained button in XCTest.
        // Count actionable leaves, so a native wrapper is not mistaken for a second control.
        let closeControls = app.buttons.matching(identifier: "closeExam").allElementsBoundByIndex.filter {
            $0.descendants(matching: .button).matching(identifier: "closeExam").count == 0
        }
        XCTAssertEqual(closeControls.count, 1)
        XCTAssertEqual(closeControls.first?.label, "Close")
        tap(element("closeExam")); tap(app.buttons["tab-statistics"])
        XCTAssertTrue(reveal(element("answerAccuracy")))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "answerAccuracy").count, 1)
        XCTAssertTrue(element("answerAccuracy").label.contains("73 correct out of 100 answered"))
        capture("model-watch-statistics")
    }
    func testExamEntryNeutralAnswersSubmissionAndReview() {
        tap(element("examMode")); tap(element("qualification-owl")); tap(element("subject-characters")); tap(element("beginExam"))
        XCTAssertTrue(element("examQuestion").waitForExistence(timeout: 5))
        let first = element("examQuestion").label
        tap(element("examAnswer0"))
        XCTAssertEqual(element("examAnswer0").value as? String, "Recorded answer")
        XCTAssertEqual(element("examAnswer0").elementType, .button)
        XCTAssertFalse(app.staticTexts["Correct. 1 mark."].exists)
        capture("watch-exam-neutral-answer")
        reveal(element("examNext"))
        XCTAssertEqual(element("examNext").label, "Next Question")
        tap(element("examNext")); XCTAssertNotEqual(first, element("examQuestion").label)
        reveal(element("examNext"))
        XCTAssertEqual(element("examNext").label, "Next Question")
        XCTAssertFalse(app.buttons["Skip Question"].exists)
        tap(app.buttons["Previous Question"]); XCTAssertEqual(first, element("examQuestion").label)
        tap(element("submitExam"))
        tap(app.buttons["Return to Paper"])
        tap(element("submitExam")); tap(app.buttons["Submit Saved Answers"])
        XCTAssertTrue(element("examResult").waitForExistence(timeout: 5))
        XCTAssertTrue(element("examResult").label.contains("Troll. Fail"))
        capture("watch-exam-result")
        tap(element("examAnswerReview"))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Answer review.")).firstMatch.waitForExistence(timeout: 5))
        capture("watch-exam-answer-review")
    }
    func testExamResumeAndLegacyStatistics() {
        app.terminate(); app.launchArguments = ["--ui-testing", "--reset-test-game", "--exam-fixture-ready", "--legacy-statistics"]; app.launch()
        tap(element("resumeExam"))
        XCTAssertTrue(element("examQuestion").label.hasPrefix("Question 20 of 20"))
        tap(element("examAnswer0")); tap(element("submitExam")); tap(app.buttons["Submit Saved Answers"])
        XCTAssertTrue(element("examResult").waitForExistence(timeout: 5))
        XCTAssertTrue(element("examResult").label.contains("Outstanding. Pass"))
        capture("watch-resumed-exam-result")
        tap(element("closeExam")); tap(app.buttons["tab-statistics"])
        XCTAssertTrue(reveal(element("answerAccuracy")))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "answerAccuracy").count, 1)
        XCTAssertTrue(element("answerAccuracy").label.contains("73 correct out of 100 answered"))
        capture("watch-statistics-legacy")
        tap(element("topicRecords")); tap(element("earlierTopics"))
        XCTAssertTrue(reveal(element("earlierTopic-Story Details")))
        XCTAssertTrue(element("earlierTopic-Story Details").label.contains("41 correct out of 60 answered"))
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        tap(app.buttons["tab-statistics"]); tap(element("examResults-transformations"))
        capture("watch-exam-attempt-history")
    }
    func testNEWTNextNavigationAndSavedAnswer() {
        tap(element("examMode")); tap(element("qualification-newt"))
        tap(element("subject-characters")); tap(element("beginExam"))
        XCTAssertTrue(element("examQuestion").waitForExistence(timeout: 5))
        XCTAssertTrue(element("examQuestion").label.hasPrefix("Question 1 of 50"))
        reveal(element("examNext"))
        XCTAssertEqual(element("examNext").label, "Next Question")
        tap(element("examNext"))
        XCTAssertTrue(element("examQuestion").label.hasPrefix("Question 2 of 50"))
        tap(element("examAnswer1"))
        reveal(element("examNext"))
        XCTAssertEqual(element("examNext").label, "Next Question")
        tap(element("examNext"))
        XCTAssertTrue(element("examQuestion").label.hasPrefix("Question 3 of 50"))
        XCTAssertFalse(app.buttons["Skip Question"].exists)
        tap(app.buttons["Previous Question"])
        reveal(element("examAnswer1"))
        XCTAssertEqual(element("examAnswer1").value as? String, "Recorded answer")
        XCTAssertEqual(element("examAnswer1").elementType, .button)
        tap(element("closeExam"))
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        tap(element("resumeExam"))
        XCTAssertTrue(element("examQuestion").label.hasPrefix("Question 2 of 50"))
        reveal(element("examAnswer1"))
        XCTAssertEqual(element("examAnswer1").value as? String, "Recorded answer")
        XCTAssertEqual(element("examAnswer1").elementType, .button)
    }
    func testExpiredExamIsScoredOnEntry() {
        app.terminate(); app.launchArguments = ["--ui-testing", "--reset-test-game", "--exam-fixture-expired"]; app.launch()
        tap(element("examMode"))
        XCTAssertTrue(element("examResult").waitForExistence(timeout: 5))
        XCTAssertTrue(element("examResult").label.contains("19 out of 50, 38 percent. Dreadful. Fail"))
        XCTAssertFalse(element("examAnswer0").exists)
        capture("watch-expired-exam")
        tap(element("anotherExam")); tap(element("qualification-newt")); tap(element("subject-characters"))
        XCTAssertTrue(reveal(element("examTiming")))
    }
    private func answerButton(_ question: Question, correct: Bool = true) -> XCUIElement {
        let text = question.answers[correct ? question.correctIndex : (question.correctIndex + 1) % 4]
        return app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label ENDSWITH %@", "answer", text)).firstMatch
    }
    private func question() throws -> Question {
        let text = element("questionText").label
        return try XCTUnwrap(QuestionBank.bundled().questions.first { text.hasSuffix($0.text) })
    }
    func testWatchPrizeLadderHasClearProgressLabels() throws {
        startClassic()
        tap(app.buttons["Prize Ladder"])
        for level in [1, 5, 10, 15] {
            let rung = element("ladder-level-\(level)")
            XCTAssertTrue(reveal(rung))
            XCTAssertTrue(rung.label.hasPrefix("\(level) of 15."))
        }
        capture("watch-prize-ladder-million")
    }
    func testWatchPrivacyPolicyIsReadableAndDismissible() {
        tap(app.buttons["tab-settings"])
        tap(app.buttons["privacyPolicy"])
        XCTAssertTrue(element("privacyDataSummary").waitForExistence(timeout: 5))
        XCTAssertTrue(element("privacyDataSummary").label.contains("does not send your gameplay records"))
        capture("watch-privacy-policy")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["privacyPolicy"].waitForExistence(timeout: 5))
        XCTAssertFalse(element("privacyDataSummary").exists)
    }
    func testIndependentWatchGameAdvancesCorrectAnswersImmediately() throws {
        let ready = expectation(for: NSPredicate(format: "exists == true AND hittable == true AND enabled == true"), evaluatedWith: app.buttons["newGame"])
        wait(for: [ready], timeout: 15)
        capture("watch-home")
        XCTAssertTrue(app.buttons["newGame"].isHittable)
        XCTAssertLessThanOrEqual(app.buttons["newGame"].frame.maxY, app.buttons["tab-game"].frame.minY)
        XCTAssertEqual(element("gameHeading").label, "Galleonaire. Master the magic. Make your mark.")
        startClassic()
        XCTAssertTrue(element("questionText").waitForExistence(timeout: 5))
        capture("watch-question")
        let q = try question()
        XCTAssertTrue(reveal(answerButton(q)))
        capture("watch-answer-choices")
        tap(answerButton(q))
        XCTAssertTrue(element("previousAnswer").label.contains("Correct!"))
        XCTAssertTrue(element("previousAnswer").label.contains(q.explanation))
        XCTAssertTrue(element("questionText").label.contains("Question 2 of 15."))
        XCTAssertFalse(app.buttons["nextQuestion"].exists)
        XCTAssertFalse(element("gameResult").exists)
        capture("watch-automatic-next-question")
    }
    func testWatchWrongAnswerEndsGameWithReachedPrize() throws {
        startClassic()
        let q = try question()
        tap(answerButton(q, correct: false))
        XCTAssertTrue(element("gameResult").waitForExistence(timeout: 5))
        XCTAssertTrue(element("gameResult").label.contains("Correct answer:"))
        XCTAssertTrue(element("gameResult").label.contains("You reached question 1 of 15"))
        XCTAssertTrue(element("gameResult").label.contains("You leave with 0 galleons"))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertFalse(app.buttons["lockAnswer"].exists)
        XCTAssertFalse(app.buttons["answer0"].exists)
        capture("watch-answer-result")
    }
    func testWatchMillionPrizeAndReturnToMenu() throws {
        startClassic()
        for level in 1...15 {
            XCTAssertTrue(element("questionText").label.contains("Question \(level) of 15."))
            if level == 15 {
                XCTAssertTrue(element("questionText").label.hasPrefix("Final question."))
                capture("watch-final-question")
            }
            tap(answerButton(try question()))
            XCTAssertFalse(app.buttons["nextQuestion"].exists)
        }
        XCTAssertTrue(element("gameResult").waitForExistence(timeout: 5))
        XCTAssertTrue(element("gameResult").label.contains("Congratulations! One million galleons!"))
        XCTAssertTrue(element("gameResult").label.contains("You leave with 1,000,000 galleons"))
        capture("watch-million-galleon-celebration")
        tap(app.buttons["mainMenu"])
        XCTAssertTrue(app.buttons["newGame"].exists)
    }
    func testWatchTabsSwapQuestionAndSettingsPreserveGame() {
        let tabs = ["game", "rules", "statistics", "settings"].map { app.buttons["tab-\($0)"] }
        XCTAssertEqual(tabs.map(\.label), ["Game", "How to play", "Statistics", "Settings"])
        XCTAssertLessThan(tabs[0].frame.minX, tabs[1].frame.minX)
        XCTAssertEqual(tabs[0].frame.minY, tabs[2].frame.minY, accuracy: 1)
        for tab in tabs { XCTAssertGreaterThanOrEqual(tab.frame.width, 44); XCTAssertGreaterThanOrEqual(tab.frame.height, 44) }
        startClassic()
        let old = element("questionText").label
        tap(app.buttons["lifelines"]); tap(app.buttons["lifeline-freePass"])
        XCTAssertTrue(element("questionText").waitForExistence(timeout: 5))
        XCTAssertNotEqual(element("questionText").label, old)
        let replacement = element("questionText").label
        tap(tabs[1]); XCTAssertTrue(element("tabHeading").exists)
        tap(tabs[2]); XCTAssertEqual(element("tabHeading").label, "Statistics")
        capture("watch-statistics")
        tap(tabs[3])
        for (identifier, label) in [("musicVolume", "Music Volume"), ("effectsVolume", "Sound Effects Volume")] {
            let slider = app.sliders[identifier]
            XCTAssertTrue(reveal(slider))
            XCTAssertEqual(slider.label, label)
            XCTAssertLessThanOrEqual(slider.frame.maxY, tabs[0].frame.minY)
        }
        capture("watch-settings")
        tap(tabs[0]); XCTAssertEqual(element("questionText").label, replacement)
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        XCTAssertEqual(element("questionText").label, replacement)
    }
    func testWatchFiftyFiftyRemovesControlsAndAudienceVotesLabelEachAnswer() {
        startClassic()
        tap(app.buttons["lifelines"]); tap(app.buttons["lifeline-fiftyFifty"])
        XCTAssertTrue(element("questionText").waitForExistence(timeout: 5))
        let remaining = (0..<4).filter { app.buttons["answer\($0)"].exists }
        XCTAssertEqual(remaining.count, 2)
        tap(app.buttons["lifelines"]); tap(app.buttons["lifeline-audience"])
        XCTAssertTrue(element("questionText").waitForExistence(timeout: 5))
        for i in remaining { XCTAssertTrue(app.buttons["answer\(i)"].label.contains("percent")) }
        capture("watch-audience-answers")
    }
    func testWatchWalkAwayReturnsToPersistedMenu() {
        startClassic()
        tap(app.buttons["walkAway"])
        tap(app.buttons["Walk Away with 0 galleons"])
        XCTAssertTrue(element("gameResult").waitForExistence(timeout: 5))
        tap(app.buttons["mainMenu"])
        XCTAssertTrue(app.buttons["newGame"].exists)
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        XCTAssertTrue(app.buttons["newGame"].exists)
        XCTAssertFalse(element("gameResult").exists)
    }
}
