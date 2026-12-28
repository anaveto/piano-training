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
    let beats = Beats(piece)
    for kind in Cursor.allCases {
        var early: [String] = [], off: [String] = [], back: [String] = []
        for line in piece.lines {
            let edges = line.edges
            var last = -Double.infinity
            for now in stride(from: line.start, to: line.end, by: 20) {
                let x = line.cursor(Double(now), kind, beat: beats[beats.number(at: Double(now))].tick, bars: bars, edges: edges), end = bars.first { $0 > now }!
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
func music(_ notes: [(Int, Int, Int, Int?)], _ ticks: Int, _ touch: Piece.Touch = .plain) -> Piece {
    Piece(exercise: 0, key: MusicKey(rawValue: 7), beats: 4, unit: 4, upbeat: 0, ticks: ticks,
          notes: notes.map { own in
              var note = Piece.Note(key: own.0, start: own.1, end: own.2, staff: 0, voice: 1, touch: own.1 == 0 ? touch : .plain)
              note.last = own.3
              return note
          }, lines: [Piece.Line(start: 0, end: ticks, height: 1000, staves: [0, 1500], columns: [.init(tick: 0, x: 0), .init(tick: ticks, x: 1000)], glyphs: [], strokes: [], shapes: [])])
}

/// One note, held so many beats, at this tempo.
@MainActor func held(_ beats: Double, tied: Double? = nil, for lasted: Double, tempo: Int, _ mark: Mark, again: Bool = false, shorter: Double? = nil, _ touch: Piece.Touch = .plain, within tolerance: Int = 25) {
    let ticks = Int(beats * 480), piece = music([(60, 0, ticks, tied.map { ticks - Int($0 * 480) }), (again ? 60 : 62, ticks, ticks + 480, nil)]
                                                          // A value beside it that it could be taken for.
                                                          + (shorter.map { [(64, ticks + 480, ticks + 480 + Int($0 * 480), nil)] } ?? []), max(1920, ticks + 960), touch)
    var settings = Settings()
    settings.length = tolerance
    let passage = Passage(piece, settings, tempo: tempo, extract: ("a", "b", 1))
    passage.schedule(start: 100, tick: passage.pace)
    passage.press(0, late: 0)
    let end = 100 + lasted * 60 / Double(tempo)
    passage.advance(to: end)
    passage.release(0, at: end)
    passage.advance(to: end + 0.01)
    say(passage.marks[0] == mark, "\(touch == .plain ? "" : "\(touch), ")\(beats) beats\(tied.map { ", the last \($0) of them tied" } ?? "")\(again ? ", then the same key" : "")\(shorter.map { ", beside notes of \($0)" } ?? ""), held \(lasted) at \(tempo): \(passage.marks[0].map { "\($0)" } ?? "-"), wanted \(mark)")
}

/// The slowest tempo and the fastest one, and four between them.
let tempos = [10, 30, 60, 120, 180, 300]

/// How many ms of a note have to sound before another key, for each value at each tempo, and before the same key where that differs.
@MainActor func lengths() {
    let rows: [(name: String, beats: Double, shorter: Double?, other: [Double], same: [Int: Double])] = [
        ("sixteenth", 0.25, nil, [300, 100, 50, 25, 17, 10], [:]), ("eighth", 0.5, 0.25, [1800, 575, 288, 144, 96, 58], [60: 100, 120: 50, 180: 33, 300: 20]),
        ("dotted eighth", 0.75, 0.5, [3300, 900, 450, 225, 150, 90], [60: 350, 120: 75, 180: 50, 300: 30]), ("quarter", 1, 0.5, [4800, 1150, 575, 288, 192, 115], [120: 100, 180: 67, 300: 40]),
        ("dotted quarter", 1.5, 1, [7800, 1800, 900, 450, 300, 180], [120: 350, 180: 100, 300: 60]), ("half", 2, 1, [10800, 2800, 1150, 575, 383, 230], [180: 267, 300: 80]),
        ("dotted half", 3, 2, [16800, 4800, 2150, 1075, 717, 430], [180: 600, 300: 200]), ("whole", 4, 2, [22800, 6800, 3000, 1500, 1000, 600], [180: 933, 300: 400])]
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

/// How many ms a note may sound: unmarked with the tolerance as it comes (25 %) and with 40 %, and with 40 % a staccato one and one under a slur, which also
/// has to sound so long. Before the same key the finger leaves a slurred note as any other.
@MainActor func longest() {
    let rows: [(beats: Double, shorter: Double?, plain: [Double], wide: [Double], staccato: [Double], slurred: [Double], least: [Double])] = [
        (0.25, nil, [1875, 650, 375, 188, 133, 100], [2000, 740, 375, 188, 133, 100], [1125, 375, 188, 150, 133, 100], [1900, 692, 350, 175, 133, 100], [1100, 333, 167, 83, 56, 33]),
        (0.5, 0.25, [3500, 1250, 650, 375, 250, 150], [3500, 1400, 740, 375, 250, 150], [2250, 750, 375, 188, 150, 150], [3400, 1320, 692, 350, 233, 150], [2600, 680, 333, 167, 111, 67]),
        (0.75, 0.5, [5000, 1875, 938, 525, 375, 225], [5000, 2000, 1050, 563, 375, 225], [3375, 1125, 563, 281, 188, 150], [4900, 1900, 990, 525, 350, 210], [4100, 1100, 510, 250, 167, 100]),
        (1, 0.5, [6500, 2500, 1250, 650, 483, 300], [6500, 2500, 1400, 740, 500, 300], [4500, 1500, 750, 375, 250, 150], [6400, 2400, 1320, 692, 467, 280], [5600, 1600, 680, 333, 222, 133]),
        (1.5, 1, [9500, 3500, 1875, 938, 650, 450], [9500, 3500, 2000, 1050, 740, 450], [6750, 2250, 1125, 563, 375, 225], [9400, 3400, 1900, 990, 692, 420], [8600, 2600, 1100, 510, 333, 200]),
        (2, 1, [12500, 4500, 2500, 1250, 833, 550], [12500, 4500, 2500, 1400, 933, 600], [9000, 3000, 1500, 750, 500, 300], [12400, 4400, 2400, 1320, 880, 560], [11600, 3600, 1600, 680, 453, 267]),
        (3, 2, [18500, 6500, 3500, 1875, 1250, 750], [18500, 6500, 3500, 2000, 1400, 840], [13500, 4500, 2250, 1125, 750, 450], [18400, 6400, 3400, 1900, 1320, 792], [17600, 5600, 2600, 1100, 717, 430]),
        (4, 2, [24500, 8500, 4500, 2500, 1667, 1000], [24500, 8500, 4500, 2500, 1833, 1120], [18000, 6000, 3000, 1500, 1000, 600], [24400, 8400, 4400, 2400, 1733, 1056], [23600, 7600, 3600, 1600, 1000, 600])]
    for row in rows {
        for (place, tempo) in tempos.enumerated() {
            let beat = Double(tempo) / 60_000
            func most(_ limit: Double, again: Bool, _ touch: Piece.Touch, _ tolerance: Int) {
                held(row.beats, for: (limit - 3) * beat, tempo: tempo, .right, again: again, shorter: row.shorter, touch, within: tolerance)
                held(row.beats, for: (limit + 3) * beat, tempo: tempo, .off, again: again, shorter: row.shorter, touch, within: tolerance)
            }
            for again in [false, true] {
                most(row.plain[place], again: again, .plain, 25)
                most(row.wide[place], again: again, .plain, 40)
                most(row.staccato[place], again: again, .staccato, 40)
                most(again ? row.wide[place] : row.slurred[place], again: again, .legato, 40)
            }
            held(row.beats, for: (row.least[place] - 3) * beat, tempo: tempo, .off, shorter: row.shorter, .legato, within: 40)
            held(row.beats, for: (row.least[place] + 3) * beat, tempo: tempo, .right, shorter: row.shorter, .legato, within: 40)
        }
    }
}

/// How many ms a key may be down into the rest after a quarter note, and how many the pedal may hold it there; and into a bar with other notes.
@MainActor func rests() {
    func into(_ beats: Double, _ late: Double, tempo: Int, byPedal: Bool) -> Mark? {
        let isRest = beats > 0, end = 480 + Int(beats * 480), passage = Passage(isRest ? music([(60, 0, 480, nil), (0, 480, end, nil), (62, end, end + 480, nil)], 4 * 1920) : music([(60, 0, 1920, nil), (62, 1920, 3840, nil)], 3840),
                                                                                Settings(), tempo: tempo, extract: ("a", "b", 1))
        passage.schedule(start: 100, tick: passage.pace)
        let off = 100 + 60 / Double(tempo) * (isRest ? 1 : 4), up = off + late / 1000
        passage.press(0, late: 0)
        if byPedal {
            passage.keep(pedal: true, at: 100.01)
            passage.release(0, at: off)
        }
        passage.advance(to: up)
        if byPedal { passage.keep(pedal: false, at: up) } else { passage.release(0, at: up) }
        passage.advance(to: 100 + 60 / Double(tempo) * (isRest ? 1 + beats : 4) + 0.001)
        return passage.marks[isRest ? 1 : 0]
    }
    let rows: [(beats: Double, key: [Double], pedal: [Double]?)] = [
        (0.25, [500, 250, 125, 63, 50, 50], nil), (0.5, [500, 500, 250, 125, 83, 50], nil), (0.75, [500, 500, 250, 150, 125, 75], nil),
        (1, [500, 500, 250, 150, 150, 100], [300, 300, 300, 250, 167, 100]), (1.5, [500, 500, 375, 188, 150, 150], [300, 300, 300, 300, 250, 150]),
        (2, [500, 500, 500, 250, 167, 150], [300, 300, 300, 300, 300, 200]), (3, [500, 500, 500, 375, 250, 150], [300, 300, 300, 300, 300, 300]),
        (4, [500, 500, 500, 500, 333, 200], [300, 300, 300, 300, 300, 300])]
    for (place, tempo) in tempos.enumerated() {
        for row in rows {
            let key = [-3, 3].map { into(row.beats, row.key[place] + $0, tempo: tempo, byPedal: false) }
            say(key[0] == .right && key[1] == .wrong, "a key down \(Int(row.key[place])) ms into a rest of \(row.beats) at \(tempo): \(key.map { $0.map { "\($0)" } ?? "-" })")
            guard let limit = row.pedal?[place] else { continue }
            let pedal = [-3, 3].map { into(row.beats, limit + $0, tempo: tempo, byPedal: true) }
            say(pedal[0] == .right && pedal[1] == .off, "the pedal down \(Int(limit)) ms into a rest of \(row.beats) at \(tempo): \(pedal.map { $0.map { "\($0)" } ?? "-" })")
        }
        let limit = [300.0, 300, 300, 250, 167, 100][place], bar = [-3, 3].map { into(0, limit + $0, tempo: tempo, byPedal: true) }
        say(bar == [.right, .off], "the pedal down \(Int(limit)) ms into the next bar at \(tempo): \(bar.map { $0.map { "\($0)" } ?? "-" })")
    }
}

/// How many ms after the change of the pedal it may come up: with a change on each beat, with one in each bar, and without signs at a new bass.
@MainActor func changes() {
    let joined: [Double: [Double]] = [1: [300, 300, 300, 250, 167, 100], 4: [300, 300, 300, 300, 300, 300]], written: [Double: [Double]] = [1: [350, 350, 350, 250, 167, 100], 4: [350, 350, 350, 350, 350, 350]]
    for (place, tempo) in tempos.enumerated() {
        let second = 8 * Double(tempo)
        for beats in [1.0, 4] {
            let far = Int(beats * 480), signs = [0, 1, 2].flatMap { change in (change == 0 ? [.down] : change == 1 ? [.up, .down] : [.up]).map { Piece.Sign(kind: $0, staff: 1, start: change * far, end: change * far) } }
            func moves(_ late: Double) -> [(tick: Double, down: Bool)] { [(0, true), (Double(far) + late / 1000 * second, false), (Double(far) + (late + 20) / 1000 * second, true), (2 * Double(far), false)] }
            let technique = joined[beats]![place], signed = written[beats]![place]
            let joins = [-3, 3].map { Expression.joins(signs, moves(technique + $0), struck: [:], second: second).right }, pedal = [-3, 3].map { Expression.pedal(signs, moves(signed + $0), notes: [], second: second).right }
            say(joins == [3, 2], "Technique, changes \(beats) beats apart at \(tempo), the pedal up \(Int(technique)) ms late: \(joins) of 3")
            say(pedal == [3, 2], "signs \(beats) beats apart at \(tempo), the pedal up \(Int(signed)) ms late: \(pedal) of 3")
        }
        let limit = [400.0, 400, 400, 250, 167, 100][place], bass = [(48, 0), (43, 1920)].map { Piece.Note(key: $0.0, start: $0.1, end: $0.1 + 1920, staff: 1, voice: 0, touch: .plain) }
        let new = [-3, 3].map { late in Expression.pedal([], [(20, true), (1920 + (limit + late) / 1000 * second, false)], notes: bass, second: second).right }
        say(new == [1, 0], "a new bass at \(tempo), the pedal up \(Int(limit)) ms late: \(new) of 1")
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
    longest()
    rests()
    changes()
    scoring()
}
print(isRight ? "PASS" : "FAIL")
exit(isRight ? 0 : 1)
