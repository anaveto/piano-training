import Foundation

extension Sheet.Event {
    /// In short, for the log: "G4:4." a dotted quarter, "B4+D5:8" a chord, "small" before a small note, "r:2" a rest, "~" tied on, "'3" a finger.
    fileprivate var short: String {
        if let gap { return "(\(gap))" }
        let notes = pitches.map { own in
            Music.letters[own.step % 7] + (own.alter == 0 ? "" : String(repeating: own.alter > 0 ? "#" : "b", count: abs(own.alter))) + "\(own.step / 7)" + (own.isTied ? "~" : "") + (own.finger.map { "'" + $0 } ?? "")
                + (own.sign.map { $0 ? "!" : "?" } ?? "") + (own.isAcross ? "^" : "")
        }
        let time = length.type == 0 ? "bar" : "\(length.type)" + String(repeating: ".", count: length.dots) + length.groups.map { "t\($0.actual)/\($0.normal)" + ($0.bracket.map { $0 ? "[]" : "|" } ?? "") + (["", ">", "<", "<>"][$0.over ?? 0]) }.joined()
        return (isGrace ? "small " : "") + (notes.isEmpty ? "r" : notes.joined(separator: "+")) + ":" + time + (beam.map { $0 ? "-joined" : "-apart" } ?? "") + marks.sorted().map { " " + $0 }.joined()
    }
}

extension Sheet.Bar {
    /// What stands in it besides the notes, each thing in short.
    fileprivate var things: [String] {
        var out = (signs ?? []).map { "\($0.name)\($0.line.map { " as a \($0.rawValue)" } ?? "")\($0.text.map { " “\($0)”" } ?? "") at \($0.tick)" }
        out += (octaves ?? []).map { "\($0.up > 0 ? "8va" : "8vb") x\(abs($0.up)) \($0.staff == 0 ? "right" : "left") \($0.from) to \($0.to.map(String.init) ?? "the end")" }
        out += clefs.map { "clef \($0.sign)\($0.line) \($0.staff == 0 ? "right" : "left") at \($0.tick)" }
        if let time { out.append("metre \(time.beats)/\(time.unit)") }
        if let sharps { out.append("key \(sharps)") }
        if let ticks { out.append("\(ticks) ticks long") }
        if opens == true { out.append("repeat begins") }
        if closes != nil { out.append("repeat ends") }
        if let ending { out.append("ending \(ending)") }
        if let edge { out.append("bar line \(edge)") }
        if let swing { out.append("swing \(swing)") }
        return out
    }
}

extension Sheet {
    /// What stood there and what came, bar by bar and hand by hand, in one line for the log: the best record of what was read wrong, and enough to bring it about again.
    func told(from old: Sheet, most: Int = 4) -> String {
        var out: [String] = []
        if old.title != title || old.composer != composer { out.append("title “\(old.title)” “\(old.composer)” to “\(title)” “\(composer)”") }
        if old.tempo != tempo { out.append("tempo \(old.tempo) to \(tempo)") }
        if old.isMinor != isMinor { out.append(isMinor ? "minor" : "major") }
        // Without the slurs, which are told by their ends: a new one gives the others new numbers.
        let before = old.unslurred, after = unslurred
        // Bars in front and at the end that stayed as they were; between them whole bars may have come or gone.
        let front = zip(before, after).prefix { $0 == $1 }.count, end = zip(before.dropFirst(front).reversed(), after.dropFirst(front).reversed()).prefix { $0 == $1 }.count
        let gone = front..<old.bars.count - end, new = front..<bars.count - end
        if gone.count != new.count {
            out.append(gone.count > new.count ? "\(gone.count - new.count) bars taken out, \(old.name(gone))" : "\(new.count - gone.count) bars put in, \(name(new))")
        } else {
            let changed = new.filter { before[$0] != after[$0] }
            for bar in changed.prefix(most) {
                let a = before[bar], b = after[bar]
                for staff in 0...1 {
                    let left = a.voices.filter { $0.staff == staff }, right = b.voices.filter { $0.staff == staff }
                    guard left.map(\.events) != right.map(\.events) else { continue }
                    let was = left.map { $0.events.map(\.short) }, now = right.map { $0.events.map(\.short) }
                    if was != now { out.append("\(name(bar..<bar + 1)) \(staff == 0 ? "right" : "left"): \(Self.changes(was.joined(separator: ["|"]).map { $0 }, now.joined(separator: ["|"]).map { $0 }))") }
                }
                let was = a.things, now = b.things
                if was != now { out.append("\(name(bar..<bar + 1)): \(was.filter { !now.contains($0) }.map { "- " + $0 }.joined(separator: ", "))\(was.contains { !now.contains($0) } && now.contains { !was.contains($0) } ? ", " : "")\(now.filter { !was.contains($0) }.map { "+ " + $0 }.joined(separator: ", "))") }
            }
            if changed.count > most { out.append("and \(changed.count - most) more bars, to \(name(changed.last!..<changed.last! + 1))") }
        }
        // Slurs by their two ends.
        let was = Set(old.slurs), now = Set(slurs)
        if gone.count == new.count, was != now {
            func say(_ slur: Slur, in sheet: Sheet) -> String { "\(sheet.event(slur.from.spot)?.short ?? "?") \(sheet.name(slur.from.bar..<slur.from.bar + 1)) to \(sheet.event(slur.to.spot)?.short ?? "?") \(sheet.name(slur.to.bar..<slur.to.bar + 1)) \(sheet.bars[slur.from.bar].voices[slur.from.voice].staff == 0 ? "right" : "left")" }
            out += was.subtracting(now).sorted { $0.from < $1.from }.prefix(most).map { "- slur " + say($0, in: old) } + now.subtracting(was).sorted { $0.from < $1.from }.prefix(most).map { "+ slur " + say($0, in: self) }
        }
        return out.isEmpty ? "nothing that can be named" : out.joined(separator: "; ")
    }

    private var unslurred: [Bar] {
        bars.map { bar in
            var own = bar
            for voice in own.voices.indices { for event in own.voices[voice].events.indices {
                own.voices[voice].events[event].slurs = nil
                (own.voices[voice].events[event].slurBegins, own.voices[voice].events[event].slurEnds) = (0, 0)
            } }
            return own
        }
    }

    /// The part of a row that differs, with one before and one after it.
    private static func changes(_ old: [String], _ new: [String]) -> String {
        let front = zip(old, new).prefix { $0 == $1 }.count, end = zip(old.dropFirst(front).reversed(), new.dropFirst(front).reversed()).prefix { $0 == $1 }.count
        func part(_ row: [String]) -> String { let from = max(0, front - 1), to = min(row.count, row.count - end + 1); return (from > 0 ? "… " : "") + row[from..<max(from, to)].joined(separator: " ") + (to < row.count ? " …" : "") }
        return "\(front + 1). of \(old.count): \(part(old)) → \(part(new))"
    }
}
