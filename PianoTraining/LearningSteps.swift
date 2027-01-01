import Foundation

/// The page on which a piece is learned step by step: its rows, what each of them says, and which comes next.
@MainActor struct LearningSteps {
    struct Row { let title: String, text: String, isNext: Bool, hold: Work.Hold?, stage: Work.Stage }

    let piece: Work, today: Int
    /// Worked out once: each row asks for it, and a long piece has many.
    private let next: Work.Stage
    private var way: Way { piece.way ?? Way() }

    init(piece: Work, today: Int = Date.days(since: 2026)) { (self.piece, self.today, next) = (piece, today, piece.next(on: today)) }

    private func row(_ title: String, _ text: String, _ stage: Work.Stage, hold: Work.Hold? = nil) -> Row { Row(title: title, text: text, isNext: next == stage, hold: hold, stage: stage) }

    /// Those of a piece that comes back today: first the bars that were the hardest. Without one, nothing.
    var back: [Row] {
        guard piece.isBack(on: today) else { return [] }
        return piece.spots.map { spot in
            let isOver = piece.isOver(spot, on: today)
            return row(piece.sheet.name(spot), isOver ? "Played today" : "Once right, or three tries", .spot(spot), hold: isOver ? .firm : nil)
        } + [row("The whole piece with the metronome", way.wholes.last.map { "The last time \(words($0))" } ?? "", .whole)]
    }

    var readings: [Row] {
        [row("First reading", way.readings.first.map(words) ?? "Your own tempo, as you like: you say when you are done", .firstReading, hold: way.readings.isEmpty ? known(.firstReading) : .done),
         row("Second reading", way.readings.count > 1 ? compared(way.readings) : "Once more, to compare with the first", .secondReading, hold: way.readings.count > 1 ? .done : known(.secondReading))]
    }

    /// Each with the bars that lead from it into the next one.
    var sections: [Row] {
        let joins = piece.joins
        return piece.sections.flatMap { section in
            [row(piece.sheet.name(section), said(piece.hold(section)) + rest(section), .section(section), hold: piece.hold(section))]
                + joins.filter { $0.lowerBound == section.upperBound - 1 }.map { join in row("Into the next section, \(piece.sheet.name(join))", said(piece.hold(join)) + rest(join), .join(join), hold: piece.hold(join)) }
        }
    }

    var hard: [Row] {
        piece.weak.map { bars in
            Row(title: piece.sheet.name(bars), text: bars.allSatisfy { (piece.plays[$0] ?? []).suffix(3).allSatisfy { $0.share >= 0.9 } } ? "The notes are right, but you stop there" : "Goes wrong again and again", isNext: false, hold: nil, stage: .section(bars))
        }
    }

    var whole: [Row] {
        [row("The whole piece with the metronome", way.wholes.last.map(words) ?? "When the sections are secure", .whole, hold: way.wholes.contains { $0.share >= 0.95 } ? .done : known(.whole)),
         row("The whole piece, free", way.frees.last.map(words) ?? "Without a beat: the music follows you", .free, hold: way.frees.isEmpty ? known(.free) : .done)]
    }

    /// It was too easy: no result, and yet reached.
    private func known(_ stage: Work.Stage) -> Work.Hold? { piece.isKnown(stage, on: today) ? .firm : nil }
    private func said(_ hold: Work.Hold) -> String { switch hold { case .new: "Not begun"; case .begun: "Begun"; case .firm: "Secure; play it again another day"; case .done: "Done" } }
    /// Its speed is put away until tomorrow.
    private func rest(_ bars: Range<Int>) -> String { Speeds.shared.rests(section(bars).speed, 0) ? "; it had its turn today and comes at a steady tempo" : "" }
    private func words(_ one: Way.Reading) -> String { "\(SkillReport.percent(one.share)) of the notes right" + (one.slow == 0 ? "" : ", stopped in \(one.slow) bar\(one.slow == 1 ? "" : "s")") }
    private func compared(_ all: [Way.Reading]) -> String { words(all.last!) + "; the first time \(words(all[0]))" }

    /// What is played for a step.
    func part(_ stage: Work.Stage) -> SightReader.Part {
        var own = switch stage {
        case .section(let bars), .join(let bars): SightReader.Part.steady(section(bars))
        case .spot(let bars): SightReader.Part(id: piece.id, bars: bars, tempo: max(10, Int(piece.sheet.speed(at: bars.lowerBound))))
        case .firstReading, .secondReading, .free, .whole: SightReader.Part(id: piece.id, bars: 0..<piece.sheet.bars.count, tempo: max(10, Int(piece.sheet.speed(at: 0))), isFree: stage != .whole, asPrinted: stage == .whole || stage == .free)
        }
        own.stage = stage
        return own
    }

    /// A section begins well below the piece's tempo.
    private func section(_ bars: Range<Int>) -> SightReader.Part { SightReader.Part(id: piece.id, bars: bars, tempo: max(10, Int(piece.sheet.speed(at: bars.lowerBound)) * 60 / 100), pushes: true) }

    /// Where time was given and taken: the tempo of each bar beside the usual one.
    struct Tempos { let usual: Double, points: [(bar: Int, tempo: Double)] }
    var tempos: Tempos? {
        guard let curve = way.curve, curve.compactMap(\.self).count > 2 else { return nil }
        let known = curve.enumerated().compactMap { bar, tempo in tempo.map { (bar: bar + piece.sheet.number(0), tempo: $0) } }, usual = known.map(\.tempo).sorted()[known.count / 2]
        // From half to twice the usual one, as far down as up: one long wait stands at the edge and does not flatten all the rest.
        return Tempos(usual: usual, points: known.map { ($0.bar, min(2 * usual, max(usual / 2, $0.tempo))) })
    }

    /// The first bars of the sections, after a tap on a bar: it sets or removes a beginning.
    func begins(turning bar: Int) -> [Int] { Set(piece.sections.map(\.lowerBound)).symmetricDifference([bar]).sorted() }

    /// The bars among which the sections are set. The first one always begins one.
    struct Bar: Equatable { let name: String, spoken: String, begins: Bool, isFirst: Bool }
    var bars: [Bar] {
        let begins = Set(piece.sections.map(\.lowerBound))
        return piece.sheet.bars.indices.map { bar in
            Bar(name: piece.sheet.number(bar) == 0 ? "Upbeat" : "\(piece.sheet.number(bar))", spoken: piece.sheet.name(bar..<bar + 1) + (begins.contains(bar) ? ", a section begins" : ""), begins: begins.contains(bar), isFirst: bar == 0)
        }
    }
    var isAsSuggested: Bool { piece.way?.begins == nil }
}

extension LearningSteps.Row {
    /// What was reached; else which one comes next.
    var isReached: Bool { hold ?? .new >= .firm }
    var image: String { hold == .done ? "checkmark.circle.fill" : hold == .firm ? "checkmark.circle" : isNext ? "play.circle.fill" : "circle" }
}

/// The step whose page is open, and each bar's results before it.
@MainActor struct LearningTurn {
    var part: SightReader.Part?
    private var running: (stage: Work.Stage, before: [Int: [Work.Play]])?

    mutating func begin(_ stage: Work.Stage, of piece: Work) {
        Pieces.shared.stepped = nil
        (part, running) = (LearningSteps(piece: piece).part(stage), (stage, piece.plays))
    }

    /// What the last step brought is kept once its page is closed.
    mutating func finish(_ id: String) {
        guard part == nil, var running else { return }
        self.running = nil
        // "Too easy" and "Too hard" went on to another step; what is slower than the step, or only one hand, is none.
        if let own = Pieces.shared.stepped {
            Pieces.shared.stepped = nil
            guard let stage = own.stage else { return }
            running = (stage, own.before)
        }
        Pieces.shared.finish(id, running.stage, running.before)
    }
}

extension Pieces {
    /// Where the sections of a piece begin; without any, as suggested.
    func setSections(_ begins: [Int]?, of id: String) {
        guard var piece = self[id] else { return }
        var way = piece.way ?? Way()
        way.begins = begins
        piece.way = way
        save(piece)
    }

    /// What a step brought, once its page is closed. `before`: each bar's results until then.
    func finish(_ id: String, _ stage: Work.Stage, _ before: [Int: [Work.Play]]) {
        guard var piece = self[id] else { return }
        // The bars that were reached now. When it was played more than once, a first reading is the first time, everything else the last.
        let new = piece.plays.filter { $0.value != before[$0.key] ?? [] }
        guard !new.isEmpty else { return log.notice("step by step \(id, privacy: .public): \(String(describing: stage), privacy: .public) left without a note") }
        guard new.count * 2 > piece.sheet.bars.count else { return }
        let results = new.compactMap { bar, plays -> (play: Work.Play, notes: Double)? in
            let before = before[bar]?.count ?? 0
            guard let play = stage == .firstReading && before < plays.count ? plays[before] : plays.last else { return nil }
            return (play, Double(max(1, piece.sheet.bars[bar].voices.reduce(0) { $0 + $1.events.reduce(0) { $0 + $1.pitches.count } })))
        }
        let notes = results.reduce(0) { $0 + $1.notes }
        let reading = Way.Reading(day: Date.days(since: 2026), share: results.reduce(0) { $0 + $1.play.share * $1.notes } / notes, slow: results.filter(\.play.isSlow).count)
        log.notice("step by step \(id, privacy: .public): \(String(describing: stage), privacy: .public) over, \(new.count) of \(piece.sheet.bars.count) bars, \(Int(1000 * reading.share)) of 1000 right, stood still in \(reading.slow)")
        var way = piece.way ?? Way()
        switch stage {
        case .firstReading: way.readings = way.readings + [reading]
        case .secondReading: way.readings = way.readings.isEmpty ? [reading] : [way.readings[0], reading]
        case .whole: way.wholes = (way.wholes + [reading]).suffix(10)
        case .free:
            way.frees = (way.frees + [reading]).suffix(10)
            if let own = freely, own.id == id, own.first == 0 { way.curve = own.tempos }
        case .section, .join, .spot: return
        }
        piece.way = way
        save(piece)
    }
}
