// Playing by ear in free tempo, by players who find so many of the notes with the first key: how much of it counts as right, how far they come, and how long a melody takes.
//   tools/session/build.sh OUT tools/check-seeking.swift -O; beside OUT the folder `data` (Engraver.swift) and the *.leads; HOMEDIR=an empty folder OUT
import Foundation

var bad = 0
func expect(_ name: String, _ ok: Bool, _ more: String = "") { if !ok { bad += 1 }; print(ok ? "ok  " : "BAD ", name, more) }

/// A player of the automatic mode. `first`: the share of notes that the first key finds, by the level of the melody and the number of melodies played.
@MainActor func play(_ melodies: Int, seed: Int, _ first: @escaping (Int, Int) -> Double) -> (levels: [Int], right: [Bool], seconds: Double, course: Course) {
    var settings = Settings()
    // Whole tunes are asked by EarTrainer, not by the reader.
    (settings.autoByEar, settings.byEar.kinds, settings.byEar.limited) = (true, [.melody], true)
    let (r, _, _, hand) = session(.byEar, settings)
    srand48(seed)
    hand.ease = 0.5; hand.step = 0.02
    func level(_ number: Int) -> Int { r.asked[number].flatMap { Int($0.question.item.dropFirst(7)) } ?? 1 }
    hand.tries = { number, _ in drand48() < first(level(number), number / 2) ? [] : (0..<Int(1 + drand48() * 4)).map { _ in hand.stranger(number) } }
    r.course.settled([])
    r.start(settings, waiting: false)
    let begun = Clock.now
    var levels: [Int] = [], right: [Bool] = [], before = r.score
    hand.go(Clock.now + 100_000) {
        if r.score.answers > before.answers { right.append(r.score.right > before.right); before = r.score }
        while levels.count * 2 + 1 < r.answered { levels.append(level(levels.count * 2 + 1)) }
        return r.answered >= 2 * melodies || r.phase == .stopped
    }
    let seconds = Clock.now - begun
    r.stop()
    return (levels, right, seconds, r.course)
}

@MainActor func go() {
    settle()
    UserDefaults.standard.register(defaults: ["checkUp": false])
    func share(_ all: [Bool]) -> Int { all.isEmpty ? 0 : 100 * all.filter { $0 }.count / all.count }
    // As good on every level: what the count of the notes makes of it.
    var reached: [Double: Int] = [:]
    for first in [0.3, 0.6, 0.8, 0.9, 0.97, 1.0] {
        let own = play(150, seed: 3) { _, _ in first }
        reached[first] = own.levels.max() ?? 0
        print("    \(Int(100 * first))% with the first key: \(share(own.right))% of the melodies right, up to level \(own.levels.max() ?? 0), the last ten on \(own.levels.suffix(10)), \(Int(own.seconds / Double(max(1, own.levels.count)))) s each")
    }
    expect("who finds all at once goes on to harder ones", reached[1.0]! > 3, "\(reached.sorted { $0.key < $1.key })")
    expect("who finds more goes at least as far", zip([0.3, 0.6, 0.8, 0.9, 0.97], [0.6, 0.8, 0.9, 0.97, 1.0]).allSatisfy { reached[$0]! <= reached[$1]! + 1 }, "\(reached.sorted { $0.key < $1.key })")
    // Who learns: each melody a little better, harder levels later. None stays for good where they began.
    for (name, speed) in [("slowly", 0.002), ("as most", 0.005), ("fast", 0.02)] {
        let own = play(300, seed: 5) { level, count in min(0.99, max(0.1, 0.55 + speed * Double(count) - 0.05 * Double(level - 1))) }
        let parts = stride(from: 0, to: own.levels.count, by: 50).map { at in own.levels[at..<min(at + 50, own.levels.count)].max() ?? 0 }
        expect("who learns \(name) comes from level 1 to \(parts.last ?? 0): \(parts) in steps of 50 melodies, \(share(own.right))% right", (parts.last ?? 0) > (parts.first ?? 0), "")
    }
}
MainActor.assumeIsolated { go() }
print(bad == 0 ? "all checks passed" : "\(bad) bad")
exit(bad == 0 ? 0 : 1)
