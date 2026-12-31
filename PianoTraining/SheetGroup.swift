import Foundation

/// Groups of any number: three in the time of two, twelve in the time of eight, one inside another.
extension Sheet {
    /// Notes one after the other in a voice of a bar, with the rests and small notes between them.
    struct Row: Equatable { let bar: Int, voice: Int, events: ClosedRange<Int> }
    /// `actual` notes in the time of `normal`, 16 for sixteenths.
    typealias Group = Length.Group

    static func plural(_ type: Int, _ count: Int = 2) -> String {
        let own = [1: "whole note", 2: "half", 4: "quarter", 8: "eighth", 16: "sixteenth", 32: "thirty-second", 64: "sixty-fourth"][type] ?? "\(type)th"
        return count == 1 ? own : type == 2 ? "halves" : own + "s"
    }

    /// The chosen notes of each voice in each bar, from the first to the last.
    func rows(_ choice: Pick) -> [Row] {
        var all: [Row] = []
        for spot in chosen(choice, rests: true).map(\.spot).sorted(by: { ($0.bar, $0.voice, $0.event) < ($1.bar, $1.voice, $1.event) }) where event(spot)!.length.type > 0 {
            let events = bars[spot.bar].voices[spot.voice].events
            if let last = all.last, last.bar == spot.bar, last.voice == spot.voice, events[(last.events.upperBound + 1)..<spot.event].allSatisfy({ $0.gap == nil && $0.length.type > 0 && ($0.pitches.isEmpty || $0.isGrace) }) {
                all[all.count - 1] = Row(bar: last.bar, voice: last.voice, events: last.events.lowerBound...spot.event)
            } else { all.append(Row(bar: spot.bar, voice: spot.voice, events: spot.event...spot.event)) }
        }
        // Small notes at its ends are not counted.
        return all.compactMap { row in
            let own = row.events.filter { !bars[row.bar].voices[row.voice].events[$0].isGrace }
            return own.first.map { Row(bar: row.bar, voice: row.voice, events: $0...own.last!) }
        }
    }

    /// How many it usually is in whose time: 3 in that of 2, 5 to 7 in that of 4, 12 in that of 8; two in that of three. In 6/8 those of its three.
    static func usual(_ actual: Int, compound: Bool = false) -> Int {
        if compound { return actual == 3 ? 2 : [3, 6, 12, 24, 48, 96, 192, 384, 768].last { $0 < actual } ?? 3 }
        if actual < 3 { return 3 }
        let below = (0...9).map { 1 << $0 }.last { $0 < actual }!
        return 2 * below == actual ? 3 * actual / 4 : below
    }

    /// The groups in which the chosen notes stand, the inner ones, where all have the same number; one note stands for its whole group.
    func group(of choice: Pick) -> Group? {
        let all = rows(choice).map { standing($0) }
        guard let first = all.first??.first, all.allSatisfy({ $0?.allSatisfy { $0.group.actual == first.group.actual && $0.group.normal == first.group.normal && $0.group.unit == first.group.unit } == true }) else { return nil }
        return first.group
    }

    /// Whether they are within a group, or some of them are groups: another one can stand inside of it, or around them.
    func touchesGroup(_ choice: Pick) -> Bool {
        rows(choice).contains { row in Tuplets(bars[row.bar].voices[row.voice].events).all.contains { $0.overlaps(row.events) } }
    }

    /// What the chosen notes would be as a group, of this number or of the one that they are themselves.
    func offer(_ actual: Int? = nil, on choice: Pick, inside: Bool? = nil) -> Group? { rows(choice).first.flatMap { plan($0, actual, nil, inside) }?.group }

    /// So many in the time of so many others, or of those that fit there: one group, or several one after the other where the notes are a multiple of it. One note
    /// stands for its group, or for as many after it as are needed. `inside`: within the group around them and around those that they have, or in place of both;
    /// nothing where the notes themselves show it. Says what was made.
    mutating func group(_ actual: Int, inTimeOf normal: Int? = nil, inside: Bool? = nil, on choice: Pick) throws -> String {
        let rows = rows(choice)
        if rows.isEmpty { throw Pick.Refusal("Choose the notes of the group first.") }
        var texts: [String] = []
        for row in rows {
            guard let plan = plan(row, actual, normal, inside) else { continue }
            make(plan, in: row)
            let own = plan.group, notes = "\(own.actual) \(Self.plural(own.unit)) in the time of \(own.normal)"
            var text = plan.isWhole ? plan.pieces.count == 1 ? "One group: \(notes)." : "\(plan.pieces.count) groups, each \(notes)." : "The group of \(own.actual) has \(plan.has) of its \(own.actual) \(Self.plural(own.unit)) so far."
            if plan.left > 0 { text += " \(plan.left == 1 ? "The last note is" : "The last \(plan.left) notes are") in no group." }
            if !texts.contains(text) { texts.append(text) }
        }
        if texts.isEmpty { throw Pick.Refusal("These notes cannot be a group.") }
        return texts.count == 1 ? texts[0] : texts[0] + " And more in the other voices or bars."
    }

    /// The same groups, in the time of so many.
    mutating func setTime(ofGroups normal: Int, on choice: Pick) throws {
        guard group(of: choice) != nil else { throw Pick.Refusal("No group stands here.") }
        for row in rows(choice) {
            for own in standing(row) ?? [] { change(row, own.events) { $0[own.depth].normal = normal } }
        }
    }

    /// Plain notes again, or those of the group around it: each group that has a chosen note goes as a whole.
    mutating func ungroup(_ choice: Pick) throws {
        var found = false
        for row in rows(choice) {
            let events = bars[row.bar].voices[row.voice].events, all = Tuplets(events)
            let inner = Set(row.events.compactMap { place in all.all.indices.filter { all.all[$0].contains(place) }.max { all.depths[$0] < all.depths[$1] } })
            for own in inner {
                change(row, all.all[own]) { $0.remove(at: all.depths[own]) }
                if all.depths[own] == 0 { for place in all.all[own] { bars[row.bar].voices[row.voice].events[place].beam = nil } }
                found = true
            }
            // One that stands alone is in no group that can be seen.
            for place in row.events where events[place].length.isTuplet && !all.all.contains(where: { $0.contains(place) }) { change(row, place...place) { $0 = [] }; found = true }
        }
        if !found { throw Pick.Refusal("No group stands here.") }
    }

    // MARK: How it is worked out

    private struct Plan {
        var group: Group, pieces: [ClosedRange<Int>], isWhole = true, has = 0, left = 0
        /// The groups around it that stay, and whether those in it do.
        var around: [Int] = [], keeps = false
    }

    private mutating func change(_ row: Row, _ events: ClosedRange<Int>, _ how: (inout [Group]) -> Void) {
        for place in events {
            var groups = bars[row.bar].voices[row.voice].events[place].length.groups
            if bars[row.bar].voices[row.voice].events[place].isGrace { continue }
            how(&groups)
            bars[row.bar].voices[row.voice].events[place].length.groups = groups
        }
        bars[row.bar].isRepaired = false
    }

    /// The groups that are just these notes, or the inner one around a single note.
    private func standing(_ row: Row) -> [(events: ClosedRange<Int>, depth: Int, group: Group)]? {
        let events = bars[row.bar].voices[row.voice].events, all = Tuplets(events)
        func own(_ index: Int) -> (events: ClosedRange<Int>, depth: Int, group: Group) {
            var group = events[all.all[index].lowerBound].length.groups[all.depths[index]]
            if group.unit == 0 { group.unit = Self.shortest(events, all.all[index]) }
            return (all.all[index], all.depths[index], group)
        }
        if row.events.count == 1 { return all.all.indices.filter { all.all[$0].contains(row.events.lowerBound) }.max { all.depths[$0] < all.depths[$1] }.map { [own($0)] } }
        for depth in 0...(all.depths.max() ?? 0) {
            let mine = all.all.indices.filter { all.depths[$0] == depth && all.all[$0].overlaps(row.events) }
            guard let first = mine.first, let last = mine.last, all.all[first].lowerBound == row.events.lowerBound, all.all[last].upperBound == row.events.upperBound else { continue }
            // Every note is in one of them.
            if row.events.allSatisfy({ place in events[place].isGrace || mine.contains { all.all[$0].contains(place) } }) { return mine.map(own) }
        }
        return nil
    }

    private static func shortest(_ events: [Event], _ range: ClosedRange<Int>) -> Int { events[range].filter { !$0.isGrace }.map(\.length.type).max() ?? 8 }

    /// Which notes the group counts, and from where to where it goes.
    private func plan(_ row: Row, _ actual: Int?, _ normal: Int?, _ inside: Bool?) -> Plan? {
        let events = bars[row.bar].voices[row.voice].events, all = Tuplets(events), groups = all.all.indices
        // One note stands for its group.
        let single = row.events.count == 1, home = single ? groups.filter { all.all[$0].contains(row.events.lowerBound) }.max { all.depths[$0] < all.depths[$1] } : nil
        let own = home.map { all.all[$0] } ?? row.events
        let within = groups.filter { own.contains(all.all[$0].lowerBound) && own.contains(all.all[$0].upperBound) }
        let around = groups.filter { !within.contains($0) && all.all[$0].contains(own.lowerBound) && all.all[$0].contains(own.upperBound) }
        func timed(_ range: ClosedRange<Int>) -> [Int] { range.filter { !events[$0].isGrace } }
        /// As it is written, or with the groups that it has as they stand.
        func time(_ place: Int, _ keeps: Bool) -> Double {
            let length = events[place].length
            return keeps ? within.filter { all.all[$0].contains(place) }.reduce(length.plain) { $0 * Double(length.groups[all.depths[$1]].normal) / Double(length.groups[all.depths[$1]].actual) } : length.plain
        }
        /// The notes that it can count: those of which it has the most first, of as many the longer ones.
        func units(_ places: [Int], _ keeps: Bool) -> [Int] {
            var counts: [Int: Int] = [:]
            let outer = keeps ? within.filter { all.depths[$0] == within.map { all.depths[$0] }.min() } : []
            for group in outer {
                let sum = timed(all.all[group]).reduce(0) { $0 + time($1, true) }
                if let type = [1, 2, 4, 8, 16, 32, 64, 128].first(where: { abs(1920 / Double($0) - sum) < 0.01 }) { counts[type, default: 0] += 1 }
            }
            for place in places where !outer.contains(where: { all.all[$0].contains(place) }) { counts[events[place].length.type, default: 0] += 1 }
            let shorter = (counts.keys.max() ?? 8)
            return counts.sorted { ($0.value, -$0.key) > ($1.value, -$1.key) }.map(\.key) + [2 * shorter, 4 * shorter].filter { $0 <= 128 }
        }
        /// As many pieces of this length one after the other as end with a note.
        func pieces(_ places: [Int], _ keeps: Bool, _ size: Double) -> [ClosedRange<Int>]? {
            var out: [ClosedRange<Int>] = [], first: Int?, sum = 0.0
            for place in places {
                if first == nil { (first, sum) = (place, 0) }
                sum += time(place, keeps)
                if sum > size + 0.01 { return nil }
                if sum > size - 0.01 { out.append(first!...place); first = nil }
            }
            return first == nil && !out.isEmpty ? out : nil
        }
        let places = timed(own), isMixed = !within.isEmpty && places.contains { place in !within.contains { all.all[$0].contains(place) } }
        let readings = within.isEmpty ? [false] : inside.map { [$0] } ?? (isMixed ? [true, false] : [false, true])
        var found: Plan?
        func whole(_ actual: Int, _ unit: Int, _ keeps: Bool, _ places: [Int]) -> Plan? {
            pieces(places, keeps, Double(actual) * 1920 / Double(unit)).map { Plan(group: Group(actual: actual, normal: 0, unit: unit), pieces: $0, keeps: keeps) }
        }
        if let actual {
            // One group before several; from a single note on shorter ones than it has count last.
            let shortest = places.map { events[$0].length.type }.max() ?? 8
            for keeps in readings {
                let units = units(places, keeps).filter { !single || $0 <= shortest }
                for isOne in [true, false] { for unit in units where found == nil { found = whole(actual, unit, keeps, places).flatMap { !isOne || $0.pieces.count == 1 ? $0 : nil } } }
            }
            // From one note on, or from the beginning of its group: as many after it as are needed.
            if found == nil, single {
                let ends = events.indices.first { $0 > own.upperBound && (events[$0].gap != nil || events[$0].length.type == 0) } ?? events.count, type = events[own.lowerBound].length.type
                for unit in [type, 2 * type, 4 * type] where found == nil && unit <= 128 {
                    for last in own.lowerBound..<ends where found == nil && !events[last].isGrace { if let own = whole(actual, unit, false, timed(own.lowerBound...last)), own.pieces.count == 1 { found = own } }
                }
            }
            // It lacks some, or has some too many.
            if found == nil {
                let keeps = readings[0], unit = units(places, keeps)[0], size = Double(actual) * 1920 / Double(unit)
                var last = places.count
                while last > 0, pieces(Array(places[..<last]), keeps, size) == nil { last -= 1 }
                found = last > 0 ? Plan(group: Group(actual: actual, normal: 0, unit: unit), pieces: pieces(Array(places[..<last]), keeps, size)!, left: places.count - last, keeps: keeps)
                    : Plan(group: Group(actual: actual, normal: 0, unit: unit), pieces: [own], isWhole: false, has: Int((places.reduce(0) { $0 + time($1, keeps) } * Double(unit) / 1920).rounded(.down)), keeps: keeps)
            }
        } else {
            for keeps in readings {
                let sum = places.reduce(0) { $0 + time($1, keeps) }
                for unit in units(places, keeps) where found == nil {
                    let count = sum * Double(unit) / 1920
                    if abs(count - count.rounded()) < 0.001, count > 1.5 { found = whole(Int(count.rounded()), unit, keeps, places) }
                }
            }
        }
        guard var plan = found else { return nil }

        // In whose time.
        let time = self.time(at: row.bar), wanted = plan.group.actual, unit = 1920 / Double(plan.group.unit), usual = Self.usual(wanted, compound: time.unit >= 8 && time.beats % 3 == 0 && plan.group.unit >= time.unit)
        let isPart = !around.isEmpty, inner = around.max { all.depths[$0] < all.depths[$1] }
        func ratio(_ group: Int) -> Double { let own = events[all.all[group].lowerBound].length.groups[all.depths[group]]; return Double(own.normal) / Double(own.actual) }
        // A part of a group that would have its number itself is the group in parts; any other one stands inside of it.
        let isInside = isPart && (inside ?? (within.contains { all.all[$0] == own } || abs(ratio(inner!) - Double(normal ?? usual) / Double(wanted)) > 0.001))
        plan.around = isInside ? around.sorted { all.depths[$0] < all.depths[$1] } : isPart && inside == nil ? around.filter { $0 != inner }.sorted { all.depths[$0] < all.depths[$1] } : []
        let scale = plan.around.reduce(1.0) { $0 * ratio($1) }, mine = plan.pieces.reduce(0.0) { $0 + timed($1).reduce(0) { $0 + events[$1].length.ticks } } / scale
        let now = mine / unit / Double(plan.pieces.count)
        func fits(_ count: Double) -> Int? { abs(count - count.rounded()) < 0.01 && Int(count.rounded()) != wanted && 3 * count > Double(wanted) && count < 2 * Double(wanted) ? Int(count.rounded()) : nil }
        if let normal { plan.group.normal = normal } else if isInside || !plan.isWhole { plan.group.normal = plan.isWhole ? fits(now) ?? usual : usual } else {
            // What is too much or too little in the bar shows it, unless other notes in it need their group, too.
            let ends = bars[row.bar].voices.filter { $0.staff == bars[row.bar].voices[row.voice].staff }.map { Self.starts($0.events, bar: ticks(of: row.bar)).last! }, end = Self.starts(events, bar: ticks(of: row.bar)).last!
            var over = Double(end - ticks(of: row.bar)) / unit
            if over < 0, end < ends.max()! { over = 0 }
            let after = over + Double(plan.pieces.count) * (Double(usual) - now), isAlone = timed(events.startIndex...events.count - 1).allSatisfy(own.contains)
            plan.group.normal = abs(after) < 0.01 || !isAlone && over * after > 0 && abs(after) < abs(over) ? usual : fits(now - over / Double(plan.pieces.count)) ?? fits(now) ?? usual
        }
        return plan
    }

    private mutating func make(_ plan: Plan, in row: Row) {
        let old = bars[row.bar].voices[row.voice].events, all = Tuplets(old), own = plan.pieces[0].lowerBound...plan.pieces.last!.upperBound
        /// With the notes that it counts: where one stands inside another, the number of each has to say it.
        func named(_ group: Group, _ range: ClosedRange<Int>) -> Group { group.unit > 0 ? group : Group(actual: group.actual, normal: group.normal, unit: Self.shortest(old, range)) }
        for (group, range) in all.all.enumerated() where range.overlaps(own) && !plan.around.contains(group) && !(own.contains(range.lowerBound) && own.contains(range.upperBound)) {
            // What is left of one that loses notes has the number of those.
            let depth = all.depths[group]
            for rest in [range.lowerBound < own.lowerBound ? range.lowerBound...own.lowerBound - 1 : nil, range.upperBound > own.upperBound ? own.upperBound + 1...range.upperBound : nil].compactMap({ $0 }) {
                let was = named(old[range.lowerBound].length.groups[depth], range), count = rest.filter { !old[$0].isGrace }.reduce(0) { $0 + old[$1].length.ticks(in: depth) } * Double(was.unit) / 1920
                let new = Int(count.rounded())
                if abs(count - count.rounded()) < 0.001, new > 1, new * was.normal % was.actual == 0 { change(row, rest) { $0[depth] = Group(actual: new, normal: new * was.normal / was.actual, unit: $0.count > 1 ? was.unit : $0[depth].unit) } }
            }
        }
        /// `isNamed`: with the notes that it counts also where it stands alone.
        func write(_ isNamed: Bool) {
            for piece in plan.pieces {
                for place in piece where !old[place].isGrace {
                    let groups = old[place].length.groups
                    let inner = plan.keeps ? all.all.indices.filter { all.all[$0].contains(place) && own.contains(all.all[$0].lowerBound) && own.contains(all.all[$0].upperBound) }.sorted { all.depths[$0] < all.depths[$1] } : []
                    var new = plan.around.map { named(groups[all.depths[$0]], all.all[$0]) } + [plan.group] + inner.map { named(groups[all.depths[$0]], all.all[$0]) }
                    if new.count == 1, !isNamed { new[0].unit = 0 }
                    bars[row.bar].voices[row.voice].events[place].length.groups = new
                }
            }
            // The other notes of the group around it say the same.
            for group in plan.around { change(row, all.all[group]) { if $0.count > all.depths[group] { $0[all.depths[group]] = named($0[all.depths[group]], all.all[group]) } } }
        }
        write(false)
        let new = Tuplets(bars[row.bar].voices[row.voice].events)
        if plan.isWhole, !plan.pieces.allSatisfy({ piece in new.all.indices.contains { new.all[$0] == piece && new.depths[$0] == plan.around.count } }) { write(true) }
        // One beam for each, where it does not lie under that of the group around it.
        if plan.around.isEmpty {
            for piece in plan.pieces {
                var last: Int?
                for place in piece where !old[place].isGrace {
                    let was = old[place].beam, isJoined = last.map { [$0, place].allSatisfy { old[$0].length.type >= 8 && !old[$0].pitches.isEmpty } }
                    bars[row.bar].voices[row.voice].events[place].beam = isJoined.map { $0 ? true : nil } ?? (was == true ? nil : was)
                    last = place
                }
            }
        }
        bars[row.bar].isRepaired = false
    }
}
