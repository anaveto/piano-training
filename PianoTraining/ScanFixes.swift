import CoreGraphics
import Foundation

/// What the app corrected in a reading, and where it is not sure: with every change of the bars it stays beside its notes.
struct ScanFixes: Equatable {
    struct Item: Identifiable, Equatable {
        var change: ScanRepair.Change
        /// It stands in the sheet now. A doubt is made only by the user.
        var isMade: Bool, isDoubt: Bool
        var id: Int
        /// Its octave line, by the bar, counted from its first one: where it was drawn, and what was in its place.
        struct Line: Equatable { var from: Int, to: Int, was: [Sheet.Octaves] }
        var lines: [Int: Line] = [:]
        fileprivate func moved(_ bar: (Int) -> Int?) -> Item? {
            guard let change = change.moved(down: 0, bar) else { return nil }
            var own = self
            (own.change, own.lines) = (change, Dictionary(lines.compactMap { place, line in bar(self.change.bars.lowerBound + place).map { ($0 - change.bars.lowerBound, line) } }) { $1 })
            return own
        }
        /// With the numbers that its bars have now, as printed editions count them.
        func words(in sheet: Sheet) -> String {
            guard change.bars.upperBound < sheet.bars.count, let place = change.words.range(of: #"bars? \d+( to \d+)?"#, options: .regularExpression) else { return change.words }
            // "Bass clef from bar 3 on".
            let isOn = change.words[place.upperBound...].hasPrefix(" on")
            return change.words.replacingCharacters(in: place, with: sheet.name(change.bars.lowerBound..<(isOn ? change.bars.lowerBound : change.bars.upperBound) + 1))
        }
    }
    var items: [Item] = []

    init() {}
    /// The changes are made in the sheet, one after the other.
    init(_ changes: [ScanRepair.Change], _ doubts: [ScanRepair.Change], in sheet: inout Sheet) {
        items = (changes.map { ($0, false) } + doubts.map { ($0, true) }).enumerated().map { Item(change: $0.element.0, isMade: false, isDoubt: $0.element.1, id: $0.offset) }
        set(true, in: &sheet)
    }

    /// What a later version read otherwise in a piece that was saved, and what of it the user has not decided after a look at it.
    init(_ changes: [ScanKept.Change], in sheet: Sheet) {
        let all = sheet.unslurred
        items = changes.enumerated().compactMap { id, own in
            // A draft that comes back after the system ended the app may have it the other way already.
            func stands(_ bars: [Sheet.Bar]) -> Bool { all.dropFirst(own.bar).prefix(bars.count).elementsEqual(bars) }
            var own = own
            if !stands(own.isMade ? own.swap.now : own.swap.was), stands(own.isMade ? own.swap.was : own.swap.now) { own.isMade.toggle() }
            guard own.bar + (own.isMade ? own.swap.now : own.swap.was).count <= all.count else { return nil }
            let bars = own.bar...own.bar + (own.isMade ? own.swap.now : own.swap.was).count - 1, (text, staff) = own.swap.words, name = "bar\(bars.count == 1 ? "" : "s") \(bars.lowerBound + 1)\(bars.count == 1 ? "" : " to \(bars.upperBound + 1)")"
            return Item(change: .init(id: id, kind: .later, bars: bars, staff: staff, text: own.isOffer ? "The app now reads \(name) otherwise: \(text). Yours stays unless you correct it." : "Read better in \(name): \(text).", notes: [], swap: own.swap), isMade: own.isMade, isDoubt: own.isOffer, id: id)
        }
    }
    func open(of changes: [ScanKept.Change]) -> [ScanKept.Change] {
        items.compactMap { item in
            guard item.change.kind == .later, changes.indices.contains(item.change.id), changes[item.change.id].isMade == item.isMade, let swap = item.change.swap else { return nil }
            return .init(bar: item.change.bars.lowerBound, swap: swap, isMade: item.isMade, isOffer: item.isDoubt)
        }
    }

    /// Those of the next page, whose bars come after so many, and which stands so much further down in the picture.
    mutating func add(_ other: ScanFixes, bars: Int, down: CGFloat) {
        let first = items.count
        items += other.items.map { var own = $0; own.id += first; own.change = own.change.moved(down: down) { $0 + bars }!; return own }
    }

    /// Those that come after the others, made in the sheet.
    mutating func add(_ changes: [ScanRepair.Change], to sheet: inout Sheet) {
        for change in changes {
            items.append(Item(change: change, isMade: false, isDoubt: false, id: change.id))
            toggle(items.count - 1, in: &sheet)
        }
    }

    /// Places where the user decides.
    mutating func add(doubts: [ScanRepair.Change]) { items += doubts.map { Item(change: $0, isMade: false, isDoubt: true, id: $0.id) } }

    /// After bars have come or gone; what belonged to a bar that is gone goes with it.
    mutating func follow(from old: Sheet, to new: Sheet) {
        guard !items.isEmpty, old.bars.count != new.bars.count else { return }
        let places = Work.places(from: old.unslurred, to: new.unslurred)
        items = items.compactMap { $0.moved { places[$0] } }
    }

    /// All that the app is sure of, in the sheet or out of it: the switch.
    mutating func set(_ isOn: Bool, in sheet: inout Sheet) {
        for index in isOn ? Array(items.indices) : items.indices.reversed() where !items[index].isDoubt && items[index].isMade != isOn { toggle(index, in: &sheet) }
    }

    /// The user has looked at it, and it is right as it stands.
    mutating func leave(_ index: Int) { items.remove(at: index) }

    /// One of them by itself.
    mutating func toggle(_ index: Int, in sheet: inout Sheet) {
        sheet.apply(items[index].change, isMade: !items[index].isMade, lines: &items[index].lines)
        items[index].isMade.toggle()
        guard let swap = items[index].change.swap, swap.was.count != swap.now.count else { return }
        // Bars came or went with it.
        let first = items[index].change.bars.lowerBound, count = items[index].isMade ? swap.now.count : swap.was.count, more = count - items[index].change.bars.count
        items = items.enumerated().map { place, item in
            guard place == index else { return item.moved { $0 > first ? $0 + more : $0 } ?? item }
            var item = item
            item.change = item.change.with(first...first + count - 1)
            return item
        }
    }
}

extension ScanRepair.Change {
    /// The same for bars with other numbers; nothing where one of them is gone.
    fileprivate func moved(down: CGFloat, _ bar: (Int) -> Int?) -> ScanRepair.Change? {
        guard let first = bar(bars.lowerBound), let last = bar(bars.upperBound), first <= last else { return nil }
        let notes = notes.compactMap { note in bar(note.bar).map { Note(bar: $0, voice: note.voice, spot: CGPoint(x: note.spot.x, y: note.spot.y + down), rank: note.rank, steps: note.steps, was: note.was, now: note.now) } }
        return ScanRepair.Change(id: id, kind: kind, bars: first...last, staff: staff, text: text, notes: notes, clef: clef, mark: mark, swap: swap?.moved(bar))
    }
    fileprivate func with(_ bars: ClosedRange<Int>) -> ScanRepair.Change { ScanRepair.Change(id: id, kind: kind, bars: bars, staff: staff, text: text, notes: notes, clef: clef, mark: mark, swap: swap) }
}

extension Sheet {
    /// A change of the app, made or taken back. The line of an octave goes along with its notes: `lines` holds what it took the place of.
    /// The notes of a chord keep their order until the user confirms: a change knows them by it.
    fileprivate mutating func apply(_ change: ScanRepair.Change, isMade: Bool, lines: inout [Int: ScanFixes.Item.Line]) {
        var out = isMade ? change.made(in: self) : change.undone(in: self)
        if change.kind == .octaveLine, let steps = change.notes.first?.steps {
            if isMade { lines = [:] }
            for bar in change.bars where bars.indices.contains(bar) {
                let whole = ticks(of: bar), place = bar - change.bars.lowerBound
                // Its notes may be gone.
                if let line = lines[place] {
                    out.draw(0, staff: change.staff, in: bar, from: line.from, to: line.to)
                    for own in line.was { out.draw(own.up, staff: own.staff, in: bar, from: own.from, to: own.to ?? whole) }
                    continue
                }
                let times = change.notes.filter { $0.bar == bar }.compactMap { note -> (Int, Int)? in
                    guard bars[bar].voices.indices.contains(note.voice), let event = bars[bar].voices[note.voice].events.firstIndex(where: { $0.spot == note.spot }) else { return nil }
                    let starts = Self.starts(bars[bar].voices[note.voice].events, bar: whole)
                    return (starts[event], starts[event + 1])
                }
                guard !times.isEmpty || bar > change.bars.lowerBound && bar < change.bars.upperBound else { continue }
                let from = min(whole - 1, bar > change.bars.lowerBound ? 0 : times.map(\.0).min()!), to = max(from + 1, bar < change.bars.upperBound ? whole : min(whole, times.map(\.1).max()!))
                let was = out.draw(isMade ? up(bar, change.staff, from) + steps / 7 : 0, staff: change.staff, in: bar, from: from, to: to)
                if isMade { lines[place] = .init(from: from, to: to, was: was) }
            }
        }
        // Bars that were taken over whole stand as they were, to the order of their signs.
        if change.swap?.arcs == nil { for bar in change.bars where out.bars.indices.contains(bar) { out.bars[bar].sortSigns() } }
        self = out
    }

    /// The notes of each chord from the lowest up.
    mutating func sortChords() {
        for bar in bars.indices { for voice in bars[bar].voices.indices { for event in bars[bar].voices[voice].events.indices where bars[bar].voices[voice].events[event].pitches.count > 1 { bars[bar].voices[voice].events[event].pitches.sort { $0.key < $1.key } } } }
    }
}
