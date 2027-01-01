import SwiftUI
import Testing

/// "Play C♯ half-whole diminished scale up to the octave" had cut the scale into two rows, with plenty of room across the iPad. Notes stand in one row wherever that is readable, and in more only where it is not.
@MainActor struct OneRowTests {
    init() { begin() }

    /// Where a question stands on an iPad held across, and in a narrow window.
    nonisolated static let across = CGSize(width: 1100, height: 420), narrow = CGSize(width: 330, height: 420)
    nonisolated static let scales = ["half-whole diminished": [0, 1, 3, 4, 6, 7, 9, 10, 12], "whole-half diminished": [0, 2, 3, 5, 6, 8, 9, 11, 12], "major": [0, 2, 4, 5, 7, 9, 11, 12], "blues": [0, 3, 5, 6, 7, 10, 12]]

    private func layout(_ keys: [Int], in area: CGSize) -> StaffLayout { .fitting(keys.map { [Written(key: $0)] }, nil, 0, nil, in: area) }
    /// How many times a note stands further left than the one before it.
    private func breaks(_ layout: StaffLayout) -> Int { zip(layout.heads, layout.heads.dropFirst()).count { $1[0].midX <= $0[0].midX } }

    @Test(arguments: scales.keys.sorted(), 55...66) func aScaleUpToTheOctaveStandsInOneRow(_ name: String, _ tonic: Int) {
        let own = layout(Self.scales[name]!.map { tonic + $0 }, in: Self.across)
        #expect(own.heads.count == Self.scales[name]!.count)
        #expect(breaks(own) == 0)
    }

    @Test func inANarrowWindowItGoesOnBelow() {
        let keys = Self.scales["half-whole diminished"]!.map { 61 + $0 }, own = layout(keys, in: Self.narrow), alone = StaffLayout(moments: keys.map { [Written(key: $0)] })
        #expect(own.heads.count == 9 && breaks(own) > 0)
        #expect(own.scale(in: Self.narrow) > alone.scale(in: Self.narrow), "it is no larger than in one row")
    }
}
