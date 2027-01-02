import Foundation
import Testing

/// Made-up sheets (MadeSheets.swift) on all their ways through the app, each way written down and compared with what stands in RuleTests/Runs/ (RunTests.swift says how): as a file and read back, drawn, played, in other keys, edited.
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct SheetRunTests {
    init() throws {
        try MadeMusic.takesPlace()
        begin()
        Today.held = Date(timeIntervalSince1970: 1_793_966_400)
        // What it says of itself as it opens differs from one Mac to another.
        _ = Library.shared
        (Log.on, Log.lines) = (true, [])
    }

    // MARK: As a file, and read back

    @Test(arguments: MadeSheets.all) func asAFile(_ own: MadeSheets.Made) throws {
        var run = WholeRun()
        let sheet = own.make()
        run.say("the sheet\n" + sheet.inFull.joined(separator: "\n"))
        run.attempt("the file") { run in
            let file = try sheet.file(), root = try #require(Node.read(file))
            run.say("the file\n" + root.lines.joined(separator: "\n"))
            var back = try Sheet(file: file)
            run.say("read back: " + back.told(from: sheet) + (back == sheet ? "" : "\n" + back.inFull.joined(separator: "\n")))
            back.bars.append(contentsOf: sheet.bars.prefix(1))
            run.say("with a bar more: " + back.told(from: sheet))
        }
        try run.compare("sheet \(own.name), file")
    }

    // MARK: Drawn

    @Test(arguments: MadeSheets.all) func drawn(_ own: MadeSheets.Made) throws {
        var run = WholeRun()
        let sheet = own.make()
        run.attempt("drawn") { run in
            let own = try sheet.engraved(theEngraver, tolerant: true, flows: true)
            run.say(own.inFull.joined(separator: "\n"))
            for (number, line) in own.piece.lines.enumerated() { let on = line.goingOn; if on.inFull != line.inFull { run.say("line \(number) where the music goes on: " + on.inFull.filter { !line.inFull.contains($0) }.joined(separator: "; ")) } }
        }
        for (most, tolerant, flows, empty, stops) in [(1, true, true, true, []), (2, false, false, false, [3]), (3, true, false, true, [1, 5]), (8, true, true, false, [])] as [(Int, Bool, Bool, Bool, Set<Int>)] {
            run.attempt("\(most) bars at the most\(tolerant ? ", tolerant" : "")\(flows ? ", flowing" : "")\(empty ? ", with empty voices" : "")\(stops.isEmpty ? "" : ", lines at \(stops.sorted())")") { run in
                let own = try sheet.engraved(theEngraver, most: most, exercise: 3, tolerant: tolerant, flows: flows, empty: empty, stops: stops)
                run.say("\(most) bars at the most\(tolerant ? ", tolerant" : "")\(flows ? ", flowing" : "")\(empty ? ", with empty voices" : ""): lines \(own.lines), missing \(own.missing.sorted())\n"
                    + own.piece.lines.enumerated().map { "line \($0.offset): " + $0.element.inShort }.joined(separator: "\n") + "\nnotes \(digest(own.piece.notes.map(\.inFull))), spots \(digest(own.spots.map { "\($0)" }))")
            }
        }
        try run.compare("sheet \(own.name), drawn")
    }

    /// Notes that are not to be seen yet: which of them a line, a beam, a slur or a tie comes up with.
    @Test(arguments: ["ties and slurs", "several voices", "beams as they are asked for", "signs at notes", "far above and far below"]) func hiddenWithTheirNotes(_ name: String) throws {
        var run = WholeRun()
        let piece = try MadeSheets.all.first { $0.name == name }!.make().engraved(theEngraver, tolerant: true, flows: true).piece, notes = piece.notes.indices
        for (way, secret) in [("all", Set(notes)), ("the right hand", Set(notes.filter { piece.notes[$0].staff == 0 })), ("every second one", Set(notes.filter { $0 % 2 == 1 })), ("every third one", Set(notes.filter { $0 % 3 == 0 })), ("all but the first", Set(notes.dropFirst()))] {
            for (number, line) in piece.lines.enumerated() {
                let heads = line.heads
                run.say("\(way), line \(number): areas " + line.shapes.map { "\($0.note == -1 ? "" : "of \($0.note) ")\(piece.hidden(at: $0, in: line, heads, secret).map(String.init) ?? "-")" }.joined(separator: " ")
                    + "; strokes " + line.strokes.map { piece.hidden(under: $0, in: line, heads, secret).map(String.init) ?? "-" }.joined(separator: " "))
            }
        }
        try run.compare("sheet \(name), hidden")
    }

    /// What holds the place of a bar on the page of the piece, and what a finger there means.
    @Test(arguments: MadeSheets.all) func onThePlate(_ own: MadeSheets.Made) throws {
        var run = WholeRun()
        let sheet = own.make()
        run.attempt("the plate") { run in
            let plate = try Plate(sheet, empty: true)
            run.say("bars begin at \(plate.begins)")
            for number in plate.drawings.indices {
                let line = PlateLine(plate: plate, number: number)
                run.say("line \(number): bars \(line.bars), edges \(plate.edges[number].map(tenth)), numbers \(BarNumbers.allCases.map { line.printed($0) { sheet.number($0) } })")
                run.say("boxes " + line.boxes.sorted { $0.key < $1.key }.map { "\($0.key): \(thousandth($0.value))" }.joined(separator: "  "))
                let high = Double(line.line.height) / PlateLine.width * 1000
                for y in stride(from: 0.0, through: high, by: high / 7) {
                    run.say("at \(tenth(y * 180)): " + stride(from: 10.0, through: 990, by: 70).map { x in
                        let tap = line.tapped(CGPoint(x: x, y: y), width: 1000, fillsRests: true), hit = line.hit(CGPoint(x: x, y: y), width: 1000, reach: 1)
                        return "\(tap.bar)\(tap.spot.map { ":\($0.voice).\($0.event).\($0.pitch ?? -1)" } ?? "")" + (hit.spot == tap.spot ? "" : "/\(hit.spot.map { "\($0.voice).\($0.event)" } ?? "-")")
                    }.joined(separator: " "))
                }
                let ticks = stride(from: line.line.start - 240, through: line.line.end + 240, by: 300).map(Double.init)
                for kind in Cursor.allCases { run.say("cursor \(kind): " + ticks.map { line.cursor($0, kind).map(tenth) ?? "-" }.joined(separator: " ")) }
                if let spot = plate.engraving.spots.first(where: { line.bars.contains($0.bar) }) { run.say("notes \(plate.notes(spot).sorted()), of the chord \(plate.notes(spot.place.spot).sorted())") }
            }
        }
        try run.compare("sheet \(own.name), plate")
    }

    // MARK: Played

    @Test(arguments: MadeSheets.all) func played(_ own: MadeSheets.Made) throws {
        var run = WholeRun()
        let sheet = own.make(), count = sheet.bars.count
        run.say("bars begin at \(sheet.begins), counted \(sheet.metres.map(\.name)), too long by \(sheet.bars.indices.map(sheet.excess))")
        run.say("range \(sheet.range.map { "\($0)" } ?? "none"), names \(sheet.bars.indices.map { sheet.name($0..<$0 + 1) }), from the second \(sheet.name(min(1, count - 1)..<count)), tempo \(sheet.bars.indices.map { Int((100 * sheet.speed(at: $0)).rounded()) })")
        run.say("movements \(sheet.movements.map { "\($0) \(sheet.name(ofMovement: $0) ?? "-")" }), keys \(sheet.bars.indices.map { sheet.key(at: $0).name })")
        for part in [0..<count, 1..<count, 0..<max(1, count - 1), count / 2..<count, count / 3..<max(count / 3 + 1, count - count / 3)] where !part.isEmpty {
            let out = sheet.writtenOut(part)
            run.say("bars \(part): \(sheet.played(part).map { "\($0.bar)\($0.by.map { " \($0)" } ?? "")" }), repeats \(sheet.hasRepeats(part)), \(out.ways.map { "\($0.at): \($0.name)\($0.isBack ? ", back" : "")" })")
            if out.bars != Array(part) { run.say("written out\n" + out.sheet.inFull.joined(separator: "\n")) }
        }
        run.say("bends \(sheet.bends(sheet.order).map { "\($0.start)-\($0.end) \(thousandth($0.from)) to \(thousandth($0.to))" })")
        func told(_ name: String, _ notes: [Sheet.Sounding]) { run.say(name + "\n" + notes.map { "  \($0.key) \(thousandth($0.on))-\(thousandth($0.off))\($0.velocity.map { " \($0)" } ?? "")\($0.by == .piano ? "" : " by \($0.by)")" }.joined(separator: "\n")) }
        told("played", sheet.sounding(tempo: sheet.tempo))
        told("as it is written", sheet.sounding(tempo: 60, .plain))
        for staff in 0...1 { run.say("hand \(staff): \(digest(sheet.sounding(tempo: 120, staff: staff).map { "\($0)" }))") }
        if count > 2 { told("bars 2 and 1", sheet.sounding(tempo: 100, order: [1, 0])) }
        let clock = sheet.clock(tempo: 90)
        run.say("the clock ends at \(thousandth(clock.end)) and stands at " + (-1...12).map { tenth(180 * clock.tick(Double($0) * clock.end / 11)) }.joined(separator: " "))
        try run.compare("sheet \(own.name), played")
    }

    // MARK: In other keys, and parts of it

    @Test(arguments: MadeSheets.all) func inOtherKeys(_ own: MadeSheets.Made) throws {
        var run = WholeRun()
        let sheet = own.make()
        for sharps in -7...7 {
            run.attempt("in \(sharps)") { run in
                let new = try sheet.transposed(to: sharps)
                run.say("in \(sharps): " + ([-6, 1].contains(sharps) ? new.inFull.joined(separator: "\n") : "\(new.range.map { "\($0)" } ?? "-") \(digest(new.inFull)), \(new.bars.map { $0.sharps.map(String.init) ?? "-" }.joined(separator: " "))") + (sheet.range.map { ", fits \(sheet.fits(sharps, $0))" } ?? ""))
            }
        }
        for part in [0..<1, sheet.bars.count / 2..<sheet.bars.count, 1..<3, 2..<5] where part.upperBound <= sheet.bars.count && !part.isEmpty {
            run.say("bars \(part) alone\n" + sheet.excerpt(part, after: true).inFull.joined(separator: "\n"))
            run.say("without the beat after them \(digest(sheet.excerpt(part).inFull)), slurs \(sheet.slurs(in: part).map { "\($0.from) to \($0.to)" }.count)")
        }
        run.say("without what earlier versions did not keep: \(digest(sheet.notesAlone.inFull)), fitted \(digest(sheet.fitted.inFull)), loose groups \(sheet.bars.indices.map { sheet.looseTuplets($0).count }), in bar 99 \(sheet.looseTuplets(99).count)")
        try run.compare("sheet \(own.name), keys")
    }

    // MARK: Metres

    /// How notes are joined by beams in each metre, and where the beats lie.
    @Test func beamsInEachMetre() throws {
        var run = WholeRun()
        for (number, metre) in MadeSheets.metres.enumerated() {
            for pickup in number % 3 == 1 ? [nil, 240, metre.0 * 1920 / metre.1 - 120] : [nil] where pickup ?? 1 > 0 {
                let sheet = MadeSheets.metre(metre, pickup: pickup)
                run.attempt("\(sheet.title)") { run in
                    let bars = try sheet.whole().all("part/measure")
                    run.say("\(sheet.title) \(metre.2.map { "\($0)" } ?? "")\(pickup.map { " after \($0)" } ?? ""), counted \(sheet.metres.map(\.name)), beat \(sheet.bars[0].time!.beat)")
                    for bar in bars {
                        let signs = ["begin": "<", "continue": "=", "end": ">", "forward hook": "-", "backward hook": "_"]
                        let notes = bar.all("note").filter { $0.text("voice") == "1" }.map { note -> String in
                            let dots = String(repeating: ".", count: note.all("dot").count), beams = note.all("beam").map { signs[$0.text]! }.joined()
                            let groups = note.all("notations/tuplet").map { ($0.attributes["type"] == "start" ? "[" : "]") + ($0.attributes["bracket"] == "yes" ? "b" : "") }.joined()
                            return (note.text("type") ?? "rest") + dots + beams + groups
                        }
                        run.say("  " + notes.joined(separator: " "))
                    }
                    let own = try sheet.engraved(theEngraver, tolerant: true)
                    run.say("  lines \(own.lines), counted \(own.piece.counted.map { "\($0.start) \($0.metre.name)" }), missing \(own.reasons.sorted { $0.key < $1.key }), \(digest(own.piece.lines.flatMap(\.inFull)))")
                }
            }
        }
        try run.compare("sheet beams in each metre")
    }

    // MARK: Edited

    typealias Spot = Engraving.Spot
    /// The button for a group of three: made where there is none, taken away where there is one.
    private static func three(_ sheet: inout Sheet, _ spot: Spot) -> String {
        do { return try sheet.group(3, on: Pick([spot])) } catch {
            let refusal = (error as? Pick.Refusal)?.text ?? "\(error)"
            do { try sheet.ungroup(Pick([spot])); return "\(refusal) Taken away." } catch { return refusal }
        }
    }
    /// Each on the sheet as the one before left it.
    private static let edits: [(name: String, make: (inout Sheet) -> String)] = [
        ("a note up two steps", { $0.move(Spot(bar: 0, voice: 0, event: 0, pitch: nil), steps: 2); return "" }),
        ("an octave down", { $0.move(Spot(bar: 0, voice: 0, event: 1, pitch: 0), steps: -7); return "" }),
        ("below the piano", { $0.move(Spot(bar: 0, voice: 1, event: 0, pitch: nil), steps: -60); return "" }),
        ("above the piano", { $0.move(Spot(bar: 1, voice: 0, event: 0, pitch: nil), steps: 60); return "" }),
        ("a note that is not there", { $0.move(Spot(bar: 99, voice: 0, event: 0, pitch: nil), steps: 1); $0.set(Spot(bar: 99, voice: 0, event: 0, pitch: nil), keys: [60]); $0.delete(Spot(bar: 0, voice: 9, event: 0, pitch: nil)); _ = three(&$0, Spot(bar: 0, voice: 0, event: 99, pitch: nil)); return "\($0.insert(after: Spot(bar: 0, voice: 0, event: 99, pitch: nil)))" }),
        ("a chord in its place", { $0.set(Spot(bar: 0, voice: 0, event: 0, pitch: nil), keys: [67, 60, 64]); return "" }),
        ("other notes in a chord", { $0.set(Spot(bar: 0, voice: 0, event: 0, pitch: nil), keys: [61, 66, 70]); return "" }),
        ("one of them up to the next", { $0.move(Spot(bar: 0, voice: 0, event: 0, pitch: 0), steps: 3); return "" }),
        ("the lowest one away", { $0.delete(Spot(bar: 0, voice: 0, event: 0, pitch: 0)); return "" }),
        ("a note for the rest of a bar", { $0.set(Spot(bar: 2, voice: 1, event: 0, pitch: nil), keys: [48], length: Sheet.Length(type: 2)); return "" }),
        ("a note in silence", { $0.change(Spot(bar: 2, voice: 1, event: 0, pitch: nil)) { $0.gap = 240 }; $0.set(Spot(bar: 2, voice: 1, event: 0, pitch: nil), keys: [50]); return "" }),
        ("one more after it", { "\($0.insert(after: Spot(bar: 0, voice: 0, event: 1, pitch: nil)))" }),
        ("one more after a rest for the bar", { $0.bars[2].voices[1].events = MadeSheets.row("r:0"); return "\($0.insert(after: Spot(bar: 2, voice: 1, event: 0, pitch: nil)))" }),
        ("three in the time of two", { three(&$0, Spot(bar: 0, voice: 0, event: 1, pitch: nil)) }),
        ("plain again from the middle", { three(&$0, Spot(bar: 0, voice: 0, event: 2, pitch: nil)) }),
        ("one alone", { three(&$0, Spot(bar: 1, voice: 0, event: 0, pitch: nil)) }),
        ("all notes of a voice away", { sheet in for _ in 0..<6 { sheet.delete(Spot(bar: 1, voice: 0, event: 0, pitch: nil)) }; return "" }),
        ("a bar after the first", { $0.insertBar(after: 0); return "" }), ("a bar after the last", { $0.insertBar(after: 99); return "" }),
        ("the first bar away", { $0.deleteBar(0); return "" }), ("a bar that is not there away", { $0.deleteBar(99); return "" }), ("the last bar away", { $0.deleteBar($0.bars.count - 1); return "" }),
        ("another clef", { $0.setClef(Sheet.Clef(staff: 1, sign: "G", line: 2), at: 1); $0.setClef(.treble, at: 1); return "" }), ("the old clef again", { $0.setClef(.bass, at: 1); return "" }),
        ("another metre", { $0.setTime(Sheet.Time(beats: 3, unit: 4), at: 1); $0.setTime(Sheet.Time(beats: 3, unit: 4), at: 1); return "" }), ("another key", { $0.setSharps(-3, at: 1); $0.setSharps(-3, at: 2); $0.setSharps(-1, at: 0); return "" }),
        ("written over the bar line", { "\($0.write([Sheet.Pitch(key: 65, sharps: 0)], Sheet.Length(type: 1, dots: 1), at: Spot(bar: 1, voice: 0, event: 0, pitch: nil)))" }),
        ("a short note written", { "\($0.write([Sheet.Pitch(key: 65, sharps: 0), Sheet.Pitch(key: 69, sharps: 0)], Sheet.Length(type: 16), at: Spot(bar: 1, voice: 0, event: 0, pitch: nil)))" }),
        ("a triplet written", { "\($0.write([Sheet.Pitch(key: 65, sharps: 0)], Sheet.Length(type: 8, actual: 3, normal: 2), at: Spot(bar: 1, voice: 0, event: 1, pitch: nil)))" }),
        ("a rest written at the end", { let bar = $0.bars.count - 1; return "\($0.write([], Sheet.Length(type: 1, dots: 1), at: Spot(bar: bar, voice: 0, event: 0, pitch: nil)))" }),
        ("written where nothing is", { "\($0.write([], Sheet.Length(), at: Spot(bar: 0, voice: 7, event: 0, pitch: nil)))" }),
        ("before and after", { sheet in sheet.bars.indices.flatMap { bar in sheet.bars[bar].voices.indices.flatMap { voice in sheet.bars[bar].voices[voice].events.indices.map { Spot(bar: bar, voice: voice, event: $0, pitch: nil) } } }
            .map { "\($0.bar).\($0.voice).\($0.event): " + [sheet.written(before: $0), sheet.event(after: $0)].map { $0.map { "\($0.bar).\($0.voice).\($0.event)" } ?? "-" }.joined(separator: ", ") }.joined(separator: "  ") }),
        ("three bars more", { $0.append(MadeSheets.all.first { $0.name == "ties and slurs" }!.make().excerpt(0..<3)); return "slurs \($0.slurs.count)" }),
        ("all bars away", { sheet in for _ in sheet.bars { sheet.deleteBar(0) }; return "\(sheet.bars.count)" })]

    @Test(arguments: ["signs at notes", "several voices", "movements", "swing", "clefs"]) func edited(_ name: String) throws {
        var run = WholeRun(), sheet = MadeSheets.all.first { $0.name == name }!.make()
        for bar in sheet.bars.indices { sheet.bars[bar].isRepaired = true }
        for edit in Self.edits {
            let old = sheet, back = edit.make(&sheet)
            run.say("\(edit.name): \(back)\n  " + sheet.told(from: old, most: 2) + "\n" + zip(sheet.bars, old.bars).enumerated().filter { $0.element.0 != $0.element.1 }.flatMap { ["bar \($0.offset)"] + $0.element.0.inFull }.joined(separator: "\n"))
        }
        run.say(sheet.inFull.joined(separator: "\n"))
        try run.compare("sheet \(name), edited")
    }

    /// One thing after the other is taken away from what stands at all bars, at some of them, and at single notes.
    @Test(arguments: MadeSheets.all) func takenAway(_ own: MadeSheets.Made) throws {
        var run = WholeRun()
        let sheet = own.make(), last = sheet.bars.count - 1, first = Spot(bar: 0, voice: 0, event: 0, pitch: nil)
        var choices: [(String, Pick)] = [("all bars", Pick(bars: 0..<last + 1)), ("the right hand", Pick(bars: 0..<last + 1, hand: 0)), ("the left hand of a bar", Pick(bars: last / 2..<last / 2 + 1, hand: 1)), ("nothing", Pick()), ("bars that are not there", Pick(bars: 90..<95)), ("the first note", Pick([first]))]
        for (name, to) in [("to the left hand", Spot(bar: 0, voice: sheet.bars[0].voices.count - 1, event: 0, pitch: nil)), ("over the bar line", Spot(bar: min(1, last), voice: 0, event: 0, pitch: nil)), ("to the last bar", Spot(bar: last, voice: 0, event: 0, pitch: nil)), ("to nothing", Spot(bar: 0, voice: 0, event: 50, pitch: nil))] { choices.append((name, sheet.choice(from: first, to: to))); choices.append((name + ", from there", sheet.choice(from: to, to: first))) }
        for bar in sheet.bars.indices { for event in sheet.bars[bar].voices[0].events.indices.prefix(8) { choices.append(("\(bar).\(event)", Pick([Spot(bar: bar, voice: 0, event: event, pitch: sheet.bars[bar].voices[0].events[event].pitches.count > 1 ? 0 : nil)]))) } }
        for (name, choice) in choices {
            let all = sheet.standing(choice)
            run.say("\(name): \(choice.notes.count) notes, \(all.map(\.name))")
            for thing in all.prefix(name == "all bars" ? 60 : 2) {
                var less = sheet
                less.take(away: thing, of: choice)
                run.say("  without \(thing.name): " + less.told(from: sheet, most: 1).prefix(300))
            }
        }
        try run.compare("sheet \(own.name), taken away")
    }

    // MARK: From notes that were played

    /// What was played to the metronome, in ticks: even, in threes, in fours, both hands at once, held and short, beside the beat.
    private typealias Tone = (key: Int, on: Double, off: Double)
    private static let hands: [(String, [Tone])] = {
        func row(_ count: Int, _ make: (Int, Double) -> Tone) -> [Tone] { (0..<count).map { make($0, Double($0)) } }
        var out: [(String, [Tone])] = [("nothing", []), ("one note", [(60, 0, 400)])]
        out.append(("quarters", row(8) { (60 + $0, $1 * 480 + Double($0 % 3) * 9 - 8, $1 * 480 + 450) }))
        out.append(("short ones", row(8) { (72 - $0, $1 * 480, $1 * 480 + 90) }))
        out.append(("threes", row(12) { (64 + $0 % 5, $1 * 160 + 4, $1 * 160 + 150) }))
        out.append(("fours and eighths", row(12) { place, now in let at = now * 120 + max(0, now - 7) * 120; return (65 + place % 3, at, at + 110) }))
        out.append(("sixes", row(12) { (67, $1 * 80, $1 * 80 + 75) }))
        out.append(("both hands", row(4) { (48 + $0, $1 * 960, $1 * 960 + 900) } + row(4) { (76 + $0, $1 * 960 + 6, $1 * 960 + 940) } + row(4) { (83 - $0, $1 * 960 + 480, $1 * 960 + 700) }))
        out.append(("close together in the bass", [(40, 0, 900), (43, 3, 900), (47, 960, 3900)]))
        out.append(("wide apart", [(36, 0, 100), (50, 0, 100), (51, 0, 100), (90, 0, 1900)]))
        out.append(("after a silence", [(60, 2400, 2800), (62, 3900, 7000)]))
        out.append(("just before the bar", [(60, 1900, 2300), (64, 1870, 1880)]))
        out.append(("the same key twice at once", [(60, 0, 400), (60, 2, 500), (62, 480, 960)]))
        return out
    }()

    @Test func writtenAsItWasPlayed() throws {
        var run = WholeRun()
        for (name, notes) in Self.hands {
            for (time, bar) in [((4, 4), 0), ((3, 4), 1), ((6, 8), 0)] {
                var sheet = MadeSheets.sheet([(0, "C5:4 | D5:4 | "), (1, "")], time: time, sharps: bar == 1 ? -3 : 2)
                sheet.write(played: notes.map { Sheet.Played(key: $0.key, on: $0.on, off: $0.off) }, from: bar)
                run.say("\(name), \(time.0)/\(time.1) from bar \(bar)\n" + sheet.bars.flatMap(\.inFull).joined(separator: "\n"))
            }
            var apart: [(pitches: [Sheet.Pitch], start: Int, end: Int)] = []
            for own in notes.sorted(by: { $0.on < $1.on }) {
                let start = max(0, Int(own.on)) / 40 * 40
                if start >= apart.last?.end ?? 0 { apart.append((pitches: [Sheet.Pitch(key: own.key, sharps: 0)], start: start, end: max(start + 40, Int(own.off) / 40 * 40))) }
            }
            for (time, upbeat) in [(Sheet.Time(), 0), (Sheet.Time(beats: 6, unit: 8), 240), (Sheet.Time(beats: 3, unit: 4), 480), (Sheet.Time(beats: 2, unit: 2), 0), (Sheet.Time(beats: 5, unit: 8), 0), (Sheet.Time(beats: 9, unit: 16), 360)] {
                let own = Sheet([apart, []], time: time, upbeat: upbeat, key: MusicKey(rawValue: 20), tempo: 72)
                run.say("\(name) in \(time.beats)/\(time.unit) after \(upbeat)\n" + own.inFull.joined(separator: "\n"))
            }
        }
        run.say("lengths " + [0, 20, 30, 40, 60, 80, 120, 160, 200, 320, 360, 400, 480, 640, 720, 800, 1000, 1440, 1800, 1920, 2880, 4000].map { "\($0): " + Sheet.lengths($0).map { "\($0.type)\(String(repeating: ".", count: $0.dots))\($0.isTuplet ? "t" : "")" }.joined(separator: " ") }.joined(separator: ", "))
        try run.compare("sheet as it was played")
    }

    /// Where nothing was played there is one bar without a note, with its metre and its key.
    @Test(arguments: [[], [[]], [[], []]] as [[[Int]]]) func whereNothingWasPlayedStandsOneEmptyBar(_ staves: [[Int]]) {
        let own = Sheet(staves.map { _ in [] }, time: Sheet.Time(beats: 3, unit: 4), key: MusicKey(rawValue: 10), tempo: 72)
        #expect(own.bars.count == 1 && own.tempo == 72)
        #expect(own.bars.first?.time == Sheet.Time(beats: 3, unit: 4) && own.bars.first?.sharps == 3 && own.bars.first?.ticks == nil)
        #expect(own.bars.allSatisfy { $0.voices.allSatisfy { $0.events.allSatisfy(\.pitches.isEmpty) } })
    }

    /// A note that is chosen and then gone, as with a bar that was taken away: an edit there changes nothing.
    @Test(arguments: [Spot(bar: 2, voice: 0, event: 0, pitch: nil), Spot(bar: 0, voice: 2, event: 0, pitch: nil), Spot(bar: 0, voice: 0, event: 4, pitch: 0)]) func anEditWhereNoNoteStandsChangesNothing(_ spot: Spot) {
        let old = MadeSheets.sheet([(0, "C5:4 D5:4 E5:4 F5:4 | G5:1"), (1, "C3:1 | C3:1")])
        var new = old
        new.move(spot, steps: 1)
        new.set(spot, keys: [60])
        new.delete(spot)
        #expect(throws: Pick.Refusal.self) { try new.group(3, on: Pick([spot])) }
        #expect(new == old && new.insert(after: spot) == spot && new.write([Sheet.Pitch(key: 60, sharps: 0)], Sheet.Length(), at: spot) == spot && new == old)
    }

    // MARK: What the left hand does

    @Test func accompaniments() throws {
        var run = WholeRun()
        let bars = ["C3:4 G3:4 E3:4 G3:4", "C3:4 E3+G3:4 E3+G3:4 E3+G3:4", "C3:8 G3:8 C4:8 G3:8 E4:8 G3:8 C4:8 G3:8", "C3:1", "C3:2", "C3:4 r:4 G2:4 r:4", "D3:4 F3:4 A3:4 F3:4", "C3:8/g C3:2 G3:2", "C3:8t G3:8t E3:8t C3:2.", "B2:4 D3:4 G3:4 D3:4", "C3:4 C#3:4 D3:4 D#3:4", "", "G2:4. D3:8 B3:2", "A1:2 E2:2", "F4:4 A4:4 C5:4 A4:4"]
        let sheet = MadeSheets.sheet([(0, bars.map { _ in "E5:2 G5:2" }.joined(separator: " | ")), (1, bars.joined(separator: " | ")), (1, bars.indices.map { $0 == 2 ? "C2:1" : "-" }.joined(separator: " | "))], title: "")
        for bar in sheet.bars.indices {
            var named = sheet
            named.title = bar % 2 == 0 ? "Made up" : ""
            guard let own = Accompaniment(named, bar: bar, id: "\(bar)") else { run.say("bar \(bar): none"); continue }
            run.say("bar \(bar): \(own.name), \(own.ticks) long, \(own.strokes.map { "\($0.steps):\($0.length.type)" })")
            for (number, chord) in ["I", "ii", "V7", "IV6", "vii°", "V/3"].map { Numeral($0) }.enumerated() {
                for (key, ticks, top) in [(MusicKey(rawValue: 7), 1920, 127), (MusicKey(rawValue: 1), 960, 55), (MusicKey(rawValue: 26), 1440, 40)] { run.say("  \(number) in \(key.name) for \(ticks) under \(top): " + own.events(chord, in: key, ticks: ticks, under: top).map(\.inFull).joined(separator: " ")) }
            }
        }
        try run.compare("sheet accompaniments")
    }
}

extension WholeRun {
    /// What goes wrong is written down, too.
    mutating func attempt(_ name: String, _ work: (inout WholeRun) throws -> Void) { do { try work(&self) } catch { failed(name, error) } }
    private mutating func failed(_ name: String, _ error: any Error) { say("\(name): \(error)") }
}
