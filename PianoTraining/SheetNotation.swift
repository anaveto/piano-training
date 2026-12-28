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
}

/// The one rule for octave lines, in music and in questions.
enum OctaveLine {
    /// How many octaves nearer to the staff notes that sound together, or in one bar, are written: where one lies beyond so many ledger lines above the upper
    /// staff or below the lower one, and the others stay on the staff or next to it. `steps`: from the lowest line of the staff. Below 0: under a line.
    static func up(_ steps: [Int], isUpper: Bool, beyond ledgers: Int) -> Int {
        guard let low = steps.min(), let high = steps.max() else { return 0 }
        let far = isUpper ? high - 9 - 2 * ledgers : -1 - 2 * ledgers - low
        let own = (0...max(0, (far + 6) / 7)).last { $0 == 0 || (isUpper ? low - 7 * $0 >= -2 : high + 7 * $0 <= 10) }!
        return isUpper ? own : -own
    }
}

extension Sheet {
    /// The bars of each line are as many as fit, `most` at the most; a new key or metre begins a new line. `tolerant`: a bar that
    /// cannot be drawn stays empty, in place of an error, and a line that cannot is broken. `flows`: the metre may change within a line.
    /// `empty`: also the rests of a voice that has nothing else, beside another one. `stops`: bars that begin a line in any case.
    /// `above`: another one's part of the same bars, on one staff over these two; its notes have the voices from 100 on.
    func engraved(_ engraver: Engraver, most: Int = 4, exercise: Int = 0, tolerant: Bool = false, flows: Bool = false, empty: Bool = false, stops: Set<Int> = [], above: Sheet? = nil) throws -> Engraving {
        var sheet = self, reasons: [Int: String] = [:], stops = stops
        while true {
            do {
                var out = try sheet.engrave(engraver, most, exercise, flows, empty, stops, above)
                (out.missing, out.reasons) = (Set(reasons.keys), reasons)
                return out
            } catch let error as Broken where tolerant {
                // The bars that do not even stand alone. If each does, the line is broken in two; a bar that fails only in its place is empty, too.
                let held = sheet.ties(), alone = error.bars.filter { bar in
                    do {
                        _ = try engraver.engrave(sheet.music(bar..<bar + 1, ties: held, empty: empty).0, exercise: 0, key: sheet.key(at: bar), keeps: empty)
                        return false
                    } catch { return true }
                }
                if alone.isEmpty, error.bars.count > 1 {
                    stops.insert(error.bars.lowerBound + error.bars.count / 2)
                    continue
                }
                let bad = Set(alone.isEmpty ? Array(error.bars) : alone).subtracting(reasons.keys)
                guard !bad.isEmpty else { throw error.reason }
                for bar in bad {
                    let plain = sheet.plain(bar)
                    if plain != sheet.bars[bar] {
                        log.notice("\(self.title, privacy: .public), bar \(bar + 1) without its small notes and tremolos: \(String(describing: error.reason), privacy: .public)")
                        sheet.bars[bar] = plain
                    } else { (sheet.bars[bar].voices, reasons[bar]) = (Bar().voices, "\(error.reason)") }
                }
            } catch let error as Broken { throw error.reason }
        }
    }

    /// A bar without the small notes beside the piece and without tremolos between two notes: they do not always fit into its time, or under a new clef.
    private func plain(_ bar: Int) -> Bar {
        var own = bars[bar]
        for v in own.voices.indices {
            let starts = Self.starts(own.voices[v].events, bar: ticks(of: bar))
            for e in own.voices[v].events.indices {
                if own.voices[v].events[e].marks.contains("cue") { own.voices[v].events[e] = Event(gap: starts[e + 1] - starts[e]) }
                own.voices[v].events[e].marks = own.voices[v].events[e].marks.filter { !$0.hasPrefix("tremolo-to-") }
            }
        }
        return own
    }

    /// A line that cannot be drawn.
    private struct Broken: Error { let bars: Range<Int>, reason: Error }

    private func engrave(_ engraver: Engraver, _ most: Int, _ exercise: Int, _ flows: Bool, _ empty: Bool, _ stops: Set<Int>, _ above: Sheet?) throws -> Engraving {
        var pieces: [Piece] = [], spots: [Engraving.Spot] = [], lines: [Range<Int>] = [], broken: [(line: Int, spot: Engraving.Spot, next: Engraving.Spot)] = []
        var first = 0, full = 0
        let held = self.ties(), slurs = self.slurs, others = above?.ties() ?? [:]
        while first < bars.count {
            // The one beat after a passage stands on its last line.
            let most = first + most + 1 == bars.count && ticks(of: bars.count - 1) < time(at: bars.count - 1).ticks ? most + 1 : most
            let end = (first + 1..<min(bars.count, first + most) + 1).first { $0 == bars.count || stops.contains($0) || bars[$0].sharps.map { $0 != sharps(at: first) } ?? false || !flows && bars[$0].time.map { $0 != time(at: first) } ?? false || bars[$0].signs?.contains { $0.name == "movement" && $0.tick == 0 } == true } ?? min(bars.count, first + most)
            var number = end - first
            while true {
                do {
                    var (music, own) = try music(first..<first + number, ties: held, slurs: slurs, empty: empty, isPlain: above != nil)
                    if let above { try add(above, others, first..<first + number, to: music, &own) }
                    // Fewer bars than on the lines before are as wide as those, and the rest of the line stays empty; so does half of it beside a single bar.
                    let here = (first..<first + number).reduce(0) { $0 + ticks(of: $1) }, share = full > 0 ? Double(here) / Double(full) : bars.count == 1 ? 0.5 : 1
                    var piece: Piece?
                    for share in number == end - first ? [share, 1.35 * share] : [] where piece == nil && share < 0.8 {
                        do { piece = try engraver.engrave(music, exercise: exercise, key: key(at: first), share: share, keeps: empty) } catch {}
                    }
                    pieces.append(try piece ?? engraver.engrave(music, exercise: exercise, key: key(at: first), keeps: empty))
                    full = max(full, here)
                    spots += own
                    break
                } catch is Engraver.Wide where number > 1 { number -= 1 } catch { throw Broken(bars: first..<first + number, reason: error) }
            }
            lines.append(first..<first + number)
            first += number
        }
        for (from, to) in held where lines.first(where: { $0.contains(from.bar) })?.contains(to.bar) == false { broken.append((lines.firstIndex { $0.contains(from.bar) }!, from, to)) }
        // A bar shorter than its metre at the beginning is an upbeat.
        let time = time(at: 0), upbeat = ticks(of: 0) < time.ticks ? ticks(of: 0) : 0
        var piece = Piece(lines: pieces)
        // Under a slur that goes on in the next line, a line's last note is no end.
        var notes = piece.notes
        for line in lines.dropLast() {
            for own in slurs where own.from.bar < line.upperBound && own.to.bar >= line.upperBound {
                let lane = lane(own.from.bar, own.from.voice)
                guard let last = spots.last(where: { $0.bar == line.upperBound - 1 && $0.voice < 100 && $0.pitch != nil && self.lane($0.bar, $0.voice) == lane }) else { continue }
                let voice = last.voice
                for index in spots.indices where spots[index].bar == last.bar && spots[index].voice == voice && spots[index].event == last.event && notes[index].touch == .plain && notes[index].end > notes[index].start {
                    let own = notes[index]
                    notes[index] = Piece.Note(key: own.key, start: own.start, end: own.end, staff: own.staff, voice: own.voice, touch: .legato, last: own.last)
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
                guard own.from.bar < line.lowerBound || own.to.bar >= line.upperBound, let part = clipped(own, to: line), part.from == part.to else { return nil }
                return (number, Set(spots.indices.filter { spots[$0].place == part.from && spots[$0].pitch != nil }), own.from.bar < line.lowerBound)
            }
        })
        piece.extras = extras
        piece.counted = zip(begins, metres).map { ($0, $1) }
        return Engraving(piece: piece, spots: spots, lines: lines)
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
    private func music(_ range: Range<Int>, ties: [Engraving.Spot: Engraving.Spot], slurs all: [Slur]? = nil, empty: Bool = false, isFile: Bool = false, isPlain: Bool = false) throws -> (Music, [Engraving.Spot]) {
        let part = Node("part", ["id": "P1"]), root = Node("score-partwise", ["version": "4.0"], [Node("part-list", [:], [Node("score-part", ["id": "P1"], [Node("part-name")])]), part])
        var spots: [Engraving.Spot] = [], octaves: [Int] = [], begun = 0, open: Set<Int> = []
        let metres = metres
        // The slurs of each event by numbers, the same one again only where the slur before it has ended, also in the order of the file: in an earlier bar, or
        // before it in its voice. Hairpins that the line before left open go on from its first note.
        var curves: [Place: (stops: [Int], starts: [Int])] = [:], hairpins: [Int: String] = [:], numbers: [Slur] = []
        for own in slurs(in: range, of: all).sorted(by: { ($0.from, $0.to) < ($1.from, $1.to) }) {
            let bar = own.from.bar, voice = own.from.voice
            let index = numbers.firstIndex { $0.to.bar < bar || $0.to.bar == bar && $0.to.event < own.from.event && [$0.from, $0.to, own.to].allSatisfy { $0.bar != bar || $0.voice == voice } } ?? numbers.count
            if index < numbers.count { numbers[index] = own } else { numbers.append(own) }
            curves[own.from, default: ([], [])].starts.append(index + 1)
            curves[own.to, default: ([], [])].stops.append(index + 1)
        }
        for bar in bars[..<range.lowerBound] {
            for sign in bar.signs ?? [] where sign.isHairpin { hairpins[sign.number] = sign.name == "stop" ? nil : sign.name }
        }
        // The glissandos of each voice that go to its next note.
        var glides: [Int: [String]] = [:]
        let drawn = isFile || isPlain ? [] : octaveLines(range)
        for own in drawn { octaves += [own.begin, own.end, own.staff, own.up] }
        let stops = Set(ties.filter { range.contains($0.key.bar) && range.contains($0.value.bar) }.map(\.value)), sharps = sharps(at: range.lowerBound)
        for number in range {
            let bar = bars[number], whole = ticks(of: number), measure = Node("measure", ["number": "\(number + 1)"])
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
                let time = time(at: number), isNew = number == 0 || bar.time != nil && bar.time != self.time(at: number - 1)
                measure.children.append(Node("attributes", [:], [
                    Node("divisions", text: "480"), Node("key", [:], [Node("fifths", text: "\(sharps)")] + (isFile ? [Node("mode", text: isMinor ? "minor" : "major")] : [])),
                    Node("time", (isNew ? [:] : ["print-object": "no"]).merging(time.sign) { a, _ in a }, [Node("beats", text: "\(time.beats)"), Node("beat-type", text: "\(time.unit)")]), Node("staves", text: "2"),
                    text(clef(0, at: number)), text(clef(1, at: number))]))
            } else {
                let new = bar.clefs.filter { $0.tick == 0 && $0 != lastClef($0.staff, before: number) }
                let time = bar.time.map { $0 == self.time(at: number - 1) ? [] : [Node("time", $0.sign, [Node("beats", text: "\($0.beats)"), Node("beat-type", text: "\($0.unit)")])] } ?? []
                let key = isFile && bar.sharps.map { $0 != self.sharps(at: number - 1) } ?? false ? [Node("key", [:], [Node("fifths", text: "\(bar.sharps!)")])] : []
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
            // Verovio takes a clef right before grace notes for one after them: it stands before the rest that comes first, if there is one.
            for (i, clef) in changes.enumerated() where !isFile {
                let near = bar.voices.filter { $0.staff == clef.staff }.map { voice in
                    let starts = Self.starts(voice.events, bar: whole)
                    return voice.events.indices.map { (start: starts[$0], event: voice.events[$0]) }
                }
                if near.contains(where: { $0.contains { $0.start == clef.tick && $0.event.isGrace } }),
                   let rest = near.flatMap({ $0 }).last(where: { $0.start < clef.tick && $0.event.pitches.isEmpty && !$0.event.isGrace })?.start, rest > 0,
                   !near.contains(where: { $0.contains { rest..<clef.tick ~= $0.start && !$0.event.pitches.isEmpty } }) { changes[i].tick = rest }
            }
            // Octave lines of its own; else far above the staff one takes the notes down, below the lower one up.
            var lift = [0, 0]
            let shifts = (bar.octaves ?? []).filter { $0.from < whole }.map { (staff: $0.staff, from: $0.from, to: min(whole, $0.to ?? whole), up: $0.up) }
            for staff in 0...1 where !isFile && !isPlain && !shifts.contains(where: { $0.staff == staff }) && !bar.clefs.contains(where: { $0.staff == staff && $0.tick > 0 })
                && !bar.voices.contains(where: { $0.staff == staff && $0.events.last?.isGrace == true }) {
                let low = clef(staff, at: number).low
                let steps = bar.voices.flatMap { voice in voice.events.flatMap { $0.pitches.filter { ($0.isAcross ? 1 - voice.staff : voice.staff) == staff }.map { $0.step - low } } }
                lift[staff] = OctaveLine.up(steps, isUpper: staff == 0, beyond: 5)
                if lift[staff] != 0 { octaves += [begun, begun + whole, staff, lift[staff]] }
            }
            if number == range.lowerBound {
                for (own, name) in hairpins.sorted(by: { $0.key < $1.key }) where !(bar.signs ?? []).contains(where: { $0.tick == 0 && $0.number == own && $0.isHairpin }) {
                    measure.children.append(Sign(name: name, number: own, staff: 0, tick: 0).node())
                    open.insert(own)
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
            for var sign in bar.signs ?? [] {
                sign.tick = min(sign.tick, whole)
                let isStop = sign.name == "stop"
                if isStop, open.remove(sign.number) == nil { continue }
                go(to: sign.tick)
                if sign.isHairpin, !isStop { open.insert(sign.number) }
                measure.children.append(sign.node())
            }
            if number == range.upperBound - 1, !isFile {
                go(to: whole)
                open.sorted().forEach { measure.children.append(Sign(name: "stop", number: $0, staff: 0, tick: whole).node()) }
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
                if turns[staff] {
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
            for (v, voice) in bar.voices.enumerated() {
                let starts = Self.starts(voice.events, bar: whole), tuplets = Tuplets(voice.events), beams = beams(voice.events, starts, number, tuplets, metres[number]), pairs = Self.pairs(voice.events)
                if voice.events.allSatisfy({ $0.gap != nil }) { continue }
                if !empty, voice.events.allSatisfy(\.pitches.isEmpty), bar.voices.contains(where: { $0.staff == voice.staff && $0 != voice && $0.events.contains { !$0.pitches.isEmpty } && $0.events[0].gap == nil }) { continue }
                // Four to a staff, as MuseScore counts them; more get numbers that neither staff has.
                let place = bar.voices[..<v].count { $0.staff == voice.staff }, name = "\(place < 4 ? 4 * voice.staff + place + 1 : 2 * place + voice.staff + 1)"
                if turns[voice.staff] { go(to: 0) }
                for (e, written) in voice.events.enumerated() where written.gap == nil {
                    let event = written
                    let start = starts[e], ticks = event.isGrace ? 0 : min(starts[e + 1], max(whole, start + 1)) - start
                    if start >= whole, !event.isGrace { throw Unfit("bar \(number + 1) is too long") }
                    for clef in changes where clef.staff == voice.staff && clef.tick <= start {
                        wait(to: clef.tick, name, voice.staff)
                        measure.children.append(Node("attributes", [:], [text(clef)]))
                        changes.removeAll { $0 == clef }
                    }
                    if !later.isEmpty { shift(to: start, voice.staff) }
                    wait(to: start, name, voice.staff)
                    let own = curves[Place(bar: number, voice: v, event: e)]
                    var marks = (own?.stops ?? []).map { Node("slur", ["type": "stop", "number": "\($0)"]) } + (own?.starts ?? []).map { Node("slur", ["type": "start", "number": "\($0)"]) }
                    let ahead = event.marks.contains { ["glissando", "slide"].contains($0) } && next(after: Engraving.Spot(bar: number, voice: v, event: e, pitch: nil), before: range.upperBound)
                    marks += Self.notations(event, tremolo: pairs[e], glides: ahead)
                    if !event.pitches.isEmpty, !event.isGrace {
                        marks += (glides[v] ?? []).map { Node($0, ["type": "stop", "number": "1"]) }
                        glides[v] = ahead ? ["glissando", "slide"].filter(event.marks.contains) : nil
                    }
                    if let kind = tuplets.marks[e] { marks += kind.map { Node("tuplet", ["type": $0, "bracket": tuplets.isOpen(e, beams) ? "yes" : "no"]) } }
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
                            note.children.append(Node("pitch", [:], [Node("step", text: Music.letters[pitch.step % 7]), Node("alter", text: "\(pitch.alter)"), Node("octave", text: "\(pitch.step / 7 - (isFile ? 0 : shifts.first { $0.staff == staff && $0.from <= start && start < $0.to }?.up ?? lift[staff]))")]))
                        } else { note.children.append(Node("rest", event.length.type == 0 ? ["measure": "yes"] : [:])) }
                        if !event.isGrace { note.children.append(Node("duration", text: "\(ticks)")) }
                        if p != nil {
                            var kinds: [String] = []
                            if stops.contains(spot) { kinds.append("stop") }
                            if let next = ties[spot], range.contains(next.bar) { kinds.append("start") }
                            note.children += kinds.map { Node("tie", ["type": $0]) }
                            notations = kinds.map { Node("tied", ["type": $0]) } + notations
                            if let finger = event.pitches[p!].finger { notations.append(Node("technical", [:], [Node("fingering", text: finger)])) }
                            if event.marks.contains("arpeggiate") { notations.append(Node("arpeggiate")) } else if event.marks.contains("arpeggiate-down") { notations.append(Node("arpeggiate", ["direction": "down"])) }
                            if event.marks.contains("non-arpeggiate"), event.pitches.count > 1, p == 0 || p == event.pitches.count - 1 { notations.append(Node("non-arpeggiate", ["type": p == 0 ? "bottom" : "top"])) }
                        }
                        // Beside the piece: in small print.
                        if event.marks.contains("cue") { note.children.insert(Node("cue"), at: 0) }
                        note.children.append(Node("voice", text: name))
                        if event.length.type > 0 {
                            note.children.append(Node("type", text: [1: "whole", 2: "half", 4: "quarter", 8: "eighth", 16: "16th", 32: "32nd", 64: "64th", 128: "128th"][pairs[e] == nil ? event.length.type : event.length.type / 2] ?? "quarter"))
                            note.children += (0..<event.length.dots).map { _ in Node("dot") }
                            if pairs[e] != nil { note.children.append(Node("time-modification", [:], [Node("actual-notes", text: "2"), Node("normal-notes", text: "1")])) }
                            else if event.length.isTuplet { note.children.append(Node("time-modification", [:], [Node("actual-notes", text: "\(event.length.actual)"), Node("normal-notes", text: "\(event.length.normal)")])) }
                        }
                        note.children.append(Node("staff", text: "\(staff + 1)"))
                        if p == 0, pairs[e] == nil { note.children += beams[e].enumerated().map { Node("beam", ["number": "\($0.offset + 1)"], text: $0.element) } }
                        if !notations.isEmpty { note.children.append(Node("notations", [:], notations)) }
                        measure.children.append(note)
                    }
                    if !event.isGrace { now = start + ticks }
                }
                if turns[voice.staff], now < whole { wait(to: whole, name, voice.staff) }
                if !later.isEmpty { shift(to: whole - 1, voice.staff) }
            }
            shift(to: whole, nil)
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
        // Accidentals by the signature of each part of it.
        var first = range.lowerBound
        while first < range.upperBound {
            let end = (first + 1..<range.upperBound).first { self.sharps(at: $0) != self.sharps(at: $0 - 1) } ?? range.upperBound
            try Music.writeSigns(Node("part", [:], Array(part.children[first - range.lowerBound..<end - range.lowerBound])), self.sharps(at: first))
            first = end
        }
        if !isFile { root.attributes["tempo"] = "shown" }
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

    /// Two neighbours that are played in turn, as one tremolo.
    private static func pairs(_ events: [Event]) -> [Int: (type: String, strokes: String)] {
        var out: [Int: (type: String, strokes: String)] = [:]
        for (index, event) in events.enumerated().dropLast() where out[index] == nil && !event.isGrace && !event.pitches.isEmpty && event.length.type > 1 && !event.length.isTuplet {
            guard let mark = event.marks.first(where: { $0.hasPrefix("tremolo-to-") }), events[index + 1].length == event.length, !events[index + 1].isGrace, !events[index + 1].pitches.isEmpty else { continue }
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

    /// Where triplets, and other such groups, begin and end.
    private struct Tuplets {
        private(set) var marks: [Int: [String]] = [:], all: [ClosedRange<Int>] = [], loose: [Int] = []

        /// Some of the group's notes have no beam: it needs a bracket.
        func isOpen(_ event: Int, _ beams: [[String]]) -> Bool { all.first { $0.contains(event) }?.contains { beams[$0].isEmpty } ?? false }

        init(_ events: [Event]) {
            var first: Int?, last = 0, sum = 0.0, unit = 0.0
            /// One that lacks a note has its number, too, or nobody sees why the bar does not add up.
            func close() {
                defer { first = nil }
                guard let begin = first else { return }
                loose += events.indices[begin...last].filter { !events[$0].isGrace }
                guard begin < last else { return }
                marks[begin, default: []].append("start")
                marks[last, default: []].append("stop")
                all.append(begin...last)
            }
            for (index, event) in events.enumerated() where !event.isGrace {
                guard event.gap == nil, event.length.isTuplet else { close(); continue }
                if first == nil || events[first!].length.actual != event.length.actual { close(); (first, sum, unit) = (index, 0, .infinity) }
                last = index
                sum += event.length.plain
                unit = min(unit, 1920 / Double(event.length.type))
                if (sum / unit).truncatingRemainder(dividingBy: Double(event.length.actual)) == 0, first != index {
                    marks[first!, default: []].append("start")
                    marks[index, default: []].append("stop")
                    all.append(first!...index)
                    first = nil
                }
            }
            close()
        }
    }

    /// Notes of a triplet, or of another such group, that lacks its other notes.
    func looseTuplets(_ bar: Int) -> [Engraving.Spot] {
        !bars.indices.contains(bar) ? [] : bars[bar].voices.indices.flatMap { voice in Tuplets(bars[bar].voices[voice].events).loose.map { Engraving.Spot(bar: bar, voice: voice, event: $0, pitch: nil) } }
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

    /// The beams of each event, from the outer one: within a beat, a quarter in 2/2 too, plain eighths in two quarters of 4/4 and 2/2, three in 6/8.
    private func beams(_ events: [Event], _ starts: [Int], _ bar: Int, _ tuplets: Tuplets, _ metre: Metre) -> [[String]] {
        var out = [[String]](repeating: [], count: events.count), group: [Int] = []
        let time = time(at: bar), isCompound = time.unit >= 8 && time.beats % 3 == 0, beat = isCompound ? 3 * 1920 / time.unit : 480
        // An upbeat ends with the bar.
        let late = max(0, time.ticks - ticks(of: bar)), shift = late % beat
        // The groups of an uneven metre, as the page says or as its notes show.
        let edges = (time.unit >= 8 && shift == 0 ? time.groups ?? (Set(metre.groups).count > 1 ? metre.groups : []) : []).reduce(into: [0]) { $0.append($0.last! + $1 * 1920 / time.unit) }
        /// Notes of one group of five over two beats stay together, too.
        func isApart(_ a: Int, _ b: Int, _ wide: Int) -> Bool {
            let one = tuplets.all.firstIndex { $0.contains(a) }, other = tuplets.all.firstIndex { $0.contains(b) }
            if let group = one ?? other, starts[tuplets.all[group].upperBound + 1] - starts[tuplets.all[group].lowerBound] > wide { return one != other }
            if edges.count > 1 { return edges.lastIndex { $0 <= starts[a] } != edges.lastIndex { $0 <= starts[b] } }
            return (starts[a] + late) / wide != (starts[b] + late) / wide
        }
        func flags(_ event: Event) -> Int { [8: 1, 16: 2, 32: 3, 64: 4, 128: 5][event.length.type] ?? 0 }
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
        for (index, event) in events.enumerated() where !event.isGrace {
            guard event.gap == nil, !event.pitches.isEmpty, flags(event) > 0 else { close(); continue }
            if let first = group.first {
                let wide = !isCompound && (time.unit < 4 || time.unit == 4 && time.beats % 2 == 0) && shift == 0 && (group + [index]).allSatisfy { flags(events[$0]) == 1 && !events[$0].length.isTuplet } ? 2 * beat : beat
                if event.beam == false || event.beam == nil && isApart(first, index, wide) { close() }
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
    /// Ties from one line to the next: one key held, as within a line, with a short curve at each side.
    fileprivate func tied(_ ties: [(line: Int, first: Int, next: Int)]) -> Piece {
        guard !ties.isEmpty else { return self }
        var notes = notes, curves: [Int: [Shape]] = [:], ends: [Int: Int] = [:]
        let space = CGFloat(Engraver.space)
        for tie in ties.sorted(by: { notes[$0.first].start > notes[$1.first].start }) {
            let (a, b) = (notes[tie.first], notes[tie.next])
            // Two voices may be tied to one note.
            let end = ends[tie.next] ?? b.end, last = b.end > b.start ? b.last ?? b.start : a.last, begin = b.end > b.start || ends[tie.next] == nil ? b.start : a.end
            ends[tie.next] = end
            notes[tie.first] = Note(key: a.key, start: a.start, end: max(a.end, end), staff: a.staff, voice: a.voice, touch: a.touch, last: last)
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
