import Foundation
import Testing

/// Which button of a site a pedal presses, by what stands on its page at that moment.
@MainActor struct SiteTests {
    init() { begin() }

    nonisolated private static let start = SitePress.Found(act: .factoryStart, isInSight: true), next = SitePress.Found(act: .factoryNext, isInSight: true), retry = SitePress.Found(act: .factoryRetry, isInSight: true)
    nonisolated private static let startBelow = SitePress.Found(act: .factoryStart, isInSight: false), nextBelow = SitePress.Found(act: .factoryNext, isInSight: false)

    /// The middle pedal is "Start", the right one "Next", the left one "Retry".
    @Test(arguments: [(66, [Act.factoryStart]), (64, [.factoryNext]), (67, [.factoryRetry])]) func atFirst(_ pedal: Int, _ acts: [Act]) {
        #expect(Site.factory.acts.filter { Settings()[act: $0].contains(pedal) } == acts)
    }

    nonisolated private static let pages: [([Act], [SitePress.Found], Int?, String)] = [
        ([.factoryStart], [next, start], 1, "before an exercise"), ([.factoryNext], [next, start], 0, "before an exercise, passed over"), ([.factoryRetry], [next, start], nil, "nothing to play again yet"),
        ([.factoryStart], [], nil, "while it is played"), ([.factoryNext], [], nil, "while it is played"), ([.factoryRetry], [next, retry], 1, "after an exercise"),
        ([.factoryStart], [next, retry], nil, "after an exercise or where the next one failed to load: nothing is there to start"),
        ([.factoryNext], [nextBelow, start], 0, "below the edge of the screen"), ([.factoryNext], [nextBelow, next], 1, "twice, one of them in sight"),
        ([.factoryStart, .factoryNext], [next, start], 1, "one pedal for both, and both there"), ([.factoryStart, .factoryNext], [next], 0, "one pedal for both, after an exercise"),
        ([.factoryStart, .factoryNext], [startBelow, next], 1, "one pedal for both, one of them in sight"), ([.factoryStart, .factoryNext], [nextBelow, startBelow], 1, "one pedal for both, none in sight"),
    ]
    /// A pedal presses what it stands for and nothing else.
    @Test(arguments: pages) func presses(_ acts: [Act], _ found: [SitePress.Found], _ place: Int?, _ page: String) { #expect(SitePress.place(acts, found) == place) }

    /// Two presses of one pedal in quick succession would go past an exercise.
    @Test(arguments: [(0.05, false), (0.49, false), (0.5, true), (3, true)]) func aSecondPress(_ seconds: Double, _ counts: Bool) {
        var press = SitePress()
        let taken = [100, 100 + seconds].map { press.takes([.factoryNext], at: $0) }
        #expect(taken == [true, counts])
    }

    /// "Next" and at once "Start" are two pedals, and both count.
    @Test func anotherPedalAtOnce() {
        var press = SitePress()
        let taken = [(Act.factoryNext, 100), (.factoryStart, 100.1), (.factoryNext, 100.2)].map { press.takes([$0.0], at: $0.1) }
        #expect(taken == [true, true, false])
    }

    /// One that does not count holds up no later one.
    @Test func aThirdPress() {
        var press = SitePress()
        let taken = [0, 0.3, 0.6].map { press.takes([.factoryNext], at: $0) }
        #expect(taken == [true, false, true])
    }

    /// As the page tells it.
    @Test func whatThePageTells() throws {
        let told = #"[{"act":"factoryStart","isInSight":true},{"act":"factoryNext","isInSight":false}]"#
        #expect(try JSONDecoder().decode([SitePress.Found].self, from: Data(told.utf8)) == [Self.start, Self.nextBelow])
    }

    /// The names that its buttons have or may have; other buttons have the same words in their names.
    @Test(arguments: [("start", Act.factoryStart), ("start exercise", .factoryStart), ("next", .factoryNext), ("next exercise", .factoryNext), ("retry", .factoryRetry), ("try again", .factoryRetry),
                      ("stop exercise", nil), ("start free trial", nil), ("next month", nil), ("restart", nil), ("get started", nil)] as [(String, Act?)]) func calledSo(_ name: String, _ act: Act?) throws {
        #expect(try Site.factory.buttons.filter { try Regex("^(\($0.called))$").wholeMatch(in: name) != nil }.map(\.act) == (act.map { [$0] } ?? []))
    }

    /// Each act of a site belongs to one button of one site, and each has a line in the settings by its name there.
    @Test func everyButtonHasItsOwnAct() {
        let all = Site.allCases.flatMap(\.buttons)
        #expect(Set(all.map(\.act)).count == all.count && all.allSatisfy { $0.act.words.name == $0.name })
    }
}
