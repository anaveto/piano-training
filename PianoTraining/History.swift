import Foundation

/// What was played, heard and asked, out of the record (NoteLog.swift): one entry for the same thing on one day, with every try at it, the last one first.
enum History {
    /// A line of the record, of whatever kind: what this page needs of it. Lines of earlier versions lack some of it.
    struct Line: Decodable, Equatable, Sendable {
        var at = 0.0, kind = ""
        /// Of an answer: the item, or the chord; its key, or the chord as it was written; the notes that were asked for and those that were struck.
        var chord: String?, symbol: String?, asked: [Int] = [], played: [Int] = [], right: Bool?
        /// Of an exercise, as NoteLog.Exercise has it.
        var exercise: String?, key: Int?, tempo: Int?, hand: Int?, share: Double?, notes: [[Int]] = [], wrong: [[Int]] = [], again: Bool?
        /// Of a take of Performing.
        var step: String?, piece: String?, work: String?, bars: [Int]?
        /// Since there is a history: what it was called, where each note ended and the metre; the tune that a question was from, and what was said of it at the end; of what was left the training and how.
        var title: String?, ends: [Int]?, metre: [Int]?, source: String?, says: String?, training: String?, how: String?
        var automatic: Bool?

        private enum Name: String, CodingKey { case at, kind, chord, symbol, notes, played, right, exercise, key, tempo, hand, share, wrong, again, step, piece, work, bars, title, ends, metre, source, says, training, how, automatic }

        init() {}
        init(from decoder: Decoder) throws {
            let own = try decoder.container(keyedBy: Name.self)
            func read<T: Decodable>(_ name: Name, _ type: T.Type = T.self) -> T? { try? own.decodeIfPresent(T.self, forKey: name) }
            (at, kind) = (try own.decode(Double.self, forKey: .at), try own.decode(String.self, forKey: .kind))
            (chord, symbol, right, played) = (read(.chord), read(.symbol), read(.right), read(.played) ?? [])
            // An answer has a row of keys there, an exercise a row for each note.
            (asked, notes) = (read(.notes) ?? [], read(.notes) ?? [])
            (exercise, key, tempo, hand, share) = (read(.exercise), read(.key), read(.tempo), read(.hand), read(.share))
            (wrong, again, step, piece, work, bars) = (read(.wrong) ?? [], read(.again), read(.step), read(.piece), read(.work), read(.bars))
            (title, ends, metre, source, says) = (read(.title), read(.ends), read(.metre), read(.source), read(.says))
            (training, how, automatic) = (read(.training), read(.how), read(.automatic))
            // The practice round of a question by ear names its item as an exercise and has a row for each note.
            if kind == "practice round", let item = exercise, Quiz.kind(item) != nil { (chord, asked, exercise) = (item, notes.compactMap { $0.count > 1 ? $0[1] : nil }, nil) }
        }

        /// The key of a question stands where a chord has its symbol.
        var tone: MusicKey? { (key ?? symbol.flatMap { Int($0) }).flatMap { (0..<30).contains($0) ? MusicKey(rawValue: $0) : nil } }
        /// The same question: the same thing asked with the same notes in the same key.
        var question: String { "\(chord ?? "") \(asked.map(String.init).joined(separator: ".")) \(symbol ?? tone.map { "\($0.rawValue)" } ?? "")" }
    }

    /// One try: how it went, or that it was left.
    struct Try: Equatable, Sendable {
        enum End: Equatable, Sendable { case graded, free, round, left(String) }
        let line: Line, end: End
        /// Of a question by ear that is still to be answered: nothing says what it was.
        var isOpen = false
        var at: Date { Date(timeIntervalSince1970: line.at) }
        /// 0 to 1; of a question 0 or 1; nothing for what was not graded.
        var share: Double? { end == .graded || end == .free ? line.share ?? line.right.map { $0 ? 1 : 0 } : nil }
    }

    struct Entry: Identifiable, Equatable, Sendable {
        let day: String, subject: Subject
        /// What it is: the exercise without what only changes how it is shown, or the item of a question.
        let what: String
        let key: MusicKey?
        /// The last one at the end.
        var tries: [Try]

        /// A question by ear that is still to be answered, when the user wants to know what it was.
        var told: Entry {
            let what = History.thing(last, subject)
            return Entry(day: day, subject: subject, what: what, key: History.key(last, subject, what), tries: tries.map { Try(line: $0.line, end: $0.end) })
        }

        var id: String { "\(day) \(subject.rawValue) \(what) \(key?.rawValue ?? -1)" }
        var last: Line { tries.last!.line }
        var isQuestion: Bool { subject.isByEar || tries.contains { $0.line.chord != nil } }
        /// Nothing tells what it was: no question of it was answered yet.
        var isOpen: Bool { tries.allSatisfy(\.isOpen) }
        var graded: [Try] { tries.filter { $0.share != nil } }
        var first: Double? { graded.first?.share }
        var best: Double? { graded.compactMap(\.share).max() }
        /// It was never graded: left, or only read.
        var isLeft: Bool { graded.isEmpty }
        /// Something went wrong in it: a question that was missed, or the first time less than nine tenths of an exercise.
        var hadTrouble: Bool { isQuestion ? graded.contains { $0.share! < 1 } : graded.contains { $0.share! < History.good } }
    }
    /// From here on an exercise went well.
    static let good = 0.9

    struct Day: Identifiable, Equatable, Sendable {
        let id: String
        var entries: [Entry]
    }

    // MARK: Out of the record

    /// The training that a line is from; nothing for what is no exercise, as the steps of Automatic practice.
    static func subject(_ line: Line) -> Subject? {
        switch line.kind {
        case "left": line.training.flatMap(Subject.init)
        case "ear": .notes
        case "rapid": .rapid
        case "byear": byEar(line)
        case "theory": .theory
        case "chord": .chords
        case "finding": .mistakes
        case "reading", "free": .keys
        case "spare", "spare, no beat": .spare
        case "transposed": .transposing
        case "rhythm": .rhythm
        case "progression": .harmony
        case "lead": .leads
        case "technique": .technique
        case "solo": .solo
        case "piece", "passage": .passages
        case "fingers": .fingers
        case "others": .others
        case "take": .performing
        case "practice round": line.exercise.map { subject(of: $0) } ?? (line.chord == nil ? nil : byEar(line))
        // The wall before a tempo is a part of the exercise that stands behind it.
        default: nil
        }
    }

    private static func byEar(_ line: Line) -> Subject { line.chord.flatMap(Quiz.kind).map { [.notes: .notes, .shift: .shift, .theory: .theory][$0.place] ?? .byEar } ?? .byEar }

    /// A practice round does not say what it was for: the form of its name does.
    static func subject(of exercise: String) -> Subject {
        let parts = exercise.split(separator: ":").map(String.init)
        guard parts.count > 1 else { return .passages }
        if FirstSteps.isOne(exercise) { return .keys }
        if parts.count == 3, SoloWay(rawValue: parts[1]) != nil, ["notes", "symbols"].contains(parts[2]) { return .solo }
        if parts.count == 4, Harmony.split(exercise) != nil { return .harmony }
        if Drill(exercise) != nil { return .technique }
        if Rhythm.split(exercise) != nil { return .rhythm }
        if parts.count == 3, Leads.name(parts[0]) != nil { return .leads }
        if parts.count > 2, SpareStep(rawValue: parts[0]) != nil { return .spare }
        if parts.count > 2, Transposing.kind(exercise) != nil { return .transposing }
        return .keys
    }

    /// Without what only changes how it is shown or asked: the same progression with its notes or its symbols is one thing.
    static func thing(_ line: Line, _ subject: Subject) -> String {
        if line.kind == "take" { return line.work ?? line.piece ?? "" }
        if let item = line.chord {
            // Of music that is drawn from many pieces each is a thing of its own; an interval is the same one in each key.
            if subject == .mistakes { return line.symbol ?? item }
            return isDrawn(line) && !line.asked.isEmpty ? line.question : item
        }
        guard let exercise = line.exercise else { return [.notes, .rapid].contains(subject) ? "row \(line.asked.count)" : "" }
        let parts = exercise.split(separator: ":").map(String.init)
        switch subject {
        case .harmony, .solo: return parts.prefix(2).joined(separator: ":")
        case .leads, .transposing: return parts.count > 2 ? "\(parts[0]):" + parts.dropFirst(2).joined(separator: ":") : exercise
        default: return exercise
        }
    }
    private static func key(_ line: Line, _ subject: Subject, _ what: String) -> MusicKey? { subject == .mistakes || what == line.chord ? nil : line.tone }
    /// The questions whose item only says how hard they are.
    private static let drawn: Set<Quiz.Kind> = [.melody, .voices, .hands, .phrase, .both]
    /// Another one comes each time that it is asked.
    static func isDrawn(_ line: Line) -> Bool { line.chord.map { Quiz.kind($0).map { drawn.contains($0) } ?? true } ?? true }

    /// The entries of a day, the last one first.
    static func entries(_ data: Data, day: String) -> [Entry] {
        let texts = data.split(separator: UInt8(ascii: "\n")), lines = texts.compactMap { try? JSONDecoder().decode(Line.self, from: Data($0)) }
        if lines.count < texts.count { log.error("history: \(texts.count - lines.count) lines of \(day, privacy: .public) not read") }
        return entries(lines, day: day)
    }
    static func entries(_ lines: [Line], day: String) -> [Entry] {
        var all: [String: Entry] = [:]
        // The practice round of a question by ear comes before its answer or after it.
        let answered = Set(lines.lazy.filter { $0.right != nil }.map(\.question))
        for line in lines { add(line, day, &all, isAnswered: answered.contains(line.question)) }
        return sorted(settled(Array(all.values)))
    }

    private static func sorted(_ all: [Entry]) -> [Entry] { all.sorted { ($1.last.at, $0.id) < ($0.last.at, $1.id) } }

    private static func add(_ line: Line, _ day: String, _ all: inout [String: Entry], isAnswered: Bool) {
        guard let subject = subject(line) else { return }
        let end: Try.End = switch line.kind {
        case "left": .left(line.how ?? "")
        case "practice round": .round
        case "free", "spare, no beat": .free
        default: .graded
        }
        // An interval comes in many keys and is one thing; a scale in each key is another. A question by ear that is still to be answered stands by itself, also after its practice round: beside earlier answers to the same thing its name would be told.
        let isOpen = subject.isByEar && (line.kind == "left" || line.kind == "practice round" && !isAnswered), what = isOpen ? "open \(line.question)" : thing(line, subject), entry = Entry(day: day, subject: subject, what: what, key: isOpen ? nil : key(line, subject, what), tries: [])
        all[entry.id, default: entry].tries.append(Try(line: line, end: end, isOpen: isOpen))
    }

    /// A question that was left and answered later the same day is one that was answered.
    private static func settled(_ all: [Entry]) -> [Entry] {
        let answers = all.filter(\.isQuestion).flatMap(\.tries).filter { $0.end == .graded }.map { ("\(subject($0.line)?.rawValue ?? "") \($0.line.question)", $0.line.at) }, answered = Dictionary(answers) { max($0, $1) }
        return all.compactMap { entry in
            guard entry.isQuestion || entry.isOpen else { return entry }
            var own = entry
            own.tries.removeAll { if case .left = $0.end, let at = answered["\(entry.subject.rawValue) \($0.line.question)"] { at > $0.line.at } else { false } }
            return own.tries.isEmpty ? nil : own
        }
    }
}

extension Subject {
    /// What sounds is the question, and its name would be the answer.
    var isByEar: Bool { [.notes, .byEar, .shift, .mistakes, .rapid].contains(self) }
}

/// The days of the record, read one after the other from the newest on, beside everything else: however many there are, the page opens at once.
@MainActor @Observable
final class HistoryReader {
    private(set) var days: [History.Day] = []
    /// All days were read.
    private(set) var isWhole = false
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var sizes: [String: Int] = [:]

    /// Where the record lies; the tests of the page have one of their own.
    static var home = URL.applicationSupportDirectory.appending(path: "notes")
    init(_ folder: URL? = nil) { self.folder = folder ?? Self.home }

    /// Reads what has changed since.
    func read() {
        guard task == nil else { return }
        let folder = folder, sizes = sizes
        task = Task {
            let files = await Task.detached(priority: .userInitiated) {
                HistoryThing.prepare()
                return Self.files(folder)
            }.value
            for (day, size) in files where sizes[day] != size {
                let own = await Task.detached(priority: .userInitiated) { Self.day(day, folder) }.value
                guard !Task.isCancelled else { return }
                put(own, size)
            }
            (isWhole, task) = (true, nil)
        }
    }
    func stop() { task?.cancel(); task = nil }
    /// The same thing on other days, as far as they are read.
    func others(_ entry: History.Entry) -> [History.Entry] {
        days.lazy.filter { $0.id != entry.day }.flatMap(\.entries).filter { !$0.isOpen && $0.subject == entry.subject && $0.what == entry.what && $0.key == entry.key }
    }
    func entry(_ id: String) -> History.Entry? { days.lazy.flatMap(\.entries).first { $0.id == id } }
    /// The same at once, for the checks.
    func readNow() {
        for (day, size) in Self.files(folder) where sizes[day] != size { put(Self.day(day, folder), size) }
        isWhole = true
    }

    private func put(_ own: History.Day, _ size: Int) {
        sizes[own.id] = size
        let place = days.firstIndex { $0.id <= own.id } ?? days.count
        if days.indices.contains(place), days[place].id == own.id { days[place] = own } else { days.insert(own, at: place) }
        if own.entries.isEmpty { days.removeAll { $0.id == own.id } }
    }

    nonisolated private static func files(_ folder: URL) -> [(day: String, size: Int)] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []).filter { $0.pathExtension == "jsonl" }
            .map { ($0.deletingPathExtension().lastPathComponent, (try? $0.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }.sorted { $0.0 > $1.0 }
    }
    nonisolated private static func day(_ day: String, _ folder: URL) -> History.Day {
        do { return History.Day(id: day, entries: History.entries(try Data(contentsOf: folder.appending(path: day + ".jsonl")), day: day)) } catch {
            log.error("history: the day \(day, privacy: .public) was not read: \(error, privacy: .public)")
            return History.Day(id: day, entries: [])
        }
    }
}
