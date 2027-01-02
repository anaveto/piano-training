/// "if you haven't actually played all of the notes in a free tempo section in order (potentially with incorrect notes in between), the middle pedal should be pause/unpause, not end": how far its notes were struck
/// one after the other, from the first to the last, with any other keys between them.
struct InOrder: Equatable {
    /// Of each step, what is struck together, the notes that are still to come, by their numbers.
    private var left: [[Int]]
    private var step = 0

    init(_ steps: [[Int]]) {
        left = steps
        goOn()
    }

    var isThrough: Bool { step == left.count }

    /// A key was struck. `isIt`: it is this note; `side`: the hand that plays it. Each hand may be one step ahead of the other, but not of itself.
    mutating func hear(side: (_ note: Int) -> Int, isIt: (_ note: Int) -> Bool) {
        guard !isThrough else { return }
        let busy = Set(left[step].map(side))
        if let own = left[step].firstIndex(where: isIt) { left[step].remove(at: own) } else if step + 1 < left.count, let next = left[step + 1].firstIndex(where: { !busy.contains(side($0)) && isIt($0) }) { left[step + 1].remove(at: next) }
        goOn()
    }
    private mutating func goOn() { while step < left.count, left[step].isEmpty { step += 1 } }
}
