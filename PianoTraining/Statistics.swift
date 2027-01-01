import Foundation
import Observation
import os

/// What is counted: the notes of ear training, the chords, the keys of sight reading, the exercises of Technique, and the
/// passages of pieces.
enum Subject: String, CaseIterable, Identifiable {
    case notes, byEar, shift, chords, harmony, leads, theory, keys, transposing, rhythm, technique, fingers, passages, solo, spare, mistakes, others, performing, rapid

    /// Those that this app has the material for, in the order of the categories.
    static let there = Category.allCases.flatMap(\.subjects).filter { ($0 != .leads || LeadBook.isThere) && ($0 != .fingers || Fingering.isThere) && ($0 != .mistakes || Finding.isThere) && ($0 != .spare || Library.isThere) && ($0 != .others || Others.isThere) }

    var id: Self { self }
    /// As on the home screen.
    var title: String { ["notes": "Notes and chords by ear", "byEar": "Playing by ear", "shift": "Transposing by ear", "chords": "Chord notation", "harmony": "Progressions", "leads": "Lead sheets", "theory": "Keys, intervals, analysis", "keys": "Sight reading", "transposing": "Transposing at sight", "rhythm": "Rhythm", "technique": "Scales and exercises", "fingers": "Fingering", "passages": "Learn a piece", "solo": "Improvisation", "spare": "Leaving notes out", "mistakes": "Finding mistakes", "others": "Playing with others", "performing": "Performing", "rapid": "Rapid fire by ear"][rawValue]! }
    /// Played from sheet music at a beat: how much of an exercise is right counts, not whether an answer is.
    var isPlayed: Bool { ![.notes, .byEar, .shift, .chords, .theory, .mistakes, .performing, .rapid].contains(self) }
    /// The player's own verdict can come before the app's; where mistakes are what is asked for, it is the answer. A performance is not interrupted by a question, and nothing stands between two questions in rapid fire.
    var hasVerdict: Bool { ![.mistakes, .performing, .rapid].contains(self) }
    /// One at the very start finds where to begin. Pieces have no levels, and rapid fire begins with five white keys.
    var hasCheckUp: Bool { ![.passages, .performing, .rapid].contains(self) }
    /// A performance goes on to its end: no pedal and no button pauses it.
    var pauses: Bool { self != .performing }
}

/// The six categories: a card of the home screen each, and the order of every list. A new training is one word in its line.
enum Category: String, CaseIterable, Identifiable {
    case reading = "Reading", listening = "Listening", theory = "Theory", technique = "Technique", music = "Making music", pieces = "Pieces"

    var id: Self { self }

    var subjects: [Subject] {
        switch self {
        case .reading: [.keys, .spare, .leads, .transposing]
        case .listening: [.notes, .rapid, .byEar, .shift, .mistakes]
        case .theory: [.chords, .harmony, .theory]
        case .technique: [.technique, .fingers, .rhythm]
        case .music: [.solo, .others]
        case .pieces: [.passages, .performing]
        }
    }

    /// Those of them that belong to it.
    func among(_ all: [Subject]) -> [Subject] { subjects.filter(all.contains) }
    /// The categories that have one of them.
    static func of(_ all: [Subject]) -> [Category] { allCases.filter { !$0.among(all).isEmpty } }
}

struct Tally: Codable, Equatable {
    /// 1 for a right answer; in sight reading also a half, for a yellow note.
    var points = 0.0
    var count = 0
    var errors: Double { Double(count) - points }

    static func + (a: Tally, b: Tally) -> Tally { Tally(points: a.points + b.points, count: a.count + b.count) }
}

/// Counts the answers for each note, chord and key: in the session and on every day. Each day is a file of its own,
/// written at each answer, so that a long history costs nothing while playing. Also the time spent on each training.
@MainActor @Observable
final class Statistics {
    /// By day ("2026-12-25"), then by subject and item: "notes 60", "chords 9:m7", "keys 22".
    private var days: [String: [String: Tally]] = [:]
    /// Since a training was last entered, by item.
    private var sessions: [Subject: [String: Tally]] = [:]
    /// The day of the running session, and what was counted on it before.
    @ObservationIgnored private var today = (name: "", before: [String: Tally]())
    /// What the sessions had counted when a new day began in them; a check's own day does not turn.
    @ObservationIgnored private var earlier: [Subject: [String: Tally]] = [:]
    @ObservationIgnored private var isLive = false
    /// Seconds spent, by day and subject; a file of its own beside the days' folder.
    private(set) var times: [String: [String: Double]] = [:]
    /// The last sign of practice, and the seconds that are not in `times` yet.
    @ObservationIgnored private var active: (subject: Subject, at: Date)?
    @ObservationIgnored private var pending = 0.0
    /// A longer time without a key is no practice, in seconds.
    var idle = UserDefaults.standard.object(forKey: "idle") as? Int ?? 30 {
        didSet { UserDefaults.standard.set(idle, forKey: "idle") }
    }
    /// Minutes a day for each training; 0 for none.
    var targets = UserDefaults.standard.dictionary(forKey: "targets") as? [String: Int] ?? [:] {
        didSet { UserDefaults.standard.set(targets, forKey: "targets") }
    }
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let queue = DispatchQueue(label: "statistics")
    /// Every answer and note, beside the days' folder.
    @ObservationIgnored let notes: NoteLog

    init(_ folder: URL = .applicationSupportDirectory.appending(path: "statistics")) {
        self.folder = folder
        notes = NoteLog(folder.deletingLastPathComponent().appending(path: "notes"))
        if let old = Kept.read([String: [String: Double]].self, timesFile, "the minutes of each day") { times = old }
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "json" {
            let day = file.deletingPathExtension().lastPathComponent
            if let own = Kept.read([String: Tally].self, file, "the answers of " + day) { days[day] = Dictionary(own.map { (Self.moved($0), $1) }, uniquingKeysWith: +) }
        }
    }

    /// Until version 34 the kinds of question besides single notes were counted for Playing by ear.
    private static func moved(_ name: String) -> String {
        guard name.hasPrefix("byEar "), Quiz.kind(String(name.dropFirst(6)))?.place == .notes else { return name }
        return "notes " + name.dropFirst(6)
    }

    /// `now`: the checks set another day.
    func begin(_ subject: Subject, now: Date? = nil) {
        sessions[subject] = [:]
        (earlier, isLive) = ([:], now == nil)
        let name = Self.name(now ?? .practice)
        today = (name, days[name] ?? [:])
    }

    /// A session that runs into a new day: what was counted until then stays with the day before.
    private func turn() {
        let name = Self.name(.practice)
        guard isLive, name != today.name, !today.name.isEmpty else { return }
        earlier = sessions
        today = (name, days[name] ?? [:])
    }

    func add(_ subject: Subject, _ answers: [(item: String, right: Bool)]) {
        var tallies = sessions[subject] ?? [:]
        for answer in answers { tallies[answer.item, default: Tally()] = tallies[answer.item, default: Tally()] + Tally(points: answer.right ? 1 : 0, count: 1) }
        set(subject, tallies)
    }

    /// Replaces what the session has counted.
    func set(_ subject: Subject, _ tallies: [String: Tally]) {
        guard tallies != sessions[subject] else { return }
        turn()
        sessions[subject] = tallies
        let old = earlier[subject] ?? [:]
        let session = Dictionary(uniqueKeysWithValues: tallies.map { name, own in ("\(subject.rawValue) \(name)", Tally(points: own.points - (old[name]?.points ?? 0), count: own.count - (old[name]?.count ?? 0))) }.filter { $1.count > 0 })
        let day = today.before.merging(session, uniquingKeysWith: +), file = folder.appending(path: today.name + ".json")
        days[today.name] = day
        queue.async { [folder] in
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try JSONEncoder().encode(day).write(to: file, options: .atomic)
            } catch {
                log.error("statistics not written: \(error, privacy: .public)")
            }
        }
    }

    func session(_ subject: Subject) -> [String: Tally] { sessions[subject] ?? [:] }

    /// Every day with answers, the first one first.
    func history(_ subject: Subject) -> [(day: Date, tallies: [String: Tally])] {
        let start = subject.rawValue + " "
        return days.sorted { $0.key < $1.key }.compactMap { name, day in
            let mine = day.filter { $0.key.hasPrefix(start) }.map { (String($0.key.dropFirst(start.count)), $0.value) }
            guard !mine.isEmpty, let date = Self.date(name) else { return nil }
            return (date, Dictionary(uniqueKeysWithValues: mine))
        }
    }

    func allTime(_ subject: Subject) -> [String: Tally] {
        history(subject).reduce(into: [:]) { $0.merge($1.tallies, uniquingKeysWith: +) }
    }

    static func name(_ day: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    static func date(_ name: String) -> Date? {
        let parts = name.split(separator: "-").compactMap { Int($0) }
        return parts.count == 3 ? Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) : nil
    }

    // MARK: Time

    private var timesFile: URL { folder.deletingLastPathComponent().appending(path: "times.json") }

    /// A sign of practice: a key or pedal moved, or the app counts off or plays while nothing is wanted of the keys. The time since the last sign
    /// counts unless it was too long: so much of it is the answer.
    @discardableResult func practise(_ subject: Subject, now: Date = .now) -> Double {
        let gap = waited(subject, now: now)
        pending += gap
        active = (subject, now)
        Date.practised(at: now)
        Notices.shared.practised(gap, now: now)
        Returning.shared.practised(gap, day: Self.name(.practice(at: now)))
        if pending >= 10 { keep(now) }
        return gap
    }

    /// What the time since the last sign counts, if the next one comes now.
    func waited(_ subject: Subject, now: Date = .now) -> Double {
        guard let active, active.subject == subject else { return 0 }
        let gap = now.timeIntervalSince(active.at)
        return gap > 0 && gap <= Double(idle) ? gap : 0
    }

    /// A pause, the training was left, or its page is covered.
    @discardableResult func rest(now: Date = .now) -> Double {
        guard let subject = active?.subject else { return 0 }
        let gap = practise(subject, now: now)
        keep(now)
        active = nil
        return gap
    }

    private func keep(_ now: Date) {
        guard pending > 0, let active else { return }
        times[Self.name(.practice(at: now)), default: [:]][active.subject.rawValue, default: 0] += pending
        pending = 0
        queue.async { [times, timesFile] in
            do {
                try FileManager.default.createDirectory(at: timesFile.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(times).write(to: timesFile, options: .atomic)
            } catch {
                log.error("times not written: \(error, privacy: .public)")
            }
        }
    }

    func seconds(_ subject: Subject, on day: Date) -> Double { times[Self.name(day)]?[subject.rawValue] ?? 0 }

    /// Of today with what runs now: the number that the home screen shows once the page is left.
    func today(_ subject: Subject, now: Date = .now) -> Double {
        seconds(subject, on: .practice(at: now)) + (active?.subject == subject ? pending : 0) + waited(subject, now: now)
    }

    /// Seconds a day that are wanted; nothing where there is no target.
    func target(_ subject: Subject) -> Double? {
        // The first three trainings began with one.
        let minutes = targets[subject.rawValue] ?? ([.notes, .chords, .keys].contains(subject) ? 10 : 0)
        return minutes > 0 ? Double(minutes) * 60 : nil
    }

    func isReached(_ subject: Subject, on day: Date) -> Bool { target(subject).map { seconds(subject, on: day) >= $0 } ?? false }

    /// The last days, today at the end.
    static func last(_ count: Int, now: Date = .practice) -> [Date] {
        let today = Calendar.current.startOfDay(for: now)
        return (0..<count).reversed().map { Calendar.current.date(byAdding: .day, value: -$0, to: today)! }
    }

    /// The days with practice, the first one first: any time, or any answers.
    var practised: [Date] {
        Set(days.filter { !$0.value.isEmpty }.keys).union(times.filter { $0.value.values.contains { $0 > 0 } }.keys).compactMap(Self.date).sorted()
    }

    /// Days with practice one after the other: up to today, or yesterday while there is none today, and the most ever.
    func streak(now: Date = .practice) -> (now: Int, longest: Int) {
        let calendar = Calendar.current, all = practised
        var run = 0, longest = 0, last: Date?
        for day in all {
            run = last.map { calendar.date(byAdding: .day, value: 1, to: $0) == day } == true ? run + 1 : 1
            (longest, last) = (max(longest, run), day)
        }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now))!
        return (last.map { $0 >= yesterday } == true ? run : 0, longest)
    }

    /// Waits until all is on the disk.
    func flush() { queue.sync {} }
}

extension Subject {
    /// Notes count by their name, in whichever octave.
    func name(_ item: String) -> String? {
        switch self {
        case .notes: return Int(item).map { keyNames[$0 % 12] } ?? Quiz.name(item)
        case .byEar, .shift, .theory: return Quiz.name(item)
        case .keys: return Int(item).map { MusicKey(rawValue: $0).name }
        case .chords:
            return Chord(id: item)?.symbol
        // One that was made of the user's own music stands there with its name.
        case .technique: return Drill(item)?.name ?? (item.contains(" ") ? item : nil)
        case .harmony: return Harmony.name(item)
        case .solo: return Solo.name(item)
        case .leads: return Leads.name(item)
        case .spare: return SpareStep(rawValue: item)?.name
        case .transposing: return Transposing.name(item)
        case .others: return OthersStep.split(item).map { "\($0.step.name), stage \($0.stage)" }
        case .rhythm: return Rhythm.name(item)
        case .fingers: return Fingering.split(item)?.stage.name
        case .passages: return item
        case .performing: return Performing.Step(rawValue: item)?.name
        case .mistakes: return Finding.name(item)
        case .rapid: return Rapid.name(item)
        }
    }

    /// The tallies by name, the most errors first; with as many errors, the one with fewer answers.
    func ranked(_ tallies: [String: Tally]) -> [(name: String, tally: Tally)] {
        var named: [String: Tally] = [:]
        for (item, tally) in tallies { if let name = name(item) { named[name, default: Tally()] = named[name, default: Tally()] + tally } }
        return named.map { (name: $0, tally: $1) }
            .sorted { ($1.tally.errors, $0.tally.count, $0.name) < ($0.tally.errors, $1.tally.count, $1.name) }
    }
}

/// "1 h 5 min", "12 min", "< 1 min".
func spoken(_ seconds: Double) -> String {
    let minutes = Int((seconds / 60).rounded())
    if minutes == 0 { return seconds > 0 ? "< 1 min" : "0 min" }
    return minutes < 60 ? "\(minutes) min" : minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
}

extension Settings {
    /// Before a new exercise of this training; off where reading is what is trained.
    subscript(practice subject: Subject) -> PracticeRound {
        get { switch subject { case .rhythm: rhythm.practice; case .technique: technique.practice; case .passages: playing.practice; case .harmony: harmony.practice; default: .off } }
        set { switch subject { case .rhythm: rhythm.practice = newValue; case .technique: technique.practice = newValue; case .passages: playing.practice = newValue; case .harmony: harmony.practice = newValue; default: break } }
    }
    /// The trainings whose tempo the app changes by itself, and the slowest one of each, in beats a minute; 0: as slow as the app plays.
    static let paced: [Subject] = [.keys, .rhythm, .technique, .harmony, .leads, .transposing, .solo, .passages, .others, .fingers]
    subscript(slowest subject: Subject) -> Int {
        get {
            switch subject {
            case .keys: slowest; case .rhythm: rhythm.slowest; case .technique: technique.slowest; case .harmony: harmony.slowest; case .leads: leads.slowest
            case .transposing: transposing.slowest; case .solo: solo.slowest; case .passages: playing.slowest; case .others: others.slowest; case .fingers: fingering.slowest; default: 0
            }
        }
        set {
            switch subject {
            case .keys: slowest = newValue; case .rhythm: rhythm.slowest = newValue; case .technique: technique.slowest = newValue; case .harmony: harmony.slowest = newValue; case .leads: leads.slowest = newValue
            case .transposing: transposing.slowest = newValue; case .solo: solo.slowest = newValue; case .passages: playing.slowest = newValue
            case .others: others.slowest = newValue; case .fingers: fingering.slowest = newValue; default: break
            }
        }
    }
}
