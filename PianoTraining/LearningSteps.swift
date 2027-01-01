import Foundation

/// The page on which a piece is learned in cycles (PieceTurns.swift): its rows, what each of them says, and which comes next.
@MainActor struct LearningSteps {
    /// `isNext`: the cycle goes on with it; `isDone`: in this cycle it was played, or too easy.
    struct Row { let title: String, text: String, isNext: Bool, isDone: Bool, kind: PieceTurns.Kind }

    let piece: Work, turns: PieceTurns
    /// Worked out once: each row asks for it, and a long piece has many.
    let turn: PieceTurns.Turn
    private let parts: [Range<Int>]
    private var way: Way { piece.way ?? Way() }

    init(piece: Work, turns: PieceTurns? = nil) {
        let turns = turns ?? .shared
        (self.piece, self.turns, turn, parts) = (piece, turns, turns.turn(piece), piece.sections(of: turns.rules().section))
    }

    private func row(_ kind: PieceTurns.Kind, _ text: String) -> Row {
        Row(title: piece.name(kind), text: text, isNext: turn.left.first == kind, isDone: turn.isBegun && !turn.left.contains(kind) && (turn.cycle > 1 || kind != .metronome), kind: kind)
    }

    /// Where the piece stands among the others.
    var standing: String {
        func counted(_ number: Int, _ word: String) -> String { "\(number) \(word)\(number == 1 ? "" : "s")" }
        if let due = turn.due, !turn.isBegun { return "Put away for now, " + (due > turns.today() ? "back in " + counted(due - turns.today(), "day") : "back today") }
        let waits = turns.waits(turn)
        return "Cycle \(turn.cycle)" + (waits > 0 ? ", after \(counted(waits, "cycle")) of other pieces" : "")
    }

    /// A piece that is no longer than a section has only that one.
    var whole: [Row] {
        parts.count < 2 ? [] : [row(.free, (way.frees.last ?? way.readings.last).map(words) ?? "Your own tempo, as you like: you say when you are done"),
                                row(.metronome, way.wholes.last.map(words) ?? "Once, at the tempo that you played in free tempo")]
    }

    var sections: [Row] { parts.map { row(.section($0), said($0)) } }

    var hard: [Row] {
        piece.weak.map { bars in
            Row(title: piece.sheet.name(bars).capitalizedFirst, text: bars.allSatisfy { (piece.plays[$0] ?? []).suffix(3).allSatisfy { $0.share >= 0.9 } } ? "The notes are right, but you stop there" : "Goes wrong again and again", isNext: false, isDone: false, kind: .section(bars))
        }
    }

    private func said(_ section: Range<Int>) -> String {
        let clean = turns.clean(section, of: piece).map { $0 < 1 ? "clean at \(Int(100 * $0))% of the piece's tempo" : "clean at the piece's tempo" }
        let now = turn.faulty.contains(section) ? turn.left.contains(.section(section)) ? "Mistakes with the metronome" : "Practised after the mistakes" : nil
        // Its speed is put away until tomorrow.
        let rests = Speeds.shared.rests(turns.part(section, of: piece).speed, 0) ? "; it had its turn today and comes at a steady tempo" : ""
        return (now == nil && clean == nil ? "Not practised yet" : [now, clean].compactMap(\.self).joined(separator: ", ").capitalizedFirst) + rests
    }
    private func words(_ one: Way.Reading) -> String { "\(SkillReport.percent(one.share)) of the notes right" + (one.slow == 0 ? "" : ", stopped in \(one.slow) bar\(one.slow == 1 ? "" : "s")") }

    /// Where time was given and taken: the tempo of each bar beside the usual one.
    struct Tempos { let usual: Double, points: [(bar: Int, tempo: Double)] }
    var tempos: Tempos? {
        guard let curve = way.curve, curve.compactMap(\.self).count > 2 else { return nil }
        let known = curve.enumerated().compactMap { bar, tempo in tempo.map { (bar: bar + piece.sheet.number(0), tempo: $0) } }, usual = known.map(\.tempo).sorted()[known.count / 2]
        // From half to twice the usual one, as far down as up: one long wait stands at the edge and does not flatten all the rest.
        return Tempos(usual: usual, points: known.map { ($0.bar, min(2 * usual, max(usual / 2, $0.tempo))) })
    }

    /// The first bars of the sections, after a tap on a bar: it sets or removes a beginning.
    func begins(turning bar: Int) -> [Int] { Set(parts.map(\.lowerBound)).symmetricDifference([bar]).sorted() }

    /// The bars among which the sections are set. The first one always begins one.
    struct Bar: Equatable { let name: String, spoken: String, begins: Bool, isFirst: Bool }
    var bars: [Bar] {
        let begins = Set(parts.map(\.lowerBound))
        return piece.sheet.bars.indices.map { bar in
            Bar(name: piece.sheet.number(bar) == 0 ? "Upbeat" : "\(piece.sheet.number(bar))", spoken: piece.sheet.name(bar..<bar + 1) + (begins.contains(bar) ? ", a section begins" : ""), begins: begins.contains(bar), isFirst: bar == 0)
        }
    }
    var isAsSuggested: Bool { piece.way?.begins == nil }
}

extension LearningSteps.Row {
    var image: String { isDone ? "checkmark.circle.fill" : isNext ? "play.circle.fill" : "circle" }
}

/// The step whose page is open, and each bar's results before it.
@MainActor struct LearningTurn {
    var part: SightReader.Part?
    private var running: (step: PieceTurns.Step, before: [Int: [Work.Play]])?

    mutating func begin(_ kind: PieceTurns.Kind, of piece: Work, _ settings: Settings) {
        let step = PieceTurns.shared.step(kind, of: piece, settings)
        Pieces.shared.stepped = nil
        (part, running) = (PieceTurns.shared.part(of: step, settings), (step, piece.plays))
    }

    /// What the last step brought is kept once its page is closed.
    mutating func finish(_ settings: Settings) {
        guard part == nil, let running else { return }
        self.running = nil
        PieceTurns.shared.finish(running.step, since: running.before, settings)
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
}
