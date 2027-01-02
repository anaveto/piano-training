import Testing

/// "if you haven't actually played all of the notes in a free tempo section in order (potentially with incorrect notes in between)": when a round in free tempo was played through.
@MainActor struct InOrderTests {
    init() { begin() }

    /// Notes that are numbered with their keys; those from 100 on are the left hand's.
    private func isThrough(_ steps: [[Int]], _ struck: [Int]) -> Bool {
        var order = InOrder(steps)
        for key in struck { order.hear { $0 < 100 ? 0 : 1 } isIt: { $0 == key } }
        return order.isThrough
    }

    @Test(arguments: [
        ([60, 62, 64], true), ([60, 62], false), ([], false), ([62, 64], false), ([64, 62, 60], false), ([60, 64, 62], false), ([60, 61, 62, 63, 64], true), ([64, 64, 60, 62, 64], true),
        // Begun again in the middle, and the missing one with what comes after it.
        ([60, 62, 60, 62, 64], true), ([60, 64, 62, 64], true),
    ]) func aLine(_ struck: [Int], _ isThrough: Bool) { #expect(self.isThrough([[60], [62], [64]], struck) == isThrough) }

    /// The keys of a chord come in any order, and all of them.
    @Test(arguments: [([64, 60, 67, 72], true), ([60, 64, 72, 67], false), ([60, 72], false)]) func aChord(_ struck: [Int], _ isThrough: Bool) { #expect(self.isThrough([[60, 64, 67], [72]], struck) == isThrough) }

    /// The same key twice is struck twice.
    @Test(arguments: [([60], false), ([60, 60], true)]) func aRepeatedNote(_ struck: [Int], _ isThrough: Bool) { #expect(self.isThrough([[60], [60]], struck) == isThrough) }

    /// In free tempo the hands are not together to the moment: one may be a step ahead, but not of itself.
    @Test(arguments: [([60, 62, 100, 102], true), ([100, 102, 60, 62], true), ([62, 60, 100, 102], false), ([60, 62, 102, 100], false)]) func twoHands(_ struck: [Int], _ isThrough: Bool) {
        #expect(self.isThrough([[60, 100], [62, 102]], struck) == isThrough)
    }

    @Test func withoutNotesItIsThrough() { #expect(isThrough([], []) && isThrough([[], []], [])) }
}
