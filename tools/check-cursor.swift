// The page while it is played: where the cursor stands, how wide a line of few bars is, when a bar is scored, and how long a note has to be held.
//   chk.sh cursor …: the same sources as check-harmony, in a folder that holds Verovio's data
import Foundation
import os
let log = Logger(OSLog.disabled)
var isRight = true
func say(_ ok: Bool, _ what: String) {
    print(ok ? "ok " : "BAD", what)
    if !ok { isRight = false }
}

@MainActor func harmony(_ id: String, _ voicing: Voicing, _ key: Int, _ engraver: Engraver) throws -> (piece: Piece, bars: [Int]) {
    let exercise = HarmonyExercise(Progression.named[id]!, voicing, in: MusicKey(rawValue: key), tempo: 51)!
    return (try exercise.sheet.engraved(engraver, flows: true).piece, exercise.sheet.begins)
}

@MainActor func cursor(_ name: String, _ piece: Piece, _ bars: [Int]) {
    for kind in Cursor.allCases {
        var early: [String] = [], off: [String] = [], back: [String] = []
        for line in piece.lines {
            let edges = line.edges
            var last = -Double.infinity
            for now in stride(from: line.start, to: line.end, by: 20) {
                let x = line.cursor(Double(now), kind, beat: piece.beat, bars: bars, edges: edges), end = bars.first { $0 > now }!
                // The first bar line right of where this bar begins.
                let begin = line.x(Double(max(line.start, bars.last { $0 <= now }!)))
                if let edge = edges.first(where: { $0 > begin }), end < line.end, x + 1.6 * 180 > edge, x > begin { early.append("\(now): \(Int(x)) of \(Int(edge))") }
                if x < last - 1 { back.append("\(now)") }
                last = x
                if kind == .smooth || kind == .notes, let column = line.columns.first(where: { $0.tick == now }), abs(x - Double(column.x)) > 1 { off.append("\(now)") }
                if kind == .beats || kind == .bars, bars.contains(now), let column = line.columns.first(where: { $0.tick == now }), abs(x - Double(column.x)) > 1 { off.append("\(now)") }
            }
        }
        say(early.isEmpty && off.isEmpty && back.isEmpty, "\(name), \(kind.rawValue): \(early.isEmpty ? "in its bar until the next one begins" : "beyond the bar line \(early.prefix(3))")\(off.isEmpty ? ", on each beginning in time" : ", not on \(off.prefix(3))")\(back.isEmpty ? "" : ", back at \(back.prefix(3))")")
    }
}

/// Notes of one hand: number, from, to, where the last tied one begins.
func music(_ notes: [(Int, Int, Int, Int?)], _ ticks: Int) -> Piece {
    Piece(exercise: 0, key: MusicKey(rawValue: 7), beats: 4, unit: 4, upbeat: 0, ticks: ticks,
          notes: notes.map { own in
              var note = Piece.Note(key: own.0, start: own.1, end: own.2, staff: 0, voice: 1, touch: .plain)
              note.last = own.3
              return note
          }, lines: [Piece.Line(start: 0, end: ticks, height: 1000, staves: [0, 1500], columns: [.init(tick: 0, x: 0), .init(tick: ticks, x: 1000)], glyphs: [], strokes: [], shapes: [])])
}

/// One note, held so many beats, at this tempo.
@MainActor func held(_ beats: Double, tied: Double? = nil, for lasted: Double, tempo: Int, _ mark: Mark, again: Bool = false, shorter: Double? = nil) {
    let ticks = Int(beats * 480), piece = music([(60, 0, ticks, tied.map { ticks - Int($0 * 480) }), (again ? 60 : 62, ticks, ticks + 480, nil)]
                                                          // A value beside it that it could be taken for.
                                                          + (shorter.map { [(64, ticks + 480, ticks + 480 + Int($0 * 480), nil)] } ?? []), max(1920, ticks + 960))
    let passage = Passage(piece, Settings(), tempo: tempo, extract: ("a", "b", 1))
    passage.schedule(start: 100, tick: passage.pace)
    passage.press(0, late: 0)
    let end = 100 + lasted * 60 / Double(tempo)
    passage.advance(to: end)
    passage.release(0, at: end)
    passage.advance(to: end + 0.01)
    say(passage.marks[0] == mark, "\(beats) beats\(tied.map { ", the last \($0) of them tied" } ?? "")\(again ? ", then the same key" : "")\(shorter.map { ", beside notes of \($0)" } ?? ""), held \(lasted) at \(tempo): \(passage.marks[0].map { "\($0)" } ?? "-"), wanted \(mark)")
}

/// How many ms of a note have to sound before another key, for each value at 30, 60, 120 and 180 beats a minute, and before the same key where that differs.
@MainActor func lengths() {
    let tempos = [30, 60, 120, 180]
    let rows: [(name: String, beats: Double, shorter: Double?, other: [Double], same: [Int: Double])] = [
        ("sixteenth", 0.25, nil, [100, 50, 25, 17], [:]), ("eighth", 0.5, 0.25, [575, 288, 144, 96], [60: 100, 120: 50, 180: 33]),
        ("dotted eighth", 0.75, 0.5, [900, 450, 225, 150], [60: 350, 120: 75, 180: 50]), ("quarter", 1, 0.5, [1150, 575, 288, 192], [120: 100, 180: 67]),
        ("dotted quarter", 1.5, 1, [1800, 900, 450, 300], [120: 350, 180: 100]), ("half", 2, 1, [2800, 1150, 575, 383], [180: 267]),
        ("dotted half", 3, 2, [4800, 2150, 1075, 717], [180: 600]), ("whole", 4, 2, [6800, 3000, 1500, 1000], [180: 933])]
    for row in rows {
        for (tempo, other) in zip(tempos, row.other) {
            for again in [false, true] {
                let least = again ? row.same[tempo] ?? other : other, beat = Double(tempo) / 60_000
                held(row.beats, for: (least - 3) * beat, tempo: tempo, .off, again: again, shorter: row.shorter)
                held(row.beats, for: (least + 3) * beat, tempo: tempo, .right, again: again, shorter: row.shorter)
            }
        }
    }
}

@MainActor func scoring() {
    let piece = music((0..<8).map { (60 + $0, 480 * $0, 480 * $0 + 480, nil) }, 3840)
    func passage(_ change: (inout Settings) -> Void = { _ in }) -> Passage {
        var settings = Settings()
        change(&settings)
        let own = Passage(piece, settings, tempo: 60, extract: ("a", "b", 1))
        own.schedule(start: 100, tick: own.pace)
        return own
    }
    func pass(_ own: Passage, to time: Double) {
        own.advance(to: time)
        own.score(at: time)
    }
    // The first note right, the second one missed, the third one still to come.
    var own = passage()
    own.press(0, late: 0)
    own.release(0, at: 100.95)
    pass(own, to: 102.5)
    say(own.marks[0] == .right && own.marks[1] == .wrong && own.shown(0) == nil && own.shown(1) == nil && own.scoreShown.count == 0, "nothing is shown within the bar")
    pass(own, to: 103.95)
    say(own.marks[3] == .wrong && own.shown(0) == nil, "nor just before its end")
    pass(own, to: 104.01)
    say(own.shown(0) == .right && own.shown(1) == .wrong && own.shown(3) == .wrong && own.shown(4) == nil && own.scoreShown.count == 4, "then the bar is there as a whole")
    pass(own, to: 109)
    say(own.scored == piece.ticks && (4..<8).allSatisfy { own.shown($0) == .wrong }, "the last bar after its end")
    own = passage { $0.scoresBars = false }
    own.press(0, late: 0)
    say(own.shown(0) == .right, "at once, where that is set")
    own = passage()
    own.press(3, late: 0)
    pass(own, to: 104.35)
    say(own.scored == 0, "a key that is still down holds it back")
    pass(own, to: 104.7)
    say(own.scored == 1920, "but not for long")
}

MainActor.assumeIsolated {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    for (id, voicing, key) in [("♭VI7-V7♭9-i7*2", Voicing.rootless, 25), ("Imaj7-VI7-ii7-V7", .rootless, 1), ("I-IV-V-I", .close, 12)] {
        let own = try! harmony(id, voicing, key, engraver)
        cursor("\(id) \(voicing.rawValue)", own.piece, own.bars)
    }
    var narrow = 0, wide: [String] = []
    for progression in Progression.all {
        guard let exercise = HarmonyExercise(progression, .close, in: MusicKey(rawValue: progression.isMinor ? 22 : 7), tempo: 60), let own = try? exercise.sheet.engraved(engraver, flows: true) else { continue }
        let bars = own.lines.map(\.count), page = Double(130 * 180)
        guard let last = bars.last, bars.count > 1, 2 * last <= bars[0] else { continue }
        narrow += 1
        let used = Double(own.piece.lines.last!.columns.last!.x) / page
        if used > 0.8 { wide.append("\(progression.id): \(bars), \(Int(100 * used)) %") }
    }
    say(narrow > 0 && wide.isEmpty, "\(narrow) progressions end with a line of few bars; wide ones: \(wide.prefix(5))")
    // The user, 2026-12-26: a tied whole and quarter let go after the whole, a tied quarter and eighth let go after an eighth.
    held(5, tied: 1, for: 4, tempo: 64, .off)
    held(5, tied: 1, for: 4.6, tempo: 64, .right)
    held(1.5, tied: 0.5, for: 0.5, tempo: 60, .off)
    held(1.5, tied: 0.5, for: 1.3, tempo: 60, .right)
    held(1.5, tied: 0.5, for: 1, tempo: 60, .off, again: true)
    held(4, for: 3.7, tempo: 60, .right)
    held(4, for: 3.3, tempo: 60, .right)
    held(4, for: 2.8, tempo: 60, .off)
    held(4, for: 4.7, tempo: 60, .off)
    held(1, for: 0.8, tempo: 60, .right)
    held(1, for: 0.5, tempo: 60, .right)
    held(1, for: 0.5, tempo: 60, .off, shorter: 0.5)
    // Octaves as they were played on 27 December, and a quarter note held for an eighth.
    held(1, for: 0.39, tempo: 38, .right)
    held(1, for: 0.568, tempo: 39, .off, again: true, shorter: 0.5)
    // Up to 400 ms to lift the finger before the same key; at 1,000 ms a note that is more than half of this one.
    held(0.5, for: 0.27, tempo: 53, .right, again: true, shorter: 0.25)
    held(1, for: 0.55, tempo: 60, .off, again: true, shorter: 0.5)
    held(0.25, for: 0.1, tempo: 120, .right)
    held(0.5, for: 0.25, tempo: 60, .off, shorter: 0.25)
    held(0.5, for: 0.3, tempo: 60, .right, shorter: 0.25)
    held(1, for: 0.6, tempo: 60, .right, again: true, shorter: 0.5)
    for tempo in [40, 60, 100, 160, 200] { held(1.5, tied: 0.5, for: 1.02, tempo: tempo, .off); held(1.5, tied: 0.5, for: 1.15, tempo: tempo, .right) }
    lengths()
    scoring()
}
print(isRight ? "PASS" : "FAIL")
exit(isRight ? 0 : 1)
