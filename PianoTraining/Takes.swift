import Foundation
import Observation

/// What was performed, on which day and how it went, with the keys and pedals of each take, and when the first key of the day was struck.
@MainActor @Observable
final class Takes {
    /// The checks set another folder.
    static var shared = Takes()

    struct Entry: Codable, Equatable, Identifiable {
        var id = UUID().uuidString
        var at = Date()
        var day: Int
        /// `isCold`: the first thing of its day; `step` is the one of the way that it belongs to, nothing for a later take of a piece.
        var isCold = false
        var step: String?
        /// The piece in Pieces, and the bars of it.
        var work: String?
        var title: String
        var bars: Range<Int>?
        var isHeart = false
        var verdict: Outcome
        /// In words, and whether it was what the step wants.
        var line: String, more: String
        var isRight: Bool
        /// How often the player asked where to go on.
        var helps: Int?
    }

    /// Everything that is kept besides the pieces themselves.
    private struct Saved: Codable {
        var version = 1
        var all: [Entry] = []
        /// The day of the last key.
        var struck: Int?
        /// The piece that the user chose for a day.
        var chosen: String?, chosenOn: Int?
        /// Played by heart; up to which bar it is played, where the user set that.
        var hearts: Set<String> = []
        var ends: [String: Int] = [:]
        /// The user's own programme, and short pieces that were played.
        var programme: [String] = []
        var shorts: Set<String> = []
        var listener = Performing.Listener.hall
    }

    private var saved = Saved()
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let queue = DispatchQueue(label: "takes")
    @ObservationIgnored private var marks: [String: Marks] = [:]
    /// The number of today; the checks set another.
    @ObservationIgnored var today: () -> Int = { Date.days(since: 2026) }

    init(_ folder: URL = .applicationSupportDirectory.appending(path: "performing")) {
        self.folder = folder
        if let old = Kept.read(Saved.self, folder.appending(path: "takes.json"), "Your takes") { saved = old }
    }

    private func save() {
        queue.async { [saved, folder] in
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try Kept.write(JSONEncoder().encode(saved), to: folder.appending(path: "takes.json"))
            } catch { log.error("takes not written: \(error, privacy: .public)") }
        }
    }
    /// Waits until all is on the disk.
    func flush() { queue.sync {} }

    var all: [Entry] { saved.all }
    func of(_ work: String) -> [Entry] { saved.all.filter { $0.work == work } }

    // MARK: The first key of the day

    /// A key was struck, on whatever page.
    func struck() {
        guard saved.struck != today() else { return }
        saved.struck = today()
        save()
        log.notice("the first key of the day")
    }
    /// No key yet today.
    var isFresh: Bool { saved.struck != today() }
    /// The cold take of today.
    var cold: Entry? { saved.all.last { $0.step == Performing.Step.cold.rawValue && $0.isCold && $0.day == today() } }

    // MARK: Which piece

    func choose(_ work: String) { (saved.chosen, saved.chosenOn) = (work, today()); save() }

    /// The day on which a piece was worked on last.
    func last(_ work: Work) -> Int? { (work.plays.values.compactMap { $0.last?.day } + of(work.id).map(\.day)).max() }

    /// The pieces that are in work: those of the last days, else the one that was played last, else the newest.
    func inWork(_ limits: Performing) -> [Work] {
        let all = Pieces.shared.all.filter { !$0.sheet.bars.isEmpty }, days = Dictionary(uniqueKeysWithValues: all.map { ($0.id, last($0) ?? .min) })
        let recent = all.filter { days[$0.id]! >= today() - limits.recent }.sorted { days[$0.id]! > days[$1.id]! }
        return recent.isEmpty ? Array(all.sorted { days[$0.id]! > days[$1.id]! }.prefix(1)) : recent
    }

    /// The piece for the cold start: the one that was chosen for today, else of those in work the one whose cold take is oldest.
    func piece(_ limits: Performing) -> Work? {
        if saved.chosenOn == today(), let own = saved.chosen.flatMap({ Pieces.shared[$0] }) { return own }
        let cold = Dictionary(saved.all.filter(\.isCold).compactMap { own in own.work.map { ($0, own.day) } }) { max($0, $1) }
        return inWork(limits).enumerated().min { (cold[$0.element.id] ?? -1, $0.offset) < (cold[$1.element.id] ?? -1, $1.offset) }?.element
    }

    func isHeart(_ work: String) -> Bool { saved.hearts.contains(work) }
    func turnHeart(_ work: String) { saved.hearts.formSymmetricDifference([work]); save() }

    /// The bars that are performed: as far as the user set it, else what is known.
    func bars(_ work: Work) -> Range<Int> {
        if let end = saved.ends[work.id], end > 0, end <= work.sheet.bars.count { return 0..<end }
        return Repertoire.shared.all.contains { $0.work == work.id && $0.state == .can } ? 0..<work.sheet.bars.count : work.known
    }
    func setEnd(_ end: Int?, of work: String) { saved.ends[work] = end; save() }

    // MARK: What is added

    /// The last ones are heard again with `strokes`; the first cold one of a day stays the only one.
    func add(_ entry: Entry, _ strokes: [Stroke], pedal: [(time: Double, down: Bool)]) {
        saved.all.append(entry)
        save()
        let keys = strokes.map { [$0.key, Int(($0.on * 1000).rounded()), Int(($0.off * 1000).rounded()), $0.velocity] }, feet = pedal.map { [Int(($0.time * 1000).rounded()), $0.down ? 1 : 0] }
        queue.async { [folder] in
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try JSONEncoder().encode(["keys": keys, "pedal": feet]).write(to: folder.appending(path: entry.id + ".keys"), options: .atomic)
            } catch { log.error("take not written: \(error, privacy: .public)") }
        }
    }

    /// A take as it sounded: with the pedal down a note goes on until the pedal comes up, or its key again.
    func sound(_ id: String) -> [Sheet.Sounding]? {
        flush()
        guard let data = try? Data(contentsOf: folder.appending(path: id + ".keys")), let own = try? JSONDecoder().decode([String: [[Int]]].self, from: data), let keys = own["keys"], let first = keys.first else { return nil }
        let begin = first[1], feet = own["pedal"] ?? []
        return keys.map { key in
            var off = key[2]
            if feet.last(where: { $0[0] <= off })?[1] == 1 { off = max(off, feet.first { $0[0] > off && $0[1] == 0 }?[0] ?? off + 1500) }
            return Sheet.Sounding(key: key[0], on: Double(key[1] - begin) / 1000, off: Double(off - begin) / 1000, velocity: key[3])
        }
    }

    /// The takes of a piece go with it.
    func forget(_ work: String) {
        let gone = of(work).map(\.id)
        saved.all.removeAll { $0.work == work }
        saved.hearts.remove(work)
        saved.ends[work] = nil
        saved.programme.removeAll { $0 == work }
        save()
        queue.async { [folder] in gone.forEach { try? FileManager.default.removeItem(at: folder.appending(path: $0 + ".keys")) } }
    }

    // MARK: Short pieces and programmes

    var shorts: Set<String> { saved.shorts }
    func played(short id: String) { saved.shorts.insert(id); save() }

    var listener: Performing.Listener { get { saved.listener } set { saved.listener = newValue; save() } }
    /// What the user put together; none: the app does.
    var programme: [String] { get { saved.programme } set { saved.programme = newValue; save() } }

    /// Pieces that can be played from beginning to end: finished in Repertoire, played as a whole on the way of the piece, or in a take.
    var finished: [Work] {
        let can = Set(Repertoire.shared.all.filter { $0.state == .can }.compactMap(\.work))
        let whole = Set(saved.all.filter { own in own.isRight && own.bars.map { $0.lowerBound == 0 && $0.upperBound == own.work.flatMap { Pieces.shared[$0] }?.sheet.bars.count } == true }.compactMap(\.work))
        return Pieces.shared.all.filter { piece in can.contains(piece.id) || whole.contains(piece.id) || (piece.way.map { ($0.wholes + $0.frees).contains { $0.share >= 0.95 } } ?? false) }
    }

    /// Of those the ones that were not performed for longest, so many at least and so many minutes.
    func programme(pieces least: Int, minutes: Int) -> [Work] {
        if !saved.programme.isEmpty { return saved.programme.compactMap { Pieces.shared[$0] } }
        let days = Dictionary(saved.all.compactMap { own in own.work.map { ($0, own.day) } }) { max($0, $1) }
        var out: [Work] = [], seconds = 0.0
        for piece in finished.sorted(by: { (days[$0.id] ?? -1, $0.added) < (days[$1.id] ?? -1, $1.added) }) where out.count < least || seconds < Double(60 * minutes) {
            out.append(piece)
            seconds += piece.sheet.seconds
        }
        return out
    }

    /// The finished piece that comes back by heart today: first what Repertoire asks for, then what was not played for longest; none that was played today.
    var heart: Work? {
        let due = Repertoire.shared.due.compactMap(\.work), all = finished.filter { last($0) != today() }
        return due.lazy.compactMap { id in all.first { $0.id == id } }.first ?? all.min { (last($0) ?? -1) < (last($1) ?? -1) }
    }

    // MARK: What a step has today

    /// The music for a step is there, and its time is now.
    func isThere(_ step: Performing.Step, _ limits: Performing) -> Bool {
        switch step {
        case .take: true
        // Automatic practice begins with it only where the user wants that.
        case .cold: limits.isFirst && isFresh && cold == nil && piece(limits) != nil
        case .on, .start: (inWork(limits) + finished).contains { bars($0).count > limits.bars }
        case .heart: heart != nil
        case .row, .listeners, .recital: programme(pieces: limits.few, minutes: 0).count >= limits.few
        }
    }

    // MARK: Signs in the score

    /// Repeats, double bars and letters, from the file that a piece was read from.
    func marks(_ work: Work) -> Marks {
        if let own = marks[work.id] { return own }
        let own = Pieces.shared.kept(work.id, "musicxml").flatMap { try? Marks($0, bars: work.sheet.bars.count) } ?? Marks()
        marks[work.id] = own
        return own
    }

    /// The places from which the piece can be begun: those that the user set, else proposed ones, with those where cold takes broke again and again.
    func starts(_ work: Work, _ limits: Performing) -> [Int] {
        if let own = work.way?.starts { return own.filter { $0 < work.sheet.bars.count }.sorted() }
        let begins = work.sections.map(\.lowerBound), broken = breaks(work, limits).map { bar in begins.last { $0 <= bar } ?? 0 }
        return Array(Set(work.starts(limits.places, marks(work)) + broken)).sorted()
    }

    /// The bars in which cold takes stopped or went back on so many days.
    func breaks(_ work: Work, _ limits: Performing) -> [Int] {
        var days: [Int: Set<Int>] = [:]
        for own in of(work.id) where own.isCold { for slip in own.verdict.slips { days[(own.bars?.lowerBound ?? 0) + slip.bar, default: []].insert(own.day) } }
        return days.filter { $0.value.count >= limits.breaks }.keys.sorted()
    }
}

/// What a score says besides its notes about where it is repeated and where something new begins. Bars from 0.
struct Marks: Equatable {
    var doubles: Set<Int> = [], letters: [Int: String] = [:]
    var jumps: [Ground.Jump] = []
    /// The last bar where it goes back to the beginning, or to a sign, and ends there.
    var fine: Int?

    init() {}

    init(_ data: Data, bars: Int) throws {
        let all = try Sheet.root(file: data).all("part"), part = all.first { $0.every("staves").contains { Int($0.text) == 2 } } ?? all.first
        let measures = part?.all("measure") ?? []
        // Bars that the sheet left out at its end change nothing; any other number means that it is no longer the same music.
        guard measures.count >= bars, measures.count <= bars + 2 else { return }
        var from = 0, first: Int?, segno: Int?, coda: Int?, toCoda: Int?, back: (bar: Int, to: String)?
        for (bar, measure) in measures.enumerated() where bar < bars {
            for line in measure.all("barline") {
                let isLeft = line.attributes["location"] == "left", way = line.first("repeat")?.attributes["direction"]
                if ["light-light", "light-heavy", "heavy-light"].contains(line.text("bar-style") ?? "") || way != nil { doubles.insert(isLeft ? bar : bar + 1) }
                if way == "forward" { (from, first) = (bar, nil) }
                if let ending = line.first("ending"), ending.attributes["type"] == "start", first == nil { first = bar }
                if way == "backward" {
                    jumps.append(.init(from: bar, to: from))
                    // The second time what stands under the first bracket is left out.
                    if let own = first, own > 0, bar + 1 < bars { jumps.append(.init(from: own - 1, to: bar + 1)) }
                    (from, first) = (bar + 1, nil)
                }
            }
            for sound in measure.all("sound") + measure.all("direction").flatMap({ $0.all("sound") }) {
                let own = sound.attributes
                if own["segno"] != nil { segno = bar }
                if own["coda"] != nil { coda = bar }
                if own["tocoda"] != nil { toCoda = bar }
                if own["fine"] != nil { fine = bar }
                if own["dacapo"] == "yes" { back = (bar, "capo") }
                if own["dalsegno"] != nil { back = (bar, "segno") }
            }
            if let letter = measure.all("direction").lazy.flatMap({ $0.all("direction-type") }).compactMap({ $0.text("rehearsal") }).first { letters[bar] = letter }
        }
        if let back { jumps.append(.init(from: back.bar, to: back.to == "capo" ? 0 : segno ?? 0)) } else { fine = nil }
        if let coda, let toCoda { jumps.append(.init(from: toCoda, to: coda)) }
        doubles = doubles.filter { $0 > 0 && $0 < bars }
    }
}

extension Sheet {
    /// How long it lasts at its own tempo.
    var seconds: Double { Double(begins.last ?? 0) / 480 * 60 / Double(max(10, tempo)) }

    /// What is new in a bar, to know it by: "in E♭ major", "after a rest", "softer". Nothing where the number has to do.
    func landmark(_ bar: Int, _ marks: Marks = Marks()) -> String? {
        guard bar > 0, bar < bars.count else { return "the beginning" }
        var out: [String] = []
        if let letter = marks.letters[bar] { out.append("letter \(letter)") }
        if let sharps = bars[bar].sharps, sharps != self.sharps(at: bar - 1) { out.append("new key signature") }
        if let time = bars[bar].time, time != self.time(at: bar - 1) { out.append("\(time.beats)/\(time.unit)") }
        if out.isEmpty, marks.doubles.contains(bar) { out.append("after the double bar") }
        let levels = Piece.Sign.levels
        if let sign = bars[bar].signs?.first(where: { levels[$0.name] != nil && $0.tick < 480 }), let level = levels[sign.name] {
            let before = bars[..<bar].reversed().lazy.compactMap { $0.signs?.last { levels[$0.name] != nil } }.first.flatMap { levels[$0.name] }
            out.append(before.map { $0 < level ? "louder" : $0 > level ? "softer" : sign.name } ?? sign.name)
        }
        if out.isEmpty, isSilent(before: bar) { out.append("after a rest") }
        return out.isEmpty ? nil : out.joined(separator: ", ")
    }

    /// All voices rest at the end of the bar before, for a beat or longer.
    func isSilent(before bar: Int) -> Bool {
        guard bar > 0 else { return false }
        let whole = ticks(of: bar - 1), beat = 1920 / time(at: bar - 1).unit
        return !bars[bar - 1].voices.contains { voice in
            zip(voice.events, Self.starts(voice.events, bar: whole).dropFirst()).contains { !$0.pitches.isEmpty && $1 > whole - beat }
        }
    }
}

extension Work {
    /// The bars that are known, from the beginning up to the end of a section. Of a piece that is learned step by step what is firm, of another one what was played; all of it where nothing says so.
    var known: Range<Int> {
        let whole = 0..<sheet.bars.count, sections = sections
        guard !plays.isEmpty, way.map({ $0.wholes.isEmpty && $0.frees.isEmpty }) ?? true, let first = sections.first else { return whole }
        if way?.readings.isEmpty == false || way?.begins != nil { return 0..<(sections.prefix { hold($0) >= .firm }.last ?? first).upperBound }
        return 0..<(sections.prefix { hold($0) > .new }.last?.upperBound ?? sheet.bars.count)
    }

    /// The best places to begin at, about so many and never closer than four bars: the beginning, then what the page shows most clearly.
    func starts(_ most: Int, _ marks: Marks) -> [Int] {
        let count = sheet.bars.count, begins = Set(sections.map(\.lowerBound))
        var points: [(bar: Int, points: Double)] = []
        for bar in 1..<max(2, count - 1) where bar < count - 1 {
            var sum = begins.contains(bar) ? min(6, ends(after: bar - 1)) / 2 + 1 : 0
            if marks.doubles.contains(bar) || marks.letters[bar] != nil { sum += 4 }
            if sheet.bars[bar].sharps.map({ $0 != sheet.sharps(at: bar - 1) }) ?? false { sum += 3 }
            if sheet.bars[bar].time.map({ $0 != sheet.time(at: bar - 1) }) ?? false { sum += 2 }
            if sheet.isSilent(before: bar) { sum += 2 }
            if sum > 0 { points.append((bar, sum)) }
        }
        var out = [0]
        for own in points.sorted(by: { ($1.points, $0.bar) < ($0.points, $1.bar) }) where out.count < most && !out.contains(where: { abs($0 - own.bar) < 4 }) { out.append(own.bar) }
        return out.sorted()
    }
}
