import CoreGraphics
import Foundation

/// A sheet as the app shows and judges it.
struct Engraving {
    /// A note of the drawing in the sheet; `pitch` is nil for a rest.
    struct Spot: Hashable {
        var bar: Int, voice: Int, event: Int, pitch: Int?
        var place: Sheet.Place { Sheet.Place(bar: bar, voice: voice, event: event) }
    }
    let piece: Piece
    /// One for each note of the piece.
    let spots: [Spot]
    /// The bars of each line.
    let lines: [Range<Int>]
    /// Bars that cannot be drawn, shown empty.
    var missing: Set<Int> = []
    /// Why each of them cannot be drawn, for the log.
    var reasons: [Int: String] = [:]
    /// Bars that are drawn, but not as the engraver should have done it, and why, for the log.
    var unread: [Int: String] = [:]
}

/// The rule for octave lines in questions; that for engraved music stands in Engraver.swift.
enum OctaveLine {
    /// How many octaves nearer to the staff notes that sound together are written: where one lies beyond so many ledger lines above the upper staff or below the lower
    /// one, and the others stay on the staff or next to it. `steps`: from the lowest line of the staff. Below 0: under a line.
    static func up(_ steps: [Int], isUpper: Bool, beyond ledgers: Int) -> Int {
        guard let low = steps.min(), let high = steps.max() else { return 0 }
        let far = isUpper ? high - 9 - 2 * ledgers : -1 - 2 * ledgers - low
        let own = (0...max(0, (far + 6) / 7)).last { $0 == 0 || (isUpper ? low - 7 * $0 >= -2 : high + 7 * $0 <= 10) }!
        return isUpper ? own : -own
    }
}

extension Sheet {
    /// The bars of each line are as many as fit, `most` at the most; a new key or metre begins a new line, but for `flows`. A bar with more notes than
    /// a line has room for goes over several. `tolerant`: so does one that cannot be drawn on one line for another reason, in place of an error.
    /// `flows`: key and metre may change within a line. `empty`: also the rests of a voice that has nothing else, beside another one. `stops`: bars that begin a line in any case.
    /// `single`: one staff, for music of the right hand alone.
    /// `above`: another one's part of the same bars, on one staff over these two; its notes have the voices from 100 on.
    func engraved(_ engraver: Engraver, most: Int = 4, exercise: Int = 0, tolerant: Bool = false, flows: Bool = false, empty: Bool = false, stops: Set<Int> = [], single: Bool = false, above: Sheet? = nil) throws -> Engraving {
        var sheet = self, reasons: [Int: String] = [:]
        while true {
            do {
                var out = try sheet.engrave(engraver, most, exercise, tolerant, flows, empty, stops, single, above)
                (out.missing, out.reasons) = (Set(reasons.keys), reasons)
                for (what, bars) in [("not drawn", reasons), ("drawn without being read back", out.unread)] where !bars.isEmpty {
                    log.error("\(self.title, privacy: .public), \(what, privacy: .public): \(bars.sorted { $0.key < $1.key }.map { "\(self.name($0.key..<$0.key + 1)), \($0.value)" }.joined(separator: "; "), privacy: .public)")
                }
                return out
            } catch let error as Broken {
                guard tolerant, reasons[error.bar] == nil else { throw error.reason }
                (sheet.bars[error.bar].voices, reasons[error.bar]) = (Bar().voices, "\(error.reason)")
            }
        }
    }

    /// An extract on one line, or on two where it is too wide, and more where one of its bars is. A new signature begins a new line.
    static func engraved(_ music: Music, _ layout: Music.Layout = .two, _ engraver: Engraver, exercise: Int = 0, key: MusicKey) throws -> Piece {
        let isMoving = music.root.every("tremolo").contains { $0.attributes["type"] == "start" }, isOneKey = music.root.every("key").count < 2
        if isOneKey, !isMoving {
            do { return try engraver.engrave(try music.opened(layout), exercise: exercise, key: key) } catch is Engraver.Wide where layout == .two {}
        }
        var sheet = try Sheet(music.folded.root)
        sheet.isMinor = key.isMinor
        return try sheet.engraved(engraver, most: isOneKey && !isMoving ? (sheet.bars.count + 1) / 2 : sheet.bars.count, exercise: exercise, flows: true).piece
    }

    // MARK: A bar over several lines

    /// Where in its bar each event of a voice stands: a long run of small notes takes the time between the notes around it.
    private static func places(_ events: [Event], bar whole: Int) -> [Int] {
        var out = starts(events, bar: whole), run: [Int] = [], from = 0
        func spread(to end: Int) {
            if run.count >= 16 { for (number, event) in run.enumerated() { out[event] = from + (end - from) * (number + 1) / (run.count + 1) } }
            run = []
        }
        for (index, event) in events.enumerated() {
            if event.isGrace { run.append(index); continue }
            spread(to: out[index])
            from = out[index]
        }
        spread(to: whole)
        return out
    }

    /// The times in a bar at which notes stand, with the number of places that they take there: small notes stand before one another.
    private func moments(_ bar: Int) -> [(tick: Int, places: Int)] {
        let whole = ticks(of: bar)
        var out: [Int: Int] = [:]
        for voice in bars[bar].voices {
            var own: [Int: Int] = [:], last = 0
            for (event, place) in zip(voice.events, Self.places(voice.events, bar: whole)) where event.gap == nil {
                // Small notes at the bar's end stand after its last note.
                if place < whole { last = place }
                own[last, default: 0] += 1
            }
            out.merge(own) { max($0, $1) }
        }
        return out.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    /// So many places are clear of one another on a line.
    private static let room = 64

    /// Where the lines of a bar end, all filled alike, on a beat if there is one near.
    private func breaks(_ bar: Int, _ parts: Int) -> [Int] {
        let moments = moments(bar), sum = moments.reduce(0) { $0 + $1.places }
        if parts >= moments.count { return moments.dropFirst().map(\.tick) }
        var out: [Int] = [], before: [(tick: Int, count: Int)] = [], count = 0
        for own in moments { before.append((own.tick, count)); count += own.places }
        for part in 1..<max(1, parts) {
            func cost(_ own: (tick: Int, count: Int)) -> Double { abs(Double(own.count) - Double(sum * part) / Double(parts)) + (own.tick % 480 == 0 ? 0 : 0.2 * Double(sum) / Double(parts)) }
            if let best = before.filter({ $0.tick > out.last ?? 0 }).min(by: { cost($0) < cost($1) }) { out.append(best.tick) }
        }
        return out
    }

    /// The part of a bar between two times, as if it were the bar. What stands outside is silence, so that every event keeps its number.
    private func part(_ bar: Int, _ from: Int, _ to: Int) -> Sheet {
        var out = self
        let whole = ticks(of: bar), isLast = to >= whole
        for v in bars[bar].voices.indices {
            let starts = Self.starts(bars[bar].voices[v].events, bar: whole), places = Self.places(bars[bar].voices[v].events, bar: whole)
            for (e, event) in bars[bar].voices[v].events.enumerated() where event.gap != nil || places[e] < from || places[e] >= to && !isLast {
                out.bars[bar].voices[v].events[e] = Event(gap: event.isGrace ? 0 : max(0, min(starts[e + 1], to) - max(starts[e], from)))
            }
        }
        let clefs = bars[bar].clefs, signs = bars[bar].signs ?? []
        out.bars[bar].clefs = (0...1).map { staff in var own = clefs.last { $0.staff == staff && $0.tick <= from } ?? clef(staff, at: bar); own.tick = 0; return own }
            + clefs.filter { from < $0.tick && $0.tick < to }.map { var own = $0; own.tick -= from; return own }
        // A hairpin or a pedal line that is open goes on, one that has ended does not begin again.
        let hairpins = Dictionary(signs.filter { $0.isHairpin && $0.tick < from }.map { ($0.number, $0) }) { $1 }.values.sorted { $0.number < $1.number }
        let here = (hairpins + signs.filter { $0.tick >= from && ($0.tick < to || isLast) }).map { var own = $0; own.tick = max(0, own.tick - from); return own }
        out.bars[bar].signs = from > 0 ? here.compactMap { $0.parted.after } : here
        if from > 0, let own = pedalLine(at: bar, from), !here.contains(where: { $0.isPedal && $0.tick == 0 }) { out.bars[bar].signs = [own] + (out.bars[bar].signs ?? []) }
        out.bars[bar].octaves = bars[bar].octaves?.compactMap { own in
            let end = min(own.to ?? whole, to)
            return max(own.from, from) < end ? Octaves(staff: own.staff, from: max(own.from, from) - from, to: end < to ? end - from : nil, up: own.up) : nil
        }
        out.bars[bar].ticks = to - from
        if from > 0 { out.bars[bar].opens = nil }
        if !isLast {
            (out.bars[bar].closes, out.bars[bar].edge) = (nil, "none")
            // As if the rest of the bar were the next one, after the last bar too.
            if bar + 1 == bars.count { out.bars.append(Bar()) }
            out.bars[bar + 1].signs = signs.filter { $0.tick == to }.map { var own = $0; own.tick = 0; return own }
        }
        return out
    }

    /// The slurs of a bar for one of its parts: over the edge they begin or end with the first or last note there of their voice.
    private func slurs(_ all: [Slur], of bar: Int, from: Int, in part: Sheet) -> [Slur] {
        func isIn(_ place: Place) -> Bool { !part.bars[bar].voices[place.voice].events[place.event].pitches.isEmpty }
        func isBefore(_ place: Place) -> Bool { place.bar < bar || place.bar == bar && !isIn(place) && Self.places(bars[bar].voices[place.voice].events, bar: ticks(of: bar))[place.event] < from }
        func edge(_ place: Place, first: Bool) -> Place? {
            let events = part.bars[bar].voices[place.voice].events, all = events.indices.filter { !events[$0].pitches.isEmpty }, plain = all.filter { !events[$0].isGrace }, notes = plain.isEmpty ? all : plain
            return (first ? notes.first : notes.last).map { Place(bar: bar, voice: place.voice, event: $0) }
        }
        return all.compactMap { own in
            guard own.from.bar <= bar, own.to.bar >= bar, !isBefore(own.to), own.from.bar < bar || isIn(own.from) || isBefore(own.from) else { return nil }
            let begin = own.from.bar < bar || isIn(own.from) ? own.from : edge(own.from, first: true), end = own.to.bar > bar || isIn(own.to) ? own.to : edge(own.to, first: false)
            guard let begin, let end, begin != end else { return nil }
            return Slur(from: begin, to: end)
        }
    }

    /// A bar that cannot be drawn.
    private struct Broken: Error { let bar: Int, reason: Error }

    private func engrave(_ engraver: Engraver, _ most: Int, _ exercise: Int, _ tolerant: Bool, _ flows: Bool, _ empty: Bool, _ stops: Set<Int>, _ single: Bool, _ above: Sheet?) throws -> Engraving {
        var pieces: [Piece] = [], spots: [Engraving.Spot] = [], lines: [Range<Int>] = [], broken: [(line: Int, spot: Engraving.Spot, next: Engraving.Spot)] = []
        var first = 0, full = 0.0, rows: [Engraving.Spot: Int] = [:], split: Set<Int> = [], unread: [Int: String] = [:]
        let held = self.ties(), slurs = self.slurs, others = above?.ties() ?? [:]
        // The fuller one of the two parts says how much room a bar takes, and where it is broken.
        func crowd(_ sheet: Sheet, _ bar: Int) -> Int { sheet.moments(bar).reduce(0) { $0 + $1.places } }
        let places = bars.indices.map { bar in max(crowd(self, bar), above.map { crowd($0, bar) } ?? 0) }, crowds = places.map { max(1, ($0 + Self.room - 1) / Self.room) }, stops = stops.union(bars.indices.filter { crowds[$0] > 1 }.flatMap { [$0, $0 + 1] })

        // Movements stand by themselves: only the last line of each may be shorter than the page is wide.
        let heads = Set(movements.map(\.lowerBound) + [bars.count])
        /// The part of a full bar: half a bar before a repeat sign asks for half of the room, in every metre.
        func width(_ bar: Int) -> Double { Double(ticks(of: bar)) / Double(max(1, self.time(at: bar).ticks)) }

        /// A bar over so many lines.
        func parts(_ bar: Int, _ count: Int, checks: Bool) throws -> [(Piece, [Engraving.Spot])] {
            let fuller = above.flatMap { crowd($0, bar) > crowd(self, bar) ? $0 : nil } ?? self, edges = [0] + fuller.breaks(bar, count) + [ticks(of: bar)]
            return try zip(edges, edges.dropFirst()).map { from, to in
                let own = part(bar, from, to)
                var (music, notes) = try own.music(bar..<bar + 1, ties: held, slurs: self.slurs(slurs, of: bar, from: from, in: own), empty: empty, isPlain: above != nil, continues: from > 0)
                if let theirs = above?.part(bar, from, to) { try own.add(theirs, others, bar..<bar + 1, to: music, &notes) }
                return (try engraver.engrave(single ? music.alone() : music, exercise: exercise, key: key(at: bar), keeps: empty, checks: checks), notes)
            }
        }
        /// A bar that has no room on one line, or cannot be drawn there: over more lines, at last without a look at what is drawn.
        func alone(_ bar: Int, _ reason: Error?) throws {
            var reason = reason, own: [(Piece, [Engraving.Spot])]?
            for checks in tolerant ? [true, false] : [true] {
                for count in [1, 2, 4].map({ $0 * crowds[bar] }) where own == nil && (reason == nil || !checks || count > 1) && (tolerant || reason == nil || reason is Engraver.Wide) {
                    do { own = try parts(bar, count, checks: checks) } catch { reason = reason ?? error }
                }
                if own != nil, !checks { unread[bar] = reason.map { "\($0)" } }
            }
            guard let own else { throw Broken(bar: bar, reason: reason!) }
            for (piece, notes) in own {
                pieces.append(piece)
                for spot in notes { rows[spot] = lines.count }
                spots += notes
                lines.append(bar..<bar + 1)
            }
            if own.count > 1 { split.insert(bar) }
            full = max(full, width(bar))
            first = bar + 1
        }
        while first < bars.count {
            if crowds[first] > 1 { try alone(first, nil); continue }
            // The one beat after a passage stands on its last line.
            let most = first + most + 1 == bars.count && ticks(of: bars.count - 1) < time(at: bars.count - 1).ticks ? most + 1 : most
            let last = (first + 1..<bars.count).first { heads.contains($0) || stops.contains($0) || !flows && (bars[$0].sharps.map { $0 != sharps(at: first) } ?? false || bars[$0].time.map { $0 != time(at: first) } ?? false) || bars[$0].signs?.contains { $0.name == "movement" && $0.tick == 0 } == true } ?? bars.count
            if heads.contains(first) { full = 0 }
            // Before a line that has to begin within a movement the last two lines share their bars, so that none stands alone over the whole width.
            let end = last - first <= most ? last : first + (heads.contains(last) || last - first >= 2 * most ? most : (last - first + 1) / 2)
            var number = end - first
            while true {
                do {
                    var (music, own) = try music(first..<first + number, ties: held, slurs: slurs, empty: empty, isPlain: above != nil)
                    if let above { try add(above, others, first..<first + number, to: music, &own) }
                    if single { music = music.alone() }
                    // Fewer bars at the end of a movement are as wide as those on the lines before, and the rest of the line stays empty; so does half of it beside a single bar.
                    let here = (first..<first + number).reduce(0) { $0 + width($1) }, isAlone = number == 1 && (most > 1 || bars.count == 1)
                    let share = !isAlone && !heads.contains(end) ? 1 : full > 0 ? here / full : isAlone ? 0.5 : 1
                    var piece: Piece?
                    for wide in number < end - first ? [] : number > 1 ? [1, 1.35] : [1, 1.35, 1.8, 2.5] where piece == nil && wide * share < 0.8 && (number > 1 || Double(places[first]) <= wide * share * Double(Self.room)) {
                        do {
                            let own = try engraver.engrave(music, exercise: exercise, key: key(at: first), share: wide * share, keeps: empty)
                            // The words of a bar can take the room of its notes.
                            if own.least(own.lines[0]) >= 1 { piece = own }
                        } catch {}
                    }
                    pieces.append(try piece ?? engraver.engrave(music, exercise: exercise, key: key(at: first), keeps: empty))
                    full = max(full, here)
                    for spot in own { rows[spot] = lines.count }
                    spots += own
                    lines.append(first..<first + number)
                    first += number
                    break
                } catch is Engraver.Wide where number > 1 { number -= 1 } catch {
                    if number > 1, tolerant { number = (number + 1) / 2 } else {
                        try alone(first, error)
                        break
                    }
                }
            }
        }
        // The voices of the part above count from 100.
        func high(_ spot: Engraving.Spot) -> Engraving.Spot { var own = spot; own.voice += 100; return own }
        for (from, to) in held.map({ ($0.key, $0.value) }) + others.map({ (high($0.key), high($0.value)) }) { if let row = rows[from], let next = rows[to], row != next { broken.append((row, from, to)) } }
        // A bar shorter than its metre at the beginning is an upbeat.
        let time = time(at: 0), upbeat = ticks(of: 0) < time.ticks ? ticks(of: 0) : 0
        var piece = Piece(lines: pieces)
        var notes = piece.notes
        // Over the end of a line within its bar a note sounds on, and under a slur a line's last note is no end.
        for index in spots.indices where split.contains(spots[index].bar) && spots[index].pitch != nil && notes[index].touch != .grace {
            let theirs = spots[index].voice >= 100 ? above : nil, voice = spots[index].voice - (theirs == nil ? 0 : 100), voices = (theirs ?? self).bars[spots[index].bar].voices
            let spot = spots[index], own = notes[index], edge = piece.lines[rows[spot]!].end, end = begins[spot.bar] + Self.starts(voices[voice].events, bar: ticks(of: spot.bar))[spot.event + 1]
            func change(_ index: Int, end: Int? = nil, touch: Piece.Touch? = nil) { let own = notes[index]; notes[index] = Piece.Note(key: own.key, start: own.start, end: end ?? own.end, staff: own.staff, voice: own.voice, touch: touch ?? own.touch, row: own.row, ties: own.ties, marks: own.marks, ornament: own.ornament, leans: own.leans) }
            // One that is tied to the note before it has no time of its own.
            if end > edge, let long = own.end > own.start ? index : notes.indices.first(where: { notes[$0].key == own.key && notes[$0].start < own.start && notes[$0].end == edge }), notes[long].end == edge { change(long, end: end) }
            if theirs == nil, own.touch == .plain, own.end > own.start, slurs.contains(where: { ($0.from.bar, $0.from.event) <= (spot.bar, spot.event) && (spot.bar, spot.event) < ($0.to.bar, $0.to.event) && lane($0.from.bar, $0.from.voice) == lane(spot.bar, spot.voice) }) { change(index, touch: .legato) }
        }
        // Under a slur that goes on in the next line, a line's last note is no end.
        for line in lines.dropLast() {
            for own in slurs where own.from.bar < line.upperBound && own.to.bar >= line.upperBound {
                let lane = lane(own.from.bar, own.from.voice)
                guard let last = spots.last(where: { $0.bar == line.upperBound - 1 && $0.voice < 100 && $0.pitch != nil && self.lane($0.bar, $0.voice) == lane }) else { continue }
                let voice = last.voice
                for index in spots.indices where spots[index].bar == last.bar && spots[index].voice == voice && spots[index].event == last.event && notes[index].touch == .plain && notes[index].end > notes[index].start {
                    let own = notes[index]
                    notes[index] = Piece.Note(key: own.key, start: own.start, end: own.end, staff: own.staff, voice: own.voice, touch: .legato, ties: own.ties, marks: own.marks, ornament: own.ornament, leans: own.leans)
                }
            }
        }
        piece = Piece(exercise: exercise, key: key(at: 0), beats: time.beats, unit: time.unit, upbeat: upbeat, ticks: piece.ticks, notes: notes, lines: piece.lines, signs: piece.signs, swings: swings, isEither: either == true && swings.isEmpty)
        piece = piece.tied(broken.compactMap { tie in
            guard let a = spots.firstIndex(of: tie.spot), let b = spots.firstIndex(of: tie.next) else { return nil }
            return (tie.line, a, b)
        })
        // Where a line has one note alone of a slur, there is a short curve beside it.
        piece = piece.slurred(lines.enumerated().flatMap { number, line in
            slurs.compactMap { own in
                guard !split.contains(line.lowerBound), own.from.bar < line.lowerBound || own.to.bar >= line.upperBound, let part = clipped(own, to: line), part.from == part.to else { return nil }
                return (number, Set(spots.indices.filter { spots[$0].place == part.from && spots[$0].pitch != nil }), own.from.bar < line.lowerBound)
            }
        })
        piece.extras = extras
        piece.counted = zip(begins, metres).map { ($0, $1) }
        return Engraving(piece: piece, spots: spots, lines: lines, unread: unread)
    }

    /// Each tied note with the one that holds it on: in the same voice, or in another one of the staff.
    private func ties() -> [Engraving.Spot: Engraving.Spot] {
        struct Place: Hashable { let start: Int, key: Int }
        var all: [Place: [Engraving.Spot]] = [:], open: [(spot: Engraving.Spot, end: Int, key: Int)] = [], begun = 0
        for (number, bar) in bars.enumerated() {
            let whole = ticks(of: number)
            for (v, voice) in bar.voices.enumerated() {
                let starts = Self.starts(voice.events, bar: whole)
                for (e, event) in voice.events.enumerated() where !event.isGrace {
                    for (p, pitch) in event.pitches.enumerated() {
                        let spot = Engraving.Spot(bar: number, voice: v, event: e, pitch: p)
                        all[Place(start: begun + starts[e], key: pitch.key), default: []].append(spot)
                        if pitch.isTied { open.append((spot, begun + starts[e + 1], pitch.key)) }
                    }
                }
            }
            begun += whole
        }
        var out: [Engraving.Spot: Engraving.Spot] = [:]
        for (spot, end, key) in open {
            let next = all[Place(start: end, key: key)] ?? []
            if let own = next.first(where: { $0.voice == spot.voice }) ?? next.first { out[spot] = own }
        }
        return out
    }

    /// All of it as MusicXML.
    func whole() throws -> Node { try fitted.music(0..<bars.count, ties: fitted.ties(), slurs: slurs, empty: true, isFile: true).0.root }

    /// The same as a file, which reads back the same.
    func file() throws -> Data {
        let root = try whole()
        root.children.insert(contentsOf: [Node("work", [:], [Node("work-title", text: title)]), Node("identification", [:], [Node("creator", ["type": "composer"], text: composer), Node("encoding", [:], [Node("software", text: Self.program)])])], at: 0)
        return Data(("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" + root.xml).utf8)
    }

    /// Bars as MusicXML for one line, and what each of its notes is here. `isFile`: for other programs, and for this one to read again. `isPlain`: without octave lines, beside another one's part.
    private func music(_ range: Range<Int>, ties: [Engraving.Spot: Engraving.Spot], slurs all: [Slur]? = nil, empty: Bool = false, isFile: Bool = false, isPlain: Bool = false, continues: Bool = false) throws -> (Music, [Engraving.Spot]) {
        let part = Node("part", ["id": "P1"]), root = Node("score-partwise", ["version": "4.0"], [Node("part-list", [:], [Node("score-part", ["id": "P1"], [Node("part-name")])]), part])
        var spots: [Engraving.Spot] = [], octaves: [Int] = [], begun = 0, open: [Int: Int] = [:]
        let metres = metres
        // The slurs of each event by numbers, the same one again only where the slur before it has ended, also in the order of the file: in an earlier bar, or
        // before it in its voice. Hairpins that the line before left open go on from its first note, each at its own staff.
        var curves: [Place: (stops: [Int], starts: [Int])] = [:], hairpins: [Int: Sign] = [:], numbers: [Slur] = []
        for own in slurs(in: range, of: all).sorted(by: { ($0.from, $0.to) < ($1.from, $1.to) }) {
            let bar = own.from.bar, voice = own.from.voice
            let index = numbers.firstIndex { $0.to.bar < bar || $0.to.bar == bar && $0.to.event < own.from.event && [$0.from, $0.to, own.to].allSatisfy { $0.bar != bar || $0.voice == voice } } ?? numbers.count
            if index < numbers.count { numbers[index] = own } else { numbers.append(own) }
            curves[own.from, default: ([], [])].starts.append(index + 1)
            curves[own.to, default: ([], [])].stops.append(index + 1)
        }
        for bar in bars[..<range.lowerBound] {
            for sign in bar.signs ?? [] where sign.isHairpin { hairpins[sign.number] = sign.name == "stop" ? nil : sign }
        }
        // The glissandos of each voice that go to its next note.
        var glides: [Int: [String]] = [:], crosses = false
        let drawn = isFile || isPlain ? [] : octaveLines(range)
        for own in drawn { octaves += [own.begin, own.end, own.staff, own.up] }
        let stops = Set(ties.filter { range.contains($0.key.bar) && range.contains($0.value.bar) }.map(\.value)), sharps = sharps(at: range.lowerBound)
        for number in range {
            let bar = bars[number], whole = ticks(of: number), measure = Node("measure", ["number": "\(number + 1 - (isFile ? bars[...number].lastIndex { $0.isFirst == true } ?? 0 : 0))"])
            var now = 0
            func text(_ clef: Clef) -> Node {
                Node("clef", ["number": "\(clef.staff + 1)"], [Node("sign", text: clef.sign), Node("line", text: "\(clef.line)")])
            }
            func go(to tick: Int) {
                if tick < now { measure.children.append(Node("backup", [:], [Node("duration", text: "\(now - tick)")])) }
                if tick > now { measure.children.append(Node("forward", [:], [Node("duration", text: "\(tick - now)")])) }
                now = tick
            }
            if number == range.lowerBound {
                let time = time(at: number), isNew = !continues && (number == 0 || bar.time != nil && bar.time != self.time(at: number - 1))
                measure.children.append(Node("attributes", [:], [
                    Node("divisions", text: "480"), Node("key", [:], [Node("fifths", text: "\(sharps)")] + (isFile ? [Node("mode", text: isMinor ? "minor" : "major")] : [])),
                    Node("time", (isNew ? [:] : ["print-object": "no"]).merging(time.sign) { a, _ in a }, [Node("beats", text: "\(time.beats)"), Node("beat-type", text: "\(time.unit)")]), Node("staves", text: "2"),
                    text(clef(0, at: number)), text(clef(1, at: number))]))
            } else {
                let new = bar.clefs.filter { $0.tick == 0 && $0 != lastClef($0.staff, before: number) }
                let time = bar.time.map { $0 == self.time(at: number - 1) ? [] : [Node("time", $0.sign, [Node("beats", text: "\($0.beats)"), Node("beat-type", text: "\($0.unit)")])] } ?? []
                let key = bar.sharps.map { $0 != self.sharps(at: number - 1) } ?? false ? [Node("key", [:], [Node("fifths", text: "\(bar.sharps!)")])] : []
                if !new.isEmpty || !time.isEmpty || !key.isEmpty { measure.children.append(Node("attributes", [:], key + time + new.map(text))) }
            }
            if isFile, number == 0 { measure.children.append(Node("sound", ["tempo": "\(tempo)"])) }
            if isFile, let swing = bar.swing { measure.children.append(Sign(name: "tempo", staff: 0, tick: 0, text: Piece.Swing(tick: 0, unit: swing).name).node()) }
            let ending = bar.ending, begins = ending != nil && (number == range.lowerBound || bars[number - 1].ending != ending), ends = ending != nil && (number + 1 == range.upperBound || bars[number + 1].ending != ending)
            // For other programs the times by their numbers; the page has them as they are written.
            let written = ending.map { $0.last?.isNumber == true ? $0 + "." : $0 } ?? "", times = isFile ? Self.passes(ending ?? "").map(String.init).joined(separator: ",") : written
            if bar.opens == true || begins {
                measure.children.append(Node("barline", ["location": "left"], (bar.opens == true ? [Node("bar-style", text: "heavy-light")] : []) + (begins ? [Node("ending", ["number": times, "type": "start"], text: written)] : [])
                                             + (bar.opens == true ? [Node("repeat", ["direction": "forward"])] : [])))
            }
            var changes = bar.clefs.filter { $0.tick > 0 && $0.tick < whole }
            // Octave lines of its own; the engraver adds others.
            let shifts = (bar.octaves ?? []).filter { $0.from < whole }.map { (staff: $0.staff, from: $0.from, to: min(whole, $0.to ?? whole), up: $0.up) }
            if number == range.lowerBound {
                for (own, sign) in hairpins.sorted(by: { $0.key < $1.key }) where !(bar.signs ?? []).contains(where: { $0.tick == 0 && $0.number == own && $0.isHairpin }) {
                    measure.children.append(Sign(name: sign.name, number: own, staff: sign.staff, tick: 0).node())
                    open[own] = sign.staff
                }
            }
            // A hairpin that goes on in the next line ends with this one.
            // In a file an octave line begins right before its first note and ends right after its last: some programs go by the order there, not by the time.
            var later: [(tick: Int, staff: Int, node: Node)] = []
            for own in isFile ? shifts : [] {
                func shift(_ type: String) -> Node { Node("direction", [:], [Node("direction-type", [:], [Node("octave-shift", ["type": type, "size": "\(7 * abs(own.up) + 1)", "number": "\(own.staff + 1)"])]), Node("staff", text: "\(own.staff + 1)")]) }
                if !(own.from == 0 && number > 0 && bars[number - 1].octaves?.contains { $0.staff == own.staff && $0.to == nil && $0.up == own.up } == true) {
                    if own.from == 0 { measure.children.append(shift(own.up > 0 ? "down" : "up")) } else { later.append((own.from, own.staff, shift(own.up > 0 ? "down" : "up"))) }
                }
                if own.to < whole || !(number + 1 < bars.count && bars[number + 1].octaves?.contains { $0.staff == own.staff && $0.from == 0 && $0.up == own.up } == true) { later.append((own.to, own.staff, shift("stop"))) }
            }
            func shift(to tick: Int, _ staff: Int?) {
                for own in later where own.tick <= tick && (staff == nil || own.staff == staff) {
                    go(to: own.tick)
                    measure.children.append(own.node)
                }
                later.removeAll { $0.tick <= tick && (staff == nil || $0.staff == staff) }
            }
            // One between the staves has its room from a hairpin that is not drawn (Engraver.swift).
            for (index, own) in drawn.enumerated() where own.up.signum() == (own.staff == 0 ? -1 : 1) {
                func room(_ type: String, _ tick: Int) {
                    go(to: tick - begun)
                    measure.children.append(Node("direction", ["placement": own.staff == 0 ? "below" : "above"], [Node("direction-type", [:], [Node("wedge", ["type": type, "number": "\(14 + own.staff)", "id": "octave-\(index)"])]), Node("staff", text: "\(own.staff + 1)")]))
                }
                if begun < own.end, own.end <= begun + whole, own.begin < begun { room("stop", own.end) }
                if begun <= own.begin, own.begin < begun + whole { room("crescendo", own.begin) }
                if begun <= own.begin, own.end <= begun + whole { room("stop", own.end) }
            }
            // One that stands behind the end, as in a bar that was read too long, comes at the end: none is lost.
            for var sign in isFile ? bar.signs ?? [] : signs(number, on: range, continues: continues) {
                sign.tick = min(sign.tick, whole)
                let isStop = sign.name == "stop"
                if isStop, open.removeValue(forKey: sign.number) == nil { continue }
                // Longer than a line: the rest would not be seen, and pushes the notes together.
                if !isFile, let text = sign.text, text.count > 110 { sign.text = text.prefix(109) + "…" }
                go(to: sign.tick)
                if sign.isHairpin, !isStop { open[sign.number] = sign.staff }
                measure.children.append(sign.node())
            }
            if number == range.upperBound - 1, !isFile {
                go(to: whole)
                open.sorted { $0.key < $1.key }.forEach { measure.children.append(Sign(name: "stop", number: $0.key, staff: $0.value, tick: whole).node()) }
            }
            // The clefs of a staff stand in one voice, in the order of their times, one that begins something at each of them: behind a longer note a clef would come too late.
            // Where there is none, or it begins on the other staff, they have a voice of their own that is not seen; so they do beside a rest that only fills the staff.
            let homes = (0...1).map { staff -> Int? in
                let ticks = Set(changes.filter { $0.staff == staff }.map(\.tick))
                return bar.voices.indices.first { v in
                    let events = bar.voices[v].events
                    return bar.voices[v].staff == staff && events.first { $0.gap == nil }?.pitches.first?.isAcross != true
                        && ticks.isSubset(of: zip(events, Self.starts(events, bar: whole)).filter { $0.0.gap == nil && !$0.0.isGrace }.map(\.1))
                }
            }
            // There at a time that plain rests reach, before the note: a rounded one could come after it.
            let onsets = bar.voices.flatMap { Self.starts($0.events, bar: whole) }
            for (i, clef) in changes.enumerated() where !isFile && homes[clef.staff] == nil {
                let plain = clef.tick / 15 * 15
                if plain > onsets.filter({ $0 < clef.tick }).max() ?? 0 { changes[i].tick = plain }
            }
            // Verovio puts a clef after the note or rest that ends there or next, in every voice of its staff: there a voice that is
            // silent for a while has rests that are not seen.
            let places = changes
            let turns = (0...1).map { staff in !isFile && !changes.filter { $0.staff == staff }.isEmpty || !isFile && number + 1 < range.upperBound && bars[number + 1].clefs.contains { $0.staff == staff && $0.tick == 0 } }
            func wait(to tick: Int, _ name: String, _ staff: Int) {
                func rest(_ type: String, _ ticks: Int, inThree: Bool = false) {
                    let around = !inThree ? [] : [Node("time-modification", [:], [Node("actual-notes", text: "3"), Node("normal-notes", text: "2")])]
                    let bracket = !inThree ? [] : [Node("notations", [:], ["start", "stop"].map { Node("tuplet", ["type": $0, "bracket": "no", "show-number": "none"]) })]
                    measure.children.append(Node("note", ["print-object": "no"], [Node("rest"), Node("duration", text: "\(ticks)"), Node("voice", text: name), Node("type", text: type)] + around + [Node("staff", text: "\(staff + 1)")] + bracket))
                    now += ticks
                }
                // A step that no plain rest fills Verovio takes for another length.
                if turns[staff] || (tick - now) % 15 != 0 {
                    for stop in places.filter({ $0.staff == staff && $0.tick > now && $0.tick < tick }).map(\.tick).sorted() + [tick] {
                        if (stop - now) % 15 != 0, let (type, ticks) = [("quarter", 320), ("eighth", 160), ("16th", 80), ("32nd", 40), ("64th", 20)].first(where: { $0.1 <= stop - now && (stop - now - $0.1) % 15 == 0 }) {
                            rest(type, ticks, inThree: true)
                        }
                        for (type, ticks) in [("whole", 1920), ("half", 960), ("quarter", 480), ("eighth", 240), ("16th", 120), ("32nd", 60), ("64th", 30), ("128th", 15), ("256th", 8), ("512th", 4), ("1024th", 2)] {
                            while stop - now >= ticks { rest(type, stop - now == ticks + 1 ? ticks + 1 : ticks) }
                        }
                        go(to: stop)
                    }
                }
                go(to: tick)
            }
            // Four to a staff, as MuseScore counts them; more get numbers that neither staff has.
            func called(_ place: Int, _ staff: Int) -> String { "\(place < 4 ? 4 * staff + place + 1 : 2 * place + staff + 1)" }
            func isFiller(_ voice: Voice) -> Bool {
                !isFile && homes[voice.staff] == nil && voice.events.allSatisfy(\.pitches.isEmpty) && bar.voices.contains { other in other.staff != voice.staff && other.events.contains { $0.pitches.contains(where: \.isAcross) } }
            }
            for (v, voice) in bar.voices.enumerated() {
                // A group over a bar line has one beginning and one end, where the bars beside this one are here, too.
                let comes = number > range.lowerBound && linked(number, v, after: false) != nil, goes = number + 1 < range.upperBound && linked(number, v, after: true) != nil
                if goes { crosses = true }
                func isEnd(_ mark: Tuplets.Mark, _ depth: Int, _ length: Length) -> Bool { length.groups[depth].over.map { mark.begins ? !(comes && $0 & 2 > 0) : !(goes && $0 & 1 > 0) } ?? true }
                let events = isFile ? voice.events : Self.filled(voice.events)
                let starts = Self.starts(events, bar: whole), tuplets = Tuplets(events), usual = beams(events, starts, number, tuplets, metres[number]), beams = isFile ? usual : Self.nested(usual, events, tuplets), pairs = Self.pairs(events)
                if voice.events.allSatisfy({ $0.gap != nil }) || isFiller(voice) { continue }
                if !empty, voice.events.allSatisfy(\.pitches.isEmpty), bar.voices.contains(where: { $0.staff == voice.staff && $0 != voice && $0.events.contains { !$0.pitches.isEmpty } && $0.events[0].gap == nil }) { continue }
                let name = called(bar.voices[..<v].count { $0.staff == voice.staff }, voice.staff)
                if turns[voice.staff] || !isFile { go(to: 0) }
                for (e, written) in events.enumerated() where written.gap == nil {
                    let event = written
                    let start = event.isGrace ? min(starts[e], whole) : starts[e], ticks = event.isGrace ? 0 : min(starts[e + 1], max(whole, start + 1)) - start
                    if start >= whole, !event.isGrace { throw Unfit("bar \(number + 1) is too long") }
                    for clef in changes where clef.staff == voice.staff && clef.tick <= start && (isFile || homes[clef.staff] == v) {
                        wait(to: clef.tick, name, voice.staff)
                        measure.children.append(Node("attributes", [:], [text(clef)]))
                        changes.removeAll { $0 == clef }
                    }
                    if !later.isEmpty { shift(to: start, voice.staff) }
                    wait(to: start, name, voice.staff)
                    if event.marks.contains("hidden") {
                        let marks = tuplets.marks[e].map { [Node("notations", [:], $0.filter { isEnd($0, tuplets.depths[$0.group], event.length) }.map { let end = tuplets.node($0, event.length, beams, isTurned: false); end.attributes["bracket"] = "no"; return end })] } ?? []
                        measure.children.append(Node("note", ["print-object": "no"], [Node("rest"), Node("duration", text: "\(ticks)"), Node("voice", text: name), Node("type", text: Self.names[event.length.type]!)]
                                                         + (0..<event.length.dots).map { _ in Node("dot") } + [Node("time-modification", [:], [Node("actual-notes", text: "\(event.length.actual)"), Node("normal-notes", text: "\(event.length.normal)")]),
                                                                                                                Node("staff", text: "\(voice.staff + 1)")] + beams[e].enumerated().map { Node("beam", ["number": "\($0.offset + 1)"], text: $0.element) } + marks))
                        now = start + ticks
                        continue
                    }
                    let own = curves[Place(bar: number, voice: v, event: e)]
                    var marks = (own?.stops ?? []).map { Node("slur", ["type": "stop", "number": "\($0)"]) } + (own?.starts ?? []).map { Node("slur", ["type": "start", "number": "\($0)"]) }
                    let ahead = event.marks.contains { ["glissando", "slide"].contains($0) } && next(after: Engraving.Spot(bar: number, voice: v, event: e, pitch: nil), before: range.upperBound)
                    marks += Self.notations(event, tremolo: pairs[e], glides: ahead)
                    if !event.pitches.isEmpty, !event.isGrace {
                        marks += (glides[v] ?? []).map { Node($0, ["type": "stop", "number": "1"]) }
                        glides[v] = ahead ? ["glissando", "slide"].filter(event.marks.contains) : nil
                    }
                    marks += (tuplets.marks[e] ?? []).filter { isEnd($0, tuplets.depths[$0.group], event.length) }.map { tuplets.node($0, event.length, beams, isTurned: pairs[e] != nil) }
                    for p in event.pitches.isEmpty ? [nil] : event.pitches.indices.map(Optional.some) {
                        let spot = Engraving.Spot(bar: number, voice: v, event: e, pitch: p), note = Node("note")
                        spots.append(spot)
                        if event.isGrace { note.children.append(Node("grace", event.marks.contains("slash") ? ["slash": "yes"] : event.marks.contains("long") ? ["steal-time-following": "50"] : [:])) }
                        if let p, p > 0 { note.children.append(Node("chord")) }
                        var staff = voice.staff, notations = p ?? 0 == 0 ? marks : []
                        if let p {
                            let pitch = event.pitches[p]
                            if pitch.isAcross { staff = 1 - staff }
                            if !isFile { note.attributes["key"] = "\(pitch.key)" }
                            if let sign = pitch.sign { note.attributes["sign"] = sign ? "yes" : "no" }
                            note.children.append(Node("pitch", [:], [Node("step", text: Music.letters[pitch.step % 7]), Node("alter", text: "\(pitch.alter)"), Node("octave", text: "\(pitch.step / 7 - (isFile ? 0 : shifts.first { $0.staff == staff && $0.from <= start && start < $0.to }?.up ?? 0))")]))
                        } else { note.children.append(Node("rest", event.length.type == 0 ? ["measure": "yes"] : [:])) }
                        if !event.isGrace { note.children.append(Node("duration", text: "\(ticks)")) }
                        if p != nil {
                            var kinds: [String] = []
                            if stops.contains(spot) { kinds.append("stop") }
                            if let next = ties[spot],
                               range.contains(next.bar) {   // no fault: Verovio draws no tie that has no end on its line
                                kinds.append("start")
                            }
                            note.children += kinds.map { Node("tie", ["type": $0]) }
                            notations = kinds.map { Node("tied", ["type": $0]) } + notations
                            if let finger = event.pitches[p!].finger { notations.append(Node("technical", [:], [Node("fingering", ["placement": event.pitches[p!].isFingerBelow ?? (voice.staff == 1) ? "below" : "above"], text: finger)])) }
                            if event.marks.contains("arpeggiate") { notations.append(Node("arpeggiate")) } else if event.marks.contains("arpeggiate-down") { notations.append(Node("arpeggiate", ["direction": "down"])) }
                            if event.marks.contains("non-arpeggiate"), event.pitches.count > 1, p == 0 || p == event.pitches.count - 1 { notations.append(Node("non-arpeggiate", ["type": p == 0 ? "bottom" : "top"])) }
                        }
                        // Beside the piece: in small print.
                        if event.marks.contains("cue") { note.children.insert(Node("cue"), at: 0) }
                        note.children.append(Node("voice", text: name))
                        if event.length.type > 0 {
                            note.children.append(Node("type", text: Self.names[pairs[e] == nil ? event.length.type : event.length.type / 2] ?? "quarter"))
                            note.children += (0..<event.length.dots).map { _ in Node("dot") }
                            if pairs[e] != nil { note.children.append(Node("time-modification", [:], [Node("actual-notes", text: "\(2 * event.length.actual)"), Node("normal-notes", text: "\(event.length.normal)")])) }
                            else if event.length.isTuplet { note.children.append(Node("time-modification", [:], [Node("actual-notes", text: "\(event.length.actual)"), Node("normal-notes", text: "\(event.length.normal)")])) }
                        }
                        if let way = ["up", "down"].first(where: { event.marks.contains("stem-\($0)") }) { note.children.append(Node("stem", text: way)) }
                        note.children.append(Node("staff", text: "\(staff + 1)"))
                        if p ?? 0 == 0, pairs[e] == nil { note.children += beams[e].enumerated().map { Node("beam", ["number": "\($0.offset + 1)"], text: $0.element) } }
                        if !notations.isEmpty { note.children.append(Node("notations", [:], notations)) }
                        measure.children.append(note)
                    }
                    if !event.isGrace { now = start + ticks }
                }
                if turns[voice.staff], now < whole { wait(to: whole, name, voice.staff) }
                if !later.isEmpty { shift(to: whole - 1, voice.staff) }
            }
            shift(to: whole, nil)
            // The others have a voice of their own that is not seen.
            for staff in 0...1 where !isFile && changes.contains(where: { $0.staff == staff }) {
                let name = called(bar.voices.count { $0.staff == staff }, staff)
                go(to: 0)
                for clef in changes.filter({ $0.staff == staff }).sorted(by: { $0.tick < $1.tick }) {
                    wait(to: clef.tick, name, staff)
                    measure.children.append(Node("attributes", [:], [text(clef)]))
                }
                wait(to: whole, name, staff)
                changes.removeAll { $0.staff == staff }
            }
            for clef in changes {
                go(to: clef.tick)
                measure.children.append(Node("attributes", [:], [text(clef)]))
            }
            go(to: whole)
            if ends || bar.closes != nil || bar.edge != nil {
                let style = bar.closes != nil ? "light-heavy" : bar.edge
                measure.children.append(Node("barline", ["location": "right"], (style.map { [Node("bar-style", text: $0)] } ?? []) + (ends ? [Node("ending", ["number": times, "type": bar.closes == nil ? "discontinue" : "stop"])] : [])
                                             + (bar.closes.map { [Node("repeat", ["direction": "backward"].merging($0 > 2 ? ["times": "\($0)"] : [:]) { a, _ in a })] } ?? [])))
            }
            part.children.append(measure)
            begun += whole
        }
        try Music.writeSigns(part, sharps)
        if !isFile, crosses { Self.partGroups(part) }
        if !isFile { root.attributes["tempo"] = "shown" }
        if continues { root.attributes["continues"] = "yes" }
        if !octaves.isEmpty { root.attributes["octaves"] = octaves.map(String.init).joined(separator: " ") }
        return (Music(root: root), spots)
    }

    /// The part of another one on a staff of its own above these two (Playing with others).
    private func add(_ other: Sheet, _ ties: [Engraving.Spot: Engraving.Spot], _ range: Range<Int>, to music: Music, _ spots: inout [Engraving.Spot]) throws {
        // The staff on which it stands; a low voice is easier to read in the bass clef.
        let count = (0...1).map { staff in other.bars.flatMap(\.voices).filter { $0.staff == staff }.flatMap(\.events).filter { !$0.pitches.isEmpty }.count }, staff = count[1] > count[0] ? 1 : 0
        let steps = other.bars.flatMap { $0.voices.filter { $0.staff == staff }.flatMap { $0.events.flatMap { $0.pitches.map(\.step) } } }.sorted(), isLow = !steps.isEmpty && steps[steps.count / 2] < 27
        var plain = other
        for bar in plain.bars.indices { plain.bars[bar].clefs = bar == range.lowerBound ? [Clef(staff: staff, sign: isLow ? "F" : "G", line: isLow ? 4 : 2)] : []; plain.bars[bar].signs = nil }
        let (theirs, all) = try plain.music(range, ties: ties, isPlain: true)
        let mine = music.root.first("part")!.all("measure"), its = theirs.root.first("part")!.all("measure")
        var own = spots[...], rest = all[...], out: [Engraving.Spot] = []
        for (number, (measure, its)) in zip(range, zip(mine, its)) {
            for e in measure.children {
                for place in [e.first("staff")].compactMap({ $0 }) { place.text = "\((Int(place.text) ?? 1) + 1)" }
                if e.name == "note", let voice = e.first("voice") { voice.text = "\((Int(voice.text) ?? 1) + 4)" }
                guard e.name == "attributes" else { continue }
                e.first("staves")?.text = "3"
                for clef in e.all("clef") { clef.attributes["number"] = "\((Int(clef.attributes["number"] ?? "") ?? 1) + 1)" }
                if number == range.lowerBound, let at = e.children.firstIndex(where: { $0.name == "clef" }), let first = e.children.firstIndex(where: { $0.name == "staves" }), at > first {
                    e.children.insert(Node("clef", ["number": "1"], [Node("sign", text: isLow ? "F" : "G"), Node("line", text: isLow ? "4" : "2")]), at: at)
                }
            }
            while let spot = own.first, spot.bar == number { out.append(spot); own.removeFirst() }
            let whole = ticks(of: number)
            var now = 0, at = whole, last = 0
            for e in its.children {
                switch e.name {
                case "backup": now -= e.number("duration") ?? 0
                case "forward": now += e.number("duration") ?? 0
                case "note":
                    let isShown = e.attributes["print-object"] != "no", long = e.number("duration") ?? 0, isChord = e.first("chord") != nil, start = isChord ? last : now
                    var spot: Engraving.Spot?
                    if isShown { spot = rest.popFirst() }
                    if !isChord { (last, now) = (now, now + long) }
                    guard isShown, let spot, (e.number("staff") ?? 1) - 1 == staff else { continue }
                    if !isChord, start != at {
                        measure.children.append(Node(start < at ? "backup" : "forward", [:], [Node("duration", text: "\(abs(start - at))")]))
                        at = start
                    }
                    // Slurs are counted for all staves together: the singer's breath is on the page as rests.
                    e.first("notations")?.children.removeAll { $0.name == "slur" }
                    e.first("staff")?.text = "1"
                    e.first("voice")?.text = "\(((Int(e.first("voice")?.text ?? "1") ?? 1) - 1) % 4 + 1)"
                    measure.children.append(e)
                    if !isChord { at += long }
                    out.append(Engraving.Spot(bar: spot.bar, voice: spot.voice + 100, event: spot.event, pitch: spot.pitch))
                default: break
                }
            }
            if at < whole { measure.children.append(Node("forward", [:], [Node("duration", text: "\(whole - at)")])) }
        }
        spots = out + own
        // The partner's notes count for the right hand where a hand is asked for: nothing is judged by them.
        music.root.attributes["hands"] = "0 0 1"
    }

    /// The signs of a bar where these bars are a line: the star of a pedal that goes up with the first note of a line stands at the end of the line before.
    /// A pedal line that goes on from the line before, or into the next one, is open there. `continues`: these bars have the sign for it (`part`).
    private func signs(_ bar: Int, on line: Range<Int>, continues: Bool = false) -> [Sign] {
        let own = bars[bar].signs ?? [], isFirst = bar > 0 && bar == line.lowerBound, isLast = bar + 1 == line.upperBound && bar + 1 < bars.count
        var out = (isFirst ? own.compactMap { $0.parted.after } : own) + (isLast ? bars[bar + 1].signs ?? [] : []).compactMap { $0.parted.before }.map { var star = $0; star.tick = ticks(of: bar); return star }
        let before = continues ? nil : pedalLine(at: bar)
        if isFirst, let before, !own.contains(where: { $0.isPedal && $0.tick == 0 }) { out.insert(before, at: 0) }
        if bar + 1 == line.upperBound, var last = out.last(where: \.isPedal) ?? before, !last.lifts, last.line != nil {
            (last.name, last.tick, last.line) = ("pedal discontinue", ticks(of: bar), .whole)
            out.append(last)
        }
        return out
    }

    /// The pedal line that is down right before this time, as it goes on from there.
    func pedalLine(at bar: Int, _ tick: Int = 0) -> Sign? {
        let last = bars[bar].signs?.last { $0.isPedal && $0.tick < tick } ?? bars[..<bar].reversed().lazy.compactMap { $0.signs?.last(where: \.isPedal) }.first
        guard var own = last, !own.lifts, own.line != nil else { return nil }
        (own.name, own.tick, own.line) = ("pedal resume", 0, .whole)
        return own
    }

    /// The octave lines over these bars, from bar to bar in one, in ticks from the first of them.
    private func octaveLines(_ range: Range<Int>) -> [(begin: Int, end: Int, staff: Int, up: Int)] {
        var out: [(begin: Int, end: Int, staff: Int, up: Int)] = [], begun = 0
        for number in range {
            let whole = ticks(of: number)
            for own in (bars[number].octaves ?? []).sorted(by: { $0.from < $1.from }) where own.from < whole {
                let from = begun + own.from, to = begun + min(whole, own.to ?? whole)
                if let last = out.lastIndex(where: { $0.staff == own.staff }), out[last].end == from, out[last].up == own.up { out[last].end = to } else { out.append((from, to, own.staff, own.up)) }
            }
            begun += whole
        }
        return out
    }

    private static let names = [1: "whole", 2: "half", 4: "quarter", 8: "eighth", 16: "16th", 32: "32nd", 64: "64th", 128: "128th"]

    /// Silence within a group such as a triplet, as a rest of the group that is not seen ("hidden").
    private static func filled(_ events: [Event]) -> [Event] {
        var out = events
        for (e, event) in events.enumerated() {
            guard let gap = event.gap, gap % 15 != 0, let near = [e - 1, e + 1].filter(events.indices.contains).map({ events[$0] }).first(where: { $0.gap == nil && $0.length.isTuplet })?.length else { continue }
            let plain = Double(gap * near.actual) / Double(near.normal)
            var length = Length.filling(Int(plain.rounded()))
            guard abs(length.plain - plain) < 1 else { continue }
            (length.actual, length.normal) = (near.actual, near.normal)
            out[e] = Event(length: length, marks: ["hidden"])
        }
        return out
    }

    private static func pairs(_ events: [Event]) -> [Int: (type: String, strokes: String)] {
        var out: [Int: (type: String, strokes: String)] = [:]
        for (index, event) in events.enumerated().dropLast() where out[index] == nil && areTurned(event, events[index + 1]) {
            let mark = event.marks.first { $0.hasPrefix("tremolo-to-") }!
            (out[index], out[index + 1]) = (("start", String(mark.last!)), ("stop", String(mark.last!)))
        }
        return out
    }

    /// Whether the voice has another note, which a glissando goes to.
    private func next(after spot: Engraving.Spot, before end: Int) -> Bool {
        (spot.bar..<end).contains { bar in
            bars[bar].voices.indices.contains(spot.voice) && bars[bar].voices[spot.voice].events.indices.contains { (bar > spot.bar || $0 > spot.event) && !bars[bar].voices[spot.voice].events[$0].isGrace && !bars[bar].voices[spot.voice].events[$0].pitches.isEmpty }
        }
    }

    private func lastClef(_ staff: Int, before bar: Int) -> Clef {
        for number in (0..<bar).reversed() { if var last = bars[number].clefs.last(where: { $0.staff == staff }) { last.tick = 0; return last } }
        return staff == 0 ? .treble : .bass
    }

    /// Where triplets, and other such groups, begin and end: the outer ones first, then those inside of them.
    struct Tuplets {
        /// An end of one of them: which one of `all`.
        struct Mark { let begins: Bool, group: Int }
        private(set) var marks: [Int: [Mark]] = [:], all: [ClosedRange<Int>] = [], depths: [Int] = [], loose: [Int] = []
        private let small: Set<Int>

        /// Some of the group's notes have no beam, or not one for all: it needs a bracket; also one with another inside, or nobody sees which number is whose.
        func isOpen(_ group: Int, _ beams: [[String]]) -> Bool {
            let own = all[group].filter { !small.contains($0) }
            return own.contains { beams[$0].isEmpty } || own.dropFirst().contains { beams[$0][0] == "begin" } || all.indices.contains { $0 != group && depths[$0] != depths[group] && all[$0].overlaps(all[group]) }
        }

        /// Says in a file that the user wanted its bracket so.
        fileprivate static let chosen = ["line-shape": "straight"]

        /// `isTurned`: in a tremolo of two notes, whose 2 is not said.
        func node(_ mark: Mark, _ length: Length, _ beams: [[String]], isTurned: Bool) -> Node {
            let depth = depths[mark.group], own = length.inside == nil ? isTurned ? Length.Group(actual: length.actual, normal: length.normal) : nil : length.groups[depth]
            func number(_ name: String, _ count: Int, _ unit: Int) -> Node { Node(name, [:], [Node("tuplet-number", text: "\(count)")] + (Sheet.types.first { $0.value == unit && $0.key != "breve" }.map { [Node("tuplet-type", text: $0.key)] } ?? [])) }
            return Node("tuplet", ["type": mark.begins ? "start" : "stop", "bracket": own?.bracket ?? (own?.over != nil || isOpen(mark.group, beams)) ? "yes" : "no"].merging(length.inside == nil ? [:] : ["number": "\(depth + 1)"]) { a, _ in a }.merging(own?.bracket == nil ? [:] : Self.chosen) { a, _ in a },
                        mark.begins ? own.map { [number("tuplet-actual", $0.actual, $0.unit), number("tuplet-normal", $0.normal, $0.unit)] } ?? [] : [])
        }

        init(_ events: [Event]) {
            let pairs = Sheet.pairs(events)
            small = Set(events.indices.filter { events[$0].isGrace })
            var outer = [events.indices.lowerBound..<events.indices.upperBound]
            for depth in 0..<(events.map(\.length.groups.count).max() ?? 0) {
                for range in outer { read(events, range, depth, pairs) }
                outer = all.indices.filter { depths[$0] == depth }.map { all[$0].lowerBound..<all[$0].upperBound + 1 }
            }
        }

        private mutating func read(_ events: [Event], _ range: Range<Int>, _ depth: Int, _ pairs: [Int: (type: String, strokes: String)]) {
            var first: Int?, last = 0, sum = 0.0, unit = 0.0
            func add(_ own: ClosedRange<Int>) {
                // At one note the outer group begins first and ends last.
                for (place, begins) in [(own.lowerBound, true), (own.upperBound, false)] {
                    let marks = marks[place] ?? []
                    self.marks[place, default: []].insert(Mark(begins: begins, group: all.count), at: marks.firstIndex { !$0.begins } ?? marks.count)
                }
                all.append(own)
                depths.append(depth)
            }
            /// One that lacks a note has its number, too, or nobody sees why the bar does not add up. A part of one that goes over the bar line is as long as it is.
            func close() {
                defer { first = nil }
                guard let begin = first, events.count > 1 || events[begin].length.groups[depth].over != nil else { return }
                if events[begin].length.groups[depth].over == nil { loose += events.indices[begin...last].filter { !events[$0].isGrace && !loose.contains($0) } }
                add(begin...last)
            }
            for index in range where !events[index].isGrace {
                let length = events[index].length
                guard events[index].gap == nil, length.groups.count > depth else { close(); continue }
                let own = length.groups[depth]
                if let begun = first, events[begun].length.groups[depth] != own { close() }
                if first == nil { (first, sum, unit) = (index, 0, .infinity) }
                last = index
                sum += length.ticks(in: depth)
                unit = own.unit > 0 ? 1920 / Double(own.unit) : min(unit, 1920 / Double(length.type))
                let count = sum / unit / Double(own.actual)
                if own.over == nil, abs(count - count.rounded()) < 0.001, count > 0.5, first != index, pairs[index]?.type != "start" {
                    add(first!...index)
                    first = nil
                }
            }
            close()
        }
    }

    /// Groups inside one another, as a file has them: each end with its number, and the count of its own notes at its beginning.
    struct TupletReader {
        private var open: [String: [(number: Int, group: Length.Group?, over: Int?, unit: Int)]] = [:]

        /// The time of a note is that of all its groups together. Of the app's own files also one that says which notes it counts.
        mutating func read(_ note: Node, voice: String, isOwn: Bool, into length: inout Length) {
            let ends = note.all("notations/tuplet"), number = { (e: Node) in Int(e.attributes["number"] ?? "") ?? 1 }
            var own = open[voice] ?? []
            for e in ends.filter({ $0.attributes["type"] == "start" }).sorted(by: { number($0) < number($1) }) {
                let counts = ["tuplet-actual", "tuplet-normal"].map { e.number($0 + "/tuplet-number") }
                let over = e.attributes["over"].flatMap { Int($0) }, unit = Sheet.types[e.text("tuplet-actual/tuplet-type") ?? ""] ?? e.attributes["unit"].flatMap { Int($0) } ?? 0
                own.append((number(e), counts[0].flatMap { actual in counts[1].map { Length.Group(actual: actual, normal: $0, unit: unit, bracket: isOwn && e.attributes["line-shape"] != nil ? e.attributes["open"] ?? e.attributes["bracket"] == "yes" : nil, over: over) } }, over, unit))
            }
            // One that does not say its count has what the others leave.
            if own.count(where: { $0.group == nil }) == 1, own.count > 1 || own[0].over != nil {
                let known = own.compactMap(\.group), actual = known.reduce(1) { $0 * $1.actual }, normal = known.reduce(1) { $0 * $1.normal }
                if actual > 0, normal > 0, length.actual % actual == 0, length.normal % normal == 0 { let place = own.firstIndex { $0.group == nil }!; own[place].group = Length.Group(actual: length.actual / actual, normal: length.normal / normal, unit: own[place].unit, over: own[place].over) }
            }
            let groups = own.compactMap(\.group)
            if groups.count == own.count, groups.count > 1 || groups.count == 1 && (isOwn || groups[0].over != nil), groups.reduce(1, { $0 * $1.actual }) == length.actual, groups.reduce(1, { $0 * $1.normal }) == length.normal { length.groups = groups }
            for e in ends where e.attributes["type"] == "stop" { own.removeAll { $0.number == number(e) } }
            open[voice] = own
        }
    }

    /// A group that goes over a bar line begins in one bar of a file and ends in a later one. Verovio knows only groups within a bar: here each bar gets its part, which says in `over`
    /// how it goes on, and one bracket goes from the first note to the last, with the number in its middle; without a bracket the longest part has the number. Where the file does not say
    /// which notes it counts, `unit` does: in each bar for itself it would be as many of the shorter ones.
    static func partGroups(_ part: Node) {
        struct Open { let mark: Node, voice: String; var parts: [(bar: Node, first: Node, last: Node, length: Int)] = [] }
        var open: [Open] = []
        func number(_ mark: Node) -> String { mark.attributes["number"] ?? "1" }
        /// A group as long as so many notes: what the first of its notes is to one of them.
        func unit(_ own: Open) -> Int? {
            let first = own.parts[0].first, whole = own.parts.reduce(0) { $0 + $1.length }
            guard let type = Sheet.types[first.text("type") ?? ""], let long = first.number("duration"), let actual = first.number("time-modification/actual-notes"), let normal = first.number("time-modification/normal-notes") else { return nil }
            let count = own.mark.number("tuplet-normal/tuplet-number") ?? normal
            let share = Double(whole * normal) / Double(count * long * actual) * (2 - pow(0.5, Double(first.all("dot").count))) / Double(type)
            return Sheet.types.values.first { abs(share * Double($0) - 1) < 0.001 }
        }
        func add(_ mark: Node, to note: Node) { if let own = note.first("notations") { own.children.append(mark) } else { note.children.append(Node("notations", [:], [mark])) } }
        /// `label`: Verovio draws it with tools/verovio/brackets.patch.
        func bracket(_ type: String, _ note: Node, _ bar: Node, _ offset: Int, _ label: String? = nil) {
            let own = Node("direction", ["placement": "above"], [Node("direction-type", [:], [Node("bracket", ["type": type, "number": "1", "line-end": "down", "line-type": "solid"].merging(label.map { ["label": $0] } ?? [:]) { $1 })])])
            if offset > 0 { own.children.append(Node("offset", text: "\(offset)")) }
            if let staff = note.text("staff") { own.children.append(Node("staff", text: staff)) }
            bar.children.insert(own, at: bar.children.firstIndex { $0 === note }!)
        }
        for bar in part.all("measure") {
            for note in bar.children where note.name == "note" && note.first("grace") == nil && note.first("chord") == nil {
                let marks = note.all("notations/tuplet"), begins = marks.filter { $0.attributes["type"] == "start" }
                if open.isEmpty, begins.isEmpty { continue }
                let voice = note.text("voice") ?? "1", length = note.number("duration") ?? 0, isPlain = note.first("time-modification") == nil
                // One that never ended.
                open.removeAll { own in own.voice == voice && (isPlain || begins.contains { number($0) == number(own.mark) }) }
                open += begins.map { Open(mark: $0, voice: voice) }
                for index in open.indices where open[index].voice == voice {
                    if let last = open[index].parts.last, last.bar === bar { open[index].parts[open[index].parts.count - 1] = (bar, last.first, note, last.length + length) } else { open[index].parts.append((bar, note, note, length)) }
                }
                for end in marks where end.attributes["type"] == "stop" {
                    guard let index = open.firstIndex(where: { $0.voice == voice && number($0.mark) == number(end) }) else { continue }
                    let own = open.remove(at: index), last = own.parts.count - 1, mark = own.mark
                    if last == 0 { continue }
                    let longest = own.parts.indices.max { own.parts[$0].length < own.parts[$1].length }
                    mark.attributes["open"] = mark.attributes["bracket"] ?? "yes"
                    if mark.text("tuplet-actual/tuplet-type") == nil, let unit = unit(own) { mark.attributes["unit"] = "\(unit)" }
                    let isOpen = mark.attributes["open"] == "yes", shows = mark.attributes["show-number"] ?? "actual"
                    let actual = mark.text("tuplet-actual/tuplet-number") ?? own.parts[0].first.text("time-modification/actual-notes"), normal = mark.text("tuplet-normal/tuplet-number") ?? own.parts[0].first.text("time-modification/normal-notes")
                    for (place, part) in own.parts.enumerated().reversed() {
                        let start = place > 0 ? mark.copy() : mark
                        if place > 0 { add(start, to: part.first) }
                        if place < last { add(end.copy(), to: part.last) }   // no fault: Verovio and the reader end each group with its bar
                        start.attributes["over"] = "\((place < last ? 1 : 0) + (place > 0 ? 2 : 0))"
                        start.attributes["bracket"] = "no"
                        if isOpen || place != longest { start.attributes["show-number"] = "none" }
                    }
                    if isOpen {
                        bracket("start", own.parts[0].first, own.parts[0].bar, 0, shows == "none" ? nil : [actual, shows == "both" ? normal : nil].compactMap { $0 }.joined(separator: ":"))
                        // As far as the head of the last note goes.
                        bracket("stop", note, bar, length / 3)
                    }
                }
            }
            open.removeAll { $0.parts.last?.bar !== bar }
        }
    }

    /// Whether the groups in which the chosen notes stand have a bracket on the page; nothing where no group stands.
    func hasBracket(_ choice: Pick) -> Bool? {
        let metres = metres, all = rows(choice).flatMap { row -> [Bool] in
            var out: [Bool] = [], before = 0
            let own = standing(row) ?? []
            for part in row.parts {
                let events = bars[part.bar].voices[part.voice].events, tuplets = Tuplets(events), beams = beams(events, Self.starts(events, bar: ticks(of: part.bar)), part.bar, tuplets, metres[part.bar])
                for (group, range) in tuplets.all.enumerated() {
                    guard let own = own.first(where: { $0.depth == tuplets.depths[group] && $0.events.contains(range.lowerBound + before) }) else { continue }
                    out.append(own.group.bracket ?? (events[range.lowerBound].length.groups[own.depth].over != nil || tuplets.isOpen(group, beams)))
                }
                before += part.count
            }
            return out
        }
        return all.isEmpty ? nil : all.allSatisfy { $0 }
    }

    /// Notes of a triplet, or of another such group, that lacks its other notes.
    func looseTuplets(_ bar: Int) -> [Engraving.Spot] {
        !bars.indices.contains(bar) ? [] : bars[bar].voices.indices.flatMap { voice -> [Engraving.Spot] in
            guard !bars[bar].voices[voice].events.isEmpty else { return [] }
            let row = row(bar, voice, 0...0), before = row.parts.prefix { $0.bar < bar }.reduce(0) { $0 + $1.count }, own = before..<before + bars[bar].voices[voice].events.count
            return Tuplets(strand(row)).loose.filter(own.contains).map { Engraving.Spot(bar: bar, voice: voice, event: $0 - before, pitch: nil) }
        }
    }

    /// After a file of the app itself was read: a beam that stands as usual is not kept as one that was asked for.
    mutating func usualBeams() {
        let metres = metres
        for bar in bars.indices {
            for voice in bars[bar].voices.indices {
                var plain = bars[bar].voices[voice].events
                let asked = plain.map(\.beam)
                for event in plain.indices { plain[event].beam = nil }
                let usual = beams(plain, Self.starts(plain, bar: ticks(of: bar)), bar, Tuplets(plain), metres[bar])
                let pairs = Self.pairs(plain)
                for event in plain.indices { if let own = asked[event], pairs[event] == nil, !plain[event].pitches.isEmpty, plain[event].length.type >= 8, own != ["continue", "end"].contains(usual[event].first) { plain[event].beam = own } }
                bars[bar].voices[voice].events = plain
            }
        }
    }

    /// For the page: a rest at the edge of a group whose beam goes on past it stands under the beam.
    private static func nested(_ beams: [[String]], _ events: [Event], _ tuplets: Tuplets) -> [[String]] {
        var out = beams
        for own in tuplets.all {
            let inside = own.filter { !events[$0].isGrace }, beamed = inside.filter { !out[$0].isEmpty }
            guard let first = beamed.first, let last = beamed.last else { continue }
            if first > inside[0], out[first][0] == "begin", out[last][0] == "continue" {
                for index in inside where index < first { out[index] = [index == inside[0] ? "begin" : "continue"] }
                out[first][0] = "continue"
            }
            if last < inside.last!, out[last][0] == "end", out[first][0] == "continue" {
                for index in inside where index > last { out[index] = [index == inside.last! ? "end" : "continue"] }
                out[last][0] = "continue"
            }
        }
        return out
    }

    /// The beams of each event, from the outer one: within a beat, a quarter in 2/2 too, plain eighths in two quarters of 4/4 and 2/2, three in 6/8.
    private func beams(_ events: [Event], _ starts: [Int], _ bar: Int, _ tuplets: Tuplets, _ metre: Metre) -> [[String]] {
        // A tremolo has its own beams.
        let pairs = Self.pairs(events), events = events.enumerated().map { index, event in var own = event; if pairs[index] != nil { own.length.type = min(4, own.length.type) }; return own }
        var out = [[String]](repeating: [], count: events.count), group: [Int] = []
        let time = time(at: bar), isCompound = Piece.isCompound(time.beats, time.unit), beat = isCompound ? 3 * 1920 / time.unit : 480
        // An upbeat ends with the bar.
        let late = max(0, time.ticks - ticks(of: bar)), shift = late % beat
        // The groups of an uneven metre, as the page says or as its notes show.
        let edges = (time.unit >= 8 && shift == 0 ? time.groups ?? (Set(metre.groups).count > 1 ? metre.groups : []) : []).reduce(into: [0]) { $0.append($0.last! + $1 * 1920 / time.unit) }
        // Eighths stand together over two beats where these hold nothing shorter and no triplet, and where the bar has its halves there: 6/4 is 3 + 3.
        let isHalved = (time.unit < 4 || time.unit == 4 && time.beats % 2 == 0 && (time.groups ?? metre.groups).allSatisfy { $0 % 2 == 0 }) && shift == 0
        let mixed = Set(events.indices.filter { !events[$0].isGrace && (events[$0].length.type > 8 || events[$0].length.isTuplet) }.map { starts[$0] / (2 * beat) })
        /// Notes of one group of five over two beats stay together, too.
        func isApart(_ a: Int, _ b: Int, _ wide: Int) -> Bool {
            let one = tuplets.all.firstIndex { $0.contains(a) }, other = tuplets.all.firstIndex { $0.contains(b) }
            if let group = one ?? other, starts[tuplets.all[group].upperBound + 1] - starts[tuplets.all[group].lowerBound] > wide { return one != other }
            if edges.count > 1 { return edges.lastIndex { $0 <= starts[a] } != edges.lastIndex { $0 <= starts[b] } }
            return (starts[a] + late) / wide != (starts[b] + late) / wide
        }
        func flags(_ event: Event) -> Int { [8: 1, 16: 2, 32: 3, 64: 4, 128: 5][event.length.type] ?? 0 }
        /// Verovio takes a beam and a group such as a triplet one inside the other: a beam that begins within a group ends with it, one from before ends before a group that has longer notes.
        func crosses(_ index: Int) -> Bool {
            if let first = group.first, let last = group.last, let own = tuplets.all.first(where: { $0.upperBound == last }), own.contains(first),
               events[own.lowerBound..<first].contains(where: { !$0.isGrace && !$0.pitches.isEmpty }) { return true }
            return tuplets.all.first { $0.lowerBound == index }.map { events[$0].contains { !$0.isGrace && !$0.pitches.isEmpty && flags($0) == 0 } } ?? false
        }
        func close() {
            defer { group = [] }
            guard group.count > 1 else { return }
            for (place, index) in group.enumerated() {
                let before = place > 0 ? flags(events[group[place - 1]]) : 0, after = place + 1 < group.count ? flags(events[group[place + 1]]) : 0
                out[index] = (1...flags(events[index])).map { level in
                    let left = before >= level, right = after >= level
                    return left && right ? "continue" : right ? "begin" : left ? "end" : place + 1 < group.count ? "forward hook" : "backward hook"
                }
            }
        }
        /// Where the beat begins from which the usual groups are counted: where a printed beam goes on over it, its first note there.
        var from = 0
        for (index, event) in events.enumerated() where !event.isGrace {
            guard event.gap == nil, !event.pitches.isEmpty, flags(event) > 0 else { close(); continue }
            if group.isEmpty { from = index } else {
                let wide = isHalved && !mixed.contains(starts[index] / (2 * beat)) ? 2 * beat : beat
                if event.beam == false || crosses(index) || event.beam == nil && isApart(from, index, wide) { close(); from = index } else if isApart(from, index, wide) { from = index }
            }
            group.append(index)
        }
        close()
        // Small notes in a row have a beam of their own.
        for (index, event) in events.enumerated() {
            if !event.isGrace || event.pitches.isEmpty || flags(event) == 0 { close(); continue }
            if event.beam == false { close() }
            group.append(index)
        }
        close()
        return out
    }
}

extension Sheet.Place { var spot: Engraving.Spot { Engraving.Spot(bar: bar, voice: voice, event: event, pitch: nil) } }

extension Piece {
    /// The least distance on a line, in spaces, between two notes of a staff that follow each other.
    func least(_ line: Line) -> Double {
        (0...1).flatMap { staff in
            let heads = Dictionary(line.heads.filter { let own = notes[$0.note]; return own.staff == staff && own.touch != .grace && own.end > own.start && own.last == nil }.map { (notes[$0.note].start, $0.x) }, uniquingKeysWith: min).sorted { $0.key < $1.key }
            return zip(heads, heads.dropFirst()).map { Double($1.value - $0.value) / Double(Engraver.space) }
        }.min() ?? .infinity
    }

    /// Ties from one line to the next: one key held, as within a line, with a short curve at each side.
    fileprivate func tied(_ ties: [(line: Int, first: Int, next: Int)]) -> Piece {
        guard !ties.isEmpty else { return self }
        var notes = notes, curves: [Int: [Shape]] = [:], ends: [Int: Int] = [:]
        let space = CGFloat(Engraver.space)
        for tie in ties.sorted(by: { notes[$0.first].start > notes[$1.first].start }) {
            let b = notes[tie.next], own = notes[tie.first]
            // What goes over the end of the line may be held in it already: the note that was struck goes on, else it would be asked for again where the line begins.
            let struck = own.end > own.start ? tie.first : notes.indices.filter { notes[$0].key == own.key && notes[$0].start == own.start && notes[$0].end > own.start && notes[$0].touch != .grace }
                .max { (notes[$0].voice == own.voice ? 1 : 0, notes[$0].end, -$0) < (notes[$1].voice == own.voice ? 1 : 0, notes[$1].end, -$1) } ?? tie.first
            let a = notes[struck]
            // Two voices may be tied to one note.
            let end = ends[tie.next] ?? b.end, held = b.end > b.start ? a.ties + [b.start] + b.ties : a.ties, begin = b.end > b.start || ends[tie.next] == nil ? b.start : a.end
            ends[tie.next] = end
            notes[struck] = Note(key: a.key, start: a.start, end: max(a.end, end), staff: a.staff, voice: a.voice, touch: a.touch, ties: held, marks: a.marks.union(b.marks.intersection(.fermata)), ornament: a.ornament, leans: a.leans)
            // With those that the line holds on from there: they have no time of their own.
            for index in notes.indices where index == tie.next || notes[index].key == b.key && notes[index].start == b.start && notes[index].end == b.start && notes[index].touch != .grace {
                notes[index] = Note(key: b.key, start: a.start, end: a.start, staff: notes[index].staff, voice: notes[index].voice, touch: .plain)
            }
            func head(_ line: Int, _ note: Int) -> CGPoint? { lines[line].glyphs.first { $0.note == note && (0xE0A0...0xE0AF).contains($0.code & 0xFFFF % 0x2000 | 0xE000) }.map { CGPoint(x: $0.x, y: $0.y) } }
            guard let line = lines.indices.first(where: { lines[$0].start <= begin && begin < lines[$0].end }) else { continue }
            if let from = head(tie.line, tie.first) { curves[tie.line, default: []].append(Self.curve(from.x + 1.4 * space, CGFloat(lines[tie.line].columns.last!.x), from.y - 0.6 * space, tie.first)) }
            if let to = head(line, tie.next) { curves[line, default: []].append(Self.curve(to.x - 1.8 * space, to.x, to.y - 0.6 * space, tie.next)) }
        }
        return with(notes, curves)
    }

    private func with(_ notes: [Note], _ curves: [Int: [Shape]]) -> Piece {
        Piece(exercise: exercise, key: key, beats: beats, unit: unit, upbeat: upbeat, ticks: ticks, notes: notes, lines: lines.enumerated().map { index, line in
            Line(start: line.start, end: line.end, height: line.height, staves: line.staves, columns: line.columns, glyphs: line.glyphs, strokes: line.strokes, shapes: line.shapes + (curves[index] ?? []), words: line.words)
        }, signs: signs, swings: swings, isEither: isEither)
    }

    private static func curve(_ x1: CGFloat, _ x2: CGFloat, _ y: CGFloat, _ note: Int, down: Bool = false) -> Shape {
        let space = CGFloat(Engraver.space), up = (down ? -0.9 : 0.9) * space, thick = (down ? -0.2 : 0.2) * space, w = (x2 - x1) / 3
        return Shape(note: note, curved: true, points: [CGPoint(x: x1, y: y), CGPoint(x: x1 + w, y: y - up), CGPoint(x: x2 - w, y: y - up), CGPoint(x: x2, y: y),
                                                       CGPoint(x: x2 - w, y: y - up - thick), CGPoint(x: x1 + w, y: y - up - thick), CGPoint(x: x1, y: y)])
    }

    /// The end of a slur at the first note of a line, or its beginning at the last one: at the side of the heads, away from the stem.
    fileprivate func slurred(_ parts: [(line: Int, notes: Set<Int>, ends: Bool)]) -> Piece {
        var curves: [Int: [Shape]] = [:]
        let space = CGFloat(Engraver.space)
        for part in parts {
            let line = lines[part.line], heads = line.glyphs.filter { part.notes.contains($0.note) && (0xE0A0...0xE0AF).contains($0.code & 0xFFFF % 0x2000 | 0xE000) }.sorted { $0.y < $1.y }
            guard let top = heads.first, let bottom = heads.last, let staff = line.staves.min(by: { abs(CGFloat($0) + 2 * space - CGFloat(top.y)) < abs(CGFloat($1) + 2 * space - CGFloat(top.y)) }) else { continue }
            let down = CGFloat(top.y + bottom.y) / 2 > CGFloat(staff) + 2.1 * space, head = down ? bottom : top, x = CGFloat(head.x) + 0.6 * space, y = CGFloat(head.y) + (down ? 0.9 : -0.9) * space
            curves[part.line, default: []].append(part.ends ? Self.curve(x - 2.4 * space, x, y, head.note, down: down) : Self.curve(x, max(x + 2 * space, CGFloat(line.columns.last!.x)), y, head.note, down: down))
        }
        return curves.isEmpty ? self : with(notes, curves)
    }
}
