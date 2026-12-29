import SwiftUI
import GalleonaireCore

struct StatisticsView: View {
    @EnvironmentObject private var store: GameStore
    @EnvironmentObject private var exams: ExamStore
    private var stats: GameStatistics { store.engine?.archive.statistics ?? GameStatistics() }
    private var progress: PlayerProgress { store.progress }
    @State private var selectedCategory: LibraryCategory?
    @State private var showingTopicRecords = false
    @AccessibilityFocusState private var heading: Bool
    var body: some View {
        NavigationStack {
            List {
                Text("Statistics").font(.title2.bold()).foregroundStyle(Palette.gold)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier("tabHeading").accessibilityFocused($heading)
                Section("Your progress") {
                    accuracy("Overall accuracy", record: progress.overall.answers).accessibilityIdentifier("overallAccuracy")
                    summary("Answers", "\(progress.overall.answers.answered) answered. \(progress.overall.answers.correct) correct. \(progress.overall.answers.answered - progress.overall.answers.correct) incorrect.")
                    summary("Consecutive correct answers", "Current: \(progress.overall.currentStreak). Longest: \(progress.overall.bestStreak).")
                    let days = progress.overall.dailyStreak()
                    summary("Daily playing streak", "Current: \(dayCount(days.current)). Longest: \(dayCount(days.longest)).")
                    summary("Learning achievements", "\(progress.mastered) questions mastered. \(progress.practice) ready for more practice.")
                    Text("Master a question with two consecutive correct answers across Classic and Study. A wrong answer marks it for practice. Daily streaks and mastery are recorded from this update; earlier totals are retained. Exams have separate records.").font(.caption)
                }.listRowBackground(Palette.panel)
                Section("Unlimited Study") {
                    if store.study?.feedbackMode == .deferred {
                        Text("Your saved Study session uses Results at the end. Its answers will be included here when you finish.").font(.caption)
                    }
                    accuracy("Study accuracy", record: progress.study.answers)
                    summary("Sessions completed", "\(progress.studySessionsCompleted)")
                    if let results = store.engine?.archive.studyResults, !results.isEmpty {
                        NavigationLink("Completed Study sessions") {
                            List(results.reversed()) { result in
                                NavigationLink {
                                    ScrollView { StudyResultView(result: result).padding() }.background(Palette.background)
                                } label: {
                                    VStack(alignment: .leading) {
                                        Text(result.scope.name)
                                        Text("\(result.answers.correct) of \(result.answers.answered) correct · \(result.answers.accuracy) percent").font(.caption)
                                    }.accessibilityElement(children: .combine)
                                }
                            }.examStyle().navigationTitle("Study results")
                        }
                    }
                    summary("Study answer streak", "Current: \(progress.study.currentStreak). Longest: \(progress.study.bestStreak).")
                    let days = progress.study.dailyStreak()
                    summary("Study daily streak", "Current: \(dayCount(days.current)). Longest: \(dayCount(days.longest)).")
                }.listRowBackground(Palette.panel)
                Section("Classic record") {
                    classicAccuracy
                    summary("Games and wins", "\(stats.gamesStarted) started. \(stats.gamesFinished) finished. \(stats.gamesWon) won.")
                    summary("Prizes", "Highest prize reached: \(galleons(store.highScore)). Highest prize banked: \(galleons(stats.bestBanked)).")
                    summary("Answer streaks", "Current: \(stats.currentStreak). Best: \(stats.bestStreak).")
                    summary("Winning streak", "Current: \(stats.currentWinningStreak ?? 0). Longest since this update: \(stats.longestWinningStreak ?? 0).")
                    let days = progress.classic.dailyStreak()
                    summary("Classic daily streak", "Current: \(dayCount(days.current)). Longest: \(dayCount(days.longest)).")
                    NavigationLink("Classic Details: Lifelines and Prize Levels") {
                        TabContent(title: "Classic Details") {
                            Text("Records begin with the statistics update; earlier games are not guessed. Highest prize reached retains your older record. A prize is banked when you win, lose or walk away. Closing saves a game; restarting abandons it without banking a prize. Correct-answer streaks continue across games and end with an incorrect answer. Restarting an unfinished game ends a Classic winning streak.")
                            Section("Lifelines") {
                                summary("Total used", "\(stats.lifelinesUsed)")
                                ForEach(Lifeline.allCases) { line in summary(line.name, "\(stats.lifelines[line.rawValue, default: 0])") }
                            }
                            Section("Prize levels") {
                                ForEach(1...15, id: \.self) { level in
                                    accuracy("Level \(level), \(galleons(QuestionBank.prizeLadder[level - 1]))", record: stats.levels[level, default: AnswerRecord()])
                                }
                            }
                        }
                    }
                }.listRowBackground(Palette.panel)
                Section("Books and movies") {
                    ForEach(LibraryCategory.allCases) { category in
                        let classic = progress.classic.categories[category, default: AnswerRecord()]
                        let study = progress.study.categories[category, default: AnswerRecord()]
                        let combined = AnswerRecord(answered: classic.answered + study.answered, correct: classic.correct + study.correct)
                        Button { selectedCategory = category } label: {
                            HStack(spacing: 12) {
                                accuracy(category.name, record: combined)
                                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
                                Image(systemName: "chevron.forward")
                                    .font(.body.bold()).foregroundStyle(Palette.gold)
                                    .accessibilityHidden(true)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                            .accessibilityLabel(accuracySummary(category.name, record: combined))
                            .accessibilityHint("Opens Classic and Study details")
                            .accessibilityIdentifier("libraryStats-\(category.rawValue)")
                    }
                    let classified = progress.classic.categories.values.reduce(0) { $0 + $1.answered }
                    if classified < stats.answers.answered {
                        summary("Earlier Classic answers", "\(stats.answers.answered - classified) answers included in totals. Books not recorded.")
                    }
                }.listRowBackground(Palette.panel)
                Button { showingTopicRecords = true } label: {
                    HStack(spacing: 12) {
                        Text("Topic records").font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.forward").font(.body.bold())
                            .foregroundStyle(Palette.gold).accessibilityHidden(true)
                    }.padding(.vertical, 6).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel("Earlier topic records and subject breakdown")
                    .accessibilityHint("Opens earlier topics and reviewed subjects")
                    .listRowBackground(Palette.panel).accessibilityIdentifier("topicRecords")
                Section("Exam results") {
                    Text("Best results on this device. Exam marks are separate from Classic records.").font(.caption)
                    ForEach(ExamSubject.allCases) { subject in
                        NavigationLink {
                            ExamAttemptsView(subject: subject)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(subject.name).font(.headline)
                                ForEach(ExamQualification.allCases) { q in
                                    if let best = exams.engine?.archive.best(subject: subject, qualification: q) {
                                        Text("\(q.name): \(best.grade.rawValue), \(best.score) out of \(q.count)")
                                    } else { Text("\(q.name): no completed exams") }
                                }
                            }.padding(.vertical, 6).fixedSize(horizontal: false, vertical: true)
                        }.accessibilityHint("Opens individual attempts").accessibilityIdentifier("examResults-\(subject.rawValue)")
                            .accessibilityElement(children: .ignore).accessibilityLabel(bestSummary(subject))
                    }
                }.listRowBackground(Palette.panel)
            }.examStyle().onAppear { heading = true }
                .navigationDestination(isPresented: $showingTopicRecords) { topicRecords }
                .navigationDestination(item: $selectedCategory) { category in
                    TabContent(title: category.name) {
                        accuracy("Classic", record: progress.classic.categories[category, default: AnswerRecord()])
                        accuracy("Unlimited Study", record: progress.study.categories[category, default: AnswerRecord()])
                    }
                }
        }
    }
    private var topicRecords: some View {
        List {
            Text("Earlier answers remain included in Classic and overall accuracy. Book records begin with this update; earlier book categories cannot be reconstructed reliably.")
                .font(.caption).fixedSize(horizontal: false, vertical: true)
            Section("Earlier topics and subjects") {
                let topics = TopicPerformance.grouped(stats.categories)
                ForEach(ExamSubject.allCases) { subject in
                    accuracy(subject.name, record: topics.subjects[subject, default: AnswerRecord()])
                }
                if !topics.earlier.isEmpty {
                    NavigationLink {
                        TabContent(title: "Earlier Topic Records") {
                            Text("These older topic labels cannot be assigned reliably to one reviewed subject. Every answer remains included in your overall Classic accuracy.")
                            ForEach(topics.earlier.keys.sorted(), id: \.self) { key in
                                accuracy(key, record: topics.earlier[key]!).accessibilityIdentifier("earlierTopic-\(key)")
                            }
                        }
                    } label: {
                        let total = topics.earlier.values.reduce(into: AnswerRecord()) { $0.answered += $1.answered; $0.correct += $1.correct }
                        accuracy("Earlier topic records", record: total)
                    }.accessibilityIdentifier("earlierTopics")
                }
            }.listRowBackground(Palette.panel)
        }.examStyle().navigationTitle("Topic Records")
    }
    private func dayCount(_ count: Int) -> String { "\(count) \(count == 1 ? "day" : "days")" }
    private func accuracySummary(_ name: String, record: AnswerRecord) -> String {
        record.answered == 0 ? "\(name). No answers recorded yet." : "\(name). \(record.accuracy) percent. \(record.correct) correct out of \(record.answered) answered."
    }
    private var classicAccuracy: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Answer accuracy").font(.headline).fixedSize(horizontal: false, vertical: true)
            Text(stats.answers.answered == 0 ? "Your record starts here" : "\(stats.answers.accuracy)%")
                .font(.largeTitle.bold()).foregroundStyle(Palette.gold)
                .fixedSize(horizontal: false, vertical: true)
            Text(stats.answers.answered == 0 ? "Play Classic to build your record." : "\(stats.answers.correct.formatted()) correct · \(stats.answers.answered.formatted()) answered")
                .font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }.padding(.vertical, 12).accessibilityElement(children: .ignore)
            .accessibilityLabel(stats.answers.answered == 0 ? "Answer accuracy. No answers recorded yet. Play Classic to build your record." : "Answer accuracy. \(stats.answers.accuracy) percent. \(stats.answers.correct) correct out of \(stats.answers.answered) answered.")
            .accessibilityIdentifier("answerAccuracy")
    }
    private func bestSummary(_ subject: ExamSubject) -> String {
        subject.name + ". " + ExamQualification.allCases.map { qualification in
            guard let best = exams.engine?.archive.best(subject: subject, qualification: qualification) else {
                return "\(qualification.name): no completed exams."
            }
            return "\(qualification.name): \(best.grade.rawValue), \(best.score) out of \(qualification.count)."
        }.joined(separator: " ")
    }
    private func summary(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(.headline).foregroundStyle(Palette.gold).fixedSize(horizontal: false, vertical: true)
            Text(value).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }.padding(.vertical, 4).accessibilityElement(children: .ignore).accessibilityLabel("\(name). \(value)")
    }
    private func accuracy(_ name: String, record: AnswerRecord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(.headline).fixedSize(horizontal: false, vertical: true)
            Text(record.answered == 0 ? "No answers recorded yet" : "\(record.accuracy)% · \(record.correct) of \(record.answered) correct")
                .font(.subheadline).fixedSize(horizontal: false, vertical: true)
            if record.answered > 0 {
                ProgressView(value: Double(record.correct), total: Double(record.answered))
                    .tint(Palette.gold).accessibilityHidden(true)
            }
        }.padding(.vertical, 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accuracySummary(name, record: record))
    }
}

private struct ExamAttemptsView: View {
    @EnvironmentObject private var exams: ExamStore
    let subject: ExamSubject
    @AccessibilityFocusState private var heading: Bool
    var body: some View {
        List {
            Text(subject.name).font(.headline).accessibilityAddTraits(.isHeader).accessibilityFocused($heading)
            ForEach(ExamQualification.allCases) { qualification in
                Section(qualification.name) {
                    let attempts = exams.results.filter { $0.subject == subject && $0.qualification == qualification }
                        .sorted { ($0.submittedAt ?? $0.startedAt) > ($1.submittedAt ?? $1.startedAt) }
                    if attempts.isEmpty { Text("No completed exams") }
                    ForEach(attempts) { result in
                        NavigationLink { ExamResultView(result: result) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("\(result.grade.rawValue). \(result.score) out of \(qualification.count). \(result.grade.passed ? "Pass" : "Fail").")
                                Text(result.submittedAt ?? result.startedAt, format: .dateTime.day().month().year().hour().minute())
                                Text(result.timing.name).font(.caption)
                            }.fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }.examStyle().navigationTitle("Exam Attempts").onAppear { heading = true }
    }
}
