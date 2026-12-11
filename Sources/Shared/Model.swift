import Foundation

struct Entry: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var date = Date()          // the day the entry is about; editable
    var text = ""
    var tags: [String] = []
    var photoIDs: [UUID] = []
    var starred = false
    var created = Date()
    var modified = Date()
    /// Optional so entries saved before voice notes existed still decode.
    var audioNotes: [AudioNote]?
    var location: EntryLocation?
    var weather: EntryWeather?

    var audio: [AudioNote] {
        get { audioNotes ?? [] }
        set { audioNotes = newValue.isEmpty ? nil : newValue }
    }

    var isEmpty: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && photoIDs.isEmpty && audio.isEmpty
    }

    /// Stores a finished transcript on its voice note and adds it to the entry text.
    mutating func apply(transcript: String, to audioID: UUID) {
        guard let i = audio.firstIndex(where: { $0.id == audioID }), audio[i].transcript == nil else { return }
        audio[i].transcript = transcript
        let t = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = body.isEmpty ? t : body + "\n" + t
    }

    /// First non-empty line, as Day One shows it.
    var title: String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return line.trimmingCharacters(in: CharacterSet(charactersIn: "# ").union(.whitespaces))
    }

    var preview: String {
        let lines = text.split(whereSeparator: \.isNewline).dropFirst()
        return lines.joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return true }
        return text.localizedCaseInsensitiveContains(q) || tags.contains { $0.localizedCaseInsensitiveContains(q) }
    }
}

struct AudioNote: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var duration: Double
    var recorded = Date()
    /// Nil while transcribing; "" when nothing was recognised.
    var transcript: String?
    var language: String?
}

/// Something counted in days (e.g. "Pt"), optionally with the money it saves. Sealed and synced like an entry.
/// It counts either every day since its start, or only the days marked for it (from the calendar, an entry or its card).
/// A "days till" counts down to a date instead (`counting == .daysTill`, `target`), optionally every year.
struct Streak: Codable, Identifiable, Hashable, Sendable {
    enum Counting: String, Codable, Sendable { case everyDay, markedDays, daysTill }

    /// An earlier run, ended by starting over.
    struct Run: Codable, Hashable, Sendable {
        var start: Date
        var end: Date
        var marked: Int?      // marked days in the run, for a streak that counts marked days
        var days: Int { marked ?? Streak.days(from: start, to: end) }
    }
    /// `amount` saved for every `everyDays` days in a row, e.g. $65 every 2 days.
    struct Savings: Codable, Hashable, Sendable {
        var amount: Decimal
        var everyDays: Int
        var currency: String
        func saved(days: Int) -> Decimal { Decimal(days / max(everyDays, 1)) * amount }
    }
    var id = UUID()
    var name = ""
    var symbol = "flame"
    var start = Date()        // when the current run began
    var past: [Run] = []      // newest last
    var savings: Savings?
    var modified = Date()
    var counting: Counting?   // nil: every day (streaks saved before marked days existed decode)
    var marks: Set<String>?   // marked days as "yyyy-MM-dd" in the local calendar
    var target: Date?         // days till: the day counted down to
    var yearly: Bool?         // days till: the same day every year (a birthday)
    var weekly: Bool?         // also show the days counted this week and the days till next week

    /// Days counted this week (Monday or Sunday first, as the calendar has it), up to today.
    func daysThisWeek(on now: Date = .now) -> Int {
        let cal = Calendar.current
        guard let week = cal.dateInterval(of: .weekOfYear, for: now) else { return 0 }
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: week.start) }.filter { counts($0, now: now) }.count
    }

    /// Days left before next week begins: 1 on the last day of the week.
    static func daysTillNextWeek(from now: Date = .now) -> Int {
        let cal = Calendar.current
        guard let week = cal.dateInterval(of: .weekOfYear, for: now) else { return 0 }
        return cal.dateComponents([.day], from: cal.startOfDay(for: now), to: week.end).day ?? 0
    }

    var countsMarkedDays: Bool { counting == .markedDays }
    var isDaysTill: Bool { counting == .daysTill }

    /// Days till: the day counted down to, from today. A yearly one moves to next year once its day has passed.
    func nextTarget(after now: Date = .now) -> Date? {
        guard let target else { return nil }
        let cal = Calendar.current
        let day = cal.startOfDay(for: target)
        guard yearly == true else { return day }
        let today = cal.startOfDay(for: now)
        let md = cal.dateComponents([.month, .day], from: day)
        return cal.nextDate(after: cal.date(byAdding: .day, value: -1, to: today)!, matching: md,
                            matchingPolicy: .nextTimePreservingSmallerComponents) ?? day
    }

    /// Days till: days left until the target (0 on the day, negative once it has passed).
    func daysLeft(on now: Date = .now) -> Int? {
        guard let next = nextTarget(after: now) else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: now), to: next).day
    }

    /// Days till: whether `date` is the day counted down to (every year's, for a yearly one).
    func isTarget(_ date: Date) -> Bool {
        guard isDaysTill, let target else { return false }
        if yearly == true {
            let cal = Calendar.current
            let (a, b) = (cal.dateComponents([.month, .day], from: target), cal.dateComponents([.month, .day], from: date))
            return a.month == b.month && a.day == b.day && date >= cal.startOfDay(for: target)
        }
        return Self.dayKey(date) == Self.dayKey(target)
    }

    static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    func isMarked(_ date: Date) -> Bool { marks?.contains(Self.dayKey(date)) ?? false }

    /// Whether `date` counts for this streak: a marked day, or a day of the current or an earlier run.
    func counts(_ date: Date, now: Date = .now) -> Bool {
        let key = Self.dayKey(date)
        guard !isDaysTill, key <= Self.dayKey(now) else { return false }
        if countsMarkedDays { return isMarked(date) }
        if key >= Self.dayKey(start) { return true }
        return past.contains { key >= Self.dayKey($0.start) && key < Self.dayKey($0.end) }
    }

    mutating func toggleMark(_ date: Date) {
        var set = marks ?? []
        let key = Self.dayKey(date)
        if set.contains(key) { set.remove(key) } else { set.insert(key) }
        marks = set
    }

    /// Days still to go before the next amount is saved.
    var daysToNextSaving: Int? {
        guard let savings else { return nil }
        let every = max(savings.everyDays, 1)
        return every - days() % every
    }

    /// Marked days from `from` to `to`, both included (the keys sort like dates).
    private func marked(from: Date, to: Date) -> Int {
        let (a, b) = (Self.dayKey(from), Self.dayKey(to))
        return (marks ?? []).filter { $0 >= a && $0 <= b }.count
    }

    /// Whole days between two moments, counted by calendar day: since yesterday is 1 day.
    static func days(from start: Date, to end: Date) -> Int {
        let c = Calendar.current
        return max(0, c.dateComponents([.day], from: c.startOfDay(for: start), to: c.startOfDay(for: end)).day ?? 0)
    }

    func days(on now: Date = .now) -> Int {
        // Marked days have no start: every marked day counts, or since the last start over.
        countsMarkedDays ? marked(from: past.isEmpty ? .distantPast : start, to: now) : Self.days(from: start, to: now)
    }
    func best(on now: Date = .now) -> Int { max(days(on: now), past.map(\.days).max() ?? 0) }
    func saved(on now: Date = .now) -> Decimal { savings?.saved(days: days(on: now)) ?? 0 }
    /// This run plus every earlier one.
    func savedInTotal(on now: Date = .now) -> Decimal {
        guard let savings else { return 0 }
        return past.reduce(saved(on: now)) { $0 + savings.saved(days: $1.days) }
    }

    /// Ends the current run now and begins a new one.
    mutating func startOver(at now: Date = .now) {
        // A day marked today belongs to the new run, not to both.
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        past.append(Run(start: start, end: now, marked: countsMarkedDays ? marked(from: start, to: yesterday) : nil))
        start = now
    }
}

/// A note written without unlocking, as sealed into the drop box. Becomes an entry at the next unlock.
struct QuickNote: Codable, Sendable {
    struct Photo: Codable, Sendable {
        var id = UUID()
        var jpeg: Data
    }
    /// A recording handed over with its transcript (e.g. from a voice recorder via hushbook-mcp).
    struct Audio: Codable, Sendable {
        var id = UUID()
        var data: Data
        var duration: Double
        var transcript: String?
    }
    var id = UUID()
    var date = Date()
    var text: String
    var photos: [Photo]
    var location: EntryLocation?
    var audio: [Audio]? = nil   // optional: notes sealed before audio existed still decode
}

/// What is stored on disk and in iCloud for an entry: the sealed JSON plus a plaintext modification time used to
/// resolve edit conflicts without the key (CloudKit records its own modification times anyway).
struct EntryEnvelope: Codable, Sendable {
    var modified: Date
    var sealed: Data
}

enum RecordName {
    static let vault = "vault"
    static func entry(_ id: UUID) -> String { "entry-\(id.uuidString)" }
    static func photo(_ id: UUID) -> String { "photo-\(id.uuidString)" }
    static func audio(_ id: UUID) -> String { "audio-\(id.uuidString)" }
    static func quickNote(_ id: UUID) -> String { "quicknote-\(id.uuidString)" }   // never synced; only seals
    static func streak(_ id: UUID) -> String { "streak-\(id.uuidString)" }

    enum Parsed { case vault, entry(UUID), photo(UUID), audio(UUID), streak(UUID), unknown }
    static func parse(_ name: String) -> Parsed {
        if name == vault { return .vault }
        if name.hasPrefix("entry-"), let id = UUID(uuidString: String(name.dropFirst(6))) { return .entry(id) }
        if name.hasPrefix("photo-"), let id = UUID(uuidString: String(name.dropFirst(6))) { return .photo(id) }
        if name.hasPrefix("audio-"), let id = UUID(uuidString: String(name.dropFirst(6))) { return .audio(id) }
        if name.hasPrefix("streak-"), let id = UUID(uuidString: String(name.dropFirst(7))) { return .streak(id) }
        return .unknown
    }
}

enum DiaryFilter: Hashable {
    case all, starred, onThisDay, tag(String)
}

enum DiaryLayout: String, CaseIterable, Identifiable {
    case list = "List", calendar = "Calendar", media = "Media", map = "Map", streaks = "Streaks"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .list: "list.bullet"
        case .calendar: "calendar"
        case .media: "photo.on.rectangle"
        case .map: "map"
        case .streaks: "flame"
        }
    }
}
