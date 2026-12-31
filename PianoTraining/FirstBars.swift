import Foundation

/// The pieces of a contents page that shows the first bars of each and no title, as the photo reader read it: each line of music is looked for among the beginnings of the composer's pieces.
enum FirstBars {
    /// A line of music, or two lines of one staff each that belong together; the piece, if one stands out.
    struct Line { var bars: [Range<Int>], notes: [Identifier.Note], y: ClosedRange<Double>, match: Identifier.Match?, isSure = false }

    /// Fewer notes stand at the beginning of many pieces.
    private static let least = 12

    /// The composer of the book, if it has one; else those whom the lines name.
    static func lines(_ sheet: Sheet, _ identifier: Identifier, composer: String?, cores: Int = 4) -> (composers: Set<String>, lines: [Line]) {
        let rows = rows(sheet), pairs = zip(rows, rows.dropFirst()).map { abs($0.bars.count - $1.bars.count) < 2 && min($0.bars.count, $1.bars.count) > 1 }
        let alone = rows.map { KnownPiece.notes(sheet, $0.bars) }, both = pairs.indices.map { pairs[$0] ? (alone[$0] + alone[$0 + 1]).sorted { ($0.time, $0.key) < ($1.time, $1.key) } : [] }
        let known = identifier.pieces.indices.filter { identifier.pieces[$0].composer == composer }
        let composers = known.isEmpty ? voted(alone + both, identifier, cores) : [composer!]
        let own = Set(identifier.pieces.indices.filter { composers.contains(identifier.pieces[$0].composer) })
        func found(_ notes: [Identifier.Note]) -> [Identifier.Match] { notes.count < 6 ? [] : Identifier.once(identifier.beginning(notes, of: own, cores: cores)) }
        let single = alone.map(found), double = both.map(found)
        // The way to take lines alone or in twos that explains the most notes.
        func worth(_ found: [Identifier.Match], _ notes: [Identifier.Note]) -> Double { max(0, found.first?.worth ?? 0) * Double(notes.count) }
        var best = [(worth: 0.0, isPair: false)]
        for at in rows.indices {
            var one = (worth: best[at].worth + worth(single[at], alone[at]), isPair: false)
            if at > 0, pairs[at - 1] { let two = best[at - 1].worth + worth(double[at - 1], both[at - 1]); if two > one.worth { one = (two, true) } }
            best.append(one)
        }
        var out: [Line] = [], at = rows.count
        while at > 0 {
            let isPair = best[at].isPair, first = at - (isPair ? 2 : 1), all = isPair ? double[first] : single[first]
            var line = Line(bars: rows[first..<at].map(\.bars), notes: isPair ? both[first] : alone[first], y: rows[first].y.lowerBound...max(rows[first].y.lowerBound, rows[at - 1].y.upperBound), match: all.first)
            if let top = all.first {
                // The collection has some pieces under two titles: they begin alike, and none is a rival of the other. The one of the list is taken.
                let near = all.dropFirst().prefix { top.worth - $0.worth < 0.05 }, same = near.filter { isSame($0, top, identifier) }
                line.isSure = top.worth >= 0.5 && same.count == near.count && line.notes.count >= least
                if identifier.pieces[top.piece].id == nil, let listed = same.first(where: { identifier.pieces[$0.piece].id != nil }) { line.match = listed }
            }
            out.insert(line, at: 0)
            at = first
        }
        return (composers, out)
    }

    /// The bars of each line: it begins where a bar stands farther left than the one before and below all that came before on its line.
    static func rows(_ sheet: Sheet) -> [(bars: Range<Int>, y: ClosedRange<Double>)] {
        var out: [(bars: Range<Int>, y: ClosedRange<Double>)] = [], last = Double.infinity
        for bar in sheet.bars.indices {
            let spots = sheet.bars[bar].voices.flatMap(\.events).compactMap(\.spot)
            guard let left = spots.map({ Double($0.x) }).min(), let low = spots.map({ Double($0.y) }).min(), let high = spots.map({ Double($0.y) }).max() else {
                if !out.isEmpty { out[out.count - 1].bars = out.last!.bars.lowerBound..<bar + 1 }
                continue
            }
            if out.isEmpty || left < last && (low + high) / 2 > out.last!.y.upperBound { out.append((bar..<bar + 1, low...high)) } else {
                let own = out.last!
                out[out.count - 1] = (own.bars.lowerBound..<bar + 1, min(own.y.lowerBound, low)...max(own.y.upperBound, high))
            }
            last = left
        }
        return out
    }

    /// Composers with at least a quarter of what the first one has: an album has several.
    private static func voted(_ lines: [[Identifier.Note]], _ identifier: Identifier, _ cores: Int) -> Set<String> {
        var votes: [String: Double] = [:]
        for notes in lines where notes.count >= least {
            for match in Identifier.once(identifier.raw(notes, cores: cores).filter { $0.range.lowerBound <= 3 }).prefix(3) where match.worth > 0.4 { votes[identifier.pieces[match.piece].composer, default: 0] += match.worth }
        }
        votes[""] = nil
        let most = votes.values.max() ?? 0
        return Set(votes.filter { 4 * $0.value >= most }.keys)
    }

    private static func isSame(_ one: Identifier.Match, _ other: Identifier.Match, _ identifier: Identifier) -> Bool {
        let notes = Array(identifier.notes(of: other.item).prefix(60))
        return identifier.beginning(notes, of: [one.piece], cores: 1).first.map { $0.worth > 0.7 } ?? false
    }
}
