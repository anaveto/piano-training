import Foundation
/// For the engines that go by tasks of their own (Fingerer.swift, Waller.swift): the time stands still, and goes on to the next moment as soon as all wait for one.
@MainActor enum Later {
    private static var waiting: [(at: Double, number: Int, go: () -> Void)] = [], number = 0

    /// From here on nobody waits for the clock on the wall.
    static func begin() {
        Clock.now = 1000
        Clock.wait = { seconds in
            await withCheckedContinuation { go in at(Clock.now + max(0, seconds)) { go.resume() } }
            try Task.checkCancellation()
        }
    }

    static func at(_ time: Double, _ go: @escaping () -> Void) {
        number += 1
        waiting.append((time, number, go))
    }

    /// Goes on until it is over; false when so many seconds have passed, or nothing happens any more. `each`: after every step.
    static func run(_ seconds: Double = 3600, each: () -> Void = {}, until isOver: () -> Bool) async -> Bool {
        let end = Clock.now + seconds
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
            Clock.now = max(Clock.now, own.at)
            own.go()
            if Clock.now > end { return false }
        }
    }
    static func forget() { for own in waiting { own.go() }; waiting = [] }
}

/// Plays each round of such an engine: one with the beat as it is counted off, with a wrong key where it is told so (`slips`: each by the hand and the tick in the passage);
/// one in free tempo without a mistake, and then says that it is done.
@MainActor final class Hands {
    private var planned: Passage?
    /// Those with the beat, and those in free tempo.
    private(set) var rounds = 0, frees = 0
    let key: (Int, Bool, Double) -> Void, done: () -> Void
    init(key: @escaping (Int, Bool, Double) -> Void, done: @escaping () -> Void) { (self.key, self.done) = (key, done) }

    func see(_ passage: Passage?, slips: (Passage) -> Set<[Int]>) {
        guard let passage, passage !== planned, passage.isScheduled else { return }
        planned = passage
        func strike(_ own: Int, _ on: Double, _ off: Double) {
            Later.at(on) { [key] in key(own, true, on) }
            Later.at(max(on + 0.02, off - 0.01)) { [key] in key(own, false, max(on + 0.02, off - 0.01)) }
        }
        if passage.isFree {
            frees += 1
            let all = Dictionary(grouping: exact(passage), by: \.on).sorted { $0.key < $1.key }, start = Clock.now + 1
            for (index, moment) in all.enumerated() { for key in Set(moment.value.map(\.key)) { strike(key, start + 0.4 * Double(index), start + 0.4 * Double(index) + 0.3) } }
            return Later.at(start + 0.4 * Double(all.count)) { [weak self, weak passage] in
                // Another one may have come meanwhile: "Another passage".
                if let self, let passage, self.planned === passage { self.done() }
            }
        }
        rounds += 1
        let slips = slips(passage), notes = passage.piece.notes.filter { $0.key > 0 }
        // One note of a moment that goes wrong is a key beside it.
        var met: Set<[Int]> = []
        for hit in exact(passage) {
            let note = notes.first { $0.key == hit.key && abs(passage.start + passage.sounds($0.start) * passage.tick - hit.on) < 0.001 }, place = note.map { [$0.staff, $0.start] } ?? [], isWrong = slips.contains(place) && met.insert(place).inserted
            // Where any key is right the stroke is left out.
            if isWrong, passage.tapping?.split != nil { continue }
            strike(isWrong ? hit.key + (notes.contains { $0.key == hit.key + 1 && $0.start == place[1] } ? -1 : 1) : hit.key, hit.on, hit.off)
        }
    }
}
