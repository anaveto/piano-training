import Foundation

/// The one scale of levels in the app: 5 is about grade 5 of the Associated Board, 9 to 11 are the diplomas, 0 is before the first grade and 12 beyond them
/// all. How hard music is to read, to play and by ear are separate measures on it. The trainings count in measures of their own; what is shown or set of
/// them goes through here.
enum Scale {
    /// Extracts, and the grades of the book.
    case reading
    /// Tunes of lead sheets, with their symbols; and the symbols alone, where the app plays the tune: below the easiest tune they go on down to nothing.
    case lead, accompanied
    /// The steps of melodies, of two voices and of tunes to harmonise. Above what exams ask by ear they are an estimate.
    case melody, voices, tune
    /// How many per cent of all chord symbols that are written are known, and the tunes that can be read with them: in four of five nine symbols of ten.
    case symbols

    /// The own measure and the level, both rising. Measured on pieces that have a grade, and by what exams ask.
    private var curve: [(own: Double, level: Double)] {
        switch self {
        case .reading: [(0, 0), (1, 0.5), (1.75, 1), (2.35, 2), (3.15, 3), (4.1, 4), (5.1, 5), (5.75, 6), (6.2, 7), (6.8, 8), (7.65, 9), (8.65, 10), (9.3, 11), (10, 12)]
        case .lead: [(1, 0.9), (2, 1.3), (3, 1.7), (4, 2.5), (5, 3.1), (6, 3.4), (7, 3.8), (8, 4.2), (9, 4.8), (10, 5.7)]
        case .accompanied: [(0, 0)] + Self.lead.curve
        case .melody: [(1, 0.5), (2, 1), (3, 1.5), (4, 2.2), (5, 2.8), (6, 3.4), (7, 4), (8, 4.7), (9, 5.4), (10, 6.3), (11, 7.6), (12, 9.5)]
        case .voices: [(1, 5.5), (2, 6.2), (3, 7), (4, 8), (5, 9), (6, 10)]
        case .tune: [(1, 4.5), (2, 6), (3, 7.3), (4, 8.7), (5, 10)]
        case .symbols: [(0, 0), (71, 0.9), (80, 1.6), (90, 1.9), (94, 3), (95.5, 3.5), (96.6, 4.2), (98, 5.7)]
        }
    }

    func level(_ own: Double) -> Double { Self.follow(curve.map { ($0.own, $0.level) }, own) }
    func own(_ level: Double) -> Double { Self.follow(curve.map { ($0.level, $0.own) }, level) }
    var range: ClosedRange<Double> { curve[0].level...curve.last!.level }

    func number(_ own: Double) -> String { level(own).formatted(.number.precision(.fractionLength(1))) }
    /// "level 3.5 to read", "about level 3.5 by ear".
    func words(_ own: Double) -> String { [.reading, .lead, .accompanied, .symbols].contains(self) ? "level \(number(own)) to read" : "about level \(number(own)) by ear" }

    /// The level to read of what one `hand` or both play. `isOwn`: it is that of the hand alone.
    static func words(_ own: Double, _ hand: Int?, isOwn: Bool) -> String { ofBoth(reading.words(own), isOwn ? nil : hand) }

    /// The level is that of the page with both hands: where one of them is played alone this is said beside it.
    static func ofBoth(_ words: String, _ hand: Int?) -> String { hand == nil ? words : "both hands: " + words }

    /// For a limit that is set in halves and kept in tenths of the own measure: at its ends nothing is left out.
    var halves: ClosedRange<Double> { 0...(2 * range.upperBound).rounded(.up) / 2 }
    func half(_ tenths: Int) -> Double { tenths <= 0 ? 0 : tenths >= 100 ? halves.upperBound : (2 * level(Double(tenths) / 10)).rounded() / 2 }
    func tenths(_ half: Double) -> Int { half <= 0 ? 0 : half >= halves.upperBound ? 100 : Int((10 * own(half)).rounded()) }

    /// Straight between two points; beyond the ends it stays as it is there.
    private static func follow(_ points: [(Double, Double)], _ value: Double) -> Double {
        guard let next = points.firstIndex(where: { $0.0 >= value }) else { return points.last!.1 }
        guard next > 0 else { return points[0].1 }
        let (from, to) = (points[next - 1], points[next])
        return from.1 + (to.1 - from.1) * (value - from.0) / (to.0 - from.0)
    }
}
