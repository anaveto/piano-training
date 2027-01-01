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
        /// Played by heart; from which bar up to which one it is played, where the user set that.
        var hearts: Set<String> = []
        var begins: [String: Int]?
        var ends: [String: Int] = [:]
        /// The user's own programme, and short pieces that were played.
        var programme: [String] = []
        var shorts: Set<String> = []
        var listener = Performing.Listener.hall
    }

    private var saved = Saved()
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let queue = DispatchQueue(label: "takes")
    /// The keys of the keyboard in use, as the app or a check says.
    static var room: () -> Room = { .whole }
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

    /// So many keys the bars that are performed need, or others of the piece, where the keyboard has too few for them.
    func lacks(_ work: Work, _ bars: Range<Int>? = nil, on own: Room? = nil) -> Int? {
        let room = own ?? Self.room()
        guard !room.isWhole else { return nil }
        return room.lacks(work.sheet.ends(bars ?? self.bars(work)))
    }
    /// It has notes there, and all of them lie on the keys: bars that only rest are nothing to perform.
    func lies(_ work: Work) -> Bool { !work.sheet.ends(bars(work)).isEmpty && lacks(work) == nil }

    func choose(_ work: String) { (saved.chosen, saved.chosenOn) = (work, today()); save() }

    /// The day on which a piece was worked on last.
    func last(_ work: Work) -> Int? { (work.plays.values.compactMap { $0.last?.day } + of(work.id).map(\.day)).max() }

    /// The pieces that are in work: those of the last days, else the one that was played last, else the newest. What does not lie on the keys waits, here and in all that the app chooses.
    func inWork(_ limits: Performing) -> [Work] {
        let all = Pieces.shared.listed.filter(lies), days = Dictionary(uniqueKeysWithValues: all.map { ($0.id, last($0) ?? .min) })
        let recent = all.filter { days[$0.id]! >= today() - limits.recent }.sorted { days[$0.id]! > days[$1.id]! }
        return recent.isEmpty ? Array(all.sorted { days[$0.id]! > days[$1.id]! }.prefix(1)) : recent
    }

    /// The piece for the cold start: the one that was chosen for today, else of those in work the one whose cold take is oldest.
    func piece(_ limits: Performing) -> Work? {
        if saved.chosenOn == today(), let own = saved.chosen.flatMap({ Pieces.shared[$0] }), lies(own) { return own }
        let cold = Dictionary(saved.all.filter(\.isCold).compactMap { own in own.work.map { ($0, own.day) } }) { max($0, $1) }
        return inWork(limits).enumerated().min { (cold[$0.element.id] ?? -1, $0.offset) < (cold[$1.element.id] ?? -1, $1.offset) }?.element
    }

    func isHeart(_ work: String) -> Bool { saved.hearts.contains(work) }
    func turnHeart(_ work: String) { saved.hearts.formSymmetricDifference([work]); save() }

    /// The bars that are performed: those that the user chose, else what is known.
    func bars(_ work: Work) -> Range<Int> {
        if let end = saved.ends[work.id], end > 0, end <= work.sheet.bars.count { return min(saved.begins?[work.id] ?? 0, end - 1)..<end }
        return Repertoire.shared.all.contains { $0.work == work.id && $0.state == .can } ? 0..<work.sheet.bars.count : work.known
    }
    /// Nothing: what is known.
    func setBars(_ bars: Range<Int>?, of work: String) {
        saved.begins = saved.begins ?? [:]
        saved.begins?[work] = bars?.lowerBound
        saved.ends[work] = bars?.upperBound
        save()
    }
    func hasBars(_ work: String) -> Bool { saved.ends[work] != nil }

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
        saved.begins?[work] = nil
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
        return Pieces.shared.listed.filter { piece in can.contains(piece.id) || whole.contains(piece.id) || (piece.way.map { ($0.wholes + $0.frees).contains { $0.share >= 0.95 } } ?? false) }
    }
    /// Those that can be played on this keyboard.
    var ready: [Work] { finished.filter(lies) }

    /// Of those the ones that were not performed for longest, so many at least and so many minutes.
    func programme(pieces least: Int, minutes: Int) -> [Work] {
        if !saved.programme.isEmpty { return saved.programme.compactMap { Pieces.shared[$0] }.filter(lies) }
        let days = Dictionary(saved.all.compactMap { own in own.work.map { ($0, own.day) } }) { max($0, $1) }
        var out: [Work] = [], seconds = 0.0
        for piece in ready.sorted(by: { (days[$0.id] ?? -1, $0.added) < (days[$1.id] ?? -1, $1.added) }) where out.count < least || seconds < Double(60 * minutes) {
            out.append(piece)
            seconds += piece.sheet.seconds
        }
        return out
    }

    /// The finished piece that comes back by heart today: first what Repertoire asks for, then what was not played for longest; none that was played today.
    var heart: Work? {
        let due = Repertoire.shared.due.compactMap(\.work), all = ready.filter { last($0) != today() }
        return due.lazy.compactMap { id in all.first { $0.id == id } }.first ?? all.min { (last($0) ?? -1) < (last($1) ?? -1) }
    }

    // MARK: What a step has today

    /// The music for a step is there, and its time is now.
    func isThere(_ step: Performing.Step, _ limits: Performing) -> Bool {
        switch step {
        case .take: Self.room().isWhole || hasShorts(limits) || Pieces.shared.listed.contains(where: lies)
        // Automatic practice begins with it only where the user wants that.
        case .cold: limits.isFirst && isFresh && cold == nil && piece(limits) != nil
        case .on, .start: (inWork(limits) + ready).contains { bars($0).count > limits.bars }
        case .heart: heart != nil
        case .row, .listeners, .recital: programme(pieces: limits.few, minutes: 0).count >= limits.few
        }
    }

    /// The app's collection has a short piece for this keyboard, as long as it is set.
    func hasShorts(_ limits: Performing) -> Bool { Shorts.shared.isThere(limits.lengths, on: Self.room()) }

    // MARK: Signs in the score

    /// The places from which the piece can be begun: those that the user set, else proposed ones, with those where cold takes broke again and again.
    func starts(_ work: Work, _ limits: Performing) -> [Int] {
        if let own = work.way?.starts { return own.filter { $0 < work.sheet.bars.count }.sorted() }
        let begins = work.sections.map(\.lowerBound), broken = breaks(work, limits).map { bar in begins.last { $0 <= bar } ?? 0 }
        return Array(Set(work.starts(limits.places) + broken)).sorted()
    }

    /// Those among the bars that are performed; where there is none, the first of these.
    func places(_ work: Work, _ limits: Performing) -> [Int] {
        let bars = bars(work), all = starts(work, limits).filter(bars.contains)
        return all.isEmpty ? [bars.lowerBound] : all
    }

    /// The bars in which cold takes stopped or went back on so many days.
    func breaks(_ work: Work, _ limits: Performing) -> [Int] {
        var days: [Int: Set<Int>] = [:]
        for own in of(work.id) where own.isCold { for slip in own.verdict.slips { days[slip.bar, default: []].insert(own.day) } }
        return days.filter { $0.value.count >= limits.breaks }.keys.sorted()
    }
}

/// What a sheet says besides its notes about where it is repeated and where something new begins. Bars from 0.
struct Marks: Equatable {
    var doubles: Set<Int> = [], letters: [Int: String] = [:]
    var jumps: [Terrain.Jump] = []
    /// The last bar where it goes back to the beginning, or to a sign, and ends there.
    var fine: Int?

    init(_ sheet: Sheet) {
        let bars = sheet.bars, order = sheet.order
        for bar in bars.indices {
            if bars[bar].opens == true { doubles.insert(bar) }
            if bars[bar].closes != nil || ["light-light", "light-heavy", "heavy-light"].contains(bars[bar].edge ?? "") { doubles.insert(bar + 1) }
            if let letter = bars[bar].signs?.first(where: { $0.name == "rehearsal" })?.text { letters[bar] = letter }
        }
        doubles = doubles.filter { $0 > 0 && $0 < bars.count }
        for (bar, next) in zip(order, order.dropFirst()) where next != bar + 1 {
            let jump = Terrain.Jump(from: bar, to: next)
            if !jumps.contains(jump) { jumps.append(jump) }
        }
        if let last = order.last, last + 1 < bars.count { fine = last }
    }
}

extension Sheet {
    /// The lowest and the highest key of some bars; none where they only rest.
    func ends(_ own: Range<Int>) -> [Int] {
        var (low, high) = (Int.max, Int.min)
        for bar in bars[own.clamped(to: bars.indices)] { for voice in bar.voices { for event in voice.events { for pitch in event.pitches { (low, high) = (min(low, pitch.key), max(high, pitch.key)) } } } }
        return low <= high ? [low, high] : []
    }

    /// How long it lasts at its own tempo.
    var seconds: Double { Double(begins.last ?? 0) / 480 * 60 / Double(max(10, tempo)) }

    /// What is new in a bar, to know it by: "in E♭ major", "after a rest", "softer". Nothing where the number has to do.
    func landmark(_ bar: Int) -> String? {
        guard bar > 0, bar < bars.count else { return "the beginning" }
        var out: [String] = []
        let marks = Marks(self)
        if let letter = marks.letters[bar] { out.append("letter \(letter)") }
        if let sharps = bars[bar].sharps, sharps != self.sharps(at: bar - 1) { out.append("new key signature") }
        if let time = bars[bar].time, time != self.time(at: bar - 1) { out.append("\(time.beats)/\(time.unit)") }
        if out.isEmpty, marks.doubles.contains(bar) { out.append("after the double bar") }
        /// The loudness at a sign and after it: fp begins loud and goes on soft.
        func begins(_ name: String) -> Double? { Piece.Sign.letters(name)?.level }
        func ends(_ name: String) -> Double? { Piece.Sign.letters(name).flatMap { $0.after ?? $0.level } }
        if let sign = bars[bar].signs?.first(where: { begins($0.name) != nil && $0.tick < 480 }), let level = begins(sign.name) {
            let before = bars[..<bar].reversed().lazy.compactMap { $0.signs?.last { ends($0.name) != nil } }.first.flatMap { ends($0.name) }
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
    /// The sections in which it is learned.
    @MainActor var sections: [Range<Int>] { sections(of: PieceTurns.shared.rules().section) }

    /// The bars that are known, from the beginning up to the end of a section. Of a piece in its first cycle the sections that had their turn, of another one what was played; all of it where nothing says so.
    @MainActor var known: Range<Int> {
        let whole = 0..<sheet.bars.count, sections = sections
        guard !plays.isEmpty, way.map({ $0.wholes.isEmpty && $0.frees.isEmpty }) ?? true, let first = sections.first else { return whole }
        if way?.readings.isEmpty == false || way?.begins != nil {
            let turn = PieceTurns.shared.turn(self)
            return turn.cycle > 1 ? whole : 0..<(sections.prefix { !turn.left.contains(.section($0)) }.last ?? first).upperBound
        }
        return 0..<(sections.prefix { $0.contains { plays[$0]?.isEmpty == false } }.last?.upperBound ?? sheet.bars.count)
    }

    /// Where a phrase seems to end after a bar, as points: slurs that close, a rest or a long note at its end, a double bar, a change of key or metre, and the usual four and eight bars.
    func ends(after bar: Int) -> Double {
        let bars = sheet.bars
        guard bars.indices.contains(bar), bar + 1 < bars.count else { return 100 }
        var points = 0.0
        let own = bars[bar], next = bars[bar + 1]
        if next.sharps != nil || next.time != nil { points += 2 }
        let place = sheet.number(bar)
        if place > 0, place % 4 == 0 { points += 1.5 }
        if place > 0, place % 8 == 0 { points += 1 }
        let ticks = sheet.ticks(of: bar)
        for staff in 0...1 {
            let voices = own.voices.filter { $0.staff == staff && $0.events.contains { !$0.pitches.isEmpty } }
            guard let voice = voices.first else { points += 0.5; continue }
            let events = voice.events.filter { !$0.isGrace }, weight = staff == 0 ? 1.0 : 0.5
            guard let last = events.last else { continue }
            if last.pitches.isEmpty { points += 1.2 * weight } else if last.pitches.contains(where: \.isTied) { points -= 2 * weight } else if last.length.ticks * 3 >= Double(ticks) { points += 1 * weight }
            // Slurs that are still open go over the bar line.
            let open = voice.events.reduce(0) { $0 + $1.slurBegins - $1.slurEnds + ($1.slurs ?? []).reduce(0) { $0 + ($1.begins ? 1 : -1) } }
            if open > 0 { points -= 1.5 * weight } else if last.slurEnds > 0 || last.slurs?.contains(where: { !$0.begins }) == true { points += 1.2 * weight }
        }
        return points
    }

    /// The best places to begin at, about so many and never closer than four bars: the beginning, then what the page shows most clearly.
    @MainActor func starts(_ most: Int) -> [Int] {
        let count = sheet.bars.count, marks = Marks(sheet), begins = Set(sections.map(\.lowerBound))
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
