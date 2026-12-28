// For the checks that run the engine of a training by itself (check-fingering.swift, check-wall.swift): a clock that goes on as soon as all wait for it, a player without
// sound, a page that is only engraved, and a hand on the keys. Compiled beside player.swift, in place of Player.swift, Work.swift and SheetView.swift.
import Foundation

@MainActor protocol Engine: AnyObject {}

@MainActor final class Player {
    func startClicks(_ settings: Settings) {}
    func click(at: Double, strong: Bool, between: Bool = false) {}
    func stopClicks() {}
}

extension Settings {
    static func load() -> Settings { UserDefaults.standard.data(forKey: "settings").flatMap { try? Settings(saved: $0) } ?? Settings() }
}

struct Plate {
    let engraving: Engraving
    init(_ sheet: Sheet) throws {
        guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
        engraving = try sheet.engraved(engraver, tolerant: true, flows: true)
    }
}

nonisolated(unsafe) private var time = 1000.0
var now: Double { time }

@MainActor func pause(_ seconds: Double) async throws {
    try Task.checkCancellation()
    await withCheckedContinuation { Clock.at(time + max(0, seconds), $0.resume) }
    try Task.checkCancellation()
}

@MainActor enum Clock {
    private static var waiting: [(at: Double, number: Int, go: () -> Void)] = [], number = 0

    static func at(_ time: Double, _ go: @escaping () -> Void) {
        number += 1
        waiting.append((time, number, go))
    }

    /// Goes on until it is over; false when so many seconds have passed, or nothing happens any more. `each`: after every step.
    static func run(_ seconds: Double = 3600, each: () -> Void = {}, until isOver: () -> Bool) async -> Bool {
        let end = time + seconds
        var idle = 0
        while true {
            for _ in 0..<20 { await Task.yield() }
            each()
            if isOver() { return true }
            guard let next = waiting.indices.min(by: { (waiting[$0].at, waiting[$0].number) < (waiting[$1].at, waiting[$1].number) }) else {
                // Something is worked out beside the clock: an answer, an engraving.
                idle += 1
                if idle > 20000 { return false }
                try? await Task.sleep(for: .microseconds(500))
                continue
            }
            idle = 0
            let own = waiting.remove(at: next)
            time = max(time, own.at)
            if time > end { own.go(); return false }
            own.go()
        }
    }
    static func forget() { for own in waiting { own.go() }; waiting = [] }
}

/// Plays each round that is counted off, with a wrong key where it is told so: `slips` says at which of the moments, each by the hand and the tick in the passage.
@MainActor final class Hands {
    private var planned: Passage?
    private(set) var rounds = 0
    let key: (Int, Bool, Double) -> Void
    init(key: @escaping (Int, Bool, Double) -> Void) { self.key = key }

    func see(_ passage: Passage?, slips: (Passage) -> Set<[Int]>) {
        guard let passage, passage !== planned, passage.isScheduled else { return }
        (planned, rounds) = (passage, rounds + 1)
        let slips = slips(passage), notes = passage.piece.notes.filter { $0.key > 0 }
        // One note of a moment that goes wrong is a key beside it.
        var done: Set<[Int]> = []
        for press in score(passage) {
            let tick = notes.first { $0.key == press.key && abs(passage.start + passage.sounds($0.start) * passage.tick - press.on) < 0.001 }, place = tick.map { [$0.staff, $0.start] } ?? [], isWrong = slips.contains(place) && done.insert(place).inserted
            // Where any key is right the stroke is left out.
            if isWrong, passage.tapping?.split != nil { continue }
            let own = isWrong ? press.key + (notes.contains { $0.key == press.key + 1 && $0.start == place[1] } ? -1 : 1) : press.key
            Clock.at(press.on) { [key] in key(own, true, press.on) }
            Clock.at(max(press.on + 0.02, press.off - 0.01)) { [key] in key(own, false, max(press.on + 0.02, press.off - 0.01)) }
        }
    }
}
