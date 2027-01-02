import Foundation

/// What is chosen in the note editor: notes and chords, or whole bars of one hand or of both.
struct Pick: Equatable {
    /// `pitch` is nil for a whole chord.
    var notes: Set<Engraving.Spot> = []
    var bars: Range<Int>?
    /// Of the bars: 0 the right hand, 1 the left one, 2 both.
    var hand = 2

    init(_ notes: Set<Engraving.Spot> = []) { self.notes = notes }
    init(bars: Range<Int>, hand: Int = 2) { (self.bars, self.hand) = (bars, hand) }
    var isEmpty: Bool { notes.isEmpty && bars == nil }

    /// What cannot be done, in words for the user.
    struct Refusal: Error { let text: String; init(_ text: String) { self.text = text } }
}

extension Sheet {
    /// One note or chord that is chosen; `pitches`: those of its notes, all where it is nil.
    struct Chosen { let spot: Spot, pitches: Set<Int>?, start: Int, end: Int }
    /// From tick to tick, on one staff.
    struct Stretch { let staff: Int; var from: Int, to: Int, spots: [Spot] }

    /// The staff on which it stands.
    private func staff(_ spot: Spot) -> Int {
        let own = bars[spot.bar].voices[spot.voice].staff
        return event(spot)?.pitches.first?.isAcross == true ? 1 - own : own
    }

    /// The notes and chords in the order of time. Of bars also the rests, where they are asked for.
    func chosen(_ choice: Pick, rests: Bool = false) -> [Chosen] {
        let begins = begins
        var out: [Chosen] = []
        if let range = choice.bars {
            for bar in range.clamped(to: 0..<bars.count) {
                for (v, voice) in bars[bar].voices.enumerated() {
                    let starts = Self.starts(voice.events, bar: ticks(of: bar))
                    for (e, event) in voice.events.enumerated() where event.gap == nil && (rests || !event.pitches.isEmpty) {
                        let spot = Spot(bar: bar, voice: v, event: e, pitch: nil)
                        if choice.hand == 2 || staff(spot) == choice.hand { out.append(Chosen(spot: spot, pitches: nil, start: begins[bar] + starts[e], end: begins[bar] + (event.isGrace ? starts[e] : starts[e + 1]))) }
                    }
                }
            }
        } else {
            for (spot, own) in Dictionary(grouping: choice.notes, by: { Spot(bar: $0.bar, voice: $0.voice, event: $0.event, pitch: nil) }) {
                guard let event = event(spot), event.gap == nil else { continue }
                let starts = Self.starts(bars[spot.bar].voices[spot.voice].events, bar: ticks(of: spot.bar)), pitches = Set(own.compactMap(\.pitch))
                out.append(Chosen(spot: spot, pitches: own.contains { $0.pitch == nil } || pitches.count == event.pitches.count ? nil : pitches, start: begins[spot.bar] + starts[spot.event], end: begins[spot.bar] + (event.isGrace ? starts[spot.event] : starts[spot.event + 1])))
            }
        }
        return out.sorted { ($0.start, $0.spot.voice, $0.spot.bar, $0.spot.event) < ($1.start, $1.spot.voice, $1.spot.bar, $1.spot.event) }
    }

    /// The bars that it reaches over, of those that are there.
    func bars(of choice: Pick) -> Range<Int>? {
        let notes = choice.notes.map(\.bar), own = choice.bars ?? notes.min().map { $0..<notes.max()! + 1 }
        return own.map { $0.clamped(to: 0..<bars.count) }.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Chosen notes that follow each other without another one between, as one stretch, for each staff; whole bars are one.
    func stretches(_ choice: Pick) -> [Stretch] {
        let begins = begins
        if let range = bars(of: choice), choice.bars != nil {
            return (choice.hand == 2 ? [0, 1] : [choice.hand]).map { staff in Stretch(staff: staff, from: begins[range.lowerBound], to: begins[range.upperBound], spots: chosen(choice).map(\.spot).filter { self.staff($0) == staff }) }
        }
        let own = chosen(choice)
        return (0...1).flatMap { staff -> [Stretch] in
            let mine = own.filter { self.staff($0.spot) == staff }, all = Set(mine.map(\.spot))
            guard let range = bars(of: choice), !mine.isEmpty else { return [] }
            let others = chosen(Pick(bars: range, hand: staff)).filter { !all.contains($0.spot) }.map(\.start)
            var out: [Stretch] = []
            for note in mine {
                if let last = out.last, let before = last.spots.last.flatMap({ spot in mine.first { $0.spot == spot } }), !others.contains(where: { $0 > before.start && $0 < note.start }) {
                    out[out.count - 1].to = max(last.to, note.end)
                    out[out.count - 1].spots.append(note.spot)
                } else { out.append(Stretch(staff: staff, from: note.start, to: note.end, spots: [note.spot])) }
            }
            return out
        }
    }

    /// A tick of the piece as a bar and a tick in it; an end belongs to the bar that it ends.
    func place(_ tick: Int, isEnd: Bool = false) -> (bar: Int, tick: Int) {
        let begins = begins, bar = isEnd ? begins.dropLast().lastIndex { $0 < tick } ?? 0 : begins.dropLast().lastIndex { $0 <= tick } ?? 0
        return (bar, tick - begins[bar])
    }

    /// All places in the piece with the same figure in the same hand: as many notes, of the same lengths and signs, that go the same ways.
    func alike(_ choice: Pick) -> Pick {
        let own = chosen(choice).filter { $0.spot.bar == chosen(choice).first?.spot.bar && $0.spot.voice == chosen(choice).first?.spot.voice }.map(\.spot)
        guard let first = own.first, own.last!.event - first.event == own.count - 1 else { return choice }
        let staff = bars[first.bar].voices[first.voice].staff
        func figure(_ bar: Int, _ voice: Int, _ from: Int) -> [String]? {
            let events = bars[bar].voices[voice].events
            guard from + own.count <= events.count else { return nil }
            return (from..<from + own.count).map { index in
                let event = events[index], up = index > from ? (event.pitches.last?.step ?? 0) - (events[index - 1].pitches.last?.step ?? 0) : 0
                return "\(event.isGrace ? "small" : "\(event.length)") \(event.pitches.count) \(event.marks.sorted()) \(up) \(event.gap ?? 0)"
            }
        }
        let wanted = figure(first.bar, first.voice, first.event)
        var out: Set<Spot> = []
        for bar in bars.indices {
            for voice in bars[bar].voices.indices where bars[bar].voices[voice].staff == staff {
                var event = 0
                while event < bars[bar].voices[voice].events.count {
                    if figure(bar, voice, event) == wanted {
                        for index in event..<event + own.count { out.insert(Spot(bar: bar, voice: voice, event: index, pitch: nil)) }
                        event += own.count
                    } else { event += 1 }
                }
            }
        }
        return Pick(out)
    }
}

// MARK: - The tools for all that is chosen

extension Sheet {
    /// Every chosen note, each once; the notes of a chord are in order again after it.
    mutating func changeNotes(_ choice: Pick, _ how: (Spot, inout Pitch) -> Void) {
        for own in chosen(choice) {
            change(own.spot) { event in
                for index in event.pitches.indices where own.pitches?.contains(index) ?? true { how(own.spot, &event.pitches[index]) }
                event.pitches = event.pitches.reduce(into: [Pitch]()) { all, pitch in if !all.contains(where: { $0.key == pitch.key }) { all.append(pitch) } }.sorted { $0.key < $1.key }
            }
        }
    }

    /// Up or down the scale. What would leave the piano stays.
    mutating func move(_ choice: Pick, steps: Int) throws {
        let keys = bars.indices.map { key(at: $0) }
        let old = self
        changeNotes(choice) { spot, pitch in
            (pitch.step, pitch.alter, pitch.isTied) = (pitch.step + steps, steps % 7 == 0 ? pitch.alter : keys[spot.bar].sign(ofStep: max(0, pitch.step + steps)), false)
        }
        if chosen(choice).contains(where: { event($0.spot)!.pitches.contains { !(21...108).contains($0.key) } }) { self = old; throw Pick.Refusal("A note would leave the keyboard.") }
    }

    /// Which accidentals the page shows in a bar, and what holds for each note without its own.
    func shownSigns(_ bar: Int) -> [Spot: (isShown: Bool, usual: Int)] {
        struct Line: Hashable { let staff: Int, step: Int }
        func rows(_ bar: Int) -> [(spot: Spot, start: Int, isGrace: Bool, line: Line, pitch: Pitch)] {
            chosen(Pick(bars: bar..<bar + 1)).flatMap { own in
                event(own.spot)!.pitches.enumerated().map { index, pitch in
                    let staff = bars[bar].voices[own.spot.voice].staff
                    return (Spot(bar: bar, voice: own.spot.voice, event: own.spot.event, pitch: index), own.start, event(own.spot)!.isGrace, Line(staff: pitch.isAcross ? 1 - staff : staff, step: pitch.step), pitch)
                }
            }.sorted { ($0.start, $0.isGrace ? 0 : 1) < ($1.start, $1.isGrace ? 0 : 1) }
        }
        let key = key(at: bar), before = bar > 0 && sharps(at: bar - 1) == sharps(at: bar) ? Dictionary(rows(bar - 1).map { ($0.line, $0.pitch.alter) }) { $1 } : [:]
        // The note that a tie goes to has no sign of its own; the next one there is struck again.
        var held = bar > 0 ? Set(rows(bar - 1).filter { $0.pitch.isTied }.map { $0.line }) : []
        var now: [Line: Int] = [:], out: [Spot: (isShown: Bool, usual: Int)] = [:]
        // As on the page: F and F♯ struck together have both their sign, and so has the next note there.
        struct Moment: Hashable { let start: Int, isGrace: Bool, line: Line }
        let all = rows(bar), heads = all.reduce(into: [Moment: Set<Int>]()) { $0[Moment(start: $1.start, isGrace: $1.isGrace, line: $1.line), default: []].insert($1.pitch.alter) }
        var isOpen: Set<Line> = []
        for own in all {
            let usual = now[own.line] ?? key.sign(ofStep: own.pitch.step), isTwo = heads[Moment(start: own.start, isGrace: own.isGrace, line: own.line)]!.count > 1, isUnsure = isTwo || isOpen.contains(own.line)
            if isTwo { isOpen.insert(own.line) } else { isOpen.remove(own.line) }
            defer { if own.pitch.isTied { held.insert(own.line) } }
            if !own.isGrace, held.remove(own.line) != nil, now[own.line] ?? before[own.line] == own.pitch.alter {
                out[own.spot] = (own.pitch.sign == true, own.pitch.alter)
                if own.pitch.sign == true { now[own.line] = own.pitch.alter }
                continue
            }
            let reminder = now[own.line] == nil && (before[own.line] ?? own.pitch.alter) != own.pitch.alter
            out[own.spot] = (own.pitch.alter != usual || isUnsure || (own.pitch.sign ?? reminder), usual)
            now[own.line] = own.pitch.alter
        }
        return out
    }

    /// An accidental on the chosen notes; where it stands already it goes, and what the key or the bar has holds again. A sign that the key has anyway can be put
    /// there as a reminder. `onwards`: also the same line or space in the rest of the bar, as a printed sign holds. Says how many notes that were.
    mutating func set(alter: Int, on choice: Pick, onwards: Bool = false) -> Int {
        let isOff = has([2: "double-sharp", 1: "sharp", 0: "natural", -1: "flat", -2: "flat-flat"][alter]!, choice)
        var more = 0
        for own in chosen(choice) {
            for index in event(own.spot)!.pitches.indices where own.pitches?.contains(index) ?? true {
                let spot = Spot(bar: own.spot.bar, voice: own.spot.voice, event: own.spot.event, pitch: index), signs = shownSigns(own.spot.bar), old = event(own.spot)!.pitches[index]
                guard let here = signs[spot] else { continue }
                var new = old
                if isOff { if old.alter != here.usual { (new.alter, new.sign) = (here.usual, nil) } else { new.sign = false } } else if old.alter != alter { (new.alter, new.sign) = (alter, nil) } else if !here.isShown { new.sign = true }
                bars[spot.bar].voices[spot.voice].events[spot.event].pitches[index] = new
                bars[spot.bar].isRepaired = false
                guard onwards, new.alter != old.alter else { continue }
                // Those after it on the same line or space that had no sign of their own.
                let staff = bars[spot.bar].voices[spot.voice].staff, line = old.isAcross ? 1 - staff : staff
                for other in chosen(Pick(bars: spot.bar..<spot.bar + 1)) where other.start > own.start || other.start == own.start && other.spot.voice == own.spot.voice && other.spot.event > own.spot.event {
                    for (place, note) in event(other.spot)!.pitches.enumerated() where note.step == old.step && note.alter == old.alter && (note.isAcross ? 1 - bars[other.spot.bar].voices[other.spot.voice].staff : bars[other.spot.bar].voices[other.spot.voice].staff) == line {
                        guard signs[Spot(bar: other.spot.bar, voice: other.spot.voice, event: other.spot.event, pitch: place)]?.isShown == false, !choice.notes.contains(Spot(bar: other.spot.bar, voice: other.spot.voice, event: other.spot.event, pitch: place)) else { continue }
                        bars[other.spot.bar].voices[other.spot.voice].events[other.spot.event].pitches[place].alter = new.alter
                        more += 1
                    }
                }
            }
            bars[own.spot.bar].voices[own.spot.voice].events[own.spot.event].pitches.sort { $0.key < $1.key }
        }
        return more
    }

    /// Under one beam, or a group of their own; the same once more: as usual.
    mutating func beam(_ isJoined: Bool, on choice: Pick) throws {
        var found = false
        for run in runs(chosen(choice).map(\.spot)) {
            let notes = run.filter { event($0)!.length.type >= 8 && !event($0)!.isGrace }
            guard isJoined ? notes.count > 1 : !notes.isEmpty else { continue }
            found = true
            let isOn = has(isJoined ? "join" : "separate", Pick(Set(notes)))
            for (index, spot) in notes.enumerated() { change(spot) { $0.beam = isOn ? nil : index > 0 ? true : isJoined ? $0.beam : false } }
            if !isJoined, let next = event(after: notes.last!), next.bar == notes.last!.bar { change(next) { $0.beam = isOn ? nil : false } }
        }
        if !found { throw Pick.Refusal(isJoined ? "Choose two or more notes with flags: eighths or shorter." : "Choose notes with flags: eighths or shorter.") }
    }

    /// Notes of chords, or whole ones, from the last to the first; the bar gets shorter by those that are gone.
    mutating func delete(_ choice: Pick) {
        // A slur that loses its end reaches to the note before it, and one that loses its beginning from the note after it.
        let gone = Set(chosen(choice, rests: true).filter { $0.pitches == nil }.map(\.spot))
        func near(_ place: Place, _ way: Int) -> Place? {
            let staff = bars[place.bar].voices[place.voice].staff, all = chosen(Pick(bars: max(0, place.bar - 1)..<min(bars.count, place.bar + 2))).map(\.spot).filter { bars[$0.bar].voices[$0.voice].staff == staff && event($0)?.isGrace == false }.map(\.place).sorted()
            return (way > 0 ? all.first { $0 > place && !gone.contains($0.spot) } : all.last { $0 < place && !gone.contains($0.spot) })
        }
        let old = slurs
        if old.contains(where: { gone.contains($0.from.spot) || gone.contains($0.to.spot) }) {
            set(slurs: old.compactMap { own in
                let from = gone.contains(own.from.spot) ? near(own.from, 1) : own.from, to = gone.contains(own.to.spot) ? near(own.to, -1) : own.to
                return from.flatMap { from in to.flatMap { from < $0 ? Slur(from: from, to: $0) : nil } }
            })
        }
        for own in chosen(choice, rests: true).sorted(by: { ($0.spot.bar, $0.spot.voice, $0.spot.event) > ($1.spot.bar, $1.spot.voice, $1.spot.event) }) {
            if let pitches = own.pitches { for pitch in pitches.sorted(by: >) { delete(Spot(bar: own.spot.bar, voice: own.spot.voice, event: own.spot.event, pitch: pitch)) } } else { delete(own.spot) }
        }
    }

    /// Several bars at once; one is left in any case.
    mutating func deleteBars(_ range: Range<Int>) throws {
        let range = range.clamped(to: 0..<bars.count)
        if range.count == bars.count { throw Pick.Refusal("One bar has to stay.") }
        for bar in range.reversed() { deleteBar(bar) }
        dropLooseSlurs()
        dropLooseLines()
    }

    /// Of a pedal line whose beginning is gone the end goes, too, as nothing shows it; at a notch it begins.
    mutating func dropLooseLines() {
        guard bars.contains(where: { $0.signs?.contains { $0.line != nil } == true }) else { return }
        var isDown = false
        for bar in bars.indices where bars[bar].signs != nil {
            bars[bar].signs = bars[bar].signs!.compactMap { sign in
                guard sign.isPedal else { return sign }
                defer { isDown = !sign.lifts }
                if sign.line == nil || isDown { return sign }
                var own = sign
                if own.name == "pedal change" { own.name = "pedal start" }
                return own.lifts ? nil : own
            }
            bars[bar].sortSigns()
        }
    }

    /// Each run of notes changes places with the one before it in its voice, or after it.
    mutating func shift(_ choice: Pick, later: Bool) throws -> Pick {
        var out: Set<Spot> = [], found = false
        for run in runs(chosen(choice, rests: true).map(\.spot)) {
            let bar = run[0].bar, voice = run[0].voice, other = later ? run.last!.event + 1 : run[0].event - 1
            guard bars[bar].voices[voice].events.indices.contains(other) else { out.formUnion(run); continue }
            let moved = bars[bar].voices[voice].events.remove(at: other)
            bars[bar].voices[voice].events.insert(moved, at: later ? run[0].event : run.last!.event)
            bars[bar].isRepaired = false
            for spot in run { out.insert(Spot(bar: bar, voice: voice, event: spot.event + (later ? 1 : -1), pitch: nil)) }
            found = true
        }
        if !found { throw Pick.Refusal("Nothing stands \(later ? "after" : "before") it in this bar.") }
        return Pick(out)
    }

    /// Another note a third above the highest of each chord.
    mutating func addNotes(_ choice: Pick) -> Pick {
        var out: Set<Spot> = []
        for own in chosen(choice) {
            let key = key(at: own.spot.bar)
            change(own.spot) { event in
                guard let top = event.pitches.last, top.step + 2 <= 51 else { return }
                event.pitches.append(Pitch(step: top.step + 2, alter: key.sign(ofStep: top.step + 2), isAcross: top.isAcross))
                out.insert(Spot(bar: own.spot.bar, voice: own.spot.voice, event: own.spot.event, pitch: event.pitches.count - 1))
            }
        }
        return out.isEmpty ? choice : Pick(out)
    }

    /// The signature from a bar on. `follows`: the notes keep their places on the page and take its signs, as where a picture was misread; otherwise they keep their pitch.
    mutating func setSharps(_ sharps: Int, at bar: Int, follows: Bool) {
        let old = self.sharps(at: bar)
        setSharps(sharps, at: bar)
        guard follows, old != sharps else { return }
        let end = bars.indices.first { $0 > bar && bars[$0].sharps != nil } ?? bars.count, before = MusicKey(rawValue: old + 7), after = MusicKey(rawValue: sharps + 7)
        // Ties hold one pitch on both sides.
        changeNotes(Pick(bars: bar..<end)) { _, pitch in if pitch.alter == before.sign(ofStep: pitch.step) { pitch.alter = after.sign(ofStep: pitch.step) } }
    }
}

// MARK: - The buttons with signs

extension Sheet {
    /// Whether all that is chosen has the sign: its button is lit then, and takes it away.
    func has(_ id: String, _ choice: Pick) -> Bool {
        let own = chosen(choice), events = own.compactMap { event($0.spot) }
        guard let range = bars(of: choice) else { return false }
        switch id {
        case "sharp", "natural", "flat", "double-sharp", "flat-flat":
            let alter = Music.marks[id]!
            // Lit where the sign can be seen.
            let signs = Set(own.map(\.spot.bar)).reduce(into: [Spot: (isShown: Bool, usual: Int)]()) { $0.merge(shownSigns($1)) { a, _ in a } }
            return !own.isEmpty && own.allSatisfy { note in event(note.spot)!.pitches.enumerated().allSatisfy { note.pitches?.contains($0) == false || $1.alter == alter && signs[Spot(bar: note.spot.bar, voice: note.spot.voice, event: note.spot.event, pitch: $0)]?.isShown == true } }
        case "join": return own.count > 1 && own.dropFirst().allSatisfy { event($0.spot)!.beam == true }
        case "separate": return !own.isEmpty && event(own[0].spot)!.beam == false && own.dropFirst().allSatisfy { event($0.spot)!.beam == true }
        case "tie": return !own.isEmpty && own.allSatisfy { note in event(note.spot)!.pitches.enumerated().contains { note.pitches?.contains($0) != false && $1.isTied } }
        case "wavy-line": return !own.isEmpty && stretches(choice).allSatisfy { stretch in stretch.spots.first.flatMap { event($0) }?.marks.contains("wavy-line") == true }
        case "slur":
            // Of one note: a slur that begins there.
            if own.count == 1 { return slurs.contains { $0.from.spot == own[0].spot } }
            let all = Set(slurs), wanted = slurs(over: choice)
            return !wanted.isEmpty && wanted.allSatisfy(all.contains)
        case "grace-short": return !events.isEmpty && events.allSatisfy { $0.isGrace && $0.marks.contains("slash") }
        case "grace-long": return !events.isEmpty && events.allSatisfy { $0.isGrace && $0.marks.contains("long") }
        case _ where id.hasPrefix("finger-"): return !own.isEmpty && own.allSatisfy { note in event(note.spot)!.pitches.enumerated().contains { note.pitches?.contains($0) != false && $1.finger == String(id.last!) } }
        case _ where NoteSign.octaves[id] != nil: let own = stretches(choice).filter { $0.from < $0.to }; return id != "loco" && !own.isEmpty && own.allSatisfy { isUnder(NoteSign.octaves[id]!, $0) }
        case "repeat": return bars[range.upperBound - 1].closes != nil && (bars[range.lowerBound].opens == true || beginsMovement(range.lowerBound))
        case "repeat-begin": return bars[range.lowerBound].opens == true
        case "repeat-end": return bars[range.upperBound - 1].closes != nil
        case "ending-1", "ending-2": return bars[range].allSatisfy { $0.ending == String(id.last!) }
        case "ending": return bars[range].allSatisfy { $0.ending.map { !["1", "2"].contains($0) } ?? false }
        case "loudness": return !own.isEmpty && spans(choice).allSatisfy { own in let at = place(own.from); return bars[at.bar].signs?.contains { $0.tick == at.tick && $0.staff == own.staff && !$0.isHairpin && $0.isLoudness && !NoteSign.levels.contains($0.name) } == true }
        case "light-light", "light-heavy": return bars[range.upperBound - 1].edge == id
        case "segno", "coda": return bars[range.lowerBound].signs?.contains { $0.name == id } == true
        case "D.C.", "D.C. al Fine", "D.S.", "D.S. al Coda", "To Coda", "Fine": return bars[range.upperBound - 1].signs?.contains { $0.name == "jump" && $0.text == id } == true
        case "crescendo", "diminuendo":
            // Of one note: one that begins there, as with a slur.
            let isOne = choice.bars == nil && own.count == 1
            return !own.isEmpty && spans(choice).allSatisfy { own in let hands = hands(choice, own); return hairpins.contains { $0.name == id && $0.from == own.from && (isOne || $0.to == own.to) && hands.contains($0.staff) } }
        case "pedal", "pedal-bars", "pedal-line", "pedal-line-bars", "treble", "bass", "tuplet", "words", "tempo", "metronome", "harmony", "rehearsal": return false
        case _ where NoteSign.levels.contains(id): return !own.isEmpty && spans(choice).allSatisfy { own in let at = place(own.from); return bars[at.bar].signs?.contains { $0.name == id && $0.tick == at.tick && $0.staff == own.staff } == true }
        default:
            let fitting = fitting(id, own.map(\.spot))
            return !fitting.isEmpty && fitting.allSatisfy { event($0)!.marks.contains(id) }
        }
    }

    /// One tap: the sign for all that is chosen, or away from it. Gives what is chosen after it, and what else there is to say.
    /// `rereads`: a clef leaves the notes where they stand on the page. `onwards`: an accidental holds to the end of the bar.
    mutating func put(_ id: String, on choice: Pick, rereads: Bool = false, onwards: Bool = false) throws -> (choice: Pick, text: String?) {
        guard !choice.isEmpty, let range = bars(of: choice) else { throw Pick.Refusal("Choose notes or bars first.") }
        let isOn = has(id, choice)
        switch id {
        case "sharp", "natural", "flat", "double-sharp", "flat-flat":
            let old = self, more = set(alter: Music.marks[id]!, on: choice, onwards: onwards)
            if chosen(choice).contains(where: { event($0.spot)!.pitches.contains { !(21...108).contains($0.key) } }) { self = old; throw Pick.Refusal("A note would leave the keyboard.") }
            return (choice, more == 0 ? nil : "Also \(counted(more, "note")) later in the bar, as the sign holds to its end.")
        case "tie": try tie(choice, !isOn)
        case "slur": try slur(choice, !isOn)
        case "join", "separate": try beam(id == "join", on: choice)
        case "wavy-line": try trill(choice, !isOn)
        case "grace-short", "grace-long": return try grace(id == "grace-short" ? "slash" : "long", on: choice, isOn: isOn)
        case _ where id.hasPrefix("finger-"): changeNotes(choice) { $1.finger = isOn ? nil : String(id.last!) }
        case _ where NoteSign.octaves[id] != nil:
            let old = self
            for own in stretches(choice) { do { try put(isOn ? 0 : NoteSign.octaves[id]!, over: own) } catch { self = old; throw error } }
        case "repeat":
            bars[range.lowerBound].opens = isOn || beginsMovement(range.lowerBound) ? nil : true
            bars[range.upperBound - 1].closes = isOn ? nil : 2
            if !isOn { [range.lowerBound, range.upperBound].forEach { settle(before: $0) } }
        case "repeat-begin":
            bars[range.lowerBound].opens = isOn ? nil : true
            if !isOn { settle(before: range.lowerBound) }
        case "repeat-end":
            bars[range.upperBound - 1].closes = isOn ? nil : 2
            if !isOn { settle(before: range.upperBound) }
        case "ending-1", "ending-2":
            for bar in range { bars[bar].ending = isOn ? nil : String(id.last!) }
            // A first ending goes back.
            if id == "ending-1", !isOn, bars[range.upperBound - 1].closes == nil { bars[range.upperBound - 1].closes = 2 }
        case "light-light", "light-heavy":
            bars[range.upperBound - 1].edge = isOn ? nil : id
            if !isOn { settle(before: range.upperBound) }
        case "segno", "coda": sign(Sign(name: id, staff: 0, tick: 0), in: range.lowerBound, isOn: !isOn) { $0.name == id }
        case "D.C.", "D.C. al Fine", "D.S.", "D.S. al Coda", "To Coda", "Fine":
            let bar = range.upperBound - 1, last = bars[bar].voices.filter { $0.staff == 0 }.flatMap { voice in zip(voice.events, Self.starts(voice.events, bar: ticks(of: bar))).filter { $0.0.gap == nil && !$0.0.isGrace }.map(\.1) }.max() ?? 0
            sign(Sign(name: "jump", staff: 0, tick: last, text: id), in: bar, isOn: !isOn) { $0.name == "jump" && $0.text == id }
        case "crescendo", "diminuendo": for own in spans(choice) { hairpin(id, own, hands(choice, own), !isOn) }
        case "pedal", "pedal-bars", "pedal-line", "pedal-line-bars": pedal(choice, inBars: id.hasSuffix("-bars"), line: id.hasPrefix("pedal-line") ? .whole : nil)
        case "treble", "bass": return (choice, try clef(id == "treble" ? "G" : "F", on: choice, rereads: rereads))
        case "tuplet": return (choice, try group(3, on: choice))
        case _ where NoteSign.levels.contains(id):
            for own in spans(choice) {
                let at = place(own.from)
                sign(Sign(name: id, staff: own.staff, tick: at.tick), in: at.bar, isOn: !isOn) { $0.tick == at.tick && $0.staff == own.staff && NoteSign.levels.contains($0.name) }
            }
        default: return try mark(id, on: choice, isOn: isOn)
        }
        return (choice, nil)
    }

    /// Words, a tempo, a number for the metronome ("quarter." and how many), a chord symbol or a letter where the choice begins; an empty text takes it away.
    mutating func write(_ id: String, _ text: String, _ number: Int = 1, on choice: Pick) throws {
        guard let first = chosen(choice, rests: true).first ?? bars(of: choice).map({ Chosen(spot: Spot(bar: $0.lowerBound, voice: 0, event: 0, pitch: nil), pitches: nil, start: begins[$0.lowerBound], end: 0) }) else { throw Pick.Refusal("Choose notes or bars first.") }
        let text = text.split(whereSeparator: \.isWhitespace).joined(separator: " "), at = place(first.start)
        if id == "loudness" {
            let text = text.lowercased()
            guard text.isEmpty || Sign.isLoudness(text) else { throw Pick.Refusal("Only the letters p, m, f, s, z and r, such as mfp.") }
            for own in spans(choice) {
                let at = place(own.from)
                sign(Sign(name: text, staff: own.staff, tick: at.tick), in: at.bar, isOn: !text.isEmpty) { $0.tick == at.tick && $0.staff == own.staff && !$0.isHairpin && $0.isLoudness }
            }
            return
        }
        if id == "ending" {
            guard text.isEmpty || !Self.passes(text).isEmpty else { throw Pick.Refusal("The times through, such as 3 or 1., 2. or 1.-3.") }
            for bar in bars(of: choice) ?? 0..<0 { bars[bar].ending = text.isEmpty ? nil : text }
            return
        }
        if ["words", "tempo"].contains(id) {
            // Swing holds from a bar on.
            if let swing = Self.swing(Node("direction", [:], [Node("words", text: text)])) { return bars[at.bar].swing = swing }
            if text.isEmpty { bars[at.bar].swing = nil }
        }
        // What it is by its words, as a file has it.
        let name = !["words", "tempo"].contains(id) ? id : Sign.isJump(text) ? "jump" : Sign.isTempo(text) ? "tempo" : id
        let staff = name == "words" ? self.staff(first.spot) : 0
        if name == "movement", !text.isEmpty { settle(before: at.bar) }
        sign(Sign(name: name, number: number, staff: staff, tick: at.tick, text: name == "harmony" ? Self.tidy(harmony: text) : text), in: at.bar, isOn: !text.isEmpty) { $0.tick == at.tick && ($0.name == name || $0.name == id) && $0.staff == staff }
    }

    // MARK: Each kind

    /// In place of what `same` finds.
    private mutating func sign(_ new: Sign, in bar: Int, isOn: Bool, _ same: (Sign) -> Bool) {
        bars[bar].signs = (bars[bar].signs ?? []).filter { !same($0) } + (isOn ? [new] : [])
        bars[bar].sortSigns()
    }

    /// The stretches for signs that hold for both hands: those of the two staves in one, where they are the same time.
    private func spans(_ choice: Pick) -> [Stretch] {
        stretches(choice).sorted { ($0.from, $0.staff) < ($1.from, $1.staff) }.reduce(into: []) { all, own in
            if let last = all.last, last.staff != own.staff, own.from < last.to || own.from == last.from { all[all.count - 1].to = max(last.to, own.to) } else { all.append(own) }
        }
    }

    /// The hands that a sign over this time is for.
    private func hands(_ choice: Pick, _ time: Stretch) -> Set<Int> { Set(stretches(choice).filter { $0.from < time.to && $0.to > time.from }.map(\.staff)) }

    private struct Hairpin { let name: String, number: Int, staff: Int, from: Int, to: Int }
    private var hairpins: [Hairpin] {
        var out: [Hairpin] = [], open: [Int: (sign: Sign, at: Int)] = [:], begun = 0
        for bar in bars.indices {
            for sign in bars[bar].signs ?? [] where sign.isHairpin {
                if sign.name != "stop" { open[sign.number] = (sign, begun + sign.tick) } else if let own = open.removeValue(forKey: sign.number) { out.append(Hairpin(name: own.sign.name, number: sign.number, staff: own.sign.staff, from: own.at, to: begun + sign.tick)) }
            }
            begun += length(of: bar)
        }
        return out
    }

    private mutating func hairpin(_ name: String, _ own: Stretch, _ hands: Set<Int>, _ isOn: Bool) {
        // Another one in its place goes; that of the other hand alone stays.
        let near = hairpins.filter { $0.from <= own.to && $0.to >= own.from }, all = near.filter { hands.contains($0.staff) && $0.from < own.to && $0.to > own.from }
        for old in all {
            for (tick, isEnd) in [(old.from, false), (old.to, true)] {
                let at = place(tick, isEnd: isEnd)
                bars[at.bar].signs?.removeAll { $0.isHairpin && $0.number == old.number && $0.tick == at.tick && ($0.name == "stop") == isEnd }
                bars[at.bar].sortSigns()
            }
        }
        guard isOn, own.to > own.from else { return }
        let from = place(own.from), to = place(own.to, isEnd: true), number = (1...).first { number in !near.contains { $0.number == number && $0.staff != own.staff } }!
        bars[from.bar].signs = (bars[from.bar].signs ?? []) + [Sign(name: name, number: number, staff: own.staff, tick: from.tick)]
        bars[to.bar].signs = (bars[to.bar].signs ?? []) + [Sign(name: "stop", number: number, staff: own.staff, tick: to.tick)]
        bars[from.bar].sortSigns()
        bars[to.bar].sortSigns()
    }

    /// One pedal from the beginning to the end, or a new one in each bar; the same once more takes it away. `line`: how it is drawn.
    private mutating func pedal(_ choice: Pick, inBars: Bool, line: Sign.Line?) {
        for own in spans(choice) where own.to > own.from {
            typealias Move = (tick: Int, name: String, line: Sign.Line?)
            let begins = begins, moves: [Move] = bars.indices.flatMap { bar in (bars[bar].signs ?? []).filter(\.isPedal).map { (begins[bar] + $0.tick, $0.name, $0.line) } }
            func down(_ move: Move?) -> Move? { move.flatMap { ["pedal stop", "pedal discontinue"].contains($0.name) ? nil : $0 } }
            /// One that ends where this one begins is another.
            func isHere(_ move: Move) -> Bool { move.tick > own.from && move.tick <= own.to || move.tick == own.from && move.name != "pedal stop" }
            // What is down already where this one begins, and what stays so after it.
            let new: Move = (own.from, "pedal start", line), old = moves.filter(isHere), before = down(moves.last { $0.tick <= own.from && !isHere($0) }), after = down(moves.last { $0.tick <= own.to })
            /// One goes up as the next one goes down: one sign where both are drawn alike, unless the next one was there as one of its own.
            func turn(_ last: Move?, _ next: Move?, _ tick: Int) -> [Move] {
                if let last, let next, (last.line == nil) == (next.line == nil), !(tick == own.to && next.tick == tick && next.name == "pedal start") { return [(tick, "pedal change", next.line.map { _ in .whole })] }
                return (last.map { [(tick, "pedal stop", $0.line.map { _ in .whole })] } ?? []) + (next.map { [(tick, "pedal start", $0.line)] } ?? [])
            }
            let all = turn(before, new, own.from) + (inBars ? begins.filter { $0 > own.from && $0 < own.to }.flatMap { turn(new, new, $0) } : []) + turn(new, after, own.to)
            let isOn = old.count == all.count && zip(old, all).allSatisfy { $0 == $1 }, range = place(own.from).bar...place(own.to).bar
            for bar in range { bars[bar].signs?.removeAll { $0.isPedal && isHere((begins[bar] + $0.tick, $0.name, nil)) } }
            for move in isOn ? before == nil || after?.tick == own.to ? turn(nil, after, own.to) : [] : all {
                let at = place(move.tick, isEnd: move.name == "pedal stop")
                bars[at.bar].signs = (bars[at.bar].signs ?? []) + [Sign(name: move.name, staff: 1, tick: at.tick, line: move.line)]
                bars[at.bar].sortSigns()
            }
            for bar in range { bars[bar].sortSigns() }
        }
    }

    /// Only where the same key follows: another tie would hold nothing.
    private mutating func tie(_ choice: Pick, _ isOn: Bool) throws {
        let all = chosen(Pick(bars: 0..<bars.count)), own = chosen(choice)
        var found = false
        for note in own {
            let event = event(note.spot)!, staff = bars[note.spot.bar].voices[note.spot.voice].staff
            guard !event.isGrace else { continue }
            let next = Set(all.filter { $0.start == note.end && $0.spot != note.spot && bars[$0.spot.bar].voices[$0.spot.voice].staff == staff && !self.event($0.spot)!.isGrace }.flatMap { self.event($0.spot)!.pitches.map(\.key) })
            change(note.spot) { event in
                for index in event.pitches.indices where note.pitches?.contains(index) ?? true {
                    if !isOn { event.pitches[index].isTied = false; found = true } else if next.contains(event.pitches[index].key) { event.pitches[index].isTied = true; found = true }
                }
            }
        }
        if !found { throw Pick.Refusal("A tie needs the same note right after this one.") }
    }

    /// One for each hand, from its first chosen note to its last; from a single note to the next one.
    private func slurs(over choice: Pick) -> [Slur] {
        stretches(choice).reduce(into: [Int: [Spot]]()) { $0[$1.staff, default: []] += $1.spots }.sorted { $0.key < $1.key }.compactMap { _, spots in
            let all = spots.filter { event($0)?.pitches.isEmpty == false }.map(\.place).sorted()
            guard let from = all.first, let to = all.count > 1 ? all.last : follower(from.spot)?.place, from != to else { return nil }
            return Slur(from: from, to: to)
        }
    }

    /// The slurs that together go the whole way of this one, each from the end of the one before.
    private func chain(_ slur: Slur, in all: [Slur]) -> [Slur] {
        func way(_ from: Place) -> [Slur]? {
            for next in all where next.from == from && next != slur && next.to <= slur.to {
                if next.to == slur.to { return [next] }
                if let rest = way(next.to) { return [next] + rest }
            }
            return nil
        }
        return way(slur.from).flatMap { $0.count > 1 ? $0 : nil } ?? []
    }

    private mutating func slur(_ choice: Pick, _ isOn: Bool) throws {
        let own = chosen(choice), all = slurs
        // At one note the slur that begins there is meant; one that ends there can be followed by the next.
        if !isOn, own.count == 1 {
            let here = all.filter { $0.from.spot == own[0].spot }
            if here.count > 1 { throw Pick.Refusal("Several slurs begin here. Tap the one that is to go, above the buttons.") }
            return set(slurs: all.filter { !here.contains($0) })
        }
        let new = slurs(over: choice)
        if new.isEmpty { throw Pick.Refusal("A slur needs a note after this one.") }
        if !isOn { return set(slurs: all.filter { !new.contains($0) }) }
        // Short ones that go from its first note to its last without a gap were read in place of this one.
        let short = new.flatMap { chain($0, in: all) }
        set(slurs: all.filter { !short.contains($0) } + new)
    }

    /// A trill whose line goes from the first note of each voice to its last.
    private mutating func trill(_ choice: Pick, _ isOn: Bool) throws {
        var found = false
        for own in stretches(choice) {
            for (_, spots) in Dictionary(grouping: own.spots.filter { event($0).map { !$0.isGrace && !$0.pitches.isEmpty } ?? false }, by: \.voice).sorted(by: { $0.key < $1.key }) {
                let order = spots.sorted { ($0.bar, $0.event) < ($1.bar, $1.event) }
                guard let from = order.first, let to = order.last else { continue }
                found = true
                change(from) { $0.marks = isOn ? $0.marks.subtracting(Self.turning).union(["trill-mark", "wavy-line"]) : $0.marks.subtracting(["trill-mark", "wavy-line"]) }
                change(to) { if isOn { $0.marks.insert("wavy-line-end") } else { $0.marks.remove("wavy-line-end") } }
            }
        }
        if !found { throw Pick.Refusal("Choose a note: a rest has no trill.") }
    }

    // MARK: Octave lines

    /// How many octaves higher than it stands a note sounds.
    func up(_ bar: Int, _ staff: Int, _ tick: Int) -> Int { bars[bar].octaves?.first { $0.staff == staff && $0.from <= tick && tick < $0.to ?? .max }?.up ?? 0 }

    /// The first bar of the piece, or of a part with a name of its own or after a final bar line.
    func beginsMovement(_ bar: Int) -> Bool { bar == 0 || bars[bar - 1].edge == "light-heavy" || bars[bar].signs?.contains { $0.name == "movement" } == true }

    /// The small notes of the whole piece: whether each has a stroke, and all with one or without.
    var hasStrokes: Bool {
        let small = bars.lazy.flatMap(\.voices).flatMap(\.events).filter(\.isGrace)
        return !small.isEmpty && small.allSatisfy { $0.marks.contains("slash") }
    }
    mutating func stroke(_ isOn: Bool) {
        for bar in bars.indices { for voice in bars[bar].voices.indices { for event in bars[bar].voices[voice].events.indices where bars[bar].voices[voice].events[event].isGrace {
            bars[bar].voices[voice].events[event].marks.subtract(["slash", "long"])
            if isOn { bars[bar].voices[voice].events[event].marks.insert("slash") }
        } } }
    }

    /// Where a part ends and the next one begins, the bars beside the line may be shorter than their metre: with both hands of one length, a bar is as long as they are.
    private mutating func settle(before next: Int) {
        for bar in next - 1...next where bars.indices.contains(bar) && bars[bar].ticks == nil {
            let whole = ticks(of: bar), ends = (0...1).map { staff in bars[bar].voices.filter { $0.staff == staff }.map { Self.starts($0.events, bar: whole).last! }.max() ?? 0 }
            if ends[0] == ends[1], ends[0] > 0, ends[0] < whole { bars[bar].ticks = ends[0] }
        }
    }

    private func isUnder(_ up: Int, _ own: Stretch) -> Bool {
        let begins = begins
        return bars.indices.allSatisfy { bar in
            let from = max(own.from, begins[bar]), to = min(own.to, begins[bar + 1])
            return from >= to || bars[bar].octaves?.contains { $0.staff == own.staff && $0.up == up && begins[bar] + $0.from <= from && begins[bar] + ($0.to ?? .max / 2) >= to } == true
        }
    }

    /// The notes stay where they stand, and sound that much higher.
    mutating func put(_ up: Int, over own: Stretch) throws {
        let begins = begins
        for bar in bars.indices where begins[bar] < own.to && begins[bar + 1] > own.from {
            let whole = length(of: bar), from = max(0, own.from - begins[bar]), to = min(whole, own.to - begins[bar])
            for voice in bars[bar].voices.indices {
                let starts = Self.starts(bars[bar].voices[voice].events, bar: whole), staff = bars[bar].voices[voice].staff
                for event in bars[bar].voices[voice].events.indices where starts[event] >= from && starts[event] < to {
                    for pitch in bars[bar].voices[voice].events[event].pitches.indices where (bars[bar].voices[voice].events[event].pitches[pitch].isAcross ? 1 - staff : staff) == own.staff {
                        bars[bar].voices[voice].events[event].pitches[pitch].step += 7 * (up - self.up(bar, own.staff, starts[event]))
                        if !(21...108).contains(bars[bar].voices[voice].events[event].pitches[pitch].key) { throw Pick.Refusal("A note under this line would leave the keyboard.") }
                    }
                    bars[bar].voices[voice].events[event].pitches.sort { $0.key < $1.key }
                }
            }
            draw(up, staff: own.staff, in: bar, from: from, to: to)
        }
    }

    /// The line alone, without its notes. What was there before and after it stays; gives what was there in its place.
    @discardableResult mutating func draw(_ up: Int, staff: Int, in bar: Int, from: Int, to: Int) -> [Octaves] {
        let whole = length(of: bar), old = (bars[bar].octaves ?? []).filter { $0.staff == staff && $0.from < to && $0.to ?? whole > from }.map { Octaves(staff: staff, from: max(from, $0.from), to: min(to, $0.to ?? whole), up: $0.up) }
        var lines = (bars[bar].octaves ?? []).flatMap { old -> [Octaves] in
            guard old.staff == staff else { return [old] }
            var before = old, after = old
            (before.to, after.from) = (min(old.to ?? whole, from), max(old.from, to))
            return (before.from < before.to! ? [before] : []) + (after.from < after.to ?? whole ? [after] : [])
        }
        if up != 0 { lines.append(Octaves(staff: staff, from: from, to: to < whole ? to : nil, up: up)) }
        bars[bar].octaves = lines
        bars[bar].sortSigns()
        return old
    }

    // MARK: Clefs

    /// For one note or bar from there to the next clef, for more of them as far as they go.
    private mutating func clef(_ sign: String, on choice: Pick, rereads: Bool) throws -> String {
        let old = self, begins = begins, line = sign == "G" ? 2 : 4
        var said = ""
        for staff in 0...1 {
            let mine = stretches(choice).filter { $0.staff == staff }
            guard let first = mine.first, let last = mine.last else { continue }
            let isOne = choice.bars.map { $0.count == 1 } ?? (chosen(choice).count == 1)
            let from = place(first.from).tick < 30 ? begins[place(first.from).bar] : first.from
            let changes: [(tick: Int, clef: Clef)] = bars.indices.flatMap { bar in old.bars[bar].clefs.filter { $0.staff == staff }.map { (begins[bar] + $0.tick, $0) } }
            let to = isOne ? changes.map(\.tick).filter { $0 > from }.min() ?? begins.last! : last.to
            func now(_ tick: Int) -> Clef { changes.last { $0.tick <= tick }?.clef ?? (staff == 0 ? .treble : .bass) }
            let after = now(to)
            for bar in bars.indices { bars[bar].clefs.removeAll { $0.staff == staff && begins[bar] + $0.tick >= from && begins[bar] + $0.tick < to } }
            let start = place(from)
            bars[start.bar].clefs.append(Clef(staff: staff, tick: start.tick, sign: sign, line: line))
            if to < begins.last!, !changes.contains(where: { $0.tick == to }) {
                let end = place(to)
                bars[end.bar].clefs.append(Clef(staff: staff, tick: end.tick, sign: after.sign, line: after.line))
            }
            // None twice in a row.
            var held = bars[0].clefs.first { $0.staff == staff && $0.tick == 0 } ?? (staff == 0 ? .treble : .bass)
            for bar in bars.indices {
                bars[bar].clefs.sort { ($0.tick, $0.staff) < ($1.tick, $1.staff) }
                bars[bar].clefs = bars[bar].clefs.filter { clef in
                    guard clef.staff == staff, bar > 0 || clef.tick > 0 else { return true }
                    defer { held = clef }
                    return clef.low != held.low || clef.sign != held.sign
                }
            }
            if rereads {
                let new = Clef(staff: staff, sign: sign, line: line)
                for bar in bars.indices where begins[bar] < to && begins[bar + 1] > from {
                    let key = key(at: bar)
                    for voice in bars[bar].voices.indices {
                        let starts = Self.starts(bars[bar].voices[voice].events, bar: ticks(of: bar)), own = bars[bar].voices[voice].staff
                        for event in bars[bar].voices[voice].events.indices where begins[bar] + starts[event] >= from && begins[bar] + starts[event] < to {
                            for index in bars[bar].voices[voice].events[event].pitches.indices {
                                var pitch = bars[bar].voices[voice].events[event].pitches[index]
                                guard (pitch.isAcross ? 1 - own : own) == staff else { continue }
                                let far = new.low - now(begins[bar] + starts[event]).low, isPlain = pitch.alter == key.sign(ofStep: pitch.step)
                                guard pitch.step + far >= 0 else { self = old; throw Pick.Refusal("In this clef a note would leave the keyboard.") }
                                pitch.step += far
                                if isPlain { pitch.alter = key.sign(ofStep: pitch.step) }
                                guard (21...108).contains(pitch.key) else { self = old; throw Pick.Refusal("In this clef a note would leave the keyboard.") }
                                bars[bar].voices[voice].events[event].pitches[index] = pitch
                            }
                        }
                    }
                }
            }
            let end = place(to, isEnd: true).bar
            said = "\(sign == "G" ? "Treble" : "Bass") clef in \(name(start.bar..<end + 1))."
        }
        return said
    }

    // MARK: Ornaments, and what stands at a note

    private static let turning: Set = ["trill-mark", "mordent", "inverted-mordent", "turn", "inverted-turn", "delayed-turn", "delayed-inverted-turn", "schleifer"]
    /// Marks of which a note has one at a time.
    private static func rivals(_ id: String) -> Set<String> {
        if turning.contains(id) { return turning }
        if let place = ["above ", "below "].first(where: id.hasPrefix) { return Set(["sharp", "natural", "flat", "double-sharp", "flat-flat"].map { place + $0 }) }
        if id.hasSuffix("arpeggiate") || id == "arpeggiate-down" { return ["arpeggiate", "arpeggiate-down", "non-arpeggiate"] }
        if id.hasPrefix("tremolo") { return Set((1...4).flatMap { ["tremolo-\($0)", "tremolo-to-\($0)"] }) }
        return ["staccato", "staccatissimo", "detached-legato"].contains(id) ? ["staccato", "staccatissimo", "detached-legato", "spiccato"] : ["accent", "strong-accent"].contains(id) ? ["accent", "strong-accent"] : [id]
    }

    /// Notes that are an ornament written out become one note with its sign; all others get the sign each.
    private mutating func mark(_ id: String, on choice: Pick, isOn: Bool) throws -> (choice: Pick, text: String?) {
        guard NoteSign.marks.contains(id) || id == "tremolo-3" else { throw Pick.Refusal("No such sign.") }
        let rests = id == "fermata" && choice.bars == nil, own = chosen(choice, rests: rests).filter { rests || !event($0.spot)!.pitches.isEmpty }
        guard !own.isEmpty else { throw Pick.Refusal("Choose a note: a rest has no such sign.") }
        if isOn {
            for note in own { change(note.spot) { event in event.marks.remove(id); if Self.turning.contains(id) { event.marks = event.marks.filter { !$0.hasPrefix("above ") && !$0.hasPrefix("below ") } } } }
            return (choice, nil)
        }
        if choice.bars == nil, Self.turning.contains(id) || id.hasPrefix("arpeggiate") || id.hasPrefix("tremolo") || id == "glissando" {
            var new: Set<Spot> = [], gone = 0, left: [Spot] = [], others: Set<String> = []
            // From the last run to the first one: the places before it stay.
            for run in runs(own.map(\.spot)).reversed() {
                if let made = collapse(run, id) {
                    new = Set(new.map { $0.bar == run[0].bar && $0.voice == run[0].voice ? Spot(bar: $0.bar, voice: $0.voice, event: $0.event - made.gone, pitch: nil) : $0 })
                    left = left.map { $0.bar == run[0].bar && $0.voice == run[0].voice ? Spot(bar: $0.bar, voice: $0.voice, event: $0.event - made.gone, pitch: nil) : $0 }
                    new.formUnion(made.spots)
                    gone += run.count
                    if made.id != id { others.insert(made.id) }
                } else { left += run }
            }
            if gone > 0 {
                if !left.isEmpty { _ = try each(id, left) }
                return (Pick(new.union(left)), "\(counted(gone, "note")) became \(new.count == 1 ? "one" : "\(new.count)") with \(others.isEmpty ? "this sign" : "the sign “\(others.compactMap { NoteSign.named[$0]?.name }.sorted().joined(separator: "” or “"))”, which stands for them").")
            }
        }
        return (choice, try each(id, own.map(\.spot)))
    }

    /// Those that can have the sign: chords for a rolled one, the first of two for what goes to the next note.
    private func fitting(_ id: String, _ spots: [Spot]) -> [Spot] {
        if id.hasSuffix("arpeggiate") || id == "arpeggiate-down" { return spots.filter { event($0)!.pitches.count > 1 } }
        // The neighbour of an ornament has it.
        if id.contains(" ") { return spots.filter { !event($0)!.marks.isDisjoint(with: Self.turning) } }
        if id.hasPrefix("tremolo-to") {
            let all = spots.filter { spot in event(after: spot).map { $0.bar == spot.bar && event($0)!.length == event(spot)!.length && !event($0)!.pitches.isEmpty && !event($0)!.isGrace && event(spot)!.length.type > 1 } ?? false }.sorted { ($0.bar, $0.voice, $0.event) < ($1.bar, $1.voice, $1.event) }
            return all.reduce(into: []) { out, spot in if out.last.map({ $0.bar != spot.bar || $0.voice != spot.voice || $0.event + 1 != spot.event }) ?? true { out.append(spot) } }
        }
        if id == "glissando" {
            // Over keys that lie between the two.
            let all = spots.filter { spot in !event(spot)!.isGrace && (follower(spot).map { abs(event($0)!.pitches.last!.step - (event(spot)!.pitches.last?.step ?? 0)) > 1 } ?? false) }
            return runs(all).compactMap(\.first)
        }
        return spots
    }

    private mutating func each(_ id: String, _ spots: [Spot]) throws -> String? {
        let fitting = fitting(id, spots)
        if fitting.isEmpty {
            throw Pick.Refusal(id.contains(" ") ? "This sign belongs to a trill, a mordent or a turn: put that in first." : id == "non-arpeggiate" ? "Choose a chord." : id.hasPrefix("arpeggiate") ? "A rolled chord needs two notes or more: choose all of its notes." : id == "glissando" ? "A glissando needs a note after it that is more than one step away."
                                 : "This tremolo needs two neighbours of the same length, shorter than a whole note, in one bar.")
        }
        for spot in fitting { change(spot) { $0.marks = $0.marks.subtracting(Self.rivals(id)).union([id]) } }
        return fitting.count == spots.count || id.hasPrefix("tremolo-to") || id == "glissando" || id.contains(" ") ? nil : "\(counted(spots.count - fitting.count, "single note")) left as \(spots.count - fitting.count == 1 ? "it was" : "they were")."
    }

    /// The one note that lasts so long, plain or in the tuplet of `own`.
    private static func length(_ ticks: Int, like own: Length) -> Length? {
        for (actual, normal) in [(1, 1), (own.actual, own.normal)] {
            for dots in 0...2 {
                for type in [1, 2, 4, 8, 16, 32] {
                    let new = Length(type: type, dots: dots, actual: actual, normal: normal)
                    if abs(new.ticks - Double(ticks)) < 1.5 { return new }
                }
            }
        }
        return nil
    }

    /// Chosen events of one voice in a bar that follow each other directly.
    private func runs(_ spots: [Spot]) -> [[Spot]] {
        spots.map { Spot(bar: $0.bar, voice: $0.voice, event: $0.event, pitch: nil) }.sorted { ($0.bar, $0.voice, $0.event) < ($1.bar, $1.voice, $1.event) }.reduce(into: []) { all, spot in
            if let last = all.last?.last, last.bar == spot.bar, last.voice == spot.voice, last.event + 1 == spot.event { all[all.count - 1].append(spot) } else { all.append([spot]) }
        }
    }

    /// What the notes of an ornament that is written out stand for: the chord or note, and those that follow it as small notes.
    static func meant(_ events: [Event], _ id: String, _ key: MusicKey) -> (pitches: [Pitch], from: Int, id: String, more: Set<String>, tail: [Event])? {
        guard events.count > 1, events.allSatisfy({ $0.gap == nil && !$0.pitches.isEmpty }) else { return nil }
        if id.hasPrefix("arpeggiate") {
            // Whole chords one after the other are no rolled one.
            guard events.contains(where: { $0.pitches.count == 1 }), !events.allSatisfy(\.isGrace) else { return nil }
            let all = events.flatMap(\.pitches), tops = events.map { $0.pitches.last!.key }
            guard Set(all.map(\.key)).count == all.count else { return nil }
            let isFalling = zip(tops, tops.dropFirst()).allSatisfy { $0 > $1 }
            guard isFalling || zip(tops, tops.dropFirst()).allSatisfy({ $0 < $1 }) else { return nil }
            return (all.sorted { $0.key < $1.key }, events.lastIndex { !$0.isGrace }!, isFalling ? "arpeggiate-down" : id, [], [])
        }
        if id == "tremolo-3" {
            guard events.count > 2, events.allSatisfy({ $0.pitches.map(\.key) == events[0].pitches.map(\.key) && $0.length.type >= 16 && !$0.isGrace }) else { return nil }
            return (events[0].pitches, 0, id, [], [])
        }
        guard turning.contains(id), events.allSatisfy({ $0.pitches.count == 1 }), events.filter({ !$0.isGrace && $0.length.type < 8 }).count <= 1 else { return nil }
        let steps = events.map { $0.pitches[0].step }, count = steps.count
        func found(_ id: String, _ place: Int, _ near: [Int], _ tail: Int = 0) -> (pitches: [Pitch], from: Int, id: String, more: Set<String>, tail: [Event])? {
            // The neighbour's own sign, where the key does not have it.
            let more = near.compactMap { place -> String? in
                let own = events[place].pitches[0]
                return own.alter == key.sign(ofStep: own.step) ? nil : Music.signs[own.alter].map { (own.step > steps[place == 0 ? 1 : place - 1] ? "above " : "below ") + $0 }
            }
            return (events[place].pitches, place, id, Set(more), events.suffix(tail).map { var own = $0; (own.isGrace, own.length) = (true, Length(type: 16)); own.marks = []; return own })
        }
        switch id {
        case "trill-mark":
            // At the end the note below and the note once more may follow.
            for tail in [0, 2] where count - tail >= (tail == 0 ? 3 : 4) {
                let body = Array(steps.dropLast(tail)), low = body.min()!, high = body.max()!
                guard high == low + 1, zip(body, body.dropFirst()).allSatisfy({ $0 != $1 }), tail == 0 || Array(steps.suffix(2)) == [low - 1, low] else { continue }
                let place = body.firstIndex(of: low)!, near = body.firstIndex(of: high)!
                return found(id, place, [near], tail)
            }
            return nil
        // The notes say which of the two signs it is, whichever was chosen.
        case "mordent", "inverted-mordent": return count == 3 && steps[0] == steps[2] && abs(steps[1] - steps[0]) == 1 ? found(steps[1] > steps[0] ? "inverted-mordent" : "mordent", events.lastIndex { !$0.isGrace && $0.pitches[0].step == steps[0] } ?? 0, [1]) : nil
        default:
            let main = steps.last!, around = Array(steps.dropLast(count == 5 && steps[0] == main ? 0 : 0))
            guard count == 4 && around[1] == main || count == 5 && around[0] == main && around[2] == main else { return nil }
            let first = around[count - 4], other = around[count - 2]
            return Set([first - main, other - main]) == [1, -1] ? found((id.hasPrefix("delayed") ? "delayed-" : "") + (first > main ? "turn" : "inverted-turn"), count - 1, [count - 4, count - 2]) : nil
        }
    }

    private mutating func collapse(_ run: [Spot], _ id: String) -> (spots: Set<Spot>, gone: Int, id: String)? {
        let bar = run[0].bar, voice = run[0].voice, first = run[0].event, all = bars[bar].voices[voice].events, events = Array(all[first..<first + run.count])
        // The time of all of them; what is too much in the bar is theirs.
        let over = max(0, Self.starts(all, bar: ticks(of: bar)).last! - ticks(of: bar))
        func time(_ events: [Event]) -> Int { Int(events.filter { !$0.isGrace }.reduce(0) { $0 + $1.length.ticks }.rounded()) }
        func written(_ ticks: Int) -> [Length] { Self.length(ticks, like: Length(type: 4, dots: 0, actual: 3, normal: 2)).map { [$0] } ?? Self.lengths(ticks) }
        var new: [Event], spots: Set<Spot> = [], own = id
        if id.hasPrefix("tremolo-to") || id == "glissando" {
            let isGlissando = id == "glissando"
            guard events.count > (isGlissando ? 2 : 3), events.allSatisfy({ !$0.isGrace && !$0.pitches.isEmpty && $0.gap == nil }) else { return nil }
            if isGlissando {
                let tops = events.map { $0.pitches.last!.step }
                guard zip(tops, tops.dropFirst()).allSatisfy({ $1 - $0 == 1 }) || zip(tops, tops.dropFirst()).allSatisfy({ $1 - $0 == -1 }) else { return nil }
            } else {
                guard events.count % 2 == 0, events[0].length.type >= 16, events.indices.allSatisfy({ events[$0].length == events[0].length && events[$0].pitches.map(\.key) == events[$0 % 2].pitches.map(\.key) }), events[0].pitches != events[1].pitches else { return nil }
            }
            let whole = time(isGlissando ? Array(events.dropLast()) : events) - over, parts = written(isGlissando ? whole : whole / 2)
            guard whole > 0, parts.count == 1 else { return nil }
            new = [events[0], isGlissando ? events.last! : events[1]]
            new[0].length = parts[0]
            if !isGlissando { new[1].length = parts[0] }
            new[0].marks = new[0].marks.subtracting(Self.rivals(id)).union([id])
            spots = [Spot(bar: bar, voice: voice, event: first, pitch: nil)]
        } else {
            guard let meant = Self.meant(events, id, key(at: bar)) else { return nil }
            own = meant.id
            var ticks = time(events)
            if ticks > over { ticks -= over }
            var main = events[meant.from]
            // A curve over the ornament alone goes with it.
            var ends = 0, open = 0
            let curves = events.flatMap { $0.slurs ?? [] }, alone = Set(curves.map(\.id)).filter { id in curves.count { $0.id == id } == 2 }, left = curves.filter { !alone.contains($0.id) }
            for event in events { for _ in 0..<event.slurEnds { if open > 0 { open -= 1 } else { ends += 1 } }; open += event.slurBegins }
            (main.pitches, main.isGrace, main.slurBegins, main.slurEnds, main.slurs) = (meant.pitches, false, open, ends, left.isEmpty ? nil : left)
            main.marks = events.reduce(into: Set<String>()) { $0.formUnion($1.marks) }.subtracting(Self.rivals(meant.id)).subtracting(["slash", "long"]).union([meant.id]).union(meant.more)
            let held = events.last!.pitches.filter(\.isTied).map(\.key)
            for index in main.pitches.indices { main.pitches[index].isTied = held.contains(main.pitches[index].key) }
            let parts = events.filter({ !$0.isGrace }).count == 1 && over == 0 ? [events.first { !$0.isGrace }!.length] : written(ticks)
            guard !parts.isEmpty else { return nil }
            new = parts.enumerated().map { place, length in
                var own = main
                own.length = length
                if place + 1 < parts.count { for index in own.pitches.indices { own.pitches[index].isTied = true } }
                if place > 0 { (own.marks, own.slurEnds, own.slurs) = ([], 0, nil); for index in own.pitches.indices { own.pitches[index].finger = nil } }
                if place + 1 < parts.count { own.slurBegins = 0 }
                return own
            } + meant.tail
            spots = [Spot(bar: bar, voice: voice, event: first, pitch: nil)]
        }
        bars[bar].voices[voice].events.replaceSubrange(first..<first + run.count, with: new)
        bars[bar].isRepaired = false
        return (spots, run.count - new.count, own)
    }

    /// Small notes, or large ones again. Their time goes to the note after them, or before them, unless the bar was too long.
    private mutating func grace(_ kind: String, on choice: Pick, isOn: Bool) throws -> (choice: Pick, text: String?) {
        let own = chosen(choice)
        guard !own.isEmpty else { throw Pick.Refusal("Choose a note: a rest cannot be a grace note.") }
        if !isOn, runs(own.map(\.spot)).contains(where: { run in !bars[run[0].bar].voices[run[0].voice].events.enumerated().contains { place, event in !event.isGrace && event.gap == nil && !own.contains { $0.spot == Spot(bar: run[0].bar, voice: run[0].voice, event: place, pitch: nil) } } }) {
            throw Pick.Refusal("A small note needs a note of full size in its bar.")
        }
        for run in runs(own.map(\.spot)) {
            let bar = run[0].bar, voice = run[0].voice, whole = ticks(of: bar), before = bars[bar].voices[voice].events
            if isOn {
                for spot in run { change(spot) { ($0.isGrace, $0.marks) = (false, $0.marks.subtracting(["slash", "long"])) } }
                continue
            }
            let new = run.filter { !before[$0.event].isGrace }, lost = Int(new.reduce(0) { $0 + before[$1.event].length.ticks }.rounded()), over = max(0, Self.starts(before, bar: whole).last! - whole)
            for spot in run {
                change(spot) { event in
                    if !event.isGrace { event.length = Length(type: run.count > 1 ? 16 : 8) }
                    event.isGrace = true
                    event.marks = event.marks.subtracting(["slash", "long"]).union([kind])
                    for index in event.pitches.indices { event.pitches[index].isTied = false }
                }
            }
            let left = lost - over, events = bars[bar].voices[voice].events
            guard left > 2 else { continue }
            let near = [events.indices.first { $0 > run.last!.event && !events[$0].isGrace && events[$0].gap == nil }, events.indices.last { $0 < run[0].event && !events[$0].isGrace && events[$0].gap == nil }].compactMap { $0 }
            for place in near {
                let own = events[place].length
                guard let length = Self.length(Int(own.ticks.rounded()) + left, like: own) else { continue }
                bars[bar].voices[voice].events[place].length = length
                break
            }
        }
        return (choice, nil)
    }
}
