// Whole tunes by ear: each one can be built up phrase by phrase in its key; played in one's own way it is recognised, and what is no tune, half of it or without its chords is not.
//   tools/session/build.sh OUT tools/check-whole.swift -O     with the keys of tools/player.swift
//   check-whole FOLDER [PART PARTS]
import Foundation
import os

let log = Logger(subsystem: "check", category: "whole")
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func expect(_ name: String, _ isRight: Bool, _ more: String = "") { print(isRight ? "ok  " : "BAD ", name, more); if !isRight { bad += 1 } }
let arguments = CommandLine.arguments, part = arguments.count > 3 ? Int(arguments[2])! : 0, parts = arguments.count > 3 ? Int(arguments[3])! : 8

var t0 = Date()
let book = LeadBook.shared
print("     \(book.tunes.count) tunes read in \(Int(1000 * Date().timeIntervalSince(t0))) ms"); t0 = Date()
let all = WholeTunes.all
print("     \(all.count) whole ones in their order in \(Int(1000 * Date().timeIntervalSince(t0))) ms; middle phrase of the levels \(Dictionary(grouping: all, by: \.phrase).mapValues(\.count).sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", "))"); t0 = Date()
print("     all items in \(Int(1000 * Date().timeIntervalSince(t0))) ms: \(Quiz.items.count)")
for (rank, own) in all.prefix(12).enumerated() { print("     \(rank + 1). \(book.named[own.id]!.title), \(book.named[own.id]!.song!.count) bars, phrases of level \(own.phrase)") }
if arguments.last == "look" {
    print("     bounds", (1...Phrase.levels).map { level in Phrase.all(level, minor: false).map { ($0.level, $0.notes.count) }.max { $0.0 < $1.0 }! })
    for one in all.prefix(400) where book.named[one.id]!.song!.count < 20 {
        let tune = book.named[one.id]!, whole = WholeTune(tune, in: MusicKey(rawValue: tune.song!.sharps + (tune.minor ? 22 : 7)))
        print(tune.title, tune.song!.count, "bars", whole.map { whole in whole.parts.map { part in whole.line.filter { part.contains($0.start) }.count } } ?? [], whole == nil ? "NOT MADE" : "", one.phrase)
    }
    exit(0)
}

/// Plays it: the tune with so many slips of ten, at its own tempo that wavers; `left`: what goes under it.
enum Left { case none, bass, chords, stride, other }
func play(_ want: Recall.Want, slips: Double = 0, left: Left = .none, without: Range<Int>? = nil, octave: Int = 0, swing: Bool = false) -> [Recall.Stroke] {
    var out: [Recall.Stroke] = [], pace = 0.0011
    var times: [Int: Double] = [:], now = 1.0, last = 0
    for tick in stride(from: 0, through: max(want.line.last!.at, want.chords.last?.to ?? 0) + 4000, by: 60) { now += Double(tick - last) * pace; last = tick; times[tick] = now; pace = min(0.0016, max(0.0007, pace * Double.random(in: 0.985...1.015))) }
    func time(_ tick: Int) -> Double { let low = min(last, tick / 60 * 60); return times[low]! + Double(tick - low) * 0.001 }
    for (index, note) in want.line.enumerated() {
        if let without, without.contains(index) { continue }
        if Double.random(in: 0..<1) < slips / 2 { continue }
        let off = Double.random(in: 0..<1) < slips ? [-3, -2, -1, 1, 2, 3].randomElement()! : 0, on = time(note.at) + Double.random(in: 0...0.02) + (swing ? Double.random(in: 0...max(0, min(0.12, 0.4 * (time(index + 1 < want.line.count ? want.line[index + 1].at : note.at + 480) - time(note.at))))) : 0)
        out.append(.init(key: note.key + off + octave, on: on, off: on + 0.2))
        if Double.random(in: 0..<1) < slips / 2 { out.append(.init(key: note.key + [-2, -1, 1, 2].randomElement()!, on: on + 0.1, off: on + 0.2)) }
    }
    let lowest = want.line.map(\.key).min()! + octave
    for chord in want.chords where left != .none {
        var bass = 36 + chord.bass
        while bass + 12 <= lowest - 12 { bass += 12 }
        if bass >= lowest { bass -= 12 }
        let (from, to) = (time(max(0, chord.from)), time(chord.to)), core = chord.core.map { tone in var key = bass + 1; while key % 12 != tone { key += 1 }; return key < lowest ? key : key - 12 }
        switch left {
        case .bass: out.append(.init(key: bass, on: from + Double.random(in: 0...0.05), off: to - 0.05))
        case .chords: for key in [bass] + core where key >= bass { out.append(.init(key: key, on: from + Double.random(in: 0...0.03), off: to - 0.05)) }; for key in core where key < bass { out.append(.init(key: key + 12, on: from, off: to)) }
        case .stride:
            // Bass, chord, the fifth below, chord.
            let each = (to - from) / 4
            for beat in 0..<4 { for key in beat % 2 == 1 ? core.map({ $0 < bass ? $0 + 12 : $0 }) : [beat == 0 ? bass : bass - 5] { out.append(.init(key: key, on: from + each * Double(beat), off: from + each * (Double(beat) + 0.8))) } }
        case .other: for key in [bass + 1, bass + 6] { out.append(.init(key: key, on: from, off: to - 0.05)) }
        case .none: break
        }
    }
    return out.sorted { $0.on < $1.on }
}

struct Count { var right = 0, all = 0; mutating func add(_ isRight: Bool) { all += 1; if isRight { right += 1 } }; var share: Double { Double(right) / Double(max(1, all)) }; var text: String { "\(right) of \(all)" } }
var steps: [Int] = [], notBuilt: [String] = [], perfect: [String] = [], seconds: [Double] = [], slow = 0.0
var tally: [String: Count] = [:]
var unlike: [String] = []
let own = all.enumerated().filter { $0.offset % parts == part }.map(\.element)
let models = Dictionary(uniqueKeysWithValues: own.compactMap { one -> (String, WholeTune)? in
    let tune = book.named[one.id]!, key = MusicKey(rawValue: tune.song!.sharps + (tune.minor ? 22 : 7))
    return WholeTune(tune, in: key).map { (one.id, $0) }
})
for one in own {
    guard let whole = models[one.id] else { notBuilt.append("\(one.id): no tune"); continue }
    for kind in [Quiz.Kind.whole, .roots, .backed] {
        let item = "\(kind.rawValue):\(one.id)", walk = whole.walk(kind)
        if kind == .whole { steps.append(walk.count) }
        for step in walk {
            guard let asked = whole.question(item, step, tempo: 90, given: true, upper: 40, low: 72) else { notBuilt.append("\(item) \(step)"); continue }
            if asked.sounds.contains(where: { !(21...108).contains($0.key) || $0.off <= $0.on || $0.on < 0 }) || asked.answer.joined().contains(where: { !(21...108).contains($0.key) || abs($0.alter) > 2 }) { notBuilt.append("\(item) \(step): sounds") }
            if step.form == .listen {
                seconds.append(asked.end)
                // The off-beats of a swung tune come late: the times between its notes are not those of an even one.
                let marks = book.named[one.id]!.song!.swing ?? [], notes = whole.line, tones = asked.sounds.filter { $0.velocity == nil }, even = zip(notes, tones).allSatisfy { abs($1.on - tones[0].on - Double($0.start - notes[0].start) / 480 * 60 / 90) < 0.001 }
                let hasOffBeats = marks.contains { mark in mark[1] == 8 && notes.contains { $0.start >= mark[0] && ($0.start - mark[0]) % 480 == 240 } }
                if marks.allSatisfy({ $0[1] == 0 }) ? !even : hasOffBeats && even { unlike.append(one.id) }
            }
            guard let want = asked.want else {
                // Note by note: as it sounds it is right.
                var attempt = Attempt(asked, exact: false), last = Attempt.Verdict.open
                for moment in asked.answer { for note in moment { last = attempt.key(note.key, true); if last == .complete { last = attempt.advance() } }; moment.forEach { _ = attempt.key($0.key, false) } }
                if last != .right { perfect.append("\(item) \(step)") }
                continue
            }
            let left: Left = kind == .roots ? .bass : kind == .backed ? .chords : .none
            t0 = Date()
            let heard = Recall.listen(play(want, left: left, swing: true), to: want)
            slow = max(slow, Date().timeIntervalSince(t0))
            if !heard.isRight { perfect.append("\(item) \(step): \(heard.share) \(heard.lost) off \(heard.off.count) of \(want.chords.count)"); if arguments.last == "why" { print("     PERFECT \(perfect.last!)") } }
        }
        let last = walk.last!, asked = whole.question(item, last, tempo: 90, given: true, upper: 40, low: 72)!, want = asked.want!, name = kind.rawValue
        let left: Left = kind == .roots ? .bass : kind == .backed ? .chords : .none
        func count(_ what: String, _ strokes: [Recall.Stroke]) {
            let heard = Recall.listen(strokes, to: want)
            tally["\(name): \(what)", default: Count()].add(heard.isRight)
            if arguments.last == "why" { print("     WHY \(name): \(what) | \(heard.isRight) share \(String(format: "%.2f", heard.share)) of \(String(format: "%.2f", Recall.bound(want.bars))) lost \(heard.lost.count) of \(want.phrases.count) off \(heard.off.count) of \(want.chords.count) bars \(want.bars) \(one.id)") }
        }
        count("two of ten notes wrong", play(want, slips: 0.2, left: left))
        count("three of ten", play(want, slips: 0.3, left: left))
        count("an octave higher", play(want, left: left, octave: 12))
        let notes = want.line.count
        if want.bars >= 12 { count("its second half left out", play(want, left: left, without: notes / 2..<notes)) }
        let middle = want.line.indices.filter { want.line[$0].at >= 8 * want.bar && want.line[$0].at < 16 * want.bar }
        if want.bars >= 24, let from = middle.first, let to = middle.last {
            if arguments.last == "why" { print("     CUT \(name): \(to + 1 - from) of \(notes) notes, in \(Set(middle.map { want.line[$0].at / want.bar }).count) bars \(one.id)") }
            count("eight bars in the middle left out", play(want, left: left, without: from..<to + 1))
        }
        // Another tune, moved into this key.
        if let other = models.values.filter({ $0.tune.id != one.id && $0.key.isMinor == whole.key.isMinor }).randomElement() {
            var shift = Question.tonic(whole.key, from: 60).key - Question.tonic(other.key, from: 60).key
            if shift > 6 { shift -= 12 } else if shift < -6 { shift += 12 }
            count("another tune", other.line.map { Recall.Stroke(key: $0.note.key + shift, on: Double($0.start) / 900, off: Double($0.end) / 900) })
        }
        if kind != .whole {
            count("without the left hand", play(want))
            count("other chords", play(want, left: .other))
            count("bass and chord in turns", play(want, left: .stride))
        }
        if kind == .backed { count("only the bass", play(want, left: .bass)) }
        if kind == .whole {
            var more = whole.question("backed:\(one.id)", last, tempo: 90, given: true, upper: 40, low: 72)!.want!
            more.line = want.line
            count("with chords all the same", play(more, left: .chords))
        }
    }
}
expect("each step of each tune can be asked", notBuilt.isEmpty, "\(notBuilt.count) \(notBuilt.prefix(4))")
expect("swung tunes are swung, and only they", unlike.isEmpty, "\(unlike.count) \(unlike.prefix(5))")
expect("played as it sounds each step is right", Double(perfect.count) <= 0.002 * Double(3 * steps.reduce(0, +)), "\(perfect.count): \(perfect.prefix(6))")
print("     \(own.count) tunes; steps to a whole tune \(steps.min()!) to \(steps.max()!), \(steps.sorted()[steps.count / 2]) in the middle; it sounds \(Int(seconds.sorted()[seconds.count / 2])) s in the middle, at most \(Int(seconds.max()!)); judged in at most \(Int(1000 * slow)) ms")
for (name, own) in tally.sorted(by: { $0.key < $1.key }) {
    let isGood = ["ten notes", "of ten", "octave", "turns", "all the same"].contains { name.contains($0) }
    expect(name, isGood ? own.share >= (name.contains("three") ? 0.88 : 0.95) : own.right <= max(1, own.all / (parts == 1 ? 40 : 20)), own.text)
}
print(bad == 0 ? "all checks passed" : "\(bad) checks failed")
exit(bad == 0 ? 0 : 1)
