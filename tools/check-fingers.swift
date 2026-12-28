// The program for fingers against the one it was written from: the same fingers for the same notes, and how long it takes.
//   copied as main.swift: swiftc -O -swift-version 5 -o check-fingers main.swift ../PianoTraining/Fingers.swift
//   check-fingers CASES.jsonl WEIGHTS.json MODEL.bin: a line for each score { kind, id, slices, S, M, L, cS, cM, cL }, the fingers by note for a small, a middle and a large hand;
//   those with a c were worked out with the weights of the app, the others with those of the original (src/solver/weights.json), each in a process of its own, as the original keeps costs without regard to its weights.
//   What the pedal holds is let go here, as the original does it; the app's own fingers hold it (Fingers.swift).
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
struct Row: Decodable {
    struct Slice: Decodable {
        struct Note: Decodable { let noteUid: String, midi: Int, onsetTick: Int, durationTick: Int, durationSec: Double, voice: String, isTieStart: Bool, isTieStop: Bool, printed: Int? }
        struct Held: Decodable { let noteUid: String, midi: Int, onsetTick: Int, endTick: Int, pedalSustained: Bool }
        let hand: String, onsetTick: Int, onsetSec: Double, phraseId: Int, isGrace: Bool, measureIndex: Int, notes: [Note], heldNotes: [Held]
    }
    let kind: String, id: String, slices: [Slice], S: [String: Int], M: [String: Int], L: [String: Int], cS: [String: Int], cM: [String: Int], cL: [String: Int]
}
let arguments = CommandLine.arguments, hands = [("S", 0.82), ("M", 1), ("L", 1.18)]
let first = try! JSONDecoder().decode(Fingers.Weights.self, from: { () -> Data in
    var own = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: arguments[2]))) as! [String: Any]
    own["likely"] = 10
    return try! JSONSerialization.data(withJSONObject: own)
}())
let model = Fingers.Model(try! Data(contentsOf: URL(fileURLWithPath: arguments[3])))!
struct Sum { var scores = 0, notes = 0, printed = 0, same = [Int](repeating: 0, count: 6), whole = 0, right = 0, differs = 0, times: [Double] = [] }
var sums: [String: Sum] = [:], order: [String] = [], shown = 0
for line in try! String(contentsOfFile: arguments[1], encoding: .utf8).split(separator: "\n") {
    let row = try! JSONDecoder().decode(Row.self, from: Data(line.utf8))
    var ids: [String: Int] = [:]
    for note in row.slices.flatMap(\.notes) where ids[note.noteUid] == nil { ids[note.noteUid] = ids.count }
    let strikes = row.slices.map { slice in
        Fingers.Strike(isLeft: slice.hand == "LH", tick: slice.onsetTick, on: slice.onsetSec, phrase: slice.phraseId, bar: slice.measureIndex, isGrace: slice.isGrace,
                       notes: slice.notes.map { Fingers.Note(id: ids[$0.noteUid]!, key: $0.midi, start: $0.onsetTick, end: $0.onsetTick + $0.durationTick, seconds: $0.durationSec, voice: Int($0.voice)!, isTiedOn: $0.isTieStart) },
                       held: slice.heldNotes.filter { !$0.pedalSustained }.map { Fingers.Held(id: ids[$0.noteUid] ?? -1, key: $0.midi, start: $0.onsetTick, end: $0.endTick) })
    }
    if sums[row.kind] == nil { order.append(row.kind) }
    var sum = sums[row.kind] ?? Sum(), isAll = true
    sum.scores += 1
    sum.notes += row.M.count
    for (number, (name, size)) in hands.enumerated() {
        for (part, weights) in [first, Fingers.Weights.usual].enumerated() {
            let start = Date(), own = Fingers.solve(strikes, Fingers.Hand(size: size), model, weights)
            if name == "M", part == 1 { sum.times.append(Date().timeIntervalSince(start) * 1000) }
            let there = part == 0 ? [row.S, row.M, row.L][number] : [row.cS, row.cM, row.cL][number]
            let same = there.count { own[ids[$0.key]!] == $0.value }
            sum.same[2 * number + part] += same
            if same < there.count {
                isAll = false
                if shown < 12 { shown += 1; print("     \(row.kind) \(row.id) \(name)\(part == 0 ? "" : ", weights of the app"): \(there.count - same) of \(there.count) differ") }
            }
            if name == "M", part == 1 {
                for note in row.slices.flatMap(\.notes) { if let printed = note.printed { sum.printed += 1; if own[ids[note.noteUid]!] == printed { sum.right += 1 } } }
                sum.differs += row.M.count { own[ids[$0.key]!] != $0.value }
            }
        }
    }
    if isAll { sum.whole += 1 }
    sums[row.kind] = sum
}
for kind in order {
    let sum = sums[kind]!, times = sum.times.sorted()
    print("\(kind): \(sum.scores) scores, \(sum.notes) notes; the same fingers as the original: small \(sum.same[0]), middle \(sum.same[2]), large \(sum.same[4]); with the weights of the app \(sum.same[1]), \(sum.same[3]), \(sum.same[5]); \(sum.whole) scores the same in all six")
    print("     as printed (middle hand, weights of the app): \(sum.right) of \(sum.printed); the weights of the app change \(sum.differs) notes; time: median \(String(format: "%.1f", times[times.count / 2])) ms, longest \(String(format: "%.1f", times.last!)) ms")
}
