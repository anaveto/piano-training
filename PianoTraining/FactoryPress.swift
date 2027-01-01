import Foundation

/// What the pedal presses on the page of Sight Reading Factory: "Start" before an exercise, "Next" after it.
struct FactoryPress: Equatable {
    enum Button: String, Decodable { case start, next }
    /// A button that could be pressed now. `isInSight`: without scrolling.
    struct Found: Equatable, Decodable { let button: Button, isInSight: Bool }
    /// A button by its place among those found, or the key that the site has for its next exercise.
    enum Way: Equatable { case button(Int), key }

    /// By the pedal or by hand.
    var last: Button?
    private var time = -Double.infinity
    /// A second press within so many seconds belongs to the first one: it would leave the exercise that has just begun.
    static let rest = 0.5

    mutating func takes(at now: Double) -> Bool {
        guard now - time >= Self.rest else { return false }
        time = now
        return true
    }

    /// Where both buttons stand there all the time they take turns.
    func way(_ all: [Found]) -> Way {
        let inSight = all.contains(where: \.isInSight)
        func place(_ button: Button) -> Int? { all.firstIndex { $0.button == button && $0.isInSight == inSight } }
        let start = place(.start), next = place(.next)
        return (last == .start ? next ?? start : start ?? next).map(Way.button) ?? .key
    }
}
