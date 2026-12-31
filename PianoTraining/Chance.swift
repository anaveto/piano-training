import Foundation

/// Every draw of the app comes from here. On the iPad it is the system's own chance; a test begins at a fixed number, so that the same code gives the same exercises in each run (docs/tests.md).
/// The functions below go before those of Swift with the same names: `Int.random(in: 1...6)`, `list.randomElement()` and `list.shuffled()` need nothing more, in the app and in its tests.
struct Chance: RandomNumberGenerator {
    /// Nil: the system's own. Only `next` reaches it, so that a draw may ask for another one while it goes on.
    nonisolated(unsafe) private static var dice = start.map(Leap.Dice.init)
    /// DRAW=NUMBER in the environment of a test: other draws than those of 1.
    private static var start: UInt64? { ProcessInfo.processInfo.environment["DRAW"].flatMap(UInt64.init) }

    /// From here on the same draws come each time: a test calls it before it begins.
    static func begin() { dice = Leap.Dice(state: start ?? 1) }

    mutating func next() -> UInt64 {
        if let drawn = Self.dice?.next() { return drawn }
        var system = SystemRandomNumberGenerator()
        return system.next()
    }
}

extension FixedWidthInteger {
    static func random(in range: Range<Self>) -> Self { var own = Chance(); return random(in: range, using: &own) }
    static func random(in range: ClosedRange<Self>) -> Self { var own = Chance(); return random(in: range, using: &own) }
}

extension BinaryFloatingPoint where RawSignificand: FixedWidthInteger {
    static func random(in range: Range<Self>) -> Self { var own = Chance(); return random(in: range, using: &own) }
    static func random(in range: ClosedRange<Self>) -> Self { var own = Chance(); return random(in: range, using: &own) }
}

extension Bool { static func random() -> Bool { var own = Chance(); return random(using: &own) } }
extension Collection { func randomElement() -> Element? { var own = Chance(); return randomElement(using: &own) } }
extension Sequence { func shuffled() -> [Element] { var own = Chance(); return shuffled(using: &own) } }
extension MutableCollection where Self: RandomAccessCollection { mutating func shuffle() { var own = Chance(); shuffle(using: &own) } }
