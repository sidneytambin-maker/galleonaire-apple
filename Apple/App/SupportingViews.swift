import SwiftUI
import GalleonaireCore

struct SheetContent<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        NavigationStack {
            List { content() }
                .navigationTitle(title)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .tint(Palette.gold)
        }.preferredColorScheme(.dark)
    }
}

struct TabContent<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        List {
            Text(title)
                #if os(watchOS)
                .font(.system(.headline, design: .serif, weight: .bold))
                #else
                .font(.system(.title2, design: .serif, weight: .bold))
                #endif
                .foregroundStyle(Palette.gold).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("tabHeading")
            content()
        }
        .scrollContentBackground(.hidden)
        .background(Palette.background)
        .foregroundStyle(Palette.text)
        .tint(Palette.gold)
    }
}

struct LifelinesView: View {
    @EnvironmentObject private var store: GameStore
    let activate: (Lifeline) -> Void
    var body: some View {
        SheetContent(title: "Lifelines") {
            ForEach(Lifeline.allCases) { line in
                let used = store.game?.usedLifelines.contains(line) ?? false
                Button { activate(line) } label: {
                    HStack(alignment: .top, spacing: 12) {
                        ArtefactSeal(lifeline: line, used: used)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(line.name).font(.headline).foregroundStyle(Palette.gold)
                            Text(used ? "Used this game" : "Available").font(.caption.bold())
                            Text(line.detail).font(.caption)
                        }.fixedSize(horizontal: false, vertical: true)
                    }.padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                }
                .disabled(used || store.game?.phase != .question)
                .buttonStyle(MagicalPressStyle())
                .accessibilityElement(children: .combine)
                .accessibilityLabel(line.name).accessibilityValue(used ? "Lifeline used" : "Lifeline. Available")
                .accessibilityHint(line.detail)
                .accessibilityIdentifier("lifeline-\(line.rawValue)")
            }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var store: GameStore
    @State private var reset = false
    @State private var privacyPolicy = false
    var body: some View {
        TabContent(title: "Settings") {
            Section("Privacy and Support") {
                Button { privacyPolicy = true } label: {
                    Label("Privacy Policy", systemImage: "hand.raised")
                }
                .accessibilityHint("Read the privacy policy offline, with links to the public policy and support.")
                .accessibilityIdentifier("privacyPolicy")
            }
            Section("Music") {
                Toggle("Background Music", isOn: toggle(.musicEnabled)).accessibilityIdentifier("musicEnabled")
                volume("Music Volume", key: .musicVolume)
            }
            Section("Feedback") {
                Toggle("Sound Effects", isOn: toggle(.effectsEnabled))
                volume("Sound Effects Volume", key: .effectsVolume)
                Toggle("Haptics", isOn: toggle(.hapticsEnabled))
            }
            Section("Study Mode answer feedback") {
                ForEach(StudyFeedbackMode.allCases) { mode in
                    let selected = store.settings.enabled(.studyDeferredFeedback) == (mode == .deferred)
                    Button {
                        store.set(.studyDeferredFeedback, value: mode == .deferred ? 1 : 0)
                    } label: {
                        HStack {
                            Text(mode == .immediate ? "Immediate feedback" : "Results at the end")
                            Spacer()
                            if selected { Image(systemName: "checkmark").foregroundStyle(Palette.gold).accessibilityHidden(true) }
                        }
                    }.accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier(mode == .immediate ? "studyFeedback-immediate" : "studyFeedback-deferred")
                }
                Text("Applies to new Study sessions in every bank. A saved session keeps its original preference. Results at the end hides correctness and adds its statistics only when you finish.").font(.caption)
            }
            Section("Preview Sounds") {
                ForEach(FeedbackEvent.allCases, id: \.rawValue) { event in
                    Button { store.feedback.play(event) } label: { Label(event.title, systemImage: "speaker.wave.2") }
                        .disabled(store.settings.effectsGain == 0)
                        .accessibilityHint("Plays this sound at your sound effects volume.")
                        .accessibilityIdentifier("preview-\(event.rawValue)")
                }
            }
            Section("Game Records") {
                Text("Highest prize reached: \(galleons(store.highScore))")
                Button("Reset Highest Prize", role: .destructive) { reset = true }
            }
            Section("About") {
                let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
                let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
                Text("Galleonaire \(version), build \(build)\nMaster the magic. Make your mark.")
                    .accessibilityLabel("Galleonaire version \(version), build \(build). Master the magic. Make your mark.")
                    .accessibilityIdentifier("aboutVersion")
                Text("Games, Study sessions, exams and records are saved on this device. Compatible preferences sync with your paired companion when available. No advertising, analytics, accounts or tracking.")
                Text("An independent fan-made quiz. Not affiliated with or endorsed by the authors, publishers or film studios referenced in the questions. Galleons are fictional points, not money.")
                Text("Original app artwork and nonverbal audio created for Galleonaire. No film music or recorded question speech is included.")
            }
        }
        .sheet(isPresented: $privacyPolicy) { PrivacyPolicyView() }
        .alert("Reset your highest prize? Your current game is kept.", isPresented: $reset) {
            Button("Reset Highest Prize", role: .destructive) { store.resetHighScore() }
            Button("Cancel", role: .cancel) {}
        }
    }
    private func toggle(_ key: SettingKey) -> Binding<Bool> { Binding(get: { store.settings.enabled(key) }, set: { store.set(key, value: $0 ? 1 : 0) }) }
    private func volume(_ label: String, key: SettingKey) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(label): \(store.settings.value(key)) percent").accessibilityHidden(true)
            Slider(value: Binding(get: { Double(store.settings.value(key)) }, set: { store.set(key, value: Int($0.rounded())) }), in: 0...100, step: 1)
                .accessibilityLabel(label)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: store.set(key, value: store.settings.value(key) + 5)
                    case .decrement: store.set(key, value: store.settings.value(key) - 5)
                    @unknown default: break
                    }
                }
                .accessibilityHint("Zero is off. One hundred percent is full volume. Adjusts in five percent steps with VoiceOver.")
                .accessibilityIdentifier(key.rawValue)
        }
    }
}

struct PrivacyPolicyView: View {
    var body: some View {
        SheetContent(title: "Privacy Policy") {
            Section("No Developer Data Collection") {
                Text("Galleonaire does not send your gameplay records to the developer. There are no accounts, advertisements, tracking or third-party analytics SDKs. Questions, artwork and audio are included in the app, and gameplay works offline.")
                    .accessibilityIdentifier("privacyDataSummary")
            }
            Section("On-device Storage") {
                Text("Your highest prize, question history, saved games, Study sessions, exams, gameplay statistics and settings are stored locally. Apple device backups may include local app data according to your device settings.")
            }
            Section("Paired iPhone and Watch") {
                Text("Compatible preferences can transfer between your paired devices through Apple's WatchConnectivity framework. A random preference identifier and revision information help resolve changes. These are not advertising identifiers and are not sent to a developer server. Games and gameplay records are independent on each device.")
            }
            Section("Your Choices") {
                Text("You can change music, sound and haptics in Settings. Removing the app removes its local container; Apple backups are managed separately in device settings. The app does not request contacts, location, health records or microphone access.")
            }
            Section("Support and Apple Services") {
                Text("If you choose to contact support, the information you send is used to answer your request. Avoid sending sensitive information. Apple separately processes App Store, TestFlight and diagnostics you choose to share under its policies. The public support tracker is visible to others; never post personal details there.")
            }
            Section("Public Policy and Contact") {
                Text("The public policy also explains support correspondence, deletion requests and GitHub Pages hosting. These links use an internet connection; reading this policy does not require one.")
                Link("Privacy Policy Online", destination: URL(string: "https://sidneytambin-maker.github.io/galleonaire-apple/privacy.html")!)
                    .accessibilityIdentifier("privacyPolicyOnline")
                Link("Galleonaire Support", destination: URL(string: "https://sidneytambin-maker.github.io/galleonaire-apple/")!)
                    .accessibilityIdentifier("supportWebsite")
                Text("Personal project by Sidney Tambin. Policy updated 16 October 2026.")
            }
        }
    }
}

struct LadderView: View {
    @EnvironmentObject private var store: GameStore
    var body: some View {
        SheetContent(title: "Prize Ladder") {
            ForEach(0..<15, id: \.self) { index in
                LadderRung(index: index, game: store.game)
            }
        }
    }
}

private struct LadderRung: View {
    let index: Int
    let game: GameState?
    private var current: Bool { game?.level == index + 1 }
    private var safe: Bool { index == 4 || index == 9 }
    private var finalPrize: Bool { index == 14 }
    private var completed: Bool {
        guard let game else { return false }
        return index + 1 < game.level || ((game.phase == .won || game.phase == .correct) && index + 1 == game.level)
    }
    private var border: Color { current ? Palette.mint : Palette.gold.opacity(safe || finalPrize ? 0.85 : 0.35) }
    private var spokenLabel: String {
        var label = "\(index + 1) of 15. \(galleons(QuestionBank.prizeLadder[index]))."
        if current { label += " Current question." }
        else if completed { label += " Completed." }
        if safe { label += " Guaranteed milestone." }
        if finalPrize { label += " Million-galleon prize." }
        return label
    }
    private var badge: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(current ? Palette.gold : Palette.background)
            RoundedRectangle(cornerRadius: 10).stroke(Palette.gold.opacity(0.7), lineWidth: 1)
            Text("\(index + 1)").font(.system(.headline, design: .serif, weight: .bold))
                .foregroundStyle(current ? Palette.background : Palette.gold)
                .minimumScaleFactor(0.6)
        }.frame(width: 42, height: 46)
    }
    private var details: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(galleons(QuestionBank.prizeLadder[index]))
                .font(.system(.headline, design: .serif, weight: .semibold))
                .foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true)
            Text("\(index + 1) of 15").font(.caption).foregroundStyle(Palette.gold)
            if current { Label("Current question", systemImage: "arrowtriangle.right.fill").font(.caption.bold()).foregroundStyle(Palette.mint) }
            else if completed { Label("Completed", systemImage: "checkmark").font(.caption).foregroundStyle(Palette.mint) }
            if safe { Label("Guaranteed milestone", systemImage: "shield.lefthalf.filled").font(.caption).foregroundStyle(Palette.gold) }
            if finalPrize { Label("Million-galleon prize", systemImage: "crown.fill").font(.caption.bold()).foregroundStyle(Palette.gold) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    var body: some View {
        HStack(alignment: .center, spacing: 12) { badge; details }
            .padding(12)
            .background(LinearGradient(colors: [Palette.panel, Palette.background], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(border, lineWidth: current || finalPrize ? 2 : 1))
            .listRowBackground(Color.clear)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenLabel)
            .accessibilityIdentifier("ladder-level-\(index + 1)")
    }
}

struct RulesView: View {
    @EnvironmentObject private var store: GameStore
    var body: some View {
        TabContent(title: "How to play") {
            Section("The Challenge") {
                Text("Answer fifteen questions to win one million fictional galleons. Each question has four answers and exactly one is correct. There is no time limit.")
                Text("Activate an answer once. A correct answer moves straight to the next question, without a Next Question button or delay. VoiceOver moves straight to the new question. Swipe left to revisit the previous answer and explanation as a separate item. An incorrect answer ends the game and reports the question reached, prize reached and winnings kept.")
                Text("Classic Galleonaire on the main menu starts a challenge across the full library. To play within one bank, choose Book and Film Quizzes, select a bank, then Classic Galleonaire. All fifteen questions and any Swap replacement stay in your selection. Your game saves automatically. Save and Return to Menu lets you explore other modes; Resume Classic brings you back. Play Again uses the same bank. Restarting abandons an unfinished game without banking its prize.")
            }
            Section("Unlimited Study Mode") {
                Text("Choose Book and Film Quizzes, select a bank, then Unlimited Study. All Questions combines all nine banks and carries a series-wide spoiler warning. Whole Series contains only the questions assigned to broader series knowledge.")
                Text("There is no timer and no game over. Immediate feedback tells you whether your answer was correct and gives a source reference. The next question appears automatically after feedback finishes. Use Save and Close to keep your place, or Finish to see your results and answer review.")
                Text("In Settings, Study Mode answer feedback also offers Results at the end. That option records answers neutrally and keeps correctness and scores hidden until you finish. Each session keeps the preference with which it began.")
                Text("Questions do not repeat until you have completed the selected bank. You can then choose Reshuffle and continue or Finish and view results. Save and Close keeps your place without ending the session. Beginning a fresh session finishes the saved session first and preserves its answers and achievements.")
            }
            Section("Prizes") {
                Text("Complete question 5 to guarantee 1,000 galleons; complete question 10 to guarantee 32,000. An incorrect answer ends the game with your guaranteed prize. Walk Away keeps your current winnings.")
                Text("Highest prize reached records your furthest progress, even when you later lose. These are game points, with no real-world value or payment.")
            }
            Section("Three Lifelines") {
                ForEach(Lifeline.allCases) { line in Text("\(line.name). \(line.detail)") }
                Text("Fifty-Fifty leaves only two answer buttons. Ask the Audience adds each vote percentage to its answer button; after Fifty-Fifty, votes are shown as a share of the remaining answers. The audience may be wrong.")
                Text("Swap Question does not restore lifelines already spent. A replacement question starts with all four answers available.")
            }
            Section("Question Sources") {
                Text("The collection has \(store.engine?.bank.questions.count ?? 0) questions across seven books, Whole Series and Movies. Individual book banks avoid later-book knowledge. Whole Series includes official wider lore and bibliography; Movies includes Harry Potter and Fantastic Beasts adaptations. Book and film details may differ. Classic questions become harder as you climb the prize ladder. O.W.L. and N.E.W.T. exams remain separate subject papers covering the full series, revealing marks only after submission.")
            }
        }
    }
}
