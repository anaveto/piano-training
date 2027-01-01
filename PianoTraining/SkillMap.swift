import Foundation
import Observation

/// Something that notes and answers tell about: "r.ledger.1.down" are the left hand's notes below the staff. The first letter is
/// the training: r reading, f what stands in music, e notes and chords by ear, b playing by ear, s transposing by ear, y theory, c chords, h rhythm, p progressions, i improvisation, l lead sheets, o leaving notes out, m transposing at sight, t technique, w finding mistakes, g playing with others; the letter alone
/// is all of it.
struct Ability: Identifiable, Hashable {
    let id: String

    static let trainings: [Character: Subject] = ["r": .keys, "f": .keys, "e": .notes, "b": .byEar, "s": .shift, "y": .theory, "c": .chords, "h": .rhythm, "p": .harmony, "i": .solo, "l": .leads, "o": .spare, "m": .transposing, "t": .technique, "w": .mistakes, "g": .others]
    var subject: Subject { Self.trainings[id.first!]! }
    private var parts: [String] { id.split(separator: ".", omittingEmptySubsequences: false).map(String.init) }

    /// Notes or answers that are needed before anything is said about it.
    var least: Int { subject.isPlayed ? 60 : 15 }
    var unit: String { subject.isPlayed ? "notes" : "answers" }

    private static let reading = ["right": "Right hand", "left": "Left hand", "signs.0": "Keys without signs", "sharps.1": "1 to 3 sharps", "sharps.4": "4 to 7 sharps", "flats.1": "1 to 3 flats", "flats.4": "4 to 7 flats",
                                  "accidentals": "Accidentals", "ledger.0.up": "Right hand on ledger lines above", "ledger.0.down": "Right hand on ledger lines below", "ledger.1.up": "Left hand on ledger lines above",
                                  "ledger.1.down": "Left hand on ledger lines below", "leap": "Leaps of a sixth and more", "two": "Two notes in one hand", "chords": "Chords of three and more in one hand",
                                  "offbeat": "Entries off the beat", "syncopes": "Syncopation", "triplets": "Triplets", "sixteenths": "Sixteenths", "against": "Different rhythms in the hands", "score": "Three and four staves"]
    private static let intervals = ["", "half step", "whole step", "minor third", "major third", "perfect fourth", "tritone", "perfect fifth", "minor sixth", "major sixth", "minor seventh", "major seventh", "octave"]

    var name: String {
        let parts = parts, rest = parts.dropFirst().joined(separator: ".")
        guard parts.count > 1 else { return subject.title }
        switch parts[0] {
        case "r": return Self.reading[rest] ?? rest
        case "f":
            let own = parts[2], name = parts[1] == "t" ? Drill(own)?.name : parts[1] == "h" ? Ratio(own)?.name : ChordType(rawValue: own).map { "Chords like \(Chord(root: 0, type: $0).symbol)" }
            return "In music: " + (name ?? own)
        case "e" where EarRow.together[parts[1]] != nil: return EarRow.together[parts[1]]!
        case "e" where ["note", "row", "up", "down"].contains(parts[1]):
            let number = Int(parts[2]) ?? 0
            return parts[1] == "note" ? keyNames[number] : parts[1] == "row" ? "\(number) notes in a row" : (number > 12 ? "More than an octave" : Self.intervals[number].prefix(1).uppercased() + Self.intervals[number].dropFirst()) + " \(parts[1])"
        case "e", "b", "s", "y":
            switch parts[1] {
            case "kind": return Quiz.Kind(rawValue: parts[2])?.title ?? rest
            case "keys": return parts[2] == "few" ? "Keys with up to 3 signs" : "Keys with 4 signs and more"
            case "turn": return "Chords" + Quiz.turned(Int(parts[2]) ?? 0)
            default: return Quiz.name(parts[1] + ":" + parts[2] + (parts[1] == "chord" ? ":0" : "")) ?? rest
            }
        case "c":
            if parts[1] == "root" { return "On \(Chord(root: Int(parts[2]) ?? 0, type: .major).symbol)" }
            return parts[1] == "kind" ? Chord(root: 0, type: ChordType(rawValue: parts[2]) ?? .major).symbol + " and the like" : parts[1] == "bass" ? "With a bass note" : "Other ways of writing"
        case "h": return parts[1] == "hand" ? (parts[2] == "0" ? "Right hand" : "Left hand") : parts[1] == "ratio" ? Ratio(parts[2])?.name ?? rest : Skill.named[parts[1]]?.name ?? rest
        case "w": return parts[1] == "kind" ? Finding.Kind(rawValue: parts[2])?.name ?? rest : Finding.Step(rawValue: parts[2])?.name ?? rest
        case "l" where parts[1] == "way": return LeadWay(rawValue: parts[2])?.name ?? Style.named[parts[2]]?.name ?? rest
        case "i" where parts[1] == "way": return SoloWay(rawValue: parts[2])?.name ?? rest
        case "o" where parts[1] == "step": return SpareStep(rawValue: parts[2])?.name ?? rest
        case "g": return OthersStep(rawValue: parts[2])?.name ?? rest
        case "o" where parts[1] == "part": return ["The bass", "The tune", "The note of the chord"][min(2, Int(parts[2]) ?? 0)]
        case "m" where parts[1] == "kind": return Transposing.name(parts[2]) ?? rest
        case "m" where parts[1] == "by": return Int(parts[2]).map { by in let name = Options.steps(by).dropFirst(2); return name.prefix(1).uppercased() + name.dropFirst() } ?? rest
        case "p", "l", "i", "m":
            return parts[1] == "hand" ? (parts[2] == "0" ? "Right hand" : "Left hand") : parts[1] == "keys" ? (parts[2] == "few" ? "Keys with up to 3 signs" : "Keys with 4 signs and more")
                : parts[1] == "shown" ? (parts[2] == "notes" ? "With the notes" : parts[2] == "symbols" ? "By the chord symbols" : "By the numerals") : Voicing(rawValue: parts[2])?.name ?? Style.named[parts[2]]?.name ?? rest
        case "t" where parts[1] == "loud": return parts[2] == "signs" ? "Dynamics of the music" : "Loudness: " + (Drill.Loudness.allCases.first { "\($0)" == parts[2] }?.rawValue.lowercased() ?? rest)
        case "t" where parts[1] == "even": return "Evenness"
        default: return parts[1] == "hand" ? (parts[2] == "0" ? "Right hand" : "Left hand") : parts[1] == "keys" ? (parts[2] == "few" ? "Keys with up to 3 signs" : "Keys with 4 signs and more")
            : parts[1] == "form" ? Drill.Form.allCases.first { $0.short == parts[2] }?.rawValue ?? rest : Material.Group.allCases.first { "\($0)" == parts[2] }?.rawValue ?? rest
        }
    }

    /// The items of the training's automatic mode that train it; none where it is no matter of the item.
    @MainActor func trains(_ item: String) -> Bool {
        let parts = parts
        guard parts.count > 1 else { return false }
        switch (parts[0], parts[1]) {
        case ("e", "note"): return Int(item).map { $0 % 12 == Int(parts[2]) } ?? false
        case ("e", "row"): return item == "x\(parts[2])"
        case ("e", let what) where EarRow.together[what] != nil: return item.hasPrefix(what + ":")
        case ("e", let what), ("b", let what), ("s", let what), ("y", let what):
            return what != "keys" && Self.heard(item).contains(id)
        case ("c", let kind):
            guard let chord = Chord(id: item) else { return false }
            return kind == "root" ? chord.root == Int(parts[2]) : kind == "kind" ? chord.type.rawValue == parts[2] : kind == "bass" && chord.bass != nil
        case ("w", let what): return Finding.split(item).map { what == "kind" ? $0.kinds.map(\.rawValue).contains(parts[2]) : $0.step.rawValue == parts[2] } ?? false
        case ("h", "ratio"): return item == "\(parts[2]):0"
        case ("f", "c"): return Chord(id: item)?.type.rawValue == parts[2]
        case ("h", let skill): return item.hasPrefix(skill + ":")
        case ("p", let what):
            guard let (_, voicing) = Harmony.split(item), let key = Harmony.key(item) else { return false }
            return what == "voicing" ? (Harmony.style(item)?.id ?? voicing.rawValue) == parts[2] : what == "keys" && (abs(key.sharps) > 3) == (parts[2] == "many")
        case ("i", let what):
            guard let way = Solo.way(item), let key = Harmony.key(item) else { return false }
            return what == "way" ? way.rawValue == parts[2] : what == "keys" && (abs(key.sharps) > 3) == (parts[2] == "many")
        case ("l", let what):
            guard let (_, sharps) = Leads.split(item) else { return false }
            return what == "way" ? Leads.group(item) == parts[2] : what == "keys" && (abs(sharps) > 3) == (parts[2] == "many")
        case ("o", "step"): return item == parts[2]
        case ("m", "kind"): return Transposing.kind(item)?.rawValue == parts[2]
        case ("g", "step"): return item.hasPrefix(parts[2] + ":")
        case ("t", let what):
            guard let (group, key) = Drill.split(item), let drill = Drill(group) else { return false }
            return what == "form" ? drill.form.short == parts[2] : what == "group" ? "\(drill.source.group)" == parts[2] : what == "keys" && (abs(key.sharps) > 3) == (parts[2] == "many")
        case ("r", "sharps"), ("r", "flats"), ("r", "signs"):
            guard let sharps = Course.key(item)?.key.sharps else { return false }
            return Self.signature(sharps) == id
        default: return false
        }
    }

    /// What an item of Theory, or one that is heard, trains.
    static func heard(_ item: String) -> Set<String> {
        let parts = item.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count > 1, let kind = Quiz.Kind(rawValue: parts[0]) else { return [] }
        let letter = Self.letter(kind)
        var out: Set = [letter, "\(letter).kind.\(kind.rawValue)"]
        switch parts[0] {
        case "interval", "degree", "above", "place", "numeral", "scale", "cadence", "tones", "figures": out.insert("\(letter).\(kind.rawValue).\(Quiz.rest(item))")
        case "chord": out.formUnion(["e.chord.\(parts[1])", "e.turn.\(parts.last!)"])
        default: break
        }
        return out
    }
    static func letter(_ kind: Quiz.Kind) -> String { kind.isTheory ? "y" : kind.place == .notes ? "e" : kind.isShift ? "s" : "b" }

    static func signature(_ sharps: Int) -> String { sharps == 0 ? "r.signs.0" : "r.\(sharps > 0 ? "sharps" : "flats").\(abs(sharps) > 3 ? 4 : 1)" }

    /// What makes each note of a line of music hard to read. A quarter has 480 ticks.
    /// `isScore`: on more than two staves, where nothing stands far from them. `drawn`: the staff and the ledger lines of each note on the page
    /// (`Piece.drawn`); where that is not known, the place without octave lines and in the usual clef. `beats`: where beats of another length begin (`Beats.runs`);
    /// without them nobody knows what lies off the beat: a dotted quarter in 6/8 does not.
    static func reading(_ notes: [(tick: Int, key: Int, staff: Int)], in key: MusicKey, isScore: Bool = false, drawn: [(staff: Int, ledgers: Int)?] = [], beats runs: [[Int]]? = nil) -> [Set<String>] {
        func beat(at tick: Int) -> (begin: Int, length: Int) {
            guard let own = runs?.last(where: { $0[0] <= tick }) ?? runs?.first, own.count == 2, own[1] > 0 else { return (tick / 480 * 480, 480) }
            return (own[0] + Int((Double(tick - own[0]) / Double(own[1])).rounded(.down)) * own[1], own[1])
        }
        var out = notes.enumerated().map { number, note -> Set<String> in
            var own: Set = ["r", signature(key.sharps), note.staff == 0 ? "r.right" : "r.left"]
            let (written, sign) = key.written(note.key), low = note.staff == 0 ? 30 : 18
            if sign { own.insert("r.accidentals") }
            var ledger: String?
            // Middle C, written the same in both staves, is no trouble.
            if isScore { own.insert("r.score") } else if let own = drawn.indices.contains(number) ? drawn[number] : nil {
                if own.ledgers != 0, written.step != 28 || abs(own.ledgers) > 1 { ledger = "r.ledger.\(own.staff).\(own.ledgers > 0 ? "up" : "down")" }
            } else if written.step == 28 {} else if written.step > low + 9 { own.insert("r.ledger.\(note.staff).up") } else if written.step < low - 1 { own.insert("r.ledger.\(note.staff).down") }
            if let ledger { own.insert(ledger) }
            if [160, 320].contains(note.tick % 480) || [80, 160].contains(note.tick % 240) { own.insert("r.triplets") } else if note.tick % 240 == 120 { own.insert("r.sixteenths") }
            return own
        }
        var beats: [[Int: Set<Int>]] = [[:], [:]]
        for staff in 0...1 {
            let moments = Dictionary(grouping: notes.indices.filter { notes[$0].staff == staff }) { notes[$0].tick }.sorted { $0.key < $1.key }, ticks = Set(moments.map(\.key))
            for (index, (tick, own)) in moments.enumerated() {
                var all: [String] = []
                let (beat, length) = beat(at: tick)
                beats[staff][beat, default: []].insert(tick - beat)
                if own.count > 1 { all.append(own.count == 2 ? "r.two" : "r.chords") }
                // The nearest way from what the hand played before.
                if index > 0 {
                    let before = moments[index - 1].value
                    if own.map({ note in before.map { abs(notes[$0].key - notes[note].key) }.min()! }).min()! >= 8 { all.append("r.leap") }
                }
                if runs != nil, tick != beat {
                    if !ticks.contains(beat) { all.append("r.offbeat") }
                    if index + 1 < moments.count, moments[index + 1].key > beat + length { all.append("r.syncopes") }
                }
                for note in own { out[note].formUnion(all) }
            }
        }
        for (index, note) in notes.enumerated() {
            let beat = beat(at: note.tick).begin
            if let one = beats[0][beat], let other = beats[1][beat], one.count > 1 || other.count > 1, !one.isSubset(of: other), !other.isSubset(of: one) { out[index].insert("r.against") }
        }
        return out
    }
}

/// How well each ability goes, day by day, from the record of every note and answer (NoteLog.swift). Each day's file is read once;
/// today's again when it has grown.
@MainActor @Observable
final class SkillMap {
    /// Notes and answers that have the same abilities in them, counted together: "r r.left r.signs.0".
    typealias Rows = [String: Tally]
    private struct Saved: Codable, Sendable { var version = 4, sizes: [String: Int] = [:], days: [String: Rows] = [:] }

    /// The checks set another record.
    static var shared = SkillMap()

    private var saved = Saved()
    private(set) var report = SkillReport()
    private(set) var isRead = false
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let file: URL
    @ObservationIgnored private let queue = DispatchQueue(label: "skills", qos: .userInitiated)
    /// The checks set another day.
    @ObservationIgnored var now: () -> Date = { .practice }
    private var names: [String] { Statistics.last(84, now: now()).map(Statistics.name) }

    init(_ root: URL = .applicationSupportDirectory) { (folder, file) = (root.appending(path: "notes"), root.appending(path: "skills.json")) }

    /// Reads what was played since the last time.
    func refresh() {
        queue.async { [saved, isRead, folder, file, names] in
            func old() -> Saved? {
                guard FileManager.default.fileExists(atPath: file.path) else { return nil }
                do {
                    let old = try JSONDecoder().decode(Saved.self, from: Data(contentsOf: file))
                    if old.version != saved.version { log.notice("skill map of version \(old.version), now \(saved.version): counted anew") }
                    return old.version == saved.version ? old : nil
                } catch {
                    log.error("skill map not read, it is counted anew: \(error, privacy: .public)")
                    return nil
                }
            }
            let before = isRead ? saved : old() ?? saved
            let new = Self.read(before, folder), report = SkillReport((new ?? before).days, names)
            if let new { do { try JSONEncoder().encode(new).write(to: file, options: .atomic) } catch { log.error("skill map not written: \(error, privacy: .public)") } }
            Task { @MainActor in (self.saved, self.report, self.isRead) = (new ?? before, report, true) }
        }
    }

    /// The same at once, for the checks.
    func refreshNow() {
        if let new = Self.read(saved, folder) { saved = new }
        (report, isRead) = (SkillReport(saved.days, names), true)
    }

    nonisolated private static func read(_ saved: Saved, _ folder: URL) -> Saved? {
        var new = saved, isChanged = false
        for day in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? [] where day.pathExtension == "jsonl" {
            let name = day.deletingPathExtension().lastPathComponent, size = (try? day.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            guard size != saved.sizes[name] else { continue }
            guard let data = try? Data(contentsOf: day) else {
                log.error("skill map without the day \(name, privacy: .public): its answers were not read")
                continue
            }
            var rows: Rows = [:]
            for line in data.split(separator: UInt8(ascii: "\n")) { count(Data(line), in: &rows) }
            (new.sizes[name], new.days[name], isChanged) = (size, rows, true)
        }
        return isChanged ? new : nil
    }

    private struct Kind: Decodable { let kind: String }
    private struct Answer: Decodable { let notes: [Int]?, chord: String?, symbol: String?, played: [Int], right: Bool }
    private struct Exercise: Decodable { let exercise: String, key: Int, hand: Int?, notes: [[Int]]; let share: Double?, shade: String?, shaded: Double?, even: Double?, figures: [String: [Double]]?, again: Bool?, beats: [[Int]]? }

    /// Counts a line of the record.
    nonisolated static func count(_ line: Data, in rows: inout Rows) {
        let decoder = JSONDecoder()
        func add(_ ids: some Sequence<String>, _ points: Double) { rows[ids.sorted().joined(separator: " "), default: Tally()] = rows[ids.sorted().joined(separator: " "), default: Tally()] + Tally(points: points, count: 1) }
        guard let kind = try? decoder.decode(Kind.self, from: line).kind else { return log.error("skill map: an answer was not read: \(String(decoding: line.prefix(120), as: UTF8.self), privacy: .public)") }
        if kind == "ear", let answer = try? decoder.decode(Answer.self, from: line), let notes = answer.notes {
            // Several notes at once are no steps of a tune.
            if let own = answer.chord?.first { return add(["e", "e.\(own)"], answer.right ? 1 : 0) }
            for (index, note) in notes.enumerated() {
                // After a wrong note the rest says nothing about the ear.
                guard index < answer.played.count, answer.played[..<index].elementsEqual(notes[..<index]) else { break }
                var ids = ["e", index == 0 ? "e.note.\(note % 12)" : "e.\(note > notes[index - 1] ? "up" : "down").\(min(13, abs(note - notes[index - 1])))"]
                if notes.count > 1 { ids.append("e.row.\(notes.count)") }
                add(ids, answer.played[index] == note ? 1 : 0)
            }
        } else if ["byear", "theory"].contains(kind), let answer = try? decoder.decode(Answer.self, from: line), let item = answer.chord {
            let sharps = answer.symbol.flatMap { Int($0) }.map { MusicKey(rawValue: $0).sharps } ?? 0
            add(Ability.heard(item).union(["\(Quiz.kind(item).map(Ability.letter) ?? "b").keys.\(abs(sharps) > 3 ? "many" : "few")"]), answer.right ? 1 : 0)
        } else if kind == "finding", let answer = try? decoder.decode(Answer.self, from: line), let (step, kinds) = answer.chord.flatMap(Finding.split) {
            // Of several kinds nothing says which was the hard one.
            add(["w", "w.step.\(step.rawValue)"] + (kinds.count == 1 ? ["w.kind.\(kinds[0].rawValue)"] : []), answer.right ? 1 : 0)
        } else if kind == "chord", let answer = try? decoder.decode(Answer.self, from: line), let id = answer.chord, let chord = Chord(id: id) {
            var ids = ["c", "c.root.\(chord.root)", "c.kind.\(chord.type.rawValue)"]
            if chord.bass != nil { ids.append("c.bass") }
            if let symbol = answer.symbol, symbol != chord.symbol { ids.append("c.written") }
            add(ids, answer.right ? 1 : 0)
        } else if let exercise = try? decoder.decode(Exercise.self, from: line) {
            // What was at sight counted the first time.
            if exercise.again == true { return }
            let notes = exercise.notes.filter { $0.count > 3 && $0[3] >= 0 }
            guard !notes.isEmpty else { return }
            let parts = exercise.exercise.split(separator: ":").map(String.init)
            // What Technique, Pieces and Sight reading have in common; a loudness weighs as much as ten notes.
            func weigh(_ id: String, _ share: Double, _ count: Int) { rows[id, default: Tally()] = rows[id, default: Tally()] + Tally(points: share * Double(count), count: count) }
            if let shade = exercise.shade, let share = exercise.shaded { weigh("t.loud.\(shade.prefix { $0 != ":" })", share, 10) }
            if let even = exercise.even { weigh("t.even", even, notes.count) }
            for (id, own) in exercise.figures ?? [:] where own.count == 2 { weigh(id.isEmpty ? "f" : "f f.\(id)", own[0], Int(own[1])) }
            var ids: [String] = []
            switch kind {
            case "reading", "free", "passage", "piece":
                for (own, note) in zip(Ability.reading(notes.map { ($0[0], $0[1], $0[2]) }, in: MusicKey(rawValue: exercise.key), isScore: ["reading", "free"].contains(kind) && parts.last?.contains("/") == true, drawn: notes.map { $0.count > 8 ? ($0[7], $0[8]) : nil }, beats: exercise.beats), notes) { add(own, Double(note[3]) / 2) }
                return
            case "rhythm":
                ids = ["h"] + (parts.first.map { [Ratio($0) != nil ? "h.ratio.\($0)" : "h.\($0)"] } ?? [])
            case "progression":
                guard parts.count > 2 else { return }
                ids = ["p", "p.voicing.\(parts[1])", "p.shown.\(parts[2])", "p.keys.\(abs(MusicKey(rawValue: exercise.key).sharps) > 3 ? "many" : "few")"]
            case "solo":
                guard parts.count > 2 else { return }
                ids = ["i", "i.way.\(parts[1])", "i.shown.\(parts[2])", "i.keys.\(abs(MusicKey(rawValue: exercise.key).sharps) > 3 ? "many" : "few")"]
                // Of the motif and the guide tones the whole counts, not each note.
                for note in notes { add(ids, ["guide", "motif"].contains(parts[1]) ? exercise.share ?? 0 : Double(note[3]) / 2) }
                return
            case "lead":
                guard parts.count > 2 else { return }
                ids = ["l", "l.way.\(parts[0])", "l.shown.\(parts[1])", "l.keys.\(abs(MusicKey(rawValue: exercise.key).sharps) > 3 ? "many" : "few")"]
            case "spare":
                // The step, and whether a note was the bass, of the tune or of the chord.
                guard let step = parts.first else { return }
                ids = ["o", "o.step.\(step)", "o.keys.\(abs(MusicKey(rawValue: exercise.key).sharps) > 3 ? "many" : "few")"]
                for note in notes { add(ids + (note.count > 7 ? ["o.part.\(note[7])"] : []), Double(note[3]) / 2) }
                return
            case "transposed":
                // By 0 half steps: a tune as it is written, before it is moved.
                guard parts.count > 2, parts[1] != "0" else { return }
                ids = ["m", "m.kind.\(parts[0])", "m.by.\(parts[1])", "m.keys.\(abs(MusicKey(rawValue: exercise.key).sharps) > 3 ? "many" : "few")"]
            case "others":
                // How many of the notes that belong together were near enough, for each of them.
                guard let step = parts.first else { return }
                for _ in notes { add(["g", "g.step.\(step)"], exercise.share ?? 0) }
                return
            case "technique":
                ids = ["t", "t.keys.\(abs(MusicKey(rawValue: exercise.key).sharps) > 3 ? "many" : "few")"]
                if parts.count > 1, let drill = Drill("\(parts[0]):\(parts[1])") { ids += ["t.form.\(drill.form.short)", "t.group.\(drill.source.group)"] }
            default: return
            }
            for note in notes { add(ids + ["\(ids[0]).hand.\(note[2])"], Double(note[3]) / 2) }
        }
    }

    // MARK: What it says

    /// Up to three things for the home screen: what has fallen, what is stuck, the widest gaps, and what was not played for long.
    func notices(_ statistics: Statistics, _ subjects: Set<Subject>) -> [SkillReport.Notice] {
        typealias Notice = SkillReport.Notice
        let percent = SkillReport.percent
        var out: [Notice] = []
        out += report.moved.filter { $0.now < $0.before }.prefix(1).map { Notice(id: $0.id, subject: $0.ability.subject, text: "\($0.ability.name): \(percent($0.now)) in the past 7 days, \(percent($0.before)) before") }
        out += report.stuck.prefix(1).map { Notice(id: $0.id, subject: $0.ability.subject, text: "\($0.ability.name): no better for two weeks, \(percent($0.now)) of \($0.count) \($0.ability.unit)") }
        out += report.gaps.prefix(3).map { Notice(id: $0.id, subject: $0.ability.subject, text: $0.text) }
        let days = Statistics.last(84, now: now()).reversed().map { $0 }
        // Days without any practice say nothing about one training.
        if let last = days.firstIndex(where: { day in Subject.allCases.contains { statistics.seconds($0, on: day) > 0 } }), last < 7 {
            for subject in Category.allCases.flatMap(\.subjects) where subjects.contains(subject) {
                if let away = days.firstIndex(where: { statistics.seconds(subject, on: $0) > 0 }), away >= 7 { out.insert(Notice(id: subject.rawValue, subject: subject, text: "Not played for \(away) days"), at: min(2, out.count)) }
            }
        }
        var seen: Set<String> = []
        return Array(out.filter { subjects.contains($0.subject) && seen.insert($0.id).inserted }.prefix(3))
    }

    /// The abilities that need work most, for the questions to come.
    func gaps(_ subject: Subject) -> [Ability] { report.gaps.filter { $0.ability.subject == subject && $0.id.first != "f" }.prefix(3).map(\.ability) + called(subject).values.map(\.ability).filter { $0.id.first == "f" } }
}

/// What the record says: each ability of the past 12 weeks, the gaps, what moved and what is stuck.
struct SkillReport: Sendable {
    struct Notice: Identifiable, Equatable { let id: String, subject: Subject, text: String }

    /// The past 4 weeks of an ability.
    struct Line: Identifiable, Sendable {
        let ability: Ability, share: Double, count: Int
        /// Days ago.
        let away: Int
        var id: String { ability.id }
        /// How sure the share is: with 95 % likelihood it is no farther off than this, by Wilson's interval, which also holds for few answers and where all were right.
        var margin: Double {
            let n = Double(max(1, count)), z = 1.96, all = 1 + z * z / n, middle = (share + z * z / (2 * n)) / all, half = z * (share * (1 - share) / n + z * z / (4 * n * n)).squareRoot() / all
            return half + abs(share - middle)
        }
        var isSure: Bool { count >= ability.least }
    }

    /// Something that goes clearly worse than the rest of its training, in the past 4 weeks, and is not mostly right.
    struct Gap: Identifiable, Equatable, Sendable {
        let ability: Ability, share: Double, rest: Double, count: Int
        var id: String { ability.id }
        var text: String { "\(ability.name): \(SkillReport.percent(share)), otherwise \(SkillReport.percent(rest)), \(count) \(ability.unit)" }
        /// What closing it would gain: how much is missing, and how often it is met.
        var weight: Double { (rest - share) * Double(count).squareRoot() }
    }

    struct Change: Identifiable, Sendable {
        let ability: Ability, before: Double, now: Double, count: Int
        var id: String { ability.id }
    }

    private(set) var lines: [Line] = [], gaps: [Gap] = [], moved: [Change] = [], stuck: [Change] = []

    static func percent(_ share: Double) -> String { "\(Int((100 * share).rounded()))%" }

    init() {}

    /// `names`: the past 84 days, today last.
    init(_ days: [String: SkillMap.Rows], _ names: [String]) {
        typealias Row = (ids: Set<Substring>, tally: Tally)
        let letters = Ability.trainings.sorted { $0.key < $1.key }.map(\.key)

        func rows(_ letter: Character, _ from: Int, _ to: Int = 0) -> [Row] {
            var all: SkillMap.Rows = [:]
            for name in names.suffix(from).dropLast(to) { for (row, tally) in days[name] ?? [:] where row.first == letter { all[row, default: Tally()] = all[row, default: Tally()] + tally } }
            return all.map { (Set($0.key.split(separator: " ")), $0.value) }
        }
        func share(_ tally: Tally) -> Double { tally.points / Double(max(1, tally.count)) }
        /// How many standard deviations the second share is above the first.
        func apart(_ a: Tally, _ b: Tally) -> Double {
            let p = (a.points + b.points) / Double(a.count + b.count), spread = max(0.0001, p * (1 - p) * (1 / Double(a.count) + 1 / Double(b.count))).squareRoot()
            return (share(b) - share(a)) / spread
        }
        /// The most telling ability first; what it explains is then left out, so that "Left hand" is not named for its lowest notes alone.
        func each<Out>(_ letter: Character, _ parts: [[Row]], _ judge: (Ability, [Tally], [Tally]) -> (out: Out, weight: Double)?) -> [Out] {
            var parts = parts, out: [Out] = []
            let abilities = Set(parts.joined().flatMap(\.ids)).filter { $0.contains(".") }.map { Ability(id: String($0)) }.sorted { $0.id < $1.id }
            while out.count < 5 {
                let best = abilities.compactMap { ability -> (out: Out, weight: Double, id: Substring)? in
                    let id = Substring(ability.id)
                    var own = Array(repeating: Tally(), count: parts.count), rest = own
                    for (index, rows) in parts.enumerated() { for row in rows { if row.ids.contains(id) { own[index] = own[index] + row.tally } else { rest[index] = rest[index] + row.tally } } }
                    return judge(ability, own, rest).map { ($0.out, $0.weight, id) }
                }.max { $0.weight < $1.weight }
                guard let best else { break }
                out.append(best.out)
                parts = parts.map { $0.filter { !$0.ids.contains(best.id) } }
            }
            return out
        }

        for letter in letters {
            gaps += each(letter, [rows(letter, 28)]) { ability, own, rest in
                guard own[0].count >= ability.least, rest[0].count >= ability.least else { return nil }
                let gap = Gap(ability: ability, share: share(own[0]), rest: share(rest[0]), count: own[0].count)
                return gap.share < 0.85 && gap.rest - gap.share >= 0.07 && apart(own[0], rest[0]) > 3 ? (gap, gap.weight) : nil
            }
            // From the three weeks before to the past 7 days.
            moved += each(letter, [rows(letter, 28, 7), rows(letter, 7)]) { ability, own, _ in
                guard own.allSatisfy({ $0.count >= ability.least }) else { return nil }
                let change = Change(ability: ability, before: share(own[0]), now: share(own[1]), count: own[1].count), size = abs(change.now - change.before)
                return size >= 0.07 && abs(apart(own[0], own[1])) > 3.5 ? (change, size * Double(own[1].count).squareRoot()) : nil
            }
            // Practised for two weeks and more, below 75%, and neither better nor worse than before.
            stuck += each(letter, [rows(letter, 42, 14), rows(letter, 14)]) { ability, own, rest in
                guard own.allSatisfy({ $0.count >= ability.least }) else { return nil }
                let change = Change(ability: ability, before: share(own[0]), now: share(own[1]), count: own[1].count)
                return change.now < 0.75 && abs(apart(own[0], own[1])) < 2 ? (change, (share(rest[1]) - change.now + 0.1) * Double(own[1].count).squareRoot()) : nil
            }
            var sums: [Substring: (tally: Tally, away: Int)] = [:]
            for (away, name) in names.reversed().enumerated() {
                for (row, tally) in days[name] ?? [:] where row.first == letter {
                    for id in row.split(separator: " ") where id.contains(".") { sums[id] = (away < 28 ? (sums[id]?.tally ?? Tally()) + tally : sums[id]?.tally ?? Tally(), sums[id]?.away ?? away) }
                }
            }
            lines += sums.map { Line(ability: Ability(id: String($0.key)), share: share($0.value.tally), count: $0.value.tally.count, away: $0.value.away) }
        }
        gaps.sort { ($0.weight, $0.id) > ($1.weight, $1.id) }
        moved.sort { abs($0.now - $0.before) > abs($1.now - $1.before) }
        stuck.sort { $0.now < $1.now }
        lines.sort { ($0.isSure ? 0 : 1, $0.share, $0.id) < ($1.isSure ? 0 : 1, $1.share, $1.id) }
    }
}
