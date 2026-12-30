import SwiftUI
import GalleonaireCore

struct StudyPlayView: View {
    @EnvironmentObject private var store: GameStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AccessibilityFocusState private var focus: StudyFocus?
    @ObservedObject var feedback: StudyFeedbackCoordinator
    @State private var completed: StudyResult?
    let saveIdentifier: String
    let saveAndClose: () -> Void
    let done: () -> Void
    private enum StudyFocus: Hashable { case question(StudyPosition), exhausted(StudyPosition) }
    private var presentationKey: String {
        "\(store.study?.id.uuidString ?? "finished"):\(store.study?.cycle ?? 0):\(store.study?.index ?? 0):\(store.study?.selectedAnswer ?? -1):\(store.study?.awaitingReshuffle ?? false):\(scenePhase):\(voiceOver):\(store.errorMessage != nil)"
    }
    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let session = store.study {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Unlimited Study", systemImage: "sparkles")
                                .font(.system(.title2, design: .serif, weight: .bold)).foregroundStyle(Palette.gold)
                                .accessibilityElement(children: .ignore).accessibilityLabel("Unlimited Study")
                                .accessibilityAddTraits(.isHeader)
                            Text(session.scope.name).font(.headline)
                            Text("\(session.answers.answered) answered · \(session.deck.count) in this bank")
                                .font(.subheadline).foregroundStyle(Palette.mint)
                                .accessibilityIdentifier("studyProgress")
                            Text(session.feedbackMode == .deferred ? "Results at the end" : "Immediate feedback")
                                .font(.caption)
                        }
                        if session.awaitingReshuffle {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("You have completed all \(session.deck.count) questions in this bank.")
                                #if os(iOS)
                                .accessibilityLabel(feedback.heading("You have completed all \(session.deck.count) questions in this bank.", for: session))
                                #endif
                                    .font(.headline).accessibilityAddTraits(.isHeader)
                                    .accessibilityFocused($focus, equals: .exhausted(StudyPosition(session)))
                                    .id("studyExhausted")
                                Text("Finish to review your session, or reshuffle for another pass.").font(.subheadline)
                                command("Reshuffle and continue", icon: "shuffle") { _ = store.reshuffleStudy() }
                                    .accessibilityIdentifier("reshuffleStudy")
                            }.padding().background(Palette.panel, in: RoundedRectangle(cornerRadius: 18))
                        } else {
                            question(session)
                            // Stable controls survive answer acceptance. Removing the focused
                            // button caused VoiceOver to choose arbitrary neighbouring controls.
                            VStack(spacing: 10) {
                                ForEach(0..<4, id: \.self) { index in
                                    answer(session, index: index)
                                }
                            }
                            if session.selectedAnswer != nil {
                                StudyAnswerFeedback(session: session).id("studyFeedback")
                            }
                        }
                    } else if let result = completed {
                        StudyResultView(result: result).id("studyResults")
                    }
                }.fixedSize(horizontal: false, vertical: true).padding().frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            #if os(watchOS)
            .safeAreaInset(edge: .bottom, spacing: 0) { watchSessionControls }
            .navigationBarBackButtonHidden(true)
            #else
            .toolbar {
                if store.study != nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Save and Close") { feedback.exit(); saveAndClose() }
                            .accessibilityIdentifier(saveIdentifier)
                            .accessibilityHint("Keeps this session so you can resume later")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Finish", action: finish)
                            .accessibilityIdentifier("finishStudy")
                            .accessibilityHint("Ends this session and shows results and answer review")
                    }
                } else if completed != nil {
                    ToolbarItem(placement: .confirmationAction) { Button("Done", action: done) }
                }
            }
            #endif
            .onAppear { feedback.enter(); synchronize() }
            .onChange(of: presentationKey) { _, _ in synchronize() }
            .onChange(of: completed?.id) { _, value in
                if value != nil { scroll.scrollTo("studyResults", anchor: .top) }
            }
            .task(id: feedback.focusRequest) {
                guard let request = feedback.focusRequest else { return }
                await Task.yield()
                guard !Task.isCancelled, scenePhase == .active,
                      feedback.focusRequest == request, let session = store.study,
                      StudyPosition(session) == request.position else { return }
                if request.exhausted && session.awaitingReshuffle {
                    scroll.scrollTo("studyExhausted", anchor: .top)
                    focus = .exhausted(request.position)
                } else if !request.exhausted && session.selectedAnswer == nil {
                    scroll.scrollTo("studyQuestion", anchor: .top)
                    focus = .question(request.position)
                } else { return }
                feedback.focusApplied(request)
            }
            .onChange(of: store.study?.selectedAnswer) { _, answer in
                // Visual readers see the feedback card; VoiceOver keeps its current
                // answer focus until the single completion-driven question transition.
                if answer != nil && !voiceOver { scroll.scrollTo("studyFeedback", anchor: .center) }
            }
        }.background(Palette.background.ignoresSafeArea()).foregroundStyle(Palette.text)
            .onDisappear { feedback.exit() }
    }
    private func finish() {
        feedback.exit()
        if store.finishStudy() { completed = store.engine?.archive.studyResults?.last }
        else { feedback.enter(); synchronize() }
    }
    private func synchronize() {
        feedback.synchronize(store.study, active: scenePhase == .active && store.errorMessage == nil, voiceOver: voiceOver) { position in
            guard scenePhase == .active, store.errorMessage == nil else { return }
            _ = store.nextStudyQuestion(expected: position)
        }
    }
    private func question(_ session: StudySession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Question \(session.index + 1) of \(session.deck.count)").font(.caption.weight(.semibold)).foregroundStyle(Palette.gold)
            ProgressView(value: Double(session.index + 1), total: Double(session.deck.count)).tint(Palette.gold).accessibilityHidden(true)
            Text(session.question.text).font(.system(.title3, design: .serif, weight: .semibold))
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.gold.opacity(0.5), lineWidth: 1))
            .accessibilityElement(children: .ignore)
            #if os(iOS)
            .accessibilityLabel(feedback.heading("Question \(session.index + 1) of \(session.deck.count). \(session.question.text)", for: session))
            #else
            .accessibilityLabel("Question \(session.index + 1) of \(session.deck.count). \(session.question.text)")
            #endif
            .accessibilityAddTraits(.isHeader).accessibilityFocused($focus, equals: .question(StudyPosition(session)))
            .accessibilityIdentifier("studyQuestion").id("studyQuestion")
    }
    #if os(watchOS)
    private var watchSessionControls: some View {
        HStack(spacing: 8) {
            if store.study != nil {
                Button { feedback.exit(); saveAndClose() } label: {
                    Text("Save and Close").frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityIdentifier(saveIdentifier)
                .accessibilityHint("Keeps this session so you can resume later")
                Button(action: finish) {
                    Text("Finish").frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityIdentifier("finishStudy")
                .accessibilityHint("Ends this session and shows results and answer review")
            } else if completed != nil {
                Button(action: done) {
                    Text("Done").frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
        .font(.footnote.weight(.semibold))
        .buttonStyle(.plain)
        .foregroundStyle(Palette.gold)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Palette.panel)
        .overlay(alignment: .top) { Rectangle().fill(Palette.gold.opacity(0.5)).frame(height: 1).accessibilityHidden(true) }
    }
    #endif
    private func answer(_ session: StudySession, index: Int) -> some View {
        let selected = session.selectedAnswer == index
        let revealed = session.selectedAnswer != nil && session.feedbackMode == .immediate
        let correct = index == session.question.correctIndex
        let accent = revealed && (selected || correct) ? (correct ? Palette.mint : Palette.rose) : Palette.gold
        return Button {
            guard session.selectedAnswer == nil else { return }
            _ = store.answerStudy(index, expected: StudyPosition(session))
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: revealed && (selected || correct) ? (correct ? "checkmark.circle.fill" : "xmark.circle.fill") : selected ? "checkmark.circle" : "circle")
                    .foregroundStyle(accent).accessibilityHidden(true)
                Text(session.question.answers[index]).frame(maxWidth: .infinity, alignment: .leading)
            }.padding(14).background(Palette.panel, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent.opacity(selected || (revealed && correct) ? 1 : 0.35), lineWidth: selected ? 2 : 1))
        }.buttonStyle(.plain).accessibilityLabel(session.question.answers[index])
            .accessibilityValue(selected ? "Selected" : "")
            .accessibilityHint(session.selectedAnswer == nil ? "Records your answer" : "Answer already recorded")
            .accessibilityIdentifier("studyAnswer\(index)")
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
    @State private var missedOnly = false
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
            ForEach(result.scope.category == nil ? LibraryCategory.allCases : []) { category in
                let answers = result.details.history.filter { $0.question.libraryCategory == category }
                if !answers.isEmpty {
                    Text("\(category.name). Unique questions attempted: \(Set(answers.map { $0.question.id }).count). Correct answers: \(answers.filter(\.correct).count) of \(answers.count).")
                        .font(.subheadline).accessibilityElement(children: .combine)
                }
            }
            Button {
                reviewExpanded.toggle()
            } label: {
                HStack {
                    Text("Review answers (\(result.details.history.count))")
                    Spacer()
                    Image(systemName: reviewExpanded ? "chevron.up" : "chevron.down").accessibilityHidden(true)
                }.padding(12).background(Palette.panel, in: RoundedRectangle(cornerRadius: 12))
            }.accessibilityValue(reviewExpanded ? "Expanded" : "Collapsed")
                .accessibilityIdentifier("studyMissedReview")
            #if os(watchOS)
                .buttonStyle(.plain)
                .contentShape(Rectangle())
            #endif
            if reviewExpanded { answerReview }
        }.onAppear { heading = true }
    }
    private var answerReview: some View {
        LazyVStack(alignment: .leading, spacing: 8) {
                Toggle("Incorrect answers only", isOn: $missedOnly)
                    .accessibilityIdentifier("studyReviewFilter")
                ForEach(missedOnly ? result.missed : result.details.history) { answer in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(answer.question.text).font(.headline)
                        Text("Your answer: \(answer.question.answers[answer.selectedAnswer])")
                        Text(answer.correct ? "Correct" : "Incorrect").fontWeight(.semibold)
                        if !answer.correct { Text("Correct answer: \(answer.question.answers[answer.question.correctIndex])") }
                        Text(answer.question.explanation)
                        Text(answer.question.source).font(.caption)
                    }.padding(.vertical, 8).accessibilityElement(children: .combine)
                }
        }
    }
}
