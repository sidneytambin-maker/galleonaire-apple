import SwiftUI
import GalleonaireCore

private enum LibraryRoute: Hashable { case category(LibraryCategory), study(StudyScope) }

struct LibraryView: View {
    @EnvironmentObject private var store: GameStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var path: [LibraryRoute] = []
    @State private var studying = false
    @AccessibilityFocusState private var heading: Bool
    let beginClassic: () -> Void

    private var columns: [GridItem] {
        #if os(watchOS)
        [GridItem(.flexible())]
        #else
        typeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 300), spacing: 18)]
        #endif
    }
    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if studying { StudyPlayView { studying = false } }
                else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Text("Choose your story").font(.system(.title2, design: .serif, weight: .bold))
                                .foregroundStyle(Palette.gold).accessibilityAddTraits(.isHeader).accessibilityFocused($heading)
                            Text("Explore a familiar book, the wider series or the screen adaptations. Then choose a challenge or learn at your own pace.")
                                .font(.subheadline)
                            LazyVGrid(columns: columns, spacing: 18) {
                                ForEach(LibraryCategory.allCases) { category in
                                    NavigationLink(value: LibraryRoute.category(category)) {
                                        LibraryCard(category: category, count: count(category))
                                    }.buttonStyle(.plain)
                                        .accessibilityElement(children: .ignore)
                                        .accessibilityLabel("\(category.name). \(count(category)) questions. \(category.subtitle)")
                                        .accessibilityHint("Choose Classic Galleonaire or Unlimited Study Mode")
                                        .accessibilityIdentifier("category-\(category.rawValue)")
                                }
                            }
                            NavigationLink(value: LibraryRoute.study(.all)) {
                                Label("Unlimited Study: All Questions", systemImage: "infinity")
                                    .font(.headline).padding().frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Palette.panel, in: RoundedRectangle(cornerRadius: 16))
                            }.accessibilityIdentifier("studyAll")
                            Text("All Questions combines all nine banks. Whole Series is its own bank of broader knowledge.")
                                .font(.caption)
                        }.padding().frame(maxWidth: 1000).frame(maxWidth: .infinity)
                    }.onAppear { heading = true }
                }
            }
            .navigationDestination(for: LibraryRoute.self) { route in
                switch route {
                case .category(let category):
                    LibraryModeView(category: category) {
                        store.newGame(category: category)
                        if store.game?.libraryCategory == category, store.errorMessage == nil { beginClassic(); dismiss() }
                    }
                case .study(let scope):
                    StudyBriefingView(scope: scope) {
                        if store.beginStudy(scope) { path = []; studying = true }
                    }
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { closeButton } }
        }.foregroundStyle(Palette.text).tint(Palette.gold).preferredColorScheme(.dark)
            .background(Palette.background)
            .alert("Progress Not Saved", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
                Button("OK") { store.errorMessage = nil }
            } message: { Text(store.errorMessage ?? "") }
    }
    private var closeButton: some View {
        Button { dismiss() } label: { Image(systemName: "xmark").accessibilityHidden(true) }
            .accessibilityLabel(studying && store.study != nil ? "Save and Close Study" : "Close Library")
            .accessibilityIdentifier("closeLibrary")
    }
    private func count(_ category: LibraryCategory) -> Int {
        store.engine?.bank.questions.filter { $0.libraryCategory == category }.count ?? 0
    }
}

private struct LibraryCard: View {
    let category: LibraryCategory
    let count: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                LibraryCrest(category: category)
                Spacer(minLength: 8)
                Text(category.number.map { "BOOK \($0)" } ?? (category == .series ? "THE SAGA" : "ON SCREEN"))
                    .font(.caption.weight(.bold)).tracking(1.3).foregroundStyle(Palette.mint)
            }.accessibilityHidden(true)
            Text(category.name).font(.system(.headline, design: .serif, weight: .semibold))
            Text("\(count) questions").font(.subheadline).foregroundStyle(Palette.gold)
            Text(category.subtitle).font(.caption)
        }.fixedSize(horizontal: false, vertical: true).padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(LinearGradient(colors: [Palette.panel, Palette.background], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Palette.gold.opacity(0.65), lineWidth: 1))
    }
}

/// Original emblem compositions using the platform's licensed symbol artwork.
private struct LibraryCrest: View {
    let category: LibraryCategory
    @ScaledMetric(relativeTo: .title2) private var size: CGFloat = 52
    var body: some View {
        ZStack {
            Circle().fill(Palette.background)
            Circle().stroke(Palette.gold.opacity(0.65), lineWidth: 1)
            Circle().inset(by: 5).stroke(Palette.mint.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
            Image(systemName: category.symbol).font(.title2).foregroundStyle(Palette.gold)
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

private struct LibraryModeView: View {
    let category: LibraryCategory
    let begin: () -> Void
    @AccessibilityFocusState private var heading: Bool
    var body: some View {
        List {
            Section {
                Text(category.name).font(.system(.title3, design: .serif, weight: .bold))
                    .foregroundStyle(Palette.gold).accessibilityAddTraits(.isHeader).accessibilityFocused($heading)
                Text(StudyScope(category: category).warning)
            }
            Section("Classic Galleonaire") {
                Text("15 questions, three lifelines and the million-galleon ladder. One wrong answer ends the game. Every question comes from this category.")
                Button("Begin Classic Galleonaire", action: begin).accessibilityIdentifier("beginClassic")
            }
            Section("Unlimited Study Mode") {
                Text("No timer, no game over. Learn from every answer, with no repeats until this bank has been exhausted. Your place is saved automatically.")
                NavigationLink("Choose Unlimited Study Mode", value: LibraryRoute.study(StudyScope(category: category)))
                    .accessibilityIdentifier("chooseStudy")
            }
        }.examStyle().navigationTitle("How to Play").onAppear { heading = true }
    }
}

private struct StudyBriefingView: View {
    @EnvironmentObject private var store: GameStore
    let scope: StudyScope
    let begin: () -> Void
    @AccessibilityFocusState private var heading: Bool
    var body: some View {
        List {
            Text("Unlimited Study: \(scope.name)").font(.headline)
                .accessibilityAddTraits(.isHeader).accessibilityFocused($heading)
            Text(scope.warning).accessibilityIdentifier("studySpoilerNotice")
            Text("Answer at your own pace. The correct answer and an explanation appear immediately. Mistakes are opportunities to practise: you can always continue.")
            if let existing = store.study {
                Text("A saved session in \(existing.scope.name) has \(existing.answers.answered) answers. Beginning a fresh session replaces that saved place. All recorded answers and achievements are kept.")
            }
            Button(store.study == nil ? "Begin Study Session" : "Begin a Fresh Study Session", action: begin)
                .accessibilityIdentifier("beginStudy")
        }.examStyle().navigationTitle("Study Briefing").onAppear { heading = true }
    }
}

struct StudyModeView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: GameStore
    var body: some View {
        NavigationStack {
            StudyPlayView { dismiss() }
                .toolbar { ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark").accessibilityHidden(true) }
                        .accessibilityLabel(store.study == nil ? "Close" : "Save and Close Study").accessibilityIdentifier("closeStudy")
                } }
        }.tint(Palette.gold).preferredColorScheme(.dark)
            .alert("Progress Not Saved", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
                Button("OK") { store.errorMessage = nil }
            } message: { Text(store.errorMessage ?? "") }
    }
}

private struct StudyPlayView: View {
    @EnvironmentObject private var store: GameStore
    @AccessibilityFocusState private var focus: StudyFocus?
    @State private var completed: AnswerRecord?
    let done: () -> Void
    private enum StudyFocus: Hashable { case question, feedback, result }
    private var focusKey: String { "\(store.study?.id.uuidString ?? "finished"): \(store.study?.cycle ?? 0): \(store.study?.index ?? 0): \(store.study?.selectedAnswer ?? -1)" }
    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let session = store.study {
                        Text("Unlimited Study").font(.system(.title2, design: .serif, weight: .bold)).foregroundStyle(Palette.gold)
                        Text(session.scope.name).font(.headline)
                        Text("\(session.answers.answered) answered this session · \(session.answers.correct) correct")
                            .font(.caption).accessibilityElement(children: .combine)
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Question \(session.index + 1) of \(session.deck.count) in this shuffle").font(.caption).foregroundStyle(Palette.mint)
                            ProgressView(value: Double(session.index + 1), total: Double(session.deck.count)).accessibilityHidden(true)
                            Text(session.question.text).font(.system(.headline, design: .serif, weight: .semibold))
                        }.padding().background(Palette.panel, in: RoundedRectangle(cornerRadius: 16))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Question \(session.index + 1) of \(session.deck.count) in this shuffle. \(session.question.text)")
                            .accessibilityAddTraits(.isHeader).accessibilityFocused($focus, equals: .question)
                            .accessibilityIdentifier("studyQuestion").id("studyQuestion")
                        if session.selectedAnswer == nil {
                            ForEach(0..<4, id: \.self) { index in
                                command(session.question.answers[index], icon: "circle") {
                                    _ = store.answerStudy(index, questionID: session.question.id)
                                }.accessibilityIdentifier("studyAnswer\(index)").accessibilityHint("Records your answer and shows feedback")
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 10) {
                                Label(session.wasCorrect ? "Correct!" : "Keep learning", systemImage: session.wasCorrect ? "checkmark.seal.fill" : "book.fill")
                                    .font(.headline).foregroundStyle(session.wasCorrect ? Palette.mint : Palette.gold)
                                if !session.wasCorrect, let selected = session.selectedAnswer { Text("Your answer: \(session.question.answers[selected])") }
                                Text("Correct answer: \(session.question.answers[session.question.correctIndex])").fontWeight(.semibold)
                                Text(session.question.explanation)
                                Text(session.question.source).font(.caption)
                            }.padding().background(Palette.panel, in: RoundedRectangle(cornerRadius: 16))
                                .accessibilityElement(children: .combine).accessibilityFocused($focus, equals: .feedback)
                                .accessibilityIdentifier("studyFeedback").id("studyFeedback")
                            command("Next Question", icon: "arrow.right", emphasized: true) { _ = store.nextStudyQuestion() }
                                .accessibilityHint("Moves to the next question").accessibilityIdentifier("studyNext")
                        }
                        Text("Progress is saved. Close to resume later, or finish this session below.").font(.caption)
                        command("Finish Study Session", icon: "checkmark.circle") {
                            let record = session.answers
                            if store.finishStudy() { completed = record }
                        }.accessibilityIdentifier("finishStudy")
                    } else if let record = completed {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Study session complete").font(.title2.bold()).foregroundStyle(Palette.gold)
                            Text("\(record.answered) questions answered. \(record.correct) correct. \(record.accuracy) percent accuracy.")
                            Text("Every answer helps you learn. Your progress is in Statistics.")
                        }.accessibilityElement(children: .combine).accessibilityFocused($focus, equals: .result)
                            .accessibilityIdentifier("studyResult").id("studyResult")
                        command("Done", icon: "checkmark", action: done)
                    }
                }.fixedSize(horizontal: false, vertical: true).padding().frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .task(id: focusKey) {
                focus = nil
                await Task.yield()
                guard !Task.isCancelled else { return }
                let target = store.study == nil ? "studyResult" : store.study?.selectedAnswer == nil ? "studyQuestion" : "studyFeedback"
                scroll.scrollTo(target, anchor: .top)
                focus = store.study == nil ? .result : store.study?.selectedAnswer == nil ? .question : .feedback
            }
        }.background(Palette.background.ignoresSafeArea()).foregroundStyle(Palette.text)
    }
}
