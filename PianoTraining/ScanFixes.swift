import CoreGraphics
import Foundation

/// What the app corrected in a reading, and where it is not sure: with every change of the bars it stays beside its notes.
struct ScanFixes: Equatable {
    struct Item: Identifiable, Equatable {
        var change: ScanRepair.Change
        /// It stands in the sheet now. A doubt is made only by the user.
        var isMade: Bool, isDoubt: Bool
        var id: Int
        /// With the numbers that its bars have now, as printed editions count them.
        func words(in sheet: Sheet) -> String {
            guard change.bars.upperBound < sheet.bars.count, let place = change.words.range(of: #"(bars? \d+|upbeat)( on,)?( to (bar )?\d+)?"#, options: .regularExpression) else { return change.words }
            let isOn = change.words[place].contains(" on,"), first = sheet.name(change.bars.lowerBound..<change.bars.lowerBound + 1)
            return change.words.replacingCharacters(in: place, with: isOn ? first + " on, to \(sheet.name(change.bars.upperBound..<change.bars.upperBound + 1))" : sheet.name(change.bars.lowerBound..<change.bars.upperBound + 1))
        }
    }
    var items: [Item] = []

    init() {}
    init(_ changes: [ScanRepair.Change], _ doubts: [ScanRepair.Change]) { items = (changes.map { ($0, false) } + doubts.map { ($0, true) }).enumerated().map { Item(change: $0.element.0, isMade: !$0.element.1, isDoubt: $0.element.1, id: $0.offset) } }

    /// Those of the next page, whose bars come after so many, and which stands so much further down in the picture.
    mutating func add(_ other: ScanFixes, bars: Int, down: CGFloat) {
        let first = items.count
        items += other.items.map { var own = $0; own.id += first; own.change = own.change.moved(down: down) { $0 + bars }!; return own }
    }

    /// After bars have come or gone; what belonged to a bar that is gone goes with it.
    mutating func follow(from old: Sheet, to new: Sheet) {
        guard !items.isEmpty, old.bars.count != new.bars.count else { return }
        let places = Work.places(from: old.bars, to: new.bars)
        items = items.compactMap { item in item.change.moved(down: 0) { places[$0] }.map { var own = item; own.change = $0; return own } }
    }

    /// All that the app is sure of, in the sheet or out of it: the switch.
    mutating func set(_ isOn: Bool, in sheet: inout Sheet) {
        for index in isOn ? Array(items.indices) : items.indices.reversed() where !items[index].isDoubt && items[index].isMade != isOn { toggle(index, in: &sheet) }
    }

    /// One of them by itself.
    mutating func toggle(_ index: Int, in sheet: inout Sheet) {
        sheet.apply(items[index].change, isMade: !items[index].isMade)
        items[index].isMade.toggle()
    }
}

extension ScanRepair.Change {
    /// The same for bars with other numbers; nothing where one of them is gone.
    fileprivate func moved(down: CGFloat, _ bar: (Int) -> Int?) -> ScanRepair.Change? {
        guard let first = bar(bars.lowerBound), let last = bar(bars.upperBound), first <= last else { return nil }
        let notes = notes.compactMap { note in bar(note.bar).map { Note(bar: $0, voice: note.voice, spot: CGPoint(x: note.spot.x, y: note.spot.y + down), rank: note.rank, steps: note.steps, was: note.was, now: note.now) } }
        return ScanRepair.Change(id: id, kind: kind, bars: first...last, staff: staff, words: words, notes: notes, clef: clef, mark: mark)
    }
}

extension Sheet {
    /// A change of the app, made or taken back. The line of an octave goes along with its notes, and no clef stands twice.
    mutating func apply(_ change: ScanRepair.Change, isMade: Bool) {
        var out = isMade ? change.made(in: self) : change.undone(in: self)
        if change.kind == .octaveLine, let steps = change.notes.first?.steps {
            for bar in change.bars where bars.indices.contains(bar) {
                let whole = ticks(of: bar), times = change.notes.filter { $0.bar == bar }.compactMap { note -> (Int, Int)? in
                    guard bars[bar].voices.indices.contains(note.voice), let event = bars[bar].voices[note.voice].events.firstIndex(where: { $0.spot == note.spot }) else { return nil }
                    let starts = Self.starts(bars[bar].voices[note.voice].events, bar: whole)
                    return (starts[event], starts[event + 1])
                }
                guard !times.isEmpty || bar > change.bars.lowerBound && bar < change.bars.upperBound else { continue }
                let from = bar > change.bars.lowerBound ? 0 : times.map(\.0).min()!, to = bar < change.bars.upperBound ? whole : min(whole, times.map(\.1).max()!)
                out.draw(up(bar, change.staff, from) + (isMade ? 1 : -1) * steps / 7, staff: change.staff, in: bar, from: from, to: max(to, from + 1))
            }
        }
        for bar in change.bars where out.bars.indices.contains(bar) { out.bars[bar].clefs.sort { ($0.tick, $0.staff) < ($1.tick, $1.staff) } }
        for bar in change.bars where out.bars.indices.contains(bar) { for voice in out.bars[bar].voices.indices { for event in out.bars[bar].voices[voice].events.indices { out.bars[bar].voices[voice].events[event].pitches.sort { $0.key < $1.key } } } }
        self = out
    }
}
