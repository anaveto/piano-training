import Foundation

/// How often each key occurs: how many of 1,000 pieces of the app are written in it, from 7 flats to 7 sharps, first in major, then in minor. Counted by tools/count-theory.py's
/// counts in 6,814 pieces of all styles, in the keys in which they were written.
extension MusicKey {
    static let uses: [Double] = [1.5, 14.4, 35.8, 59.4, 97.2, 93.5, 135.9, 208.2, 147.3, 112.3, 68.5, 59.3, 21.7, 9.1, 2.8,
                                 1.5, 14.1, 27.0, 44.6, 71.8, 77.5, 93.2, 152.0, 86.6, 53.3, 40.1, 38.3, 13.9, 5.3, 1.8]
    private static let places: [Double] = uses.indices.map { own in
        let mode = own < 15 ? 0..<15 : 15..<30
        return Double(mode.filter { uses[$0] > uses[own] || uses[$0] == uses[own] && $0 < own }.count) / 2
    }
    /// Its place among the keys of its mode, the most frequent first, on the measure of signs: 0 for the first one, 7 for the last.
    var place: Double { Self.places[rawValue] }

    /// The place of a signature on the same measure, for music that is taken by its signs whatever its mode: a major key and its relative minor counted together.
    static func place(signs: Int) -> Double { Double(signatures.firstIndex(of: signs)!) / 2 }
    private static let signatures = (-7...7).sorted { (-both($0), $0) < (-both($1), $1) }
    private static func both(_ signs: Int) -> Double { uses[signs + 7] + uses[signs + 22] }
}
