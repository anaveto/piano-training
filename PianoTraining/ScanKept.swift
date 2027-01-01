import Foundation

/// What was read of the pages of a piece, kept beside it: what the reader wrote, and what the app made of that before the user changed anything. A later version of the app corrects
/// the same reading again and knows by it which bars are the user's, as a merge of three files does by the last state that two of them had in common.
struct ScanKept: Codable {
    /// The number of the app's corrections, of what Sheet(file:), ScanRepair.corrected and KnownPiece.look make of a page: one more whenever they make something else of the same page.
    static let now = 2
    /// A page of the picture. `text`: what the reader wrote; nothing where it found no notes. `number`: which of the pages of its file, where it is from one.
    struct Page: Codable, Equatable { var text: String?; var height: Double; var number: Int? = nil }
    /// What a later version corrected, or only offers since the bars are the user's; `bar`: the first of them in the piece.
    struct Change: Codable, Equatable { var bar: Int, swap: ScanRepair.Change.Swap, isMade: Bool, isOffer: Bool }

    var number = ScanKept.now
    var pages: [Page] = []
    /// Of some bars of a page: which of those that were read.
    var few: Range<Int>?
    /// The app's own corrections were switched off when it was read: a later reading is compared without them.
    var isPlain: Bool?
    /// As the user saw them first, each by itself (`Sheet.alike`); nothing where nobody knows it any more.
    var bars: [Sheet.Bar]?
    /// What the same corrections make of the picture as it is kept: packed as a photo it may show a small sign otherwise than on the day of the reading.
    var again: [Sheet.Bar]?
    /// Until the user has decided.
    var changes: [Change]?

    init(pages: [Page]) { self.pages = pages }

    /// Of a piece from before its reading was kept: what the log still has of its pages, one after the other, which stand in a picture of this height. Where each begins there, its notes say.
    init?(texts: [String], of piece: Sheet, height: Double) {
        let own = piece.bars.flatMap(\.spots), columns = Dictionary(grouping: own) { Int($0.x.rounded()) }
        var tops: [Double] = []
        for text in texts {
            let spots = (try? Sheet(file: Data(text.utf8)))?.bars.flatMap(\.spots) ?? []
            let downs = Dictionary(spots.flatMap { spot in (columns[Int(spot.x.rounded())] ?? []).map { (Int(($0.y - spot.y).rounded()), 1) } }, uniquingKeysWith: +)
            // Another photo that had the same number has its notes elsewhere.
            guard let top = downs.max(by: { ($0.value, -$0.key) < ($1.value, -$1.key) }), 3 * top.value > spots.count, Double(top.key) >= tops.last ?? 0, Double(top.key) < height else { return nil }
            tops.append(tops.isEmpty ? 0 : Double(top.key))
        }
        guard !tops.isEmpty else { return nil }
        pages = zip(texts, zip(tops, tops.dropFirst() + [height])).map { Page(text: $0, height: $1.1 - $1.0) }
        // Versions before this one read some bars of the same text otherwise: what the user saw first is not known.
        number = 0
    }

    init?(packed: Data) {
        do { self = try JSONDecoder().decode(ScanKept.self, from: (packed as NSData).decompressed(using: .lzma) as Data) } catch {
            log.error("the kept reading of a piece not read: \(error, privacy: .public)")
            return nil
        }
    }
    func packed() throws -> Data { try (JSONEncoder().encode(self) as NSData).compressed(using: .lzma) as Data }
}

// MARK: - A newer reading of the same pages

extension ScanKept {
    /// Brings a newer reading of the same pages into the piece as it is now. Bars that are still as they were read first become as they are read now; where the user changed anything the
    /// piece stays, and the newer reading is only offered. `corrects`: the user's switch; without it all is only offered.
    mutating func take(_ read: Sheet, into mine: Sheet, corrects: Bool = true) -> Sheet {
        var new = read.confirmed
        for bar in new.bars.indices { new.bars[bar].joinSigns() }
        let fresh = new.alike, own = mine.alike, base = bars ?? own, before = bars == nil ? nil : again ?? base
        let at = Self.places(of: base, in: own), to = Self.places(of: base, in: fresh)
        // Pages that show other notes say nothing about this piece.
        guard 2 * to.count(where: { $0 != nil }) > base.count else {
            log.notice("a newer reading has too little in common with the piece, \(to.count { $0 != nil }) of \(base.count) bars")
            return mine
        }
        var anchors: [(old: Int, new: Int)] = [], home: [Int: Int] = [:]
        for (old, new) in to.enumerated() { if let new, new > anchors.last?.new ?? -1 { anchors.append((old, new)) } }
        for (old, place) in at.enumerated() { if let place { home[place] = old } }
        let users = Set(own.indices.filter { bar in home[bar].map { own[bar] != base[$0] } ?? true }), arcs = (mine: mine.arcs, new: new.arcs), plain = (mine: mine.unslurred, new: new.unslurred)
        var bars: [Sheet.Bar] = [], again: [Sheet.Bar] = [], found: [Change] = []
        for (index, anchor) in anchors.enumerated() {
            // With the bars that only one of the two readings has. Where the first reading is not known, nobody knows who took them out.
            var olds = anchor.old..<anchor.old + 1, news = anchor.new..<anchor.new + 1
            if before != nil {
                olds = (index == 0 ? 0 : anchor.old)..<(index + 1 < anchors.count ? anchors[index + 1].old : base.count)
                news = (index == 0 ? 0 : anchor.new)..<(index + 1 < anchors.count ? anchors[index + 1].new : fresh.count)
            }
            again += fresh[news]
            guard before.map({ Array($0[olds]) != Array(fresh[news]) }) ?? true, Array(base[olds]) != Array(fresh[news]) else { bars += base[olds]; continue }
            bars += fresh[news]
            // Bars that the user took out stay out.
            let here = olds.compactMap { at[$0] }
            guard here.count == olds.count, zip(here, here.dropFirst()).allSatisfy({ $1 == $0 + 1 }), let first = here.first else { continue }
            let isUsers = before == nil || here.contains(where: users.contains), more = news.count - here.count, was = Array(plain.mine[first..<first + here.count])
            if isUsers, Array(own[first..<first + here.count]) == Array(fresh[news]) { continue }
            var now = Array(plain.new[news]), isAsRead = true
            if isUsers, before != nil, here.count == 1, news.count == 1 {
                let (old, new) = (base[olds.lowerBound].unslurred, now[0])
                now = [.merged(old, was[0], new)]
                // Where both changed the same notes and nothing else is new, the reading takes their place if the user wants it.
                if now == was { now = [.merged(old, new, was[0])] }
                isAsRead = own[first].ends == base[olds.lowerBound].ends
            }
            // A slur that begins or ends in another bar of the user stays as it is.
            func isFar(_ bar: Int) -> Bool { !here.contains(bar) && before != nil && users.contains(bar) }
            let old = arcs.mine.filter { arc in here.contains(where: arc.touches) }
            var there = old.filter { !isAsRead || isFar($0.from.bar) || isFar($0.to.bar) }
            if isAsRead {
                there += arcs.new.filter { arc in news.contains(where: arc.touches) }.compactMap { arc in
                    arc.moved { bar in
                        if news.contains(bar) { return first + bar - news.lowerBound }
                        return to.firstIndex(of: bar).flatMap { at[$0] }.flatMap { isFar($0) ? nil : $0 > first ? $0 + more : $0 }
                    }
                }
            }
            let slurs = Set(there).symmetricDifference(old)
            // A slur alone is told where it begins.
            if now == was, slurs.allSatisfy({ !isUsers && !here.contains($0.from.bar) }) { continue }
            // Several bars that come or go are looked at first.
            found.append(Change(bar: first, swap: .init(was: was, now: now, arcs: .init(was: old, now: there)), isMade: false, isOffer: isUsers || !corrects || abs(more) > 1))
        }
        found.sort { $0.bar < $1.bar }
        // What an earlier correction left open and this one does not touch stays open.
        var left = (changes ?? []).filter { old in !found.contains { $0.bar == old.bar } }, out = mine, kept = users.sorted()
        for index in found.indices {
            let own = found[index], more = own.swap.now.count - own.swap.was.count, made = out.with(own.swap, at: own.bar)
            if own.isOffer { continue }
            func place(_ bar: Int) -> Int { bar > own.bar ? bar + more : bar }
            // A bar that does not add up here as it is read now is looked at first. A metre that is read otherwise makes no bar of the user too short or too long.
            if (own.bar..<own.bar + own.swap.now.count).contains(where: { made.excess($0) != 0 }) || kept.contains(where: { made.ticks(of: place($0)) != out.ticks(of: $0) }) { found[index].isOffer = true; continue }
            if let old = changes?.first(where: { $0.bar == own.bar && $0.isMade && $0.swap.now.count == own.swap.was.count }) {
                found[index].swap.was = old.swap.was
                found[index].swap.arcs?.was = old.swap.arcs?.was ?? []
            }
            (out, found[index].isMade) = (made, true)
            guard more != 0 else { continue }
            kept = kept.map(place)
            left = left.compactMap { $0.moved(place) }
            for other in found.indices where other != index { if let moved = found[other].moved(place) { found[other] = moved } }
        }
        func names(_ isMade: Bool) -> String { let own = found.filter { $0.isMade == isMade }; return own.isEmpty ? "none" : own.map { out.name($0.bar..<$0.bar + 1) }.joined(separator: ", ") }
        log.notice("read again by corrections \(Self.now), \(self.bars == nil ? "the first reading is not known" : "before by \(number)"): corrected \(names(true)); offered \(names(false)); \(users.count) bars are the user's")
        found = (found + left).sorted { $0.bar < $1.bar }
        (number, self.bars, self.again, changes) = (Self.now, bars, again, found.isEmpty ? nil : found)
        return out
    }

    /// For each bar the one of `other` whose notes stand at the same places of the picture, nothing where there is none: so a bar is found again wherever the user moved it, and of two copies the
    /// one that is as it was. Rests alone may have no place: they follow the bar before.
    static func places(of own: [Sheet.Bar], in other: [Sheet.Bar]) -> [Int?] {
        // A second look of the reader puts a note some points beside the first.
        let near = 12.0
        func cell(_ spot: CGPoint) -> SIMD2<Int> { SIMD2(Int((spot.x / near).rounded(.down)), Int((spot.y / near).rounded(.down))) }
        var cells: [SIMD2<Int>: [(bar: Int, spot: CGPoint)]] = [:]
        for (bar, one) in other.enumerated() { for spot in one.spots { cells[cell(spot), default: []].append((bar, spot)) } }
        var found: [(own: Int, other: Int, notes: Int, isSame: Bool)] = []
        for (bar, one) in own.enumerated() {
            var notes: [Int: Int] = [:]
            for spot in one.spots {
                let here = cell(spot)
                let all = (-1...1).flatMap { x in (-1...1).flatMap { y in cells[here &+ SIMD2(x, y)] ?? [] } }.filter { hypot($0.spot.x - spot.x, $0.spot.y - spot.y) <= near }
                for bar in Set(all.map(\.bar)) { notes[bar, default: 0] += 1 }
            }
            found += notes.map { (bar, $0.key, $0.value, one == other[$0.key]) }
        }
        found.sort { ($0.isSame ? 1 : 0, $0.notes, -abs($0.own - $0.other), -$0.other) > ($1.isSame ? 1 : 0, $1.notes, -abs($1.own - $1.other), -$1.other) }
        var out = [Int?](repeating: nil, count: own.count), taken: Set<Int> = []
        for one in found where out[one.own] == nil && !taken.contains(one.other) { out[one.own] = one.other; taken.insert(one.other) }
        for bar in own.indices where out[bar] == nil && own[bar].spots.isEmpty {
            guard let next = bar == 0 ? 0 : out[bar - 1].map({ $0 + 1 }), other.indices.contains(next), !taken.contains(next), other[next].spots.isEmpty else { continue }
            out[bar] = next
            taken.insert(next)
        }
        return out
    }
}

extension ScanKept.Change {
    /// After bars have come or gone; nothing where its own is gone.
    func moved(_ place: (Int) -> Int?) -> ScanKept.Change? {
        place(bar).map { new in var own = self; (own.bar, own.swap) = (new, swap.moved(place)); return own }
    }
}

extension ScanRepair.Change.Swap {
    func moved(_ place: (Int) -> Int?) -> Self {
        var own = self
        own.arcs = arcs.map { .init(was: $0.was.compactMap { $0.moved(place) }, now: $0.now.compactMap { $0.moved(place) }) }
        return own
    }
}

// MARK: - A bar by itself

/// A slur by the time of its two ends: so it finds them again after other notes came into its bars.
struct Arc: Codable, Hashable {
    struct End: Codable, Hashable { var bar: Int, staff: Int, lane: Int, event: Int, tick: Int }
    var from: End, to: End
    func touches(_ bar: Int) -> Bool { from.bar == bar || to.bar == bar }
    func moved(_ place: (Int) -> Int?) -> Arc? {
        guard let first = place(from.bar), let last = place(to.bar) else { return nil }
        var own = self
        (own.from.bar, own.to.bar) = (first, last)
        return own
    }
}

extension Sheet {
    var arcs: [Arc] {
        func end(_ place: Place) -> Arc.End {
            let lane = lane(place.bar, place.voice)
            return Arc.End(bar: place.bar, staff: lane.staff, lane: lane.number, event: place.event, tick: Self.starts(bars[place.bar].voices[place.voice].events, bar: ticks(of: place.bar))[place.event])
        }
        return slurs.map { Arc(from: end($0.from), to: end($0.to)) }
    }

    private func place(of end: Arc.End) -> Place? {
        guard bars.indices.contains(end.bar), let voice = bars[end.bar].voices.indices.first(where: { lane(end.bar, $0) == (end.staff, end.lane) }) else { return nil }
        let events = bars[end.bar].voices[voice].events, starts = Self.starts(events, bar: ticks(of: end.bar))
        return events.indices.filter { !events[$0].pitches.isEmpty }.min { (abs(starts[$0] - end.tick), abs($0 - end.event)) < (abs(starts[$1] - end.tick), abs($1 - end.event)) }.map { Place(bar: end.bar, voice: voice, event: $0) }
    }

    /// With these bars and their slurs in place of the others, or taken back.
    func with(_ swap: ScanRepair.Change.Swap, at bar: Int, back: Bool = false) -> Sheet {
        let (old, new) = back ? (swap.now, swap.was) : (swap.was, swap.now), more = new.count - old.count
        guard bar + old.count <= bars.count else { return self }
        let here = bar..<bar + old.count, others = arcs.filter { !here.contains($0.from.bar) && !here.contains($0.to.bar) }.compactMap { $0.moved { $0 < bar ? $0 : $0 + more } }
        var out = self
        out.bars.replaceSubrange(here, with: new)
        out.set(slurs: (others + ((back ? swap.arcs?.was : swap.arcs?.now) ?? [])).compactMap { arc in out.place(of: arc.from).flatMap { from in out.place(of: arc.to).map { Slur(from: from, to: $0) } } })
        return out
    }

    /// As it is saved: the marks of the reading are gone, and bars at the end that nothing was written into.
    var confirmed: Sheet {
        var out = self
        while out.bars.count > 1, out.bars.last!.isBare { out.bars.removeLast() }
        for bar in out.bars.indices { (out.bars[bar].isRepaired, out.bars[bar].repair) = (false, nil) }
        out.sortChords()
        return out.fitted
    }

    /// Each bar by itself, to be compared with another state of the sheet: a slur is only an end in it, as every change of one slur gives all of them new numbers.
    var alike: [Bar] {
        var own = self
        own.set(slurs: own.slurs)
        return own.bars.map { bar in
            var bar = bar
            bar.joinSigns()
            bar.sortSigns()
            for voice in bar.voices.indices { for event in bar.voices[voice].events.indices {
                bar.voices[voice].events[event].slurs = bar.voices[voice].events[event].slurs.map { ends in ends.map { SlurEnd(id: 0, begins: $0.begins) }.sorted { !$0.begins && $1.begins } }
            } }
            return bar
        }
    }
}

extension Sheet.Bar {
    /// The ends of slurs in it.
    fileprivate var ends: [[[Sheet.SlurEnd]?]] { voices.map { $0.events.map(\.slurs) } }

    /// What the user changed and what the newer reading changed in one bar: note by note where both have as many as the first reading, else hand by hand. Where both changed the same, the user's stays.
    static func merged(_ base: Self, _ mine: Self, _ new: Self) -> Self {
        func one<Part: Equatable>(_ part: (Self) -> Part) -> Part { part(mine) == part(base) ? part(new) : part(mine) }
        func all<Part: Equatable>(_ part: (Self) -> [Part]) -> [Part] { part(mine).filter { !part(base).contains($0) || part(new).contains($0) } + part(new).filter { !part(base).contains($0) && !part(mine).contains($0) } }
        var out = mine
        out.voices = (0...1).flatMap { staff -> [Sheet.Voice] in
            let parts = [base, mine, new].map { bar in bar.voices.filter { $0.staff == staff } }
            guard parts[1] != parts[0] else { return parts[2] }
            guard Set(parts.map { $0.map(\.events.count) }).count == 1 else { return parts[1] }
            return parts[1].indices.map { voice in
                Sheet.Voice(staff: staff, events: parts[1][voice].events.indices.map { event in parts[1][voice].events[event] == parts[0][voice].events[event] ? parts[2][voice].events[event] : parts[1][voice].events[event] })
            }
        }
        (out.clefs, out.time, out.sharps, out.ticks) = (all(\.clefs), one(\.time), one(\.sharps), one(\.ticks))
        (out.opens, out.closes, out.ending, out.edge, out.swing, out.isFirst) = (one(\.opens), one(\.closes), one(\.ending), one(\.edge), one(\.swing), one(\.isFirst))
        (out.signs, out.octaves) = (all { $0.signs ?? [] }, all { $0.octaves ?? [] })
        out.sortSigns()
        return out
    }
}

extension ScanRepair.Change.Swap {
    /// What differs, in the words of the app, and in which hand; 2 for both.
    var words: (text: String, staff: Int) {
        func parts(_ part: (Sheet.Bar) -> [String]) -> Bool { was.flatMap(part) != now.flatMap(part) }
        func events(_ part: @escaping (Sheet.Event) -> String) -> (Sheet.Bar) -> [String] { { bar in bar.voices.flatMap { voice in ["\(voice.staff)"] + voice.events.map(part) } } }
        func signs(_ isOwn: @escaping (Sheet.Sign) -> Bool) -> (Sheet.Bar) -> [String] { { bar in (bar.signs ?? []).filter(isOwn).map { "\($0.name) \($0.tick) \($0.text ?? "")" } } }
        var out: [String] = []
        if was.count != now.count { out.append("the number of bars") }
        if parts(events { "\($0.pitches.map(\.key))" }) { out.append("notes") }
        if parts(events { "\($0.length) \($0.gap ?? 0) \($0.isGrace)" }) || parts({ ["\($0.ticks ?? 0) \($0.time.map { "\($0.beats)/\($0.unit)" } ?? "")"] }) { out.append("lengths") }
        if parts(events { "\($0.pitches.map(\.isTied))" }) { out.append("ties") }
        if let arcs, Set(arcs.was) != Set(arcs.now) { out.append("slurs") }
        if parts(events { "\($0.pitches.map(\.finger))" }) { out.append("fingers") }
        if parts(signs(\.isLoudness)) { out.append("loudness") }
        if parts(signs { $0.name.hasPrefix("pedal ") }) { out.append("pedal") }
        if parts(signs { !$0.isLoudness && !$0.name.hasPrefix("pedal ") }) { out.append("words") }
        if parts(events { "\($0.marks.sorted())" }) { out.append("signs at notes") }
        if parts({ $0.clefs.map { "\($0)" } + ["\($0.sharps ?? 9)"] }) { out.append("clef or key") }
        if parts({ ($0.octaves ?? []).map { "\($0)" } }) { out.append("octave lines") }
        if parts({ ["\($0.opens ?? false) \($0.closes ?? 0) \($0.ending ?? "") \($0.edge ?? "")"] }) { out.append("bar lines") }
        // Only a place in the picture, a beam or a spelling.
        if out.isEmpty { out.append("how it is written") }
        let hands = (0...1).filter { staff in was.map { $0.voices.filter { $0.staff == staff } } != now.map { $0.voices.filter { $0.staff == staff } } || arcs.map { Set($0.was.filter { $0.from.staff == staff }) != Set($0.now.filter { $0.from.staff == staff }) } == true }
        return (out.count == 1 ? out[0] : out.dropLast().joined(separator: ", ") + " and " + out.last!, hands.count == 1 ? hands[0] : 2)
    }
}

// MARK: - Pieces that were read before

extension Pieces {
    /// What is kept of the reading of a piece. That of a book takes a moment to unpack.
    func reading(_ id: String) async -> ScanKept? {
        guard let data = kept(id, "read") else { return nil }
        return await Task.detached(priority: .userInitiated) { ScanKept(packed: data) }.value
    }

    /// Once for each version of the corrections, after the start and one piece after the other. `found`: the reading of a piece that was saved before it was kept, where the log still has it;
    /// `read`: what the app makes of a kept reading now; `corrects`: the user's switch.
    func correctAgain(corrects: Bool, found: (Work) -> ScanKept?, read: (Work, ScanKept) async throws -> Sheet) async {
        for id in all.filter({ $0.source == .picture && $0.corrected != ScanKept.now }).map(\.id) {
            guard let piece = self[id] else { continue }
            var own = await reading(id)
            if own == nil { own = found(piece) }
            guard let kept = own else { continue }
            // A piece at which the app ended again and again is left alone.
            let key = "corrects \(ScanKept.now) \(id)", tries = UserDefaults.standard.integer(forKey: key)
            guard tries < 3 else { continue }
            UserDefaults.standard.set(tries + 1, forKey: key)
            do {
                let new = try await read(piece, kept)
                // What is open in the editor is not changed under the user's hands.
                while edited == id { try await Clock.wait(5) }
                take(new, kept, of: id, corrects: corrects)
            } catch { log.error("\(id, privacy: .public) not read again: \(error, privacy: .public)") }
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    /// A newer reading of the pages of a piece.
    func take(_ whole: Sheet, _ reading: ScanKept, of id: String, corrects: Bool) {
        guard var piece = self[id] else { return }
        var kept = reading, new = whole
        if kept.bars == nil, piece.isExercise == true {
            // Some bars of a page: those that it has.
            let own = ScanKept.places(of: piece.sheet.alike, in: whole.alike).compactMap(\.self)
            kept.few = own.min().map { $0..<own.max()! + 1 }
        }
        if let few = kept.few, few.upperBound <= whole.bars.count { new = whole.few(few, ScanFixes()).sheet }
        if kept.bars == nil { kept.isPlain = corrects ? nil : true }
        if kept.number == ScanKept.now, kept.again == nil {
            // By the same corrections: what they make of the picture as it is kept.
            kept.again = new.confirmed.alike
            kept.bars = kept.bars ?? kept.again
            log.notice("\(id, privacy: .public): its reading is kept, \(new.bars.count) bars")
        } else {
            let old = piece.sheet, sheet = kept.take(new, into: old, corrects: corrects), made = (kept.changes ?? []).filter(\.isMade)
            moveFingers(of: id, from: old, to: sheet)
            piece.take(sheet, keeping: Set(made.flatMap { $0.bar..<$0.bar + $0.swap.was.count }))
        }
        piece.corrected = ScanKept.now
        keep(kept, of: id)
        save(piece)
    }

    /// The user's own fingerings are kept by bar, time and key: a note that is read otherwise now keeps its finger.
    private func moveFingers(of id: String, from old: Sheet, to new: Sheet) {
        guard old.bars != new.bars, let all = kept(id, "fingers").flatMap({ try? JSONDecoder().decode([String: String].self, from: $0) }), !all.isEmpty else { return }
        var names: [String: String] = [:]
        for (bar, place) in Work.places(from: old.unslurred, to: new.unslurred).enumerated() {
            guard let place, old.bars[bar].voices.map(\.events.count) == new.bars[place].voices.map(\.events.count) else { continue }
            for (was, now) in zip(old.bars[bar].voices, new.bars[place].voices) {
                let starts = (Sheet.starts(was.events, bar: old.ticks(of: bar)), Sheet.starts(now.events, bar: new.ticks(of: place)))
                for event in was.events.indices { for (a, b) in zip(was.events[event].pitches, now.events[event].pitches) { names["\(bar):\(starts.0[event]):\(a.key)"] = "\(place):\(starts.1[event]):\(b.key)" } }
            }
        }
        do { keep(try JSONEncoder().encode(Dictionary(all.map { (names[$0.key] ?? $0.key, $0.value) }) { a, _ in a }), "fingers", of: id) } catch { log.error("fingerings of \(id, privacy: .public) not written: \(error, privacy: .public)") }
    }

    /// The user has seen what a later version corrected, and leaves the rest as it is; or takes all of it back.
    func settle(_ id: String, takesBack: Bool = false) async {
        guard var kept = await reading(id), var piece = self[id], let changes = kept.changes else { return }
        if takesBack {
            var sheet = piece.sheet, fixes = ScanFixes(changes, in: sheet)
            let bars = Set(fixes.items.filter(\.isMade).flatMap { Array($0.change.bars) })
            fixes.set(false, in: &sheet)
            moveFingers(of: id, from: piece.sheet, to: sheet)
            piece.take(sheet, keeping: bars)
        }
        kept.changes = nil
        keep(kept, of: id)
        save(piece)
    }
}

extension Sheet {
    /// "bar 3", "bars 3, 7 to 9 and 12" or "the upbeat and bar 4", by the numbers of the piece; of a great many only how many they are and where.
    func names(_ changes: [ScanKept.Change]) -> String {
        let all = Set(changes.flatMap { $0.bar..<$0.bar + max(1, ($0.isMade ? $0.swap.now : $0.swap.was).count) }).map(number).filter { $0 > 0 }, own = Set(all).sorted()
        let runs = own.reduce(into: [ClosedRange<Int>]()) { if let last = $0.last, last.upperBound + 1 == $1 { $0[$0.count - 1] = last.lowerBound...$1 } else { $0.append($1...$1) } }
        let names = runs.flatMap { $0.count == 2 ? ["\($0.lowerBound)", "\($0.upperBound)"] : [$0.count == 1 ? "\($0.lowerBound)" : "\($0.lowerBound) to \($0.upperBound)"] }
        let upbeat = changes.contains { number($0.bar) == 0 } ? ["the upbeat"] : []
        let bars = names.isEmpty ? [] : names.count > 12 ? ["\(own.count) bars between \(own[0]) and \(own.last!)"] : ["bar\(own.count == 1 ? "" : "s") " + (names.count == 1 ? names[0] : names.dropLast().joined(separator: ", ") + " and " + names.last!)]
        return (upbeat + bars).joined(separator: " and ")
    }

    /// Where a picture of several pages is cut to be read again: beside the pages of equal height that it seems to hold, in the middle between two lines of music.
    func cuts(in size: CGSize) -> [Double] {
        let count = max(1, Int((size.height / max(1, size.width) / 1.4).rounded())), frames = rows(in: size).compactMap(\.frame)
        let between = zip(frames, frames.dropFirst()).filter { $0.minY < $1.minY }.map { ($0.maxY + $1.minY) / 2 }
        let inner = (1..<max(1, count)).map { page in let edge = size.height * Double(page) / Double(count); return between.min { abs($0 - edge) < abs($1 - edge) } ?? edge }
        return ([0] + Set(inner).sorted() + [size.height]).map { $0.rounded() }
    }
}
