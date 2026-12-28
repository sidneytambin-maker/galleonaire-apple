import Foundation

public enum LibraryCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case book1, book2, book3, book4, book5, book6, book7, series, movies
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .book1: "Harry Potter and the Philosopher's Stone"
        case .book2: "Harry Potter and the Chamber of Secrets"
        case .book3: "Harry Potter and the Prisoner of Azkaban"
        case .book4: "Harry Potter and the Goblet of Fire"
        case .book5: "Harry Potter and the Order of the Phoenix"
        case .book6: "Harry Potter and the Half-Blood Prince"
        case .book7: "Harry Potter and the Deathly Hallows"
        case .series: "Harry Potter: Whole Series"
        case .movies: "Harry Potter: Movies"
        }
    }
    public var number: Int? { Self.allCases.firstIndex(of: self).flatMap { $0 < 7 ? $0 + 1 : nil } }
    public var subtitle: String {
        if let number { return "Book \(number) · Knowledge from this book only" }
        return self == .series ? "Across the saga, its bibliography and official wider lore" : "Harry Potter and Fantastic Beasts adaptations"
    }
    public var symbol: String {
        switch self {
        case .book1: "sparkles"
        case .book2: "key.fill"
        case .book3: "moon.stars.fill"
        case .book4: "flame.fill"
        case .book5: "bird.fill"
        case .book6: "drop.fill"
        case .book7: "triangle"
        case .series: "books.vertical.fill"
        case .movies: "film.fill"
        }
    }
}

public struct LibraryBank: Codable, Sendable {
    public let schemaVersion: Int
    public let questions: [Question]
    public static func bundled() throws -> Self {
        guard let url = Bundle.module.url(forResource: "library-bank", withExtension: "json") else {
            throw GameError.invalidBank("missing reviewed library")
        }
        let bank = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard bank.schemaVersion == 1, bank.questions.allSatisfy({ $0.libraryCategory != nil }) else {
            throw GameError.invalidBank("library classifications")
        }
        return bank
    }
}

extension Question {
    func reordered(_ order: [Int]) -> Question {
        Question(id: id, level: level, difficulty: difficulty, category: category, text: text,
                 answers: order.map { answers[$0] }, correctIndex: order.firstIndex(of: correctIndex)!,
                 explanation: explanation, source: source, sourceURL: sourceURL, factKey: factKey,
                 libraryCategory: libraryCategory)
    }
}

public enum StudyScope: String, Codable, CaseIterable, Identifiable, Sendable {
    case book1, book2, book3, book4, book5, book6, book7, series, movies, all
    public var id: String { rawValue }
    public var category: LibraryCategory? { LibraryCategory(rawValue: rawValue) }
    public var name: String { category?.name ?? "All Questions" }
    public init(category: LibraryCategory) { self = Self(rawValue: category.rawValue)! }
    public var warning: String {
        if let number = category?.number { return "Includes spoilers within Book \(number). No later-book knowledge is needed." }
        return self == .all ? "All Questions combines every book, Whole Series and Movies category. Contains series-wide spoilers." : "Contains series-wide spoilers."
    }
}

public struct StudySession: Codable, Equatable, Sendable, Identifiable {
    public var id = UUID()
    public let scope: StudyScope
    public var deck: [String]
    public var index: Int
    public var cycle = 1
    /// Already shuffled content is frozen until this question has been answered and continued.
    public var question: Question
    public var selectedAnswer: Int?
    public var answers = AnswerRecord()
    public var random: RandomState
    public var wasCorrect: Bool { selectedAnswer == question.correctIndex }
    public var isValid: Bool {
        !deck.isEmpty && Set(deck).count == deck.count && deck.indices.contains(index) &&
        deck[index] == question.id && cycle > 0 && answers.isValid &&
        question.answers.count == 4 && (0..<4).contains(question.correctIndex) &&
        (selectedAnswer.map { (0..<4).contains($0) } ?? true) &&
        (scope.category == nil || question.libraryCategory == scope.category)
    }
}

public struct LearningRecord: Codable, Equatable, Sendable {
    public var answers = AnswerRecord()
    public var currentStreak = 0
    public var bestStreak = 0
    public var categories: [LibraryCategory: AnswerRecord] = [:]
    public var playingDays: Set<String> = []
    public init() {}
    mutating func record(_ question: Question, correct: Bool, at now: Date, calendar: Calendar) {
        answers.record(correct)
        currentStreak = correct ? currentStreak + 1 : 0
        bestStreak = max(bestStreak, currentStreak)
        if let category = question.libraryCategory { categories[category, default: AnswerRecord()].record(correct) }
        playingDays.insert(Self.day(now, calendar: calendar))
    }
    public static func day(_ date: Date, calendar: Calendar) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let c = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    public func dailyStreak(at now: Date = Date(), calendar: Calendar = .current) -> (current: Int, longest: Int) {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let formatter = DateFormatter()
        formatter.calendar = utc; formatter.timeZone = utc.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        let dates = playingDays.compactMap { formatter.date(from: $0) }.sorted()
        var best = 0, run = 0, previous: Date?
        for date in dates {
            run = previous.map { utc.dateComponents([.day], from: $0, to: date).day == 1 } == true ? run + 1 : 1
            best = max(best, run); previous = date
        }
        guard let last = dates.last, let today = formatter.date(from: Self.day(now, calendar: calendar)) else { return (0, best) }
        let distance = utc.dateComponents([.day], from: last, to: today).day ?? -1
        return ((0...1).contains(distance) ? run : 0, best)
    }
    public var isValid: Bool {
        answers.isValid && currentStreak >= 0 && bestStreak >= currentStreak && bestStreak <= answers.correct &&
        categories.values.allSatisfy(\.isValid) &&
        categories.values.reduce(0) { $0 + $1.answered } <= answers.answered &&
        playingDays.allSatisfy { $0.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil }
    }
}

public struct PlayerProgress: Codable, Equatable, Sendable {
    public var overall = LearningRecord()
    public var classic = LearningRecord()
    public var study = LearningRecord()
    public var studySessionsCompleted = 0
    /// Consecutive correct responses per question: two means mastered; zero means further practice.
    public var mastery: [String: Int] = [:]
    public init(legacy: GameStatistics? = nil) {
        if let legacy {
            classic.answers = legacy.answers; classic.currentStreak = legacy.currentStreak
            classic.bestStreak = legacy.bestStreak; overall = classic
        }
    }
    public var mastered: Int { mastery.values.filter { $0 >= 2 }.count }
    public var practice: Int { mastery.values.filter { $0 == 0 }.count }
    mutating func record(_ q: Question, correct: Bool, studying: Bool, at now: Date, calendar: Calendar) {
        overall.record(q, correct: correct, at: now, calendar: calendar)
        if studying { study.record(q, correct: correct, at: now, calendar: calendar) }
        else { classic.record(q, correct: correct, at: now, calendar: calendar) }
        mastery[q.id] = correct ? min(2, mastery[q.id, default: 0] + 1) : 0
    }
    public var isValid: Bool {
        overall.isValid && classic.isValid && study.isValid && studySessionsCompleted >= 0 &&
        overall.answers.answered == classic.answers.answered + study.answers.answered &&
        overall.answers.correct == classic.answers.correct + study.answers.correct &&
        mastery.values.allSatisfy { (0...2).contains($0) }
    }
}

extension GameEngine {
    public var progress: PlayerProgress { archive.playerProgress ?? PlayerProgress(legacy: archive.statistics) }
    public var study: StudySession? { archive.study }

    public mutating func beginStudy(_ scope: StudyScope, seed: UInt64 = UInt64.random(in: 0...UInt64.max)) throws {
        var random = RandomState(seed: seed)
        let deck = bank.questions.filter { scope.category == nil || $0.libraryCategory == scope.category }.map(\.id).shuffled(using: &random)
        guard let id = deck.first, let q = bank.question(id) else { throw GameError.noQuestion }
        archive.study = StudySession(scope: scope, deck: deck, index: 0,
                                     question: q.reordered(Array(0..<4).shuffled(using: &random)), random: random)
    }
    @discardableResult public mutating func answerStudy(_ answer: Int, questionID: String, at now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard var session = study, session.question.id == questionID, session.selectedAnswer == nil,
              (0..<4).contains(answer) else { return false }
        session.selectedAnswer = answer
        let success = answer == session.question.correctIndex
        session.answers.record(success)
        var updated = progress
        updated.record(session.question, correct: success, studying: true, at: now, calendar: calendar)
        archive.playerProgress = updated; archive.study = session
        return true
    }
    @discardableResult public mutating func nextStudyQuestion() throws -> Bool {
        guard var session = study, session.selectedAnswer != nil else { return false }
        session.index += 1
        if session.index == session.deck.count {
            let previous = session.question.id
            session.deck = bank.questions.filter { session.scope.category == nil || $0.libraryCategory == session.scope.category }.map(\.id).shuffled(using: &session.random)
            if session.deck.count > 1, session.deck.first == previous { session.deck.swapAt(0, 1) }
            session.index = 0; session.cycle += 1
        }
        guard let q = bank.question(session.deck[session.index]) else { throw GameError.noQuestion }
        session.question = q.reordered(Array(0..<4).shuffled(using: &session.random))
        session.selectedAnswer = nil; archive.study = session
        return true
    }
    @discardableResult public mutating func finishStudy() -> Bool {
        guard let session = study else { return false }
        var updated = progress
        if session.answers.answered > 0 { updated.studySessionsCompleted += 1 }
        archive.playerProgress = updated; archive.study = nil
        return true
    }
}
