import Foundation
import Observation

/// The numbers of the rules by which pieces are learned in cycles.
struct PieceRules: Codable, Equatable {
    /// A piece is put away for the time being when more per cent of its notes were right with the metronome.
    var over = 95
    /// After so many days it comes back, and each time after so many times as long as the time before.
    var days = 7, growth = 2
    /// So many of a hundred minutes of practice, at most, are for pieces that come back.
    var returning = 15
    /// A piece that is not put away waits for so many cycles of other pieces, and after each further cycle for so many times as many.
    var rest = 1, restGrowth = 2
    /// The run with the metronome is no slower than so many per cent of the piece's tempo. A piece that the app chose and that was read slower, or with fewer per cent of its notes right, is put back.
    var slowest = 50, right = 80
    /// Bars of a section; the part of a bar that it has more before and after them, in per cent; and the per cent of the piece's tempo at which it begins the first time.
    var section = 4, overlap = 50, start = 60
    /// Bars of a new piece at most, and when none of these is left.
    var bars = 40, longer = 100
    /// Levels by which the next one is easier after one that was put back, and harder when none is left; and how far a piece may lie above that level to play.
    var step = 0.5, above = 2.5
    /// A passage is played by each hand alone at first.
    var apart = false
}

/// A piece is learned in cycles, hands together, and pieces take turns. In the first cycle the whole is played in free tempo, then each section with the metronome. In every later one the
/// whole is played in free tempo, then once with the metronome, then each section that had an error in it. With enough right in that run the piece is put away and comes back some days
/// later. After a cycle another piece has its turn.
@MainActor @Observable
final class PieceTurns {
    enum Kind: Codable, Hashable { case free, metronome, section(Range<Int>)
        var bars: Range<Int>? { if case .section(let bars) = self { bars } else { nil } }
    }

    /// What is played next of a piece.
    struct Step: Hashable {
        /// The piece in Pieces.
        let id: String, title: String
        let kind: Kind, cycle: Int
        /// All its bars, or those of the section, without what the section has more on either side.
        let bars: Range<Int>
        /// Quarter notes a minute at the first of these bars: with the metronome that of the run, of a section the one that it gets up to, in free tempo the one that is expected.
        let tempo: Int
        /// How long it takes, about.
        let seconds: Double
        /// Why it comes, as a sentence.
        let reason: String
    }

    /// What a step brought.
    struct Result: Equatable {
        /// The part of the notes that was right, and the bars with errors, from 0.
        var share = 1.0, errors: Set<Int> = []
        /// In free tempo: the tempo of each bar of the piece, in quarter notes a minute.
        var tempos: [Double?] = []
        /// Of a section: the fastest tempo that was clean.
        var clean: Int?
        /// How long it took, where that is known.
        var seconds: Double?
    }

    /// Where a piece stands.
    struct Turn: Codable, Equatable {
        var cycle = 1
        /// The steps left of the cycle, in their order.
        var left: [Kind]
        /// The sections with errors in the last run with the metronome, and whether that was over the limit.
        var faulty: [Range<Int>] = [], isOver = false
        /// The day on which it comes back, where it is put away; how long the next time will be; how often it came back.
        var due: Int?, gap: Int, returns = 0
        /// It waits for so many cycles of other pieces, from the one on that was the last of its own.
        var rest = 1, ended: Int?
        /// The player chose it, not the app; put back after its first reading.
        var isOwn: Bool, isBack = false
        /// Its place in the order in which first readings, cycles and steps came.
        var read: Int?, begun: Int?, played: Int?
        /// The days on which the whole and each section, by its first bar, were played last.
        var whole: Int?, sections: [Int: Int] = [:]
        /// The tempo of the last run in free tempo, as a part of the piece's own.
        var pace: Double?
        /// Played in all, and since it first came back.
        var seconds = 0.0, returned = 0.0

        /// A step of its cycle was played, and others are left.
        var isBegun = false
    }

    /// A piece that may come as a new one. `isOwn`: the player chose it; `read`, `play`: how hard it is; `work`: the piece itself, not yet kept; `open`: it goes to the player's pieces.
    struct Offer { let id: String, isOwn: Bool, read: Double, play: Double, bars: Int, work: () -> Work?, open: () -> Void }

    /// The checks set one that is not kept.
    static var shared = PieceTurns()
    /// By the piece.
    private(set) var turns: [String: Turn]
    var rules: PieceRules { didSet { if isKept, rules != oldValue { Kept.set(rules, "pieceRules") } } }
    /// The checks set another day, and other pieces to choose from.
    @ObservationIgnored var today: () -> Int = { Date.days(since: 2026) }
    @ObservationIgnored var offers: () -> [Offer] = PieceTurns.listed
    @ObservationIgnored private let isKept: Bool
    /// The new piece that was named last, before it is opened; and those that cannot be opened.
    @ObservationIgnored private var offered: (work: Work, offer: Offer)?
    @ObservationIgnored private var unfit: Set<String> = []

    init(isKept: Bool = true) {
        self.isKept = isKept
        turns = isKept ? Kept.list("pieceTurns", "pieces that you learn") : [:]
        rules = isKept ? Kept.defaults(PieceRules.self, "pieceRules", "the rules for pieces") ?? PieceRules() : PieceRules()
    }

    private func keep() { if isKept { Kept.set(turns, "pieceTurns") } }

    // MARK: Where a piece stands

    private func isOver(_ share: Double) -> Bool { 100 * share > Double(rules.over) }
    /// The steps of a first cycle, and of a later one. A piece that is no longer than a section is that section, once in each cycle.
    private func steps(_ cycle: Int, _ sections: [Range<Int>]) -> [Kind] { sections.count < 2 ? sections.map(Kind.section) : cycle == 1 ? [.free] + sections.map(Kind.section) : [.free, .metronome] }

    /// Where a piece stands; one from before there were cycles goes on from the place that it had reached.
    func turn(_ work: Work) -> Turn {
        let sections = work.sections(of: rules.section)
        guard var own = turns[work.id] else { return reached(work, sections) }
        // Where the sections are others by now: those that have bars of the ones before.
        func now(_ old: [Range<Int>]) -> [Range<Int>] { old.allSatisfy(sections.contains) ? old : sections.filter { new in old.contains { $0.overlaps(new) } } }
        own.left = own.left.filter { $0.bars == nil } + now(own.left.compactMap(\.bars)).map(Kind.section)
        own.faulty = now(own.faulty)
        if own.left.isEmpty { (own.left, own.isBegun) = (steps(own.cycle, sections), false) }
        return own
    }

    /// By what is kept with the piece, and by the bars of it that were clean at some tempo by themselves.
    private func reached(_ work: Work, _ sections: [Range<Int>]) -> Turn {
        let way = work.way ?? Way(), readings = way.readings + way.frees
        var own = Turn(left: steps(1, sections), gap: rules.days, rest: rules.rest, isOwn: true)
        own.pace = way.curve.flatMap { pace($0, work.sheet) }
        own.whole = (readings + way.wholes).map(\.day).max()
        if let last = way.wholes.last {
            (own.cycle, own.left) = (way.wholes.count + 1, steps(2, sections))
            if isOver(last.share) { (own.due, own.gap, own.returns) = (last.day + rules.days, rules.days * rules.growth, 1) }
            return own
        }
        // "3f2a91bc/4-8:own:2:0": both hands, in its own key.
        let worked = Speeds.shared.last.compactMap { name, last -> (bars: Range<Int>, day: Int)? in
            guard last.tempo > 0, name.hasPrefix(work.id + "/"), name.hasSuffix(":own:2:0") else { return nil }
            let edges = name.dropFirst(work.id.count + 1).prefix { $0 != ":" }.split(separator: "-").compactMap { Int($0) }
            return edges.count == 2 && edges[0] < edges[1] ? (edges[0]..<edges[1], last.day) : nil
        }
        for section in sections { own.sections[section.lowerBound] = worked.filter { $0.bars.overlaps(section) }.map(\.day).max() }
        guard sections.count > 1 else { return own }
        let left = sections.filter { section in !section.allSatisfy { bar in work.isFirm(bar) || worked.contains { $0.bars.contains(bar) } } }
        own.left = (readings.isEmpty ? [.free] : []) + left.map(Kind.section)
        own.isBegun = !readings.isEmpty && !left.isEmpty
        if own.left.isEmpty { (own.cycle, own.left) = (2, steps(2, sections)) }
        return own
    }

    /// The middle of the tempos of the bars, as a part of the piece's own.
    private func pace(_ tempos: [Double?], _ sheet: Sheet) -> Double? {
        let all = tempos.enumerated().compactMap { bar, tempo in sheet.bars.indices.contains(bar) ? tempo.map { $0 / max(1, sheet.speed(at: bar)) } : nil }.sorted()
        return all.isEmpty ? nil : all[all.count / 2]
    }

    /// So many cycles of other pieces come before its next one.
    func waits(_ turn: Turn) -> Int { turn.isBegun || turn.due != nil ? 0 : turn.ended.map { max(0, $0 + turn.rest - (turns.values.compactMap(\.ended).max() ?? 0)) } ?? 0 }
    /// The fastest tempo at which a section was clean, as a part of the piece's own.
    func clean(_ bars: Range<Int>, of work: Work) -> Double? { let own = part(bars, of: work); return Speeds.shared.best[own.speed + ":0"].map { min(1, Double($0.tempo) / Double(own.most!)) } }

    // MARK: What comes

    /// The next step of today, nothing where none may come. `session`: the steps that were played in this session; `level`: what is read in free tempo; `practised`: the seconds of
    /// practice in all areas, of which what comes back has its part.
    func next(after session: [Step] = [], level: Double, practised: Double, _ settings: Settings) -> Step? {
        let today = today(), cycles = turns.values.compactMap(\.ended).max() ?? 0, last = turns.filter { $0.value.begun != nil }.max { $0.value.begun! < $1.value.begun! }?.key
        let all = Pieces.shared.listed.filter { turns[$0.id] != nil || $0.way.map { !$0.readings.isEmpty || !$0.wholes.isEmpty } ?? false }.map { (work: $0, turn: turn($0)) }.filter { !$0.turn.isBack && !$0.turn.left.isEmpty }
        // The whole comes in one session a day, with the metronome after the free one, and a section not on two days in a row.
        let ready = all.filter { work, turn in
            guard let bars = turn.left[0].bars else { return turn.whole != today || turn.left[0] == .metronome && session.last.map { $0.id == work.id && $0.kind == .free } ?? false }
            return today - (turn.sections[bars.lowerBound] ?? -9) > 1 && !Speeds.shared.rests(part(bars, of: work).speed, 0)
        }
        func step(_ own: (work: Work, turn: Turn)?) -> Step? { own.map { self.step($0.turn.left[0], of: $0.work, settings) } }
        func waited(_ turn: Turn) -> Int { turn.ended.map { $0 + turn.rest } ?? 0 }
        // First a cycle that is under way: of the piece at hand, else of the one that waited longest.
        let begun = ready.filter(\.turn.isBegun)
        if let own = begun.first(where: { $0.work.id == session.last?.id }) ?? begun.min(by: { $0.turn.played ?? 0 < $1.turn.played ?? 0 }) { return step(own) }
        // Then what comes back today, what has rested, and a new one: no piece has two cycles in a row while another one can come.
        let open = ready.filter { !$0.turn.isBegun && $0.turn.due ?? today <= today }, others = open.filter { $0.work.id != last }
        let back = others.filter { $0.turn.due != nil }.min { $0.turn.due! < $1.turn.due! }, returned = turns.values.reduce(0) { $0 + $1.returned }
        if back != nil, 100 * returned <= Double(rules.returning) * practised { return step(back) }
        if let own = others.filter({ $0.turn.due == nil && ($0.turn.ended == nil || cycles >= waited($0.turn)) }).min(by: { waited($0.turn) < waited($1.turn) }) { return step(own) }
        if let new = new(level) { return step((new, turn(new))) }
        return step(back ?? others.min { waited($0.turn) < waited($1.turn) } ?? open.first)
    }

    /// A piece that was not played yet: one that the player chose, else the hardest one that can be read by now, short ones first, then longer and harder ones.
    private func new(_ level: Double) -> Work? {
        let all = offers().filter { turns[$0.id] == nil && !unfit.contains($0.id) }
        // One step easier after each that was put back, and a step up again after each that held.
        let easier = turns.values.filter { !$0.isOwn && $0.read != nil }.sorted { $0.read! < $1.read! }.reduce(0) { max(0, $0 + ($1.isBack ? 1 : -1)) }
        func hardest(_ level: Double, _ bars: Int) -> Offer? { all.filter { $0.read <= level && $0.play <= level + rules.above && $0.bars <= bars }.max { ($0.read, $1.id) < ($1.read, $0.id) } }
        let steps = rules.step > 0 ? Int(12 / rules.step) : 0
        let first = all.first(where: \.isOwn) ?? (0...steps).lazy.flatMap { step in [self.rules.bars, self.rules.longer].lazy.map { (level + Double(step - easier) * self.rules.step, $0) } }.compactMap { hardest($0, $1) }.first
        guard let offer = first ?? all.min(by: { ($0.read, $0.bars, $0.id) < ($1.read, $1.bars, $1.id) }) else { return nil }
        if let offered, offered.work.id == offer.id { return offered.work }
        guard let work = offer.work(), offer.isOwn || work.staves(work.sheet.bars.indices).count > 1 else {
            log.error("piece \(offer.id, privacy: .public) does not come: it cannot be read, or it is for one hand")
            unfit.insert(offer.id)
            return new(level)
        }
        offered = (work, offer)
        return work
    }

    /// The pieces that the player learns by the list Repertoire; then all others of it that have a score in the app and that the player does not know.
    static func listed() -> [Offer] {
        let own = Repertoire.shared, pieces = Pieces.shared, typed = Set((pieces.scores?.entries ?? []).map(\.id))
        func offer(_ work: ListedPiece, isOwn: Bool) -> Offer? {
            guard let id = typed.contains(work.id) ? "repertoire-" + work.id : work.mine.map({ "own-" + $0 }), isOwn || work.read != nil && work.bars != nil else { return nil }
            return Offer(id: id, isOwn: isOwn, read: work.read ?? 0, play: work.play ?? work.read ?? 0, bars: work.bars ?? 0) {
                guard pieces[id] == nil else { return pieces[id] }
                return pieces.score(of: work).flatMap { try? Sheet(file: pieces.file($0.entry, of: $0.shelf)) }.map { var sheet = $0; (sheet.title, sheet.composer) = (work.title, own.list.composer(work)); return Work(id: id, sheet: sheet, source: .own) }
            } open: { if let (entry, shelf) = pieces.score(of: work) { _ = try? pieces.open(entry, of: shelf) } }
        }
        let chosen = own.all.filter { $0.state == .learning }.sorted { ($0.begun ?? $0.added) < ($1.begun ?? $1.added) }, known = Set(own.all.filter { $0.state != .want }.map(\.id)).union(own.unwanted).union(own.seen)
        return chosen.compactMap { one in
            guard let id = one.work, let work = pieces[id] else { return own.list[one.id].flatMap { offer($0, isOwn: true) } }
            return Offer(id: id, isOwn: true, read: 0, play: 0, bars: work.sheet.bars.count, work: { work }, open: {})
        } + own.list.works.filter { $0.isTyped && !known.contains($0.id) }.compactMap { offer($0, isOwn: false) }
    }

    // MARK: A step

    /// Any step of a piece, also one that the rules do not ask for now.
    func step(_ kind: Kind, of work: Work, _ settings: Settings) -> Step {
        let turn = turn(work), sheet = work.sheet, own = part(kind, of: work, turn, settings)
        return Step(id: work.id, title: work.title, kind: kind, cycle: turn.cycle, bars: own.bars, tempo: own.most ?? own.tempo, seconds: seconds(own, sheet, turn, settings), reason: reason(kind, turn))
    }

    private func reason(_ kind: Kind, _ turn: Turn) -> String {
        switch kind {
        case .free:
            if turn.returns > 0 { return "It was put away and is back." }
            if turn.cycle > 1 { return "Cycle \(turn.cycle) begins with the whole piece in free tempo." }
            return turn.isOwn ? "You chose this piece: this is its first reading." : "A new piece, as hard as what you read now."
        case .metronome: return "The whole piece once with the metronome, at the tempo that you played."
        case .section(let bars): return turn.faulty.contains(bars) ? "With the metronome there were mistakes in these bars." : "Cycle \(turn.cycle): each section in turn."
        }
    }

    /// How a section is played: as every exercise that gets faster, up to the piece's tempo.
    private func part(_ bars: Range<Int>, of work: Work) -> SightReader.Part {
        let edge = work.sheet.overlap(bars, rules.overlap), tempo = work.sheet.speed(at: bars.lowerBound - (edge.from == nil ? 0 : 1)), most = max(10, Int(tempo.rounded()))
        return SightReader.Part(id: work.id, bars: bars, tempo: max(10, most * rules.start / 100), pushes: true, most: most, from: edge.from, to: edge.to)
    }

    private func part(_ kind: Kind, of work: Work, _ turn: Turn, _ settings: Settings) -> SightReader.Part {
        let pace = turn.pace ?? 0, tempo = work.sheet.speed(at: 0), least = Double(rules.slowest) / 100
        switch kind {
        // The first reading takes each bar once.
        case .free: return SightReader.Part(id: work.id, bars: work.sheet.bars.indices, tempo: max(10, Int((tempo * (turn.pace ?? least)).rounded())), isFree: true, asPrinted: settings.playing.asPrinted && turn.cycle > 1)
        case .metronome: return SightReader.Part(id: work.id, bars: work.sheet.bars.indices, tempo: max(10, Int((tempo * min(1, max(least, pace))).rounded())), asPrinted: settings.playing.asPrinted)
        case .section(let bars): return part(bars, of: work)
        }
    }

    /// The step as it is played, always by both hands; a new piece is opened with it. A section that rests until tomorrow comes again and again at the tempo that was clean.
    func part(of step: Step, _ settings: Settings) -> SightReader.Part? {
        if turns[step.id] == nil, let offered, offered.work.id == step.id {
            if Pieces.shared[step.id] == nil { offered.offer.open() }
            var own = turn(Pieces.shared[step.id] ?? offered.work)
            own.isOwn = offered.offer.isOwn
            turns[step.id] = own
            keep()
        }
        guard let work = Pieces.shared[step.id] else { return nil }
        var own = part(step.kind, of: work, turn(work), settings)
        if own.pushes, Speeds.shared.rests(own.speed, 0) { (own.pushes, own.repeats, own.tempo) = (false, true, Speeds.shared.climbs[own.speed + ":0"]?.fastest ?? own.tempo) }
        return own
    }

    /// How long a part takes, about. A section goes as its climb does, for a player who is clean up to somewhat more than the time before, the first time up to 80 % of the tempo.
    private func seconds(_ part: SightReader.Part, _ sheet: Sheet, _ turn: Turn, _ settings: Settings) -> Double {
        guard let most = part.most else {
            let own = (part.asPrinted ? sheet.order(part.bars) : Array(part.bars)).reduce(0) { $0 + Double(sheet.ticks(of: $1)) / sheet.speed(at: $1) } / 8 * sheet.speed(at: 0) / Double(part.tempo)
            return own + (part.isFree ? 0 : Double(settings.countdown * 60) / Double(part.tempo))
        }
        guard var climb = Speeds.shared.climb(part.speed, [0], start: part.tempo, upTo: most, settings.push) else { return 0 }
        let quarters = Double(sheet.excerpt(part.bars, from: part.from, to: part.to).begins.last!) / 480, limit = climb.before.map { min(most, $0 * 115 / 100) } ?? most * 80 / 100
        let free = max(1, min(Double(limit), Double(most) * (turn.pace ?? Double(rules.slowest) / 100)))
        var seconds = 0.0
        while !climb.isOver {
            if case .graded(let tempo) = climb.round {
                seconds += (quarters + Double(settings.countdown)) * 60 / Double(tempo)
                _ = climb.count(tempo <= limit ? .clean : .mistake, settings.push)
            } else { seconds += quarters * 60 / free; _ = climb.count(.free, settings.push) }
        }
        return seconds
    }

    // MARK: What it brought

    /// What a step brought, by what was played in the bars since `before`. Nothing where it is not over: of the whole less than half was reached, or the section has more rounds today.
    func result(of step: Step, since before: [Int: [Work.Play]]) -> Result? {
        guard let work = Pieces.shared[step.id] else { return nil }
        if let bars = step.kind.bars {
            guard let climb = Speeds.shared.climbs[part(bars, of: work).speed + ":0"], climb.isOver, Speeds.shared.rests(part(bars, of: work).speed, 0) else { return nil }
            return Result(clean: climb.fastest, seconds: climb.seconds)
        }
        let new = work.plays.filter { $0.value != before[$0.key] ?? [] }, isFirst = step.kind == .free && step.cycle == 1
        guard 2 * new.count > work.sheet.bars.count else { return nil }
        // Played more than once, a first reading is the first time, everything else the last.
        let played = new.compactMap { bar, plays in (isFirst && before[bar]?.count ?? 0 < plays.count ? plays[before[bar]?.count ?? 0] : plays.last).map { (bar: bar, play: $0) } }
        func notes(_ bar: Int) -> Double { Double(max(1, work.sheet.bars[bar].voices.reduce(0) { $0 + $1.events.reduce(0) { $0 + $1.pitches.count } })) }
        let share = played.reduce(0) { $0 + $1.play.share * notes($1.bar) } / played.reduce(0) { $0 + notes($1.bar) }
        let own = step.kind == .free ? Pieces.shared.freely.flatMap { $0.id == work.id ? Array(repeating: nil, count: $0.first) + $0.tempos : nil } : nil
        return Result(share: share, errors: Set(played.filter { $0.play.isWrong ?? ($0.play.share < 0.9) }.map(\.bar)), tempos: own ?? [])
    }

    /// Counts a step that is over. Any step may come at any time: what the cycle still asks for stays.
    func count(_ step: Step, _ result: Result) {
        guard var work = Pieces.shared[step.id] else { return }
        var own = turn(work)
        let sections = work.sections(of: rules.section), day = today(), place = 1 + (turns.values.compactMap(\.played).max() ?? 0), wasBegun = own.isBegun, left = own.left, reading = Way.Reading(day: day, share: result.share, slow: 0)
        var way = work.way ?? Way()
        // The app gives back what it put back only when the player takes it.
        if own.isBack { (own.isOwn, own.isBack) = (true, false) }
        own.played = place
        own.seconds += result.seconds ?? step.seconds
        if own.returns > 0 { own.returned += result.seconds ?? step.seconds }
        let isFirst = own.cycle == 1 && own.read == nil && (step.kind == .free || sections.count < 2)
        switch step.kind {
        case .free:
            (own.whole, own.pace) = (day, pace(result.tempos, work.sheet) ?? own.pace)
            own.left.removeAll { $0 == .free }
            if way.readings.isEmpty { way.readings = [reading] } else { way.frees = (way.frees + [reading]).suffix(10) }
            if !result.tempos.isEmpty { way.curve = result.tempos }
        case .metronome:
            // It says which sections need work, whatever was left before it.
            (own.whole, own.isOver, own.cycle) = (day, isOver(result.share), max(2, own.cycle))
            own.faulty = sections.filter { !result.errors.isDisjoint(with: $0) }
            own.left = own.faulty.map(Kind.section)
            way.wholes = (way.wholes + [reading]).suffix(10)
        case .section(let bars):
            own.sections[bars.lowerBound] = day
            own.left.removeAll { $0 == step.kind }
            if sections == [bars] { own.isOver = result.clean ?? 0 >= step.tempo }
        }
        if isFirst {
            own.read = place
            let isSlow = step.kind == .free ? own.pace.map { 100 * $0 < Double(rules.slowest) } ?? false : 100 * (result.clean ?? 0) < rules.slowest * step.tempo
            own.isBack = !own.isOwn && (isSlow || 100 * result.share < Double(rules.right))
        }
        own.isBegun = wasBegun || own.left != left
        if own.isBegun, !wasBegun { own.begun = place }
        log.notice("piece \(step.id, privacy: .public), cycle \(own.cycle), \(String(describing: step.kind), privacy: .public): \(Int(1000 * result.share)) of 1000 right, errors in \(result.errors.count) bars, tempo \(Int(100 * (own.pace ?? 0))) % of its own, clean at \(result.clean ?? 0) of \(step.tempo)\(own.isBack ? ": put back" : "", privacy: .public)")
        if own.isBegun, own.left.isEmpty {
            // The cycle is over, and another piece has its turn.
            own.ended = 1 + (turns.values.compactMap(\.ended).max() ?? 0)
            if own.isOver { (own.due, own.gap, own.returns, own.rest) = (day + own.gap, own.gap * rules.growth, own.returns + 1, rules.rest) } else { (own.due, own.rest) = (nil, own.cycle < 2 ? rules.rest : own.rest * rules.restGrowth) }
            log.notice("piece \(step.id, privacy: .public): cycle \(own.cycle) is over, \(own.due.map { "put away for \($0 - day) days" } ?? "\(own.rest) cycles of others come before the next", privacy: .public)")
            (own.cycle, own.left, own.isBegun, own.isOver) = (own.cycle + 1, steps(own.cycle + 1, sections), false, false)
        }
        turns[step.id] = own
        keep()
        work.way = way
        Pieces.shared.save(work)
    }
}
