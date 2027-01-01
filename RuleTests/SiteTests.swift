import Foundation
import Testing

/// Which button of Sight Reading Factory the pedal presses, by what stands on the page and what was pressed last.
@MainActor struct FactoryPressTests {
    init() { begin() }

    nonisolated private static let start = FactoryPress.Found(button: .start, isInSight: true), next = FactoryPress.Found(button: .next, isInSight: true)
    nonisolated private static let startBelow = FactoryPress.Found(button: .start, isInSight: false), nextBelow = FactoryPress.Found(button: .next, isInSight: false)

    nonisolated private static let pages: [([FactoryPress.Found], FactoryPress.Button?, FactoryPress.Way, String)] = [
        ([start], nil, .button(0), "Start alone"), ([next], nil, .button(0), "Next alone"), ([next], .start, .button(0), "the exercise is over"), ([start], .next, .button(0), "the next exercise waits"),
        ([start], .start, .button(0), "Start of the options, then Start of the exercise"), ([next], .next, .button(0), "one exercise after the other is passed over"),
        ([next, start], nil, .button(1), "both there, nothing pressed yet"), ([next, start], .next, .button(1), "both there, a new exercise"), ([next, start], .start, .button(0), "both there, the exercise was begun"),
        ([startBelow, next], nil, .button(1), "one below the screen"), ([nextBelow, start], .start, .button(1), "the other one below the screen"), ([nextBelow], .start, .button(0), "only one below the screen"),
        ([startBelow, nextBelow], .start, .button(1), "both below the screen"), ([next, next], nil, .button(0), "the same one twice"), ([], nil, .key, "none"), ([], .start, .key, "none after Start"),
    ]
    /// "Start" begins an exercise and "Next" leaves it: where both stand there, the pedal never leaves one that was not begun.
    @Test(arguments: pages) func thePedalPresses(_ found: [FactoryPress.Found], _ last: FactoryPress.Button?, _ way: FactoryPress.Way, _ page: String) {
        var press = FactoryPress()
        press.last = last
        #expect(press.way(found) == way)
    }

    /// Two presses in quick succession would begin an exercise and leave it.
    @Test(arguments: [(0.05, false), (0.49, false), (0.5, true), (3, true)]) func aSecondPress(_ seconds: Double, _ counts: Bool) {
        var press = FactoryPress()
        let taken = [100, 100 + seconds].map { press.takes(at: $0) }
        #expect(taken == [true, counts])
    }

    /// One that does not count holds up no later one.
    @Test func aThirdPress() {
        var press = FactoryPress()
        let taken = [0, 0.3, 0.6].map { press.takes(at: $0) }
        #expect(taken == [true, false, true])
    }

    /// As the page tells it.
    @Test func whatThePageTells() throws {
        let told = #"[{"button":"start","isInSight":true},{"button":"next","isInSight":false}]"#
        #expect(try JSONDecoder().decode([FactoryPress.Found].self, from: Data(told.utf8)) == [Self.start, Self.nextBelow])
    }
}
