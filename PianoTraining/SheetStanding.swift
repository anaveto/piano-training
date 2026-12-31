import Foundation

/// One thing that stands at the chosen notes or bars, by its name: it can be taken away alone, also one of two slurs.
struct Standing: Identifiable, Equatable {
    enum What: Equatable {
        case slur(Sheet.Slur), tie(Engraving.Spot), mark(String), finger(Engraving.Spot), sign(bar: Int, place: Int), hairpin(bar: Int, place: Int), octaves(bar: Int, place: Int), clef(bar: Int, place: Int)
        case opens(Int), closes(Int), ending(Int), edge(Int)
    }
    let what: What, name: String
    var id: String { "\(what)" }
}

extension Sheet {
    /// All notes of a hand from one to the other, over bar lines; of one voice where both are in it, and of both hands where they are in two.
    func choice(from first: Spot, to last: Spot) -> Pick {
        let bars = min(first.bar, last.bar)..<max(first.bar, last.bar) + 1, ends = chosen(Pick([first, last]), rests: true)
        guard let low = ends.first, let high = ends.last, event(first) != nil, event(last) != nil else { return Pick([last]) }
        let a = lane(first.bar, first.voice), b = lane(last.bar, last.voice)
        let all = chosen(Pick(bars: bars)).filter { own in
            let lane = lane(own.spot.bar, own.spot.voice)
            guard a.staff != b.staff || lane.staff == a.staff, a != b || lane == a else { return false }
            return (own.start > low.start || own.start == low.start && (own.spot.voice != low.spot.voice || own.spot.event >= low.spot.event)) && (own.start < high.start || own.start == high.start && (own.spot.voice != high.spot.voice || own.spot.event <= high.spot.event))
        }
        // A rest at an end was meant, too: a group can begin with it.
        return Pick(Set(all.map(\.spot) + [first, last].filter { event($0)!.pitches.isEmpty }))
    }

    private func letter(_ spot: Spot) -> String { event(spot).flatMap { $0.pitches.last }.map { Music.letters[$0.step % 7] + ($0.alter > 0 ? "♯" : $0.alter < 0 ? "♭" : "") } ?? "a rest" }

    /// What stands there of a pedal; the end of a line goes with it.
    private static let pedals = ["pedal start": "Ped.", "pedal change": "Star and Ped.", "pedal stop": "Star of the pedal", "pedal start line": "Pedal line", "pedal resume line": "Pedal line", "pedal change line": "Notch in the pedal line"]

    /// What the page has at the chosen notes, or in the chosen bars, that one tap can take away.
    func standing(_ choice: Pick) -> [Standing] {
        let own = chosen(choice, rests: true), spots = Set(own.map(\.spot)), begins = begins
        guard let range = bars(of: choice), let from = own.map(\.start).min(), let to = own.map({ max($0.end, $0.start + 1) }).max() else { return [] }
        let hands = choice.bars != nil ? (choice.hand == 2 ? [0, 1] : [choice.hand]) : Array(Set(own.map { bars[$0.spot.bar].voices[$0.spot.voice].staff })), isBars = choice.bars != nil
        var out: [Standing] = []
        func add(_ what: Standing.What, _ name: String, _ staff: Int? = nil) { if !out.contains(where: { $0.what == what }) { out.append(Standing(what: what, name: name + (staff.map { $0 == 0 ? ", right hand" : ", left hand" } ?? ""))) } }
        // Every slur over them, by its first and last note.
        for slur in slurs {
            let staff = bars[slur.from.bar].voices[slur.from.voice].staff, ends = chosen(Pick([slur.from.spot, slur.to.spot]))
            guard hands.contains(staff), let first = ends.first?.start, let last = ends.last?.start, first < to, last >= from else { continue }
            add(.slur(slur), "Slur \(letter(slur.from.spot))–\(letter(slur.to.spot))" + (slur.from.bar == slur.to.bar && isBars == false ? "" : ", " + name(slur.from.bar..<slur.to.bar + 1)))
        }
        for note in own {
            guard let event = event(note.spot) else { continue }
            for (index, pitch) in event.pitches.enumerated() where note.pitches?.contains(index) ?? true {
                let spot = Spot(bar: note.spot.bar, voice: note.spot.voice, event: note.spot.event, pitch: index), more = spots.count > 1 || event.pitches.count > 1 ? " at \(letter(Spot(bar: spot.bar, voice: spot.voice, event: spot.event, pitch: nil)))" : ""
                if pitch.isTied { add(.tie(spot), "Tie" + more) }
                if let finger = pitch.finger { add(.finger(spot), "Finger \(finger)" + more) }
            }
        }
        for mark in Set(own.flatMap { event($0.spot)?.marks ?? [] }).sorted() { if let name = NoteSign.named[mark]?.name ?? ["slash": "Short grace note", "long": "Long grace note", "slide": "Slide"][mark] { add(.mark(mark), name) } }
        let isInEach = Set(range.flatMap { bars[$0].signs ?? [] }.filter { $0.isHairpin && $0.name != "stop" }.map(\.staff)).count > 1
        for bar in range {
            for (place, sign) in (bars[bar].signs ?? []).enumerated() {
                let at = begins[bar] + sign.tick
                guard sign.name != "stop", !sign.lifts || sign.line == nil, isBars || at >= from && at < to || at == from else { continue }
                add(sign.isHairpin ? .hairpin(bar: bar, place: place) : .sign(bar: bar, place: place), sign.isHairpin || sign.text == nil ? NoteSign.named[sign.name]?.name ?? Self.pedals[sign.name + (sign.line == nil ? "" : " line")] ?? sign.name : sign.name == "metronome" ? "♩ = \(sign.number)" : "“\(sign.text!)”", isInEach && sign.isHairpin ? sign.staff : nil)
            }
            for (place, line) in (bars[bar].octaves ?? []).enumerated() where hands.contains(line.staff) && begins[bar] + line.from < to && begins[bar] + (line.to ?? length(of: bar)) > from {
                add(.octaves(bar: bar, place: place), (NoteSign.octaves.first { $0.value == line.up }?.key ?? "Octave line") + (range.count > 1 ? ", " + name(bar..<bar + 1) : ""))
            }
            for (place, clef) in bars[bar].clefs.enumerated() where hands.contains(clef.staff) && (bar > 0 || clef.tick > 0) && (isBars || begins[bar] + clef.tick >= from && begins[bar] + clef.tick < to) { add(.clef(bar: bar, place: place), clef.sign == "G" ? "Treble clef" : clef.sign == "F" ? "Bass clef" : "C clef") }
            guard isBars else { continue }
            let more = range.count > 1 ? ", " + name(bar..<bar + 1) : ""
            if bars[bar].opens == true { add(.opens(bar), "Repeat begins" + more) }
            if bars[bar].closes != nil { add(.closes(bar), "Repeat ends" + more) }
            if let ending = bars[bar].ending { add(.ending(bar), "Ending \(ending)" + more) }
            if let edge = bars[bar].edge { add(.edge(bar), (NoteSign.named[edge]?.name ?? "Bar line") + more) }
        }
        return out
    }

    /// Without this one thing.
    mutating func take(away own: Standing, of choice: Pick) {
        switch own.what {
        case .slur(let slur): set(slurs: slurs.filter { $0 != slur })
        case .tie(let spot): changeNotes(Pick([spot])) { $1.isTied = false }
        case .finger(let spot): changeNotes(Pick([spot])) { $1.finger = nil }
        case .mark(let mark): for note in chosen(choice, rests: true) { change(note.spot) { $0.marks.remove(mark) } }
        case .sign(let bar, let place):
            let sign = bars[bar].signs!.remove(at: place)
            bars[bar].sortSigns()
            guard sign.line != nil, sign.name != "pedal change" else { break }
            // A line goes with its notches and its end.
            let after = (bar..<bars.count).flatMap { next in (bars[next].signs ?? []).filter { $0.isPedal && (next > bar || $0.tick > sign.tick) }.map { (bar: next, sign: $0) } }, notches = after.prefix { $0.sign.name == "pedal change" }
            for own in notches + after.dropFirst(notches.count).prefix(1).filter(\.sign.lifts) {
                bars[own.bar].signs!.removeAll { $0 == own.sign }
                bars[own.bar].sortSigns()
            }
        case .hairpin(let bar, let place):
            // With its end, which has the same number.
            let sign = bars[bar].signs![place], tick = sign.tick
            bars[bar].signs!.remove(at: place)
            for next in bar..<bars.count {
                guard let end = bars[next].signs?.firstIndex(where: { $0.name == "stop" && $0.number == sign.number && (next > bar || $0.tick > tick) }) else { continue }
                bars[next].signs!.remove(at: end)
                bars[next].sortSigns()
                break
            }
            bars[bar].sortSigns()
        case .octaves(let bar, let place):
            let line = bars[bar].octaves![place], begin = begins[bar]
            try? put(0, over: Stretch(staff: line.staff, from: begin + line.from, to: begin + (line.to ?? length(of: bar)), spots: []))
        case .clef(let bar, let place): bars[bar].clefs.remove(at: place)
        case .opens(let bar): bars[bar].opens = nil
        case .closes(let bar): bars[bar].closes = nil
        case .ending(let bar): bars[bar].ending = nil
        case .edge(let bar): bars[bar].edge = nil
        }
    }
}
