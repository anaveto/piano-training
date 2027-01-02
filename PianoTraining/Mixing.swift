import Foundation

/// Which question may come now, so that none of them can be answered from memory: never one of the last two, and no two or three in an order in which they came lately.
/// Whatever is longer holds two of them, and stays away with them.
struct Mixing {
    /// So far it looks back.
    static let reach = 60
    /// A missed one that has waited for so many questions more than its distance comes before all others. The more there are of them the longer, or hardly anything else would come.
    static func patience(_ missed: Int) -> Int { max(12, 4 * missed) }
    /// Of a hundred questions so many go to what was missed, once its distance has passed; fewer while too much goes wrong.
    static let share = (usual: 40, easier: 20)

    /// The last ones, the newest at the end.
    private(set) var asked: [String] = []

    mutating func add(_ item: String) { asked = (asked + [item]).suffix(Self.reach + 3) }

    /// Those that may come now. Two at least, as far as there are others than the last two, or the next one could be told: with five notes there are only twenty orders of two.
    func fresh(_ items: [String]) -> [String] {
        let near = asked.suffix(2), others = items.filter { !near.contains($0) }
        if others.isEmpty {
            let other = items.filter { $0 != asked.last }
            return other.isEmpty ? items : other
        }
        guard others.count > 2 else { return others }
        let all = others.map { (item: $0, rest: rest($0, among: items.count)) }, rested = all.filter { $0.rest >= 1 }
        return (rested.count > 1 ? rested : Array(all.shuffled().sorted { $0.rest > $1.rest }.prefix(2))).map(\.item)
    }

    /// How long ago the two and the three questions came that would end with it, 1 for as long as they can stay away among so many.
    private func rest(_ item: String, among count: Int) -> Double {
        (2...3).map { size in
            let own = asked.suffix(size - 1) + [item], orders = (0..<size).reduce(1) { $0 * (count - $1) }, most = max(3, min(Self.reach, orders / 2))
            guard own.count == size else { return 1 }
            let ago = (1...most).first { ago in
                let end = asked.count - ago
                return end >= size - 1 && asked[end] == item && asked[(end - size + 1)...end].elementsEqual(own)
            }
            return ago.map { Double($0) / Double(most) } ?? 1
        }.min()!
    }
}
