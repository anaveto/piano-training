import Foundation
struct Hit { var key: Int, on: Double, off: Double, vel = 60 }
/// "C4:4 r:4 E4+G4:8 C4:4~ C4:8. | ..." staff 0 bars and staff 1 bars. length: number, dots, t for triplet, s for seven in the time of four; suffix ' staccato, - tenuto, > accent, ^ fermata, ~ tie, ( slur begin, ) slur end
func pitch(_ s: String) -> Sheet.Pitch {
    let l = ["C":0,"D":1,"E":2,"F":3,"G":4,"A":5,"B":6][String(s.prefix(1))]!, a = s.contains("#") ? 1 : s.contains("b") ? -1 : 0
    return Sheet.Pitch(step: Int(String(s.last!))! * 7 + l, alter: a)
}
func events(_ bar: String) -> [Sheet.Event] {
    bar.split(separator: " ").map { w in
        let p = w.split(separator: ":"), names = String(p[0]), len = String(p[1])
        var e = Sheet.Event()
        e.length = Sheet.Length(type: Int(len.prefix { $0.isNumber })!, dots: len.contains(".") ? 1 : 0, actual: len.contains("t") ? 3 : len.contains("s") ? 7 : 1, normal: len.contains("t") ? 2 : len.contains("s") ? 4 : 1)
        if names != "r" { e.pitches = names.split(separator: "+").map { var q = pitch(String($0)); q.isTied = len.contains("~"); return q } }
        e.marks = Set([("'", "staccato"), ("-", "tenuto"), (">", "accent"), ("^", "fermata")].filter { len.contains($0.0) }.map(\.1))
        if len.contains("(") { e.slurBegins = 1 }
        if len.contains(")") { e.slurEnds = 1 }
        if len.contains("g") { e.isGrace = true }
        return e
    }
}
/// voices: (staff, "bar | bar")
func sheet(_ voices: [(Int, String)], time: (Int, Int) = (4, 4), sharps: Int = 0, pickup: Int? = nil, title: String = "t") -> Sheet {
    var s = Sheet(); s.title = title
    let parts = voices.map { ($0.0, $0.1.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }) }, n = parts.map { $0.1.count }.max()!
    for b in 0..<n {
        var bar = Sheet.Bar()
        bar.voices = parts.map { staff, bars in Sheet.Voice(staff: staff, events: b < bars.count && !bars[b].isEmpty ? events(bars[b]) : [Sheet.Event(length: .init(type: 0))]) }
        if !bar.voices.contains(where: { $0.staff == 1 }) { bar.voices.append(Sheet.Voice(staff: 1, events: [Sheet.Event(length: .init(type: 0))])) }
        if b == 0 { bar.time = Sheet.Time(beats: time.0, unit: time.1); bar.sharps = sharps; bar.ticks = pickup }
        s.bars.append(bar)
    }
    return s
}
@MainActor var theEngraver: Engraver { Library.shared.engraver! }
/// Exact playing of a passage that is scheduled, with its ornaments and rolled chords from the lowest note up; on a keyboard with few keys in the octave in which it lies there. `adorns`: without them, each note alone.
@MainActor func exact(_ p: Passage, adorns: Bool = true) -> [Hit] {
    let notes = p.piece.notes.indices.filter { p.isPlayed($0) }.map { p.piece.notes[$0] }.filter { $0.key > 0 && $0.end > $0.start && $0.touch != .grace }
    let plain = Dictionary(grouping: notes) { [$0.key, $0.start] }.map { place, group in
        let next = notes.filter { $0.key == place[0] && $0.start > place[1] }.map(\.start).min() ?? .max, end = group.map(\.end).max()!
        let off = p.start + p.sounds(min(end, next)) * p.tick, on = p.start + p.sounds(place[1]) * p.tick + group.map { p.rolls($0) }.max()!
        return Hit(key: place[0] + p.shift + p.lift, on: on, off: next <= end ? max(off - 0.05, (on + off) / 2) : off)
    }
    return p.adorned(plain.map { ($0.key, $0.on, $0.off) }, asked: { _, _, _ in adorns }).map { Hit(key: $0.key, on: $0.on, off: $0.off) }.sorted { ($0.on, $0.key) < ($1.on, $1.key) }
}
/// Staccato, unless another voice holds the key; `tick`: where it sounds, with an ornament the last stroke of it.
@MainActor func isShort(_ p: Passage, _ key: Int, _ tick: Int) -> Bool {
    let here = p.piece.notes.indices.filter { p.isPlayed($0) }.map { p.piece.notes[$0] }.filter { $0.key + p.shift == key && $0.end > $0.start && (abs(p.sounds($0.start) - Double(tick)) < 1 || $0.ornament != nil && p.sounds($0.start) < Double(tick) && Double(tick) < p.sounds($0.end)) }
    return here.contains { short in short.touch == .staccato && !here.contains { $0.touch != .staccato && $0.end >= short.end } }
}
/// Drives a passage alone through the same steps as SightReader.key.
@MainActor func play(_ p: Passage, _ hits: [Hit], pedal: [(at: Double, down: Bool)] = [], tail: Double = 2) {
    var ev = hits.flatMap { [(t: $0.on, k: $0.key, d: true, v: $0.vel), (t: $0.off, k: $0.key, d: false, v: 0)] }
    ev.sort { ($0.t, $0.d ? 1 : 0) < ($1.t, $1.d ? 1 : 0) }
    var held: [Int: Int?] = [:], clock = p.start - 1
    func to(_ t: Double) { while clock + 0.02 < t { clock += 0.02; p.advance(to: clock); p.score(at: clock) }; clock = max(clock, t); p.advance(to: t); p.score(at: t) }
    var moves = pedal
    func press(until t: Double) { while let next = moves.first, next.at <= t { to(next.at); p.keep(pedal: next.down, at: next.at); moves.removeFirst() } }
    for e in ev {
        press(until: e.t)
        to(e.t)
        p.keep(e.k, e.d, e.v, at: e.t)
        if e.d {
            let own = p.own(e.k, at: e.t)
            if let m = p.match(own, at: e.t) { p.press(m.due, late: m.late, velocity: e.v, struck: e.k); p.add(press: e.k, at: e.t, for: m.due); held[e.k] = .some(m.due) } else if e.t > p.start - p.reach { p.add(press: e.k, at: e.t, as: p.pressWrong(own, at: e.t)); held[e.k] = .some(nil) }
        } else if let h = held.removeValue(forKey: e.k) { if let due = h { p.release(due, at: e.t) } else { p.lift(e.k, at: e.t) } }
    }
    press(until: p.end + tail)
    to(p.end + tail)
    p.judge()
}
@MainActor func summary(_ p: Passage) -> String {
    let m = p.marks.enumerated().filter { p.piece.notes[$0.offset].end > p.piece.notes[$0.offset].start }
    func n(_ k: Mark) -> Int { m.filter { $0.element == k }.count }
    let s = p.score
    return "green \(n(.right)) yellow \(n(.off)) red \(n(.wrong)) wrong keys \(p.extras.count) | score \(s.points)/\(s.count) = \(s.count == 0 ? "-" : String(format: "%.0f %%", 100 * s.points / Double(s.count)))"
}
@MainActor func row(_ p: Passage) -> String {
    p.piece.notes.indices.filter { p.isPlayed($0) && p.piece.notes[$0].end > p.piece.notes[$0].start }.sorted { (p.piece.notes[$0].start, p.piece.notes[$0].staff, -p.piece.notes[$0].key) < (p.piece.notes[$1].start, p.piece.notes[$1].staff, -p.piece.notes[$1].key) }.map { i in
        let n = p.piece.notes[i], c = p.marks[i].map { ["right": "G", "off": "Y", "wrong": "R"]["\($0)"]! } ?? "-"
        return (n.key == 0 ? "rest" : "\(n.key)") + "@\(n.start)" + c
    }.joined(separator: " ")
}
/// Where a program keeps its files: an empty folder of its own.
let scratch = ProcessInfo.processInfo.environment["HOMEDIR"].map { URL(fileURLWithPath: $0) } ?? .temporaryDirectory.appending(path: UUID().uuidString)
@MainActor func settle() {
    Pieces.shared = Pieces(scratch.appending(path: UUID().uuidString + "/pieces")); Shades.shared = Shades(isKept: false); Speeds.shared = Speeds(isKept: false); (Turns.shared, PieceTurns.shared) = (Turns(isKept: false), PieceTurns(isKept: false))
}
