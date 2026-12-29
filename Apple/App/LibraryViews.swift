import SwiftUI
import GalleonaireCore

private enum LibraryRoute: Hashable { case category(StudyScope), study(StudyScope) }

struct LibraryView: View {
    @EnvironmentObject private var store: GameStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var path: [LibraryRoute] = []
    @State private var studying = false
    @StateObject private var studyFeedback = StudyFeedbackCoordinator()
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
                if studying { StudyPlayView(feedback: studyFeedback, saveIdentifier: "closeLibrary", saveAndClose: { dismiss() }, done: { studying = false }) }
                else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Text("Choose your story").font(.system(.title2, design: .serif, weight: .bold))
                                .foregroundStyle(Palette.gold).accessibilityAddTraits(.isHeader).accessibilityFocused($heading)
                            Text("Explore a familiar book, the wider series or the screen adaptations. Then choose a challenge or learn at your own pace.")
                                .font(.subheadline)
                            LazyVGrid(columns: columns, spacing: 18) {
                                ForEach(Array(LibraryCategory.allCases.prefix(7)) + [.movies, .series]) { category in
                                    NavigationLink(value: LibraryRoute.category(StudyScope(category: category))) {
                                        LibraryCard(category: category, count: count(category))
                                    }.buttonStyle(.plain)
                                        .accessibilityElement(children: .ignore)
                                        .accessibilityLabel("\(category.name). \(count(category)) questions. \(category.subtitle)")
                                        .accessibilityHint("Choose Classic Galleonaire or Unlimited Study Mode")
                                        .accessibilityIdentifier("category-\(category.rawValue)")
                                }
                            }
                            NavigationLink(value: LibraryRoute.category(.all)) {
                                Label("All Questions · \(store.engine?.bank.questions.count ?? 0) questions", systemImage: "infinity")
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
                case .category(let scope):
                    LibraryModeView(scope: scope) {
                        store.newGame(category: scope.category)
                        if store.game?.libraryCategory == scope.category, store.errorMessage == nil { beginClassic(); dismiss() }
                    }
                case .study(let scope):
                    StudyBriefingView(scope: scope) {
                        if store.beginStudy(scope) { path = []; studying = true }
                    }
                }
            }
            .toolbar { if !studying { ToolbarItem(placement: .cancellationAction) { closeButton } } }
        }.foregroundStyle(Palette.text).tint(Palette.gold).preferredColorScheme(.dark)
            .background(Palette.background)
            .alert("Progress Not Saved", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
                Button("OK") { store.errorMessage = nil }
            } message: { Text(store.errorMessage ?? "") }
    }
    private var closeButton: some View {
        Button { dismiss() } label: { Image(systemName: "xmark").accessibilityHidden(true) }
            .accessibilityLabel(studying && store.study != nil ? "Save and resume later" : "Close Book and Film Quizzes")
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
    @EnvironmentObject private var store: GameStore
    let scope: StudyScope
    let begin: () -> Void
    @AccessibilityFocusState private var heading: Bool
    private var count: Int { store.engine?.bank.questions.filter { scope.category == nil || $0.libraryCategory == scope.category }.count ?? 0 }
    var body: some View {
        List {
            Section {
                Text(scope.name).font(.system(.title3, design: .serif, weight: .bold))
                    .foregroundStyle(Palette.gold).accessibilityAddTraits(.isHeader).accessibilityFocused($heading)
                Text("\(count) questions").accessibilityIdentifier("bankQuestionCount")
                Text(scope.warning).accessibilityIdentifier("bankSpoilerNotice")
            }
            Section("Classic Galleonaire") {
                Text("15 questions, three lifelines and the million-galleon ladder. One wrong answer ends the game. Every question comes from this bank.")
                Button("Begin Classic Galleonaire", action: begin).accessibilityIdentifier("beginClassic")
            }
            Section("Unlimited Study") {
                Text("No timer and no game over. Questions advance after feedback. Finish when you choose, or save and return later. At the end of the bank, choose whether to reshuffle.")
                NavigationLink("Choose Unlimited Study", value: LibraryRoute.study(scope))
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
            Text(store.settings.enabled(.studyDeferredFeedback) ? "Results at the end: answers are recorded neutrally. Correctness, references and statistics are revealed only when you finish. Save and resume later keeps results hidden." : "Immediate feedback: hear the answer and its source, then move automatically to the next question. There is no time limit to choose an answer. Use Save and Close to keep your place, or Finish to see your results.")
            if let existing = store.study {
                Text("A saved session in \(existing.scope.name) has \(existing.answers.answered) answers. Beginning a fresh session replaces that saved place. The saved session will be finished and its results kept, including any deferred answers.")
            }
            Button(store.study == nil ? "Begin Study Session" : "Begin a Fresh Study Session", action: begin)
                .accessibilityIdentifier("beginStudy")
        }.examStyle().navigationTitle("Study Briefing").onAppear { heading = true }
    }
}

struct StudyModeView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: GameStore
    @StateObject private var studyFeedback = StudyFeedbackCoordinator()
    var body: some View {
        NavigationStack {
            StudyPlayView(feedback: studyFeedback, saveIdentifier: "closeStudy", saveAndClose: { dismiss() }, done: { dismiss() })
        }.tint(Palette.gold).preferredColorScheme(.dark)
            .alert("Progress Not Saved", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
                Button("OK") { store.errorMessage = nil }
            } message: { Text(store.errorMessage ?? "") }
    }
}
