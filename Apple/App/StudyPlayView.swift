import SwiftUI
import GalleonaireCore

struct StudyPlayView: View {
    @EnvironmentObject private var store: GameStore
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var focus: StudyFocus?
    @StateObject private var feedback = StudyFeedbackCoordinator()
    @State private var completed: StudyResult?
    @State private var replay = 0
    let done: () -> Void
    private enum StudyFocus: Hashable { case question, exhausted }
    private var focusKey: String { "\(store.study?.id.uuidString ?? "finished"):\(store.study?.cycle ?? 0):\(store.study?.index ?? 0):\(store.study?.selectedAnswer ?? -1):\(store.study?.awaitingReshuffle ?? false):\(replay):\(scenePhase)" }
    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let session = store.study {
                        Text("Unlimited Study").font(.system(.title2, design: .serif, weight: .bold)).foregroundStyle(Palette.gold)
                        Text(session.scope.name).font(.headline)
                        Text("\(session.answers.answered) answered this session · \(session.deck.count) questions in this bank")
                            .font(.caption).accessibilityIdentifier("studyProgress")
                        if session.awaitingReshuffle {
                            Text("You have completed all \(session.deck.count) questions in this bank.")
                                .font(.headline).accessibilityAddTraits(.isHeader)
                                .accessibilityFocused($focus, equals: .exhausted).id("studyExhausted")
                            command("Reshuffle and continue", icon: "shuffle") { _ = store.reshuffleStudy() }
                                .accessibilityIdentifier("reshuffleStudy")
                        } else {
                            question(session)
                            if session.selectedAnswer == nil {
                                ForEach(0..<4, id: \.self) { index in
                                    command(session.question.answers[index], icon: "circle") {
                                        _ = store.answerStudy(index, questionID: session.question.id)
                                    }.accessibilityIdentifier("studyAnswer\(index)")
                                        .accessibilityHint("Records your answer")
                                }
                            } else {
                                StudyAnswerFeedback(session: session).id("studyFeedback")
                                command(feedback.paused ? "Replay feedback and continue" : "Pause automatic advance", icon: feedback.paused ? "play.fill" : "pause.fill") {
                                    if feedback.paused { replay += 1 } else { feedback.pause() }
                                }.accessibilityIdentifier("studyPause")
                            }
                        }
                        Text("Save and resume later keeps your place. Finish reveals and saves your session results.").font(.caption)
                        command("Finish and view results", icon: "checkmark.circle") {
                            feedback.cancel()
                            if store.finishStudy() { completed = store.engine?.archive.studyResults?.last }
                        }.accessibilityIdentifier("finishStudy")
                    } else if let result = completed {
                        StudyResultView(result: result).id("studyResults")
                        command("Done", icon: "checkmark", action: done)
                    }
                }.fixedSize(horizontal: false, vertical: true).padding().frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .task(id: focusKey) {
                feedback.cancel(); focus = nil
                await Task.yield()
                guard !Task.isCancelled, scenePhase == .active else { return }
                guard let session = store.study else {
                    if completed != nil { scroll.scrollTo("studyResults", anchor: .top) }
                    return
                }
                if session.awaitingReshuffle {
                    scroll.scrollTo("studyExhausted", anchor: .top); focus = .exhausted
                } else if session.selectedAnswer == nil {
                    scroll.scrollTo("studyQuestion", anchor: .top); focus = .question
                } else {
                    scroll.scrollTo("studyFeedback", anchor: .top)
                    feedback.play(session.feedbackText) {
                        guard scenePhase == .active, store.study?.id == session.id,
                              store.study?.cycle == session.cycle, store.study?.question.id == session.question.id,
                              store.study?.selectedAnswer != nil else { return }
                        _ = store.nextStudyQuestion()
                    }
                }
            }
        }.background(Palette.background.ignoresSafeArea()).foregroundStyle(Palette.text)
            .onDisappear { feedback.cancel() }
            .onChange(of: scenePhase) { _, phase in if phase != .active { feedback.cancel() } }
    }
    private func question(_ session: StudySession) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Question \(session.index + 1) of \(session.deck.count) in this pass").font(.caption).foregroundStyle(Palette.mint)
            ProgressView(value: Double(session.index + 1), total: Double(session.deck.count)).accessibilityHidden(true)
            Text(session.question.text).font(.system(.headline, design: .serif, weight: .semibold))
        }.padding().background(Palette.panel, in: RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Question \(session.index + 1) of \(session.deck.count). \(session.question.text)")
            .accessibilityAddTraits(.isHeader).accessibilityFocused($focus, equals: .question)
            .accessibilityIdentifier("studyQuestion").id("studyQuestion")
    }
}

private struct StudyAnswerFeedback: View {
    let session: StudySession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    private var deferred: Bool { session.feedbackMode == .deferred }
    private var color: Color { deferred ? Palette.gold : session.wasCorrect ? Palette.mint : Palette.rose }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(deferred ? "Answer recorded" : session.wasCorrect ? "Correct" : "Incorrect",
                  systemImage: deferred ? "checkmark.circle" : session.wasCorrect ? "checkmark.seal.fill" : "xmark.circle.fill")
                .font(.headline).foregroundStyle(color)
            if !deferred {
                if !session.wasCorrect { Text("Correct answer: \(session.question.answers[session.question.correctIndex])").fontWeight(.semibold) }
                Text(session.question.explanation)
                Text(session.question.source).font(.subheadline)
            }
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
            .background(deferred ? Palette.panel : session.wasCorrect ? Color(red: 0.025, green: 0.22, blue: 0.12) : Color(red: 0.30, green: 0.055, blue: 0.07), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(color, lineWidth: 2))
            .scaleEffect(reduceMotion || appeared ? 1 : 0.97)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: appeared)
            .onAppear { appeared = true }
            .accessibilityElement(children: .ignore).accessibilityLabel(session.feedbackText)
            .accessibilityIdentifier("studyFeedback")
    }
}

struct StudyResultView: View {
    let result: StudyResult
    @AccessibilityFocusState private var heading: Bool
    @State private var reviewExpanded = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Study session complete").font(.title2.bold()).foregroundStyle(Palette.gold)
                Text(result.scope.name).font(.headline)
                Text("\(result.answers.correct) correct. \(result.answers.answered - result.answers.correct) incorrect. \(result.answers.accuracy) percent accuracy.")
                Text("Best consecutive correct streak: \(result.details.bestStreak).")
                Text("Unique questions attempted: \(result.uniqueAttempted) of \(result.details.bankCount).")
                if result.details.history.count < result.answers.answered {
                    Text("Older answers remain in your totals. Detailed coverage and review begin with this update.").font(.caption)
                }
            }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                .accessibilityFocused($heading).accessibilityIdentifier("studyResult")
            ForEach(LibraryCategory.allCases) { category in
                let answers = result.details.history.filter { $0.question.libraryCategory == category }
                if !answers.isEmpty {
                    Text("\(category.name): \(Set(answers.map { $0.question.id }).count) unique questions attempted. \(answers.filter(\.correct).count) of \(answers.count) answers correct.")
                        .font(.subheadline).accessibilityElement(children: .combine)
                }
            }
            #if os(watchOS)
            Button {
                reviewExpanded.toggle()
            } label: {
                Label("Review incorrect answers (\(result.missed.count))", systemImage: reviewExpanded ? "chevron.up" : "chevron.down")
            }.accessibilityValue(reviewExpanded ? "Expanded" : "Collapsed")
                .accessibilityIdentifier("studyMissedReview")
            if reviewExpanded { missedAnswers }
            #else
            DisclosureGroup("Review incorrect answers (\(result.missed.count))") { missedAnswers }
                .accessibilityIdentifier("studyMissedReview")
            #endif
        }.onAppear { heading = true }
    }
    private var missedAnswers: some View {
        VStack(alignment: .leading, spacing: 8) {
                ForEach(result.missed) { answer in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(answer.question.text).font(.headline)
                        Text("Your answer: \(answer.question.answers[answer.selectedAnswer])")
                        Text("Correct answer: \(answer.question.answers[answer.question.correctIndex])")
                        Text(answer.question.explanation)
                        Text(answer.question.source).font(.caption)
                    }.padding(.vertical, 8).accessibilityElement(children: .combine)
                }
        }
    }
}
