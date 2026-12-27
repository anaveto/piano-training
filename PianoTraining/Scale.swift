import Foundation

/// The one scale of levels in the app: 5 is about grade 5 of the Associated Board, 9 to 11 are the diplomas. How hard music is to read and how hard to
/// play are two measures on it. The trainings count in measures of their own; what is shown or set of them goes through here.
enum Scale {
    /// Extracts, tunes of lead sheets and the grades of the book, to read.
    case reading
    /// The steps of these, to play. Nobody has graded them: the level is an estimate.
    case melody, voices, tune

    /// The own measure and the level, both rising.
    private var curve: [(own: Double, level: Double)] {
        switch self {
        case .reading: return [(0, 0), (10, 10)]
        case .melody: return [(1, 1), (12, 12)]
        case .voices: return [(1, 1), (6, 6)]
        case .tune: return [(1, 1), (5, 5)]
        }
    }

    func level(_ own: Double) -> Double { Self.follow(curve.map { ($0.own, $0.level) }, own) }
    func own(_ level: Double) -> Double { Self.follow(curve.map { ($0.level, $0.own) }, level) }

    /// The highest level there is, and the lowest.
    var range: ClosedRange<Double> { curve[0].level...curve.last!.level }

    /// "level 3.5 to read"; "about level 3.5 to play".
    func words(_ own: Double) -> String { (self == .reading ? "level " : "about level ") + number(own) + (self == .reading ? " to read" : " to play") }
    func number(_ own: Double) -> String { level(own).formatted(.number.precision(.fractionLength(1))) }

    /// Straight between two points; beyond the ends it stays there.
    private static func follow(_ points: [(Double, Double)], _ value: Double) -> Double {
        guard let next = points.firstIndex(where: { $0.0 >= value }) else { return points.last!.1 }
        guard next > 0 else { return points[0].1 }
        let (from, to) = (points[next - 1], points[next])
        return from.1 + (to.1 - from.1) * (value - from.0) / (to.0 - from.0)
    }
}
