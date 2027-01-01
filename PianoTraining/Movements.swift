import Foundation

extension SightReader.Part {
    /// Each movement by itself, as far as it is chosen: it is counted off and has its tempo and its record.
    func movements(of sheet: Sheet) -> [Self] {
        let all = sheet.movements.map { $0.clamped(to: bars) }.filter { !$0.isEmpty }
        guard all.count > 1 else { return [self] }
        return all.map { own in
            var out = Self(id: id, bars: own, tempo: max(10, Int((Double(tempo) * sheet.speed(at: own.lowerBound) / sheet.speed(at: bars.lowerBound)).rounded())), sharps: sharps, hand: hand)
            (out.isFree, out.repeats, out.pushes, out.anyway, out.asPrinted, out.stage, out.isAlone) = (isFree, repeats, pushes, anyway, asPrinted, stage, isAlone)
            out.most = most.map { max(10, Int((Double($0) * sheet.speed(at: own.lowerBound) / sheet.speed(at: bars.lowerBound)).rounded())) }
            (out.from, out.to) = (own.lowerBound == bars.lowerBound ? from : nil, own.upperBound == bars.upperBound ? to : nil)
            return out
        }
    }
}

extension Passage {
    /// Where the bars that come next are not the next ones on the page: the first two of them, marked, with what is said above them.
    struct Way: Equatable { let start: Int, end: Int, name: String, isBack: Bool }

    /// `begins`: where the bars written out begin, in ticks, with the end of the last one.
    static func ways(_ all: [Sheet.Way], _ begins: [Int]) -> [Way] {
        all.enumerated().map { index, way in
            let next = index + 1 < all.count ? all[index + 1].at : begins.count - 1
            return Way(start: begins[way.at], end: begins[max(way.at + 1, min(way.at + 2, next))], name: way.name, isBack: way.isBack)
        }
    }
}
