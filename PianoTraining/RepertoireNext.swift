import Foundation

/// What to work on next: pieces for the weak areas, short and well below what can be played, and one to read at sight.
struct NextPieces {
    /// What the user set on the page.
    struct Wish: Codable, Equatable {
        /// Steps to easier (below 0) or harder pieces.
        var shift = 0
        /// The areas to work on; none: the weakest ones by the record.
        var focus: Set<Trained> = []
        /// Beside the areas: reading at sight, a manner of playing, styles and kinds (`PieceAim`, by its id).
        var aims: Set<String>?
        var eras: Set<Int> = []
        var stay = Stay.weeks
        /// Only what stands in the user's books.
        var fromBooks: Bool?
        /// Also pieces of which the list does not know what they train.
        var unknown: Bool?
        /// How hard the pieces are to be; nothing: by the user's own pieces.
        var level: Double?

        /// Where the pieces are looked for, `centre` being the level by the user's own ones.
        func aim(_ centre: Double) -> Double { min(11.5, max(0.3, (level ?? centre + stay.shift) + 0.9 * Double(shift))) }
    }
    /// How long a piece may take: by its bars, and by how far it lies above the others.
    enum Stay: String, Codable, CaseIterable { case days = "Days", weeks = "Weeks", months = "Months"
        var bars: ClosedRange<Int> { switch self { case .days: 4...36; case .weeks: 8...100; case .months: 60...2000 } }
        var shift: Double { switch self { case .days: -0.6; case .weeks: 0; case .months: 1.5 } }
    }
    struct Pick: Identifiable { let work: ListedPiece, area: Trained?, reason: String; var isSight = false; var id: String { work.id } }
    /// What a piece is looked for: an area that is counted in the notes, or an aim.
    private struct Goal: Hashable { var area: Trained?, aim: PieceAim?
        /// Neither: a piece of which it is not known.
        var isUnknown: Bool { area == nil && aim == nil }
        var name: String { area?.name ?? aim?.name ?? "What it trains is not known" }
        func strength(_ work: ListedPiece) -> Int { area.map(work.strength) ?? (aim?.holds(work) ?? (work.trains == nil) ? 60 : 0) }
    }
    struct Weak { let area: Trained, share: Double?, text: String }

    let list: PieceList
    /// The user's pieces, and those that were swiped away.
    var own: [OwnPiece], unwanted: Set<String>
    /// Read at sight before.
    var seen: Set<String> = []
    var liking = Liking()
    let weak: [Weak]
    /// The level that is read, on the scale.
    let reads: Double?
    /// The days since 2001: another piece to read each day.
    let day: Int
    /// What was harder or easier for the user than its level says.
    var shifts = OwnLevels()
    /// What the user says of pieces in place of the list.
    var corrections: [String: Correction] = [:]
    /// The pieces that may be chosen; all without it.
    var within: Set<String>? = nil

    private var works: [ListedPiece] { corrections.isEmpty ? list.works : list.works.map { $0.corrected(corrections[$0.id]) } }
    private func level(_ own: OwnPiece) -> Double? { list[own.id].flatMap { $0.corrected(corrections[$0.id]).play } ?? own.level }

    /// The areas by how much is missing. What was hardly played yet, but can be practised in the app, stands in the middle: nothing is known of it.
    static func weak(_ lines: [SkillReport.Line]) -> [Weak] {
        Trained.allCases.filter { !$0.abilities.isEmpty }.map { area in
            let own = lines.filter { line in area.abilities.contains { line.id == $0 || line.id.hasPrefix($0 + ".") } }, count = own.reduce(0) { $0 + $1.count }
            guard count >= 15 else { return Weak(area: area, share: nil, text: "\(area.name): hardly practised yet") }
            let share = own.reduce(0) { $0 + $1.share * Double($1.count) } / Double(count)
            return Weak(area: area, share: share, text: "\(area.name): \(SkillReport.percent(share)) right")
        }.enumerated().sorted { ($0.element.share ?? 0.55, $0.offset) < ($1.element.share ?? 0.55, $1.offset) }.map(\.element)
    }

    /// Where the pieces to learn lie: about two thirds of the hardest that were played, so that each is learned in a short time. How long the last ones took moves it.
    var centre: Double {
        let levels = own.filter { [.can, .once].contains($0.state) }.compactMap { one in level(one).map { $0 + (shifts.shift[one.id] ?? 0) } }.sorted()
        var level = levels.isEmpty ? min(8, (reads ?? 2) + 1) : max(1, levels[min(levels.count - 1, levels.count * 9 / 10)] * 0.62)
        // Whatever year it was: a piece from before the app counts as one from now.
        let days = own.compactMap { one in one.begun.flatMap { begun in one.learned.map { (end: $0, days: max(0, $0.timeIntervalSince(begun) / 86400)) } } }.sorted { $0.end < $1.end }.suffix(5).map(\.days)
        if days.count >= 2 { level += days.reduce(0) { $0 + ($1 < 10 ? 0.3 : $1 > 45 ? -0.3 : 0) } }
        return min(11, max(0.5, level))
    }

    /// The first ones and as many turns more as were asked for, no piece twice; `isAll`: there are no others.
    func picks(_ wish: Wish, turns: Int) -> (picks: [Pick], isAll: Bool) {
        var out = picks(wish)
        for turn in 1..<max(1, turns) {
            let more = picks(wish, besides: Set(out.map(\.id)), turn: turn)
            if more.isEmpty { return (out, true) }
            out += more
        }
        return (out, false)
    }

    /// Each turn goes on with the next weak areas.
    func picks(_ wish: Wish = Wish(), besides: Set<String> = [], turn: Int = 0) -> [Pick] {
        let centre = wish.aim(centre), known = Set(own.map(\.id)).union(unwanted).union(besides), sets = Set(own.compactMap { list[$0.id]?.of })
        let aims = (wish.aims ?? []).compactMap(PieceAim.init(id:)), reading = aims.contains(.sight), others = aims.filter { $0 != .sight }.sorted { $0.name < $1.name }
        // Reading at sight alone: several pieces for it, each by another composer.
        if reading, wish.focus.isEmpty, others.isEmpty {
            var out: [Pick] = [], left = known.union(seen)
            for _ in 0..<5 { guard let next = sight(wish, left, Set(out.map(\.work.c))) else { break }; out.append(next); left.insert(next.id) }
            return out
        }
        let isFree = wish.focus.isEmpty && others.isEmpty
        let free = weak.map(\.area).filter { !liking.hidden.contains(PieceTag(.trains, $0.rawValue)) }
        let named = isFree ? (0..<min(4, free.count)).map { free[(4 * turn + $0) % free.count] } : weak.map(\.area).filter(wish.focus.contains) + Trained.allCases.filter { area in wish.focus.contains(area) && !weak.contains { $0.area == area } }
        let takesUnknown = wish.unknown ?? false, areas = named.map { Goal(area: $0) } + others.map { Goal(aim: $0) } + (takesUnknown ? [Goal()] : [])
        let works = works, met = Set(own.compactMap { list[$0.id]?.era })
        // The longer way at the ends of the scale, where few pieces are.
        for width in [1.0, 1.7, 3, 12] {
            let open = works.filter { work in
                guard let play = work.play, play - centre <= min(width, 1.7), centre - play <= width, !known.contains(work.id), !(work.of.map(known.contains) ?? false), work.trains != nil || takesUnknown || others.contains { $0.holds(work) }, !liking.hides(work, list), within?.contains(work.id) ?? true else { return false }
                return (wish.eras.isEmpty || work.era.map { wish.eras.contains($0.rawValue) } ?? false) && (work.bars.map(wish.stay.bars.contains) ?? (wish.stay == .weeks || takesUnknown && work.trains == nil))
            }
            // An easy piece has no wide leaps as a hard one has them: what trains an area is what does so more than most of about the same level.
            let bars = Dictionary(uniqueKeysWithValues: areas.map { area in
                let all = open.map { area.strength($0) }.sorted()
                return (area, all.isEmpty ? 100 : max(25, min(75, all[all.count * 4 / 5])))
            })
            func trains(_ work: ListedPiece, _ area: Goal) -> Bool { area.area == nil ? area.strength(work) > 0 : area.strength(work) >= bars[area]! }
            let taste = liking.values.isEmpty ? [:] : Dictionary(uniqueKeysWithValues: open.map { ($0.id, liking.points($0, list)) })
            var out: [Pick] = [], left = areas, composers: Set<Int> = []
            while !left.isEmpty {
                var best: (worth: Double, area: Goal, work: ListedPiece)?
                for work in open where !composers.contains(work.c) {
                    let base = min(12, 1.2 * Double(work.lists ?? 1)) + (work.rank == nil ? 0 : 8) - (wish.stay == .months ? 0 : Double(work.bars ?? 60) / 12) - 6 * abs(work.play! - centre) / width + (work.isTyped ? 4 : 0) - (sets.contains(work.of ?? "") ? 6 : 0)
                        + (work.era.map { met.contains($0) } ?? true ? 0 : 3) - (work.sure ?? 0 >= 3 ? 5 : 0)
                    for area in left where trains(work, area) {
                        let more = areas.filter { $0 != area && !$0.isUnknown && trains(work, $0) }.count, worth = base + Double(area.strength(work)) + 7 * Double(more) + (taste[work.id] ?? 0)
                        if best.map({ worth > $0.worth }) ?? true { best = (worth, area, work) }
                    }
                }
                guard let best else { break }
                let also = areas.filter { $0 != best.area && !$0.isUnknown && trains(best.work, $0) }.map { $0.name.lowercased() }
                let why = weak.first { $0.area == best.area.area }.flatMap { isFree ? $0.text : nil } ?? best.area.name
                out.append(Pick(work: best.work, area: best.area.area, reason: why + (also.isEmpty ? "" : "; also \(also.joined(separator: ", "))")))
                composers.insert(best.work.c)
                left.removeAll { $0 == best.area }
                // For what the user has named there are several to choose from.
                if left.isEmpty, !isFree, out.count < 4 { left = areas }
            }
            if left.isEmpty || width == 12 || !isFree && out.count >= areas.count && out.count >= 3 { return out + (isFree || reading ? [sight(wish, known.union(seen), composers)].compactMap { $0 } : []) }
        }
        return []
    }

    /// A short, easy piece that is read once or twice and never learned; another one after it, and each day.
    private func sight(_ wish: Wish, _ known: Set<String>, _ composers: Set<Int>) -> Pick? {
        let level = max(0, (reads ?? max(1, (wish.level ?? centre) - 2)) + 0.5 * Double(wish.shift))
        // Of the ones that lie nearest, and none that is much harder.
        let near = works.filter { work in
            guard let read = work.read, read - level <= 1, (work.play ?? 0) - level <= 2.5, within?.contains(work.id) ?? work.isTyped, !known.contains(work.id), !composers.contains(work.c), !liking.hides(work, list) else { return false }
            return work.bars.map { $0 <= 40 } ?? false
        }.sorted { (abs($0.read! - level), $0.id) < (abs($1.read! - level), $1.id) }.prefix(20)
        // Of these the ones that are not disliked, where there are enough.
        let fine = near.filter { liking.points($0, list) > -0.4 * liking.weight }, open = fine.count >= 5 ? fine : Array(near)
        if !open.isEmpty { return Pick(work: open[Int((UInt64(bitPattern: Int64(day)) &* 2654435761) % UInt64(open.count))], area: nil, reason: "Sight reading: read it once or twice, then comes another one", isSight: true) }
        return nil
    }
}

extension PieceList {
    /// What the page of the most listed pieces is set to.
    struct Most: Codable, Equatable {
        static let own = -1
        /// From this level to the next one, or about the user's own.
        var level = Most.own
        var eras: Set<Int> = [], kinds: Set<String> = [], hidesOwn = false
    }

    /// The pieces that the most lists name, the most often named first. A set as a whole is no piece to learn.
    func most(_ filter: Most, centre: Double?, without own: Set<String>, corrections: [String: Correction] = [:]) -> [ListedPiece] {
        // A piece at the edge belongs to the level that begins there.
        let range = filter.level != Most.own ? Double(filter.level)..<Double(filter.level + 1) : centre.map { $0 - 1..<$0 + 1 } ?? 0..<13
        return (corrections.isEmpty ? works : works.map { $0.corrected(corrections[$0.id]) }).filter { work in
            guard let play = work.play, range.contains(play), work.lists ?? 0 > 0, !(work.tags?.contains("set") ?? false), !own.contains(work.id) else { return false }
            return (filter.eras.isEmpty || work.era.map { filter.eras.contains($0.rawValue) } ?? false) && (filter.kinds.isEmpty || !filter.kinds.isDisjoint(with: work.tags ?? []))
        }.sorted { ($1.lists!, $0.rank ?? 99, $0.id) < ($0.lists!, $1.rank ?? 99, $1.id) }.prefix(200).map { $0 }
    }
}
