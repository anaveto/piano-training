// Checks the note editor: each button on one note, a chord, both hands, a bar, all bars, the first and the last one; drawn, written to a file, read again, taken away again.
//   tools/session/build.sh OUT tools/check-editor.swift -O
//   check-editor FONTS FILE...     FONTS: Verovio/data; FILE: MusicXML, among them pages that were read from scans. "-files" before them: only read, written and read again.
import Foundation
import ImageIO

var failed = 0, done = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: @autoclosure () -> String) {
    done += 1
    if !right { failed += 1; if failed < 200 { print("BAD ", what()) } }
}
typealias Spot = Engraving.Spot

/// As a file gives it: silence at the end of a voice is not written, and what a reading had to mend is not said.
func plain(_ sheet: Sheet) -> Sheet {
    var out = sheet
    out.sortChords()
    for bar in out.bars.indices {
        (out.bars[bar].isRepaired, out.bars[bar].repair) = (false, nil)
        if out.bars[bar].ticks == out.time(at: bar).ticks { out.bars[bar].ticks = nil }
        if out.bars[bar].signs?.isEmpty == true { out.bars[bar].signs = nil }
        // How it is counted comes back from the tempo mark, also where words stand before it.
        if out.bars[bar].signs?.contains(where: { $0.name == "metronome" }) == true { out.bars[bar].time?.counted = nil }
        for voice in out.bars[bar].voices.indices {
            while out.bars[bar].voices[voice].events.last?.gap != nil { out.bars[bar].voices[voice].events.removeLast() }
            for event in out.bars[bar].voices[voice].events.indices { out.bars[bar].voices[voice].events[event].spot = nil }
            // Two silences are as long as one.
            out.bars[bar].voices[voice].events = out.bars[bar].voices[voice].events.reduce(into: []) { all, event in if let gap = event.gap, let last = all.last?.gap { all[all.count - 1].gap = last + gap } else { all.append(event) } }
        }
    }
    return out
}
/// Slurs that a reader began and never ended, or ended without a beginning, are none in a file; the others have their numbers in order.
func whole(_ sheet: Sheet) -> Sheet {
    var out = sheet
    out.set(slurs: sheet.slurs)
    out.usualBeams()
    // A staff without a clef, or a page without a metre, has the usual one.
    if out.bars[0].time == nil { out.bars[0].time = Sheet.Time() }
    for clef in [Sheet.Clef.treble, .bass] where !out.bars[0].clefs.contains(where: { $0.staff == clef.staff && $0.tick == 0 }) { out.bars[0].clefs.append(clef) }
    out.bars[0].sortSigns()
    // A sign that stands there anyway was not asked for.
    var bare = out
    for bar in bare.bars.indices { for voice in bare.bars[bar].voices.indices { for event in bare.bars[bar].voices[voice].events.indices { for pitch in bare.bars[bar].voices[voice].events[event].pitches.indices { bare.bars[bar].voices[voice].events[event].pitches[pitch].sign = nil } } } }
    for bar in out.bars.indices { for (spot, own) in bare.shownSigns(bar) where own.isShown { out.bars[bar].voices[spot.voice].events[spot.event].pitches[spot.pitch!].sign = nil } }
    // So is a tie to a key that does not follow, and the same clef once more.
    let all = out.chosen(Pick(bars: 0..<out.bars.count)).filter { !out.event($0.spot)!.isGrace }
    var keys: [Int: Set<Int>] = [:]
    for own in all { keys[own.start, default: []].formUnion(out.event(own.spot)!.pitches.map(\.key)) }
    for own in out.chosen(Pick(bars: 0..<out.bars.count)) {
        for index in out.event(own.spot)!.pitches.indices where out.event(own.spot)!.isGrace || keys[own.end]?.contains(out.event(own.spot)!.pitches[index].key) != true { out.bars[own.spot.bar].voices[own.spot.voice].events[own.spot.event].pitches[index].isTied = false }
    }
    var held = [Sheet.Clef.treble, .bass]
    for bar in out.bars.indices {
        out.bars[bar].clefs = out.bars[bar].clefs.filter { clef in
            defer { held[clef.staff] = clef }
            return bar == 0 || clef.tick > 0 || clef.sign != held[clef.staff].sign || clef.line != held[clef.staff].line
        }
    }
    return out
}
/// The first place where two sheets differ.
func difference(_ a: Sheet, _ b: Sheet) -> String {
    if a.bars.count != b.bars.count { return "\(a.bars.count) and \(b.bars.count) bars" }
    for (number, (one, other)) in zip(a.bars, b.bars).enumerated() where one != other {
        var out = "bar \(number + 1): "
        if one.signs != other.signs { out += "signs \(one.signs ?? []) / \(other.signs ?? [])" }
        if one.octaves != other.octaves { out += "octaves \(one.octaves ?? []) / \(other.octaves ?? [])" }
        if one.clefs != other.clefs { out += "clefs \(one.clefs) / \(other.clefs)" }
        if one.voices.count != other.voices.count { return out + "\(one.voices.count) and \(other.voices.count) voices" }
        for (v, (p, q)) in zip(one.voices, other.voices).enumerated() where p != q {
            if p.staff != q.staff || p.events.count != q.events.count { return out + "voice \(v): staff \(p.staff), \(q.staff), \(p.events.count) and \(q.events.count) events" }
            for (e, (x, y)) in zip(p.events, q.events).enumerated() where x != y { return out + "voice \(v) event \(e): \(x) / \(y)" }
        }
        return out + "\(one.time as Any) \(other.time as Any) \(one.ticks as Any) \(other.ticks as Any) \(one.opens as Any) \(other.opens as Any) \(one.closes as Any) \(other.closes as Any) \(one.ending as Any) \(other.ending as Any) \(one.edge as Any) \(other.edge as Any) \(one.sharps as Any) \(other.sharps as Any)"
    }
    return "title, tempo \(a.tempo) \(b.tempo) or mode \(a.isMinor) \(b.isMinor)"
}
func again(_ sheet: Sheet, _ what: String) {
    do {
        var back = try Sheet(file: sheet.file())
        back.set(slurs: back.slurs)
        let one = plain(whole(sheet.fitted)), other = plain(whole(back))
        check(one == other, "\(what): not the same after a file: \(difference(one, other).prefix(700))")
    } catch { check(false, "\(what): no file: \(error)") }
}

let files = Array(CommandLine.arguments.dropFirst(2)), engraver = Engraver(fonts: URL(fileURLWithPath: CommandLine.arguments[1]))!

func drawn(_ sheet: Sheet, _ what: String, _ sign: NoteSign? = nil) {
    do {
        let own = try sheet.fitted.engraved(engraver, tolerant: true, empty: true)
        check(own.missing.isEmpty, "\(what): bars \(own.missing.sorted().map { $0 + 1 }) not drawn: \(reason(sheet.fitted, own.missing.min()))")
        guard let sign else { return }
        let codes = Set(own.piece.lines.flatMap { $0.glyphs.map { $0.code >= 0x12000 ? $0.code - 0x4000 : $0.code >= 0x10000 ? $0.code - 0x2000 : $0.code } }), words = own.piece.lines.flatMap { $0.words.map { $0.parts.map(\.text).joined() } }
        let isThere = switch sign.id {
        case "tie", "slur", "loco", "join", "separate", "tuplet", "tremolo-to-3", "non-arpeggiate", "natural", "sharp", "flat", "treble", "bass", "light-light", "light-heavy": true
        case "crescendo", "diminuendo": !own.piece.signs.filter { [.louder, .softer].contains($0.kind) }.isEmpty
        case _ where sign.group == .fingers: words.contains(String(sign.id.last!))
        case "ending-1", "ending-2": words.contains { $0.hasPrefix(String(sign.id.last!)) }
        case "8va", "8vb": !codes.isDisjoint(with: [0xE510, 0xE511, 0xE51C])
        case "staccatissimo": !codes.isDisjoint(with: Set(0xE4A6...0xE4AB))
        // The wave stands upright.
        case "arpeggiate", "arpeggiate-down": own.piece.lines.contains { $0.glyphs.contains { $0.code >= Piece.Glyph.upright } }
        case "15ma", "15mb": !codes.isDisjoint(with: [0xE514, 0xE515, 0xE51D])
        case "repeat", "repeat-begin", "repeat-end": codes.contains(0xE044)
        case "grace-short", "grace-long": own.piece.notes.contains { $0.touch == .grace }
        case "glissando": codes.contains(0xEAAF)
        case "delayed-turn": codes.contains(0xE567)
        case "wavy-line": codes.contains(0xE566)
        case "pedal-line", "pedal-line-bars": own.piece.lines.contains { $0.strokes.contains { $0.note == -1 && $0.width == 18 && $0.y1 == $0.y2 } }
        case "detached-legato": !codes.isDisjoint(with: [0xE4B2, 0xE4B3]) || codes.isSuperset(of: [0xE4A4]) || codes.isSuperset(of: [0xE4A5])
        case "pp", "ppp", "mp", "mf", "ff", "fff", "fp", "sf", "sfz", "fz", "rfz", "sfp", "rf": !codes.isDisjoint(with: Set(0xE520...0xE54F))
        case _ where !sign.glyphs.isEmpty: !codes.isDisjoint(with: sign.glyphs.flatMap { [Int($0), Int($0) + 1] })
        default: words.contains { $0.contains(sign.text ?? "") }
        }
        check(isThere, "\(what): the page does not show it")
    } catch { check(false, "\(what): not drawn: \(error)") }
}
func reason(_ sheet: Sheet, _ bar: Int?) -> String {
    guard let bar else { return "" }
    do { _ = try sheet.excerpt(bar..<bar + 1).engraved(engraver, empty: true); return "alone it is" } catch { return "\(error)" }
}
func spotsIn(_ sheet: Sheet, _ range: Range<Int>) -> [CGPoint] { sheet.bars[range].flatMap { $0.voices.flatMap { $0.events.compactMap(\.spot) } } }
func keys(_ sheet: Sheet, _ choice: Pick) -> [Int] { sheet.chosen(choice).flatMap { sheet.event($0.spot)!.pitches.map(\.key) } }
/// Which key sounds from when to when.
func played(_ sheet: Sheet) -> [String] { sheet.sounding(tempo: sheet.tempo).map { "\($0.key) \(Int(($0.on * 1000).rounded())) \(Int(($0.off * 1000).rounded())) \($0.velocity ?? 0)" }.sorted() }

/// Notes from words: "C5:8 E5+G5:4 -:4", bar by bar, one text for each hand.
func sheet(_ right: [String], _ left: [String], sharps: Int = 0) -> Sheet {
    func events(_ text: String) -> [Sheet.Event] {
        text.split(separator: " ").map { word in
            let parts = word.split(separator: ":"), isGrace = parts[1].hasPrefix("g"), type = Int(parts[1].filter(\.isNumber))!
            var event = Sheet.Event(length: Sheet.Length(type: type, dots: parts[1].filter { $0 == "." }.count), isGrace: isGrace)
            if parts[1].hasSuffix("t") { (event.length.actual, event.length.normal) = (3, 2) }
            event.pitches = parts[0] == "-" ? [] : parts[0].split(separator: "+").map { name in
                let letter = Music.letters.firstIndex(of: String(name.prefix(1)))!, octave = Int(name.filter(\.isNumber))!, alter = name.contains("#") ? 1 : name.contains("b") ? -1 : 0
                return Sheet.Pitch(step: letter + 7 * octave, alter: alter)
            }
            return event
        }
    }
    var out = Sheet()
    out.bars = zip(right, left).map { Sheet.Bar(voices: [Sheet.Voice(staff: 0, events: events($0)), Sheet.Voice(staff: 1, events: events($1))]) }
    (out.bars[0].sharps, out.bars[0].time, out.bars[0].clefs) = (sharps, Sheet.Time(), [.treble, .bass])
    return out
}

func buttons(_ sheet: Sheet, _ name: String) {
    let all = sheet.chosen(Pick(bars: 0..<sheet.bars.count)).filter { !sheet.event($0.spot)!.isGrace }.map(\.spot), last = sheet.bars.count - 1
    let single = all.first { sheet.event($0)!.pitches.count == 1 && sheet.event($0)!.length.type > 1 && $0.bar < last }, chord = all.first { sheet.event($0)!.pitches.count > 1 && $0.bar < last }
    var choices: [(String, Pick)] = []
    if let single { choices.append(("one note", Pick([single]))) }
    if let chord { choices += [("a chord", Pick([chord])), ("a note of a chord", Pick([Spot(bar: chord.bar, voice: chord.voice, event: chord.event, pitch: 0)]))] }
    if let bar = sheet.bars.indices.first(where: { bar in (0...1).allSatisfy { !sheet.chosen(Pick(bars: bar..<bar + 1, hand: $0)).isEmpty } }) {
        choices.append(("notes in both hands", Pick(Set((0...1).flatMap { sheet.chosen(Pick(bars: bar..<bar + 1, hand: $0)).prefix(2).map(\.spot) }))))
    }
    choices += [("the first bar", Pick(bars: 0..<1)), ("the last bar", Pick(bars: last..<last + 1)), ("all bars", Pick(bars: 0..<last + 1)), ("the right hand", Pick(bars: 0..<last + 1, hand: 0)), ("the left hand", Pick(bars: 0..<last + 1, hand: 1))]
    let before = played(sheet)
    for (where_, choice) in choices where !choice.isEmpty {
        for sign in NoteSign.all where ![.words].contains(sign.group) && !sign.id.contains(" ") || sign.group == .order {
            let what = "\(name), \(sign.name) on \(where_)"
            var own = sheet
            do {
                let (after, _) = try own.put(sign.id, on: choice)
                let isChanged = own != sheet, wasOn = sheet.has(sign.id, choice)
                if ["natural", "treble", "bass", "loco", "sharp", "flat", "join", "separate"].contains(sign.id) || wasOn { if !isChanged { continue } } else { check(isChanged, "\(what): nothing happened") }
                drawn(own, what, wasOn ? nil : sign)
                again(own, what)
                if let up = NoteSign.octaves[sign.id], up != 0, !wasOn { check(keys(own, choice).sorted() == keys(sheet, choice).map { $0 + 12 * up }.sorted() || choice.notes.first?.pitch != nil, "\(what): the notes do not sound \(up) octaves away") }
                if sign.judged == .yes || sign.judged == .page, [.fingers, .notes].contains(sign.group) == false { _ = played(own) }
                if sign.group == .fingers { check(played(own) == before, "\(what): sounds otherwise") }
                if [.ornaments].contains(sign.group), !wasOn, !["grace-long", "non-arpeggiate", "cue"].contains(sign.id) { check(played(own) != before, "\(what): is not heard") }
                // The same tap once more takes it away.
                if !["treble", "bass", "loco", "sharp", "flat", "natural", "double-sharp", "flat-flat", "separate", "grace-short", "grace-long", "tuplet", "tie"].contains(sign.id), !wasOn {
                    var back = own
                    _ = try back.put(sign.id, on: after)
                    // What was there before in its place does not come back by itself; that is what Undo is for.
                    let had = sheet.chosen(choice).contains { !sheet.event($0.spot)!.marks.isEmpty || sheet.event($0.spot)!.pitches.contains { $0.finger != nil } } || sheet.bars.contains { $0.signs != nil || $0.octaves != nil || $0.closes != nil } || sheet.chosen(choice).contains { sheet.event($0.spot)!.slurs != nil }
                    // Notes that became one stay so.
                    let isJoined = own.chosen(Pick(bars: 0..<own.bars.count)).count != sheet.chosen(Pick(bars: 0..<sheet.bars.count)).count
                    if !had, !isJoined, sign.id != "ending-1" { check(plain(back) == plain(sheet), "\(what): twice is not as before: \(difference(plain(back), plain(sheet)).prefix(400))") }
                    if !sign.id.hasPrefix("pedal") { check(!back.has(sign.id, after), "\(what): still lit") }
                }
            } catch let error as Pick.Refusal {
                refused[sign.name + ": " + error.text, default: 0] += 1
                check(own == sheet, "\(what): refused, and changed all the same")
            } catch { check(false, "\(what): \(error)") }
        }
        for (id, text, number) in [("words", "dolce", 1), ("words", "D.C. al Fine", 1), ("tempo", "Con moto", 1), ("tempo", "Allegro", 132), ("metronome", "quarter.", 72), ("harmony", "Bbm7b5/Eb", 1), ("harmony", "N.C.", 1), ("rehearsal", "A", 1), ("movement", "Romanze", 1)] {
            var own = sheet
            let what = "\(name), \(id) “\(text)” on \(where_)"
            do {
                try own.write(id, text, number, on: choice)
                check(own != sheet, "\(what): nothing happened")
                drawn(own, what)
                again(own, what)
                try own.write(id, "", on: choice)
                if !sheet.bars.contains(where: { $0.signs != nil }), text != "D.C. al Fine" { check(plain(own) == plain(sheet), "\(what): an empty text leaves it there") }
            } catch { check(false, "\(what): \(error)") }
        }
    }
}
var refused: [String: Int] = [:]

/// Written out, and what it has to become.
func ornaments() {
    func one(_ right: String, _ id: String, _ from: Int, _ count: Int, _ then: String, _ marks: Set<String>, sharps: Int = 0, line: Int = #line) {
        var own = sheet([right, "C5:1"], ["C3:1", "C3:1"], sharps: sharps)
        do {
            let (after, text) = try own.put(id, on: Pick(Set((from..<from + count).map { Spot(bar: 0, voice: 0, event: $0, pitch: nil) })))
            let events = own.bars[0].voices[0].events
            let made = events.map { event in (event.pitches.isEmpty ? "-" : event.pitches.map { Music.letters[$0.step % 7] + ($0.alter > 0 ? "#" : $0.alter < 0 ? "b" : "") + "\($0.step / 7)" }.joined(separator: "+")) + ":" + (event.isGrace ? "g" : "") + "\(event.length.type)" + String(repeating: ".", count: event.length.dots) + (event.length.isTuplet ? "t" : "") }.joined(separator: " ")
            check(made == then, "line \(line), \(id) on \(right): \(made), not \(then)")
            check(after.notes.first.flatMap { own.event($0) }?.marks == marks, "line \(line), \(id): marks \(after.notes.first.flatMap { own.event($0) }?.marks.sorted() ?? [])")
            check(own.excess(0) == 0, "line \(line), \(id): the bar is \(own.excess(0)) off")
            drawn(own, "line \(line), \(id)", NoteSign.named[id])
            again(own, "line \(line), \(id)")
            _ = text
        } catch { check(false, "line \(line), \(id) on \(right): \((error as? Pick.Refusal)?.text ?? "\(error)")") }
    }
    one("C5:32 D5:32 C5:32 D5:32 C5:32 D5:32 C5:32 D5:32 E5:4 F5:2", "trill-mark", 0, 8, "C5:4 E5:4 F5:2", ["trill-mark"])
    one("D5:16 C5:16 D5:16 C5:16 E5:4 F5:2", "trill-mark", 0, 4, "C5:4 E5:4 F5:2", ["trill-mark"])
    one("C5:32 D5:32 C5:32 D5:32 C5:32 D5:32 B4:32 C5:32 E5:4 F5:2", "trill-mark", 0, 8, "C5:4 B4:g16 C5:g16 E5:4 F5:2", ["trill-mark"])
    one("F5:32 G#5:32 F5:32 G#5:32 F5:32 G#5:32 F5:32 G#5:32 E5:4 F5:2", "trill-mark", 0, 8, "F5:4 E5:4 F5:2", ["trill-mark", "above sharp"])
    one("C5:32 D5:32 C5:8. E5:4 F5:2", "inverted-mordent", 0, 3, "C5:4 E5:4 F5:2", ["inverted-mordent"])
    one("C5:32 B4:32 C5:8. E5:4 F5:2", "mordent", 0, 3, "C5:4 E5:4 F5:2", ["mordent"])
    // Too long by what the small notes were given.
    one("C5:16 B4:16 C5:4 E5:4 F5:2", "mordent", 0, 3, "C5:4 E5:4 F5:2", ["mordent"])
    one("C5:g16 B4:g16 C5:4 E5:4 F5:2", "mordent", 0, 3, "C5:4 E5:4 F5:2", ["mordent"])
    one("D5:16 C5:16 B4:16 C5:16 E5:4 F5:2", "turn", 0, 4, "C5:4 E5:4 F5:2", ["turn"])
    one("C5:8 D5:16t C5:16t B4:16t C5:4 F5:2", "turn", 0, 5, "C5:2 F5:2", ["turn"])
    one("B4:16 C5:16 D5:16 C5:16 E5:4 F5:2", "inverted-turn", 0, 4, "C5:4 E5:4 F5:2", ["inverted-turn"])
    one("C5:16 E5:16 G5:16 C6:16 E5:4 F5:2", "arpeggiate", 0, 4, "C5+E5+G5+C6:4 E5:4 F5:2", ["arpeggiate"])
    one("C5:g16 E5:g16 G5:4 E5:4 F5:2", "arpeggiate", 0, 3, "C5+E5+G5:4 E5:4 F5:2", ["arpeggiate"])
    one("G5:16 E5:16 C5:8 E5:4 F5:2", "arpeggiate", 0, 3, "C5+E5+G5:4 E5:4 F5:2", ["arpeggiate-down"])
    one("C5+E5:4 E5+G5:4 F5:2", "arpeggiate", 0, 2, "C5+E5:4 E5+G5:4 F5:2", ["arpeggiate"])
    one("C5:32 C5:32 C5:32 C5:32 C5:32 C5:32 C5:32 C5:32 E5:4 F5:2", "tremolo-3", 0, 8, "C5:4 E5:4 F5:2", ["tremolo-3"])
    one("C5:32 G5:32 C5:32 G5:32 C5:32 G5:32 C5:32 G5:32 E5:4 F5:2", "tremolo-to-3", 0, 8, "C5:8 G5:8 E5:4 F5:2", ["tremolo-to-3"])
    one("C5:16 D5:16 E5:16 F5:16 G5:4 F5:2", "glissando", 0, 5, "C5:4 G5:4 F5:2", ["glissando"])
    // The neighbour of an ornament.
    for (id, ornament, key) in [("above sharp", "trill-mark", 78), ("below sharp", "mordent", 75), ("above sharp", "turn", 78), ("below natural", "turn", 74)] {
        var own = sheet(["E5:2 E5:2", "C5:1"], ["C3:1", "C3:1"]), spot = Pick([Spot(bar: 0, voice: 0, event: 0, pitch: nil)])
        do {
            check((try? own.put(id, on: spot)) == nil, "\(id) without an ornament")
            spot = try own.put(ornament, on: spot).choice
            _ = try own.put(id, on: spot)
            check(own.has(id, spot) && own.sounding(tempo: 80).contains { $0.key == key }, "\(id) of a \(ornament): \(own.sounding(tempo: 80).map(\.key))")
            drawn(own, "\(id) of a \(ornament)")
            again(own, "\(id) of a \(ornament)")
        } catch { check(false, "\(id) of a \(ornament): \(error)") }
    }
    one("C5:4 E5:4 G5:4 C5:4", "trill-mark", 0, 4, "C5:4 E5:4 G5:4 C5:4", ["trill-mark"])
    one("D5:8 C5:8 E5:4 F5:2", "grace-short", 0, 1, "D5:g8 C5:4 E5:4 F5:2", ["slash"])
    one("D5:16 E5:16 C5:4 E5:4 F5:4 F5:8", "grace-short", 0, 2, "D5:g16 E5:g16 C5:4. E5:4 F5:4 F5:8", ["slash"])
    one("D5:16 C5:4 E5:4 F5:2", "grace-long", 0, 1, "D5:g8 C5:4 E5:4 F5:2", ["long"])
}

func octaves() {
    var own = sheet(["C5:4 D5:4 E5:4 F5:4", "G5:4 F5:4 E5:4 D5:4", "C5:1"], ["C3:2 E3:2", "G3:1", "C3:1"])
    let first = own
    _ = try! own.put("8va", on: Pick(bars: 0..<3, hand: 0))
    check(keys(own, Pick(bars: 0..<3, hand: 1)) == keys(first, Pick(bars: 0..<3, hand: 1)), "8va of the right hand leaves the left one")
    check(own.bars.allSatisfy { $0.octaves == [Sheet.Octaves(staff: 0, from: 0, to: nil, up: 1)] }, "one line over three bars")
    // It was too long: the last bar and the last two notes before it do not belong there.
    _ = try! own.put("loco", on: Pick(bars: 2..<3, hand: 0))
    _ = try! own.put("loco", on: Pick([Spot(bar: 1, voice: 0, event: 2, pitch: nil), Spot(bar: 1, voice: 0, event: 3, pitch: nil)]))
    check(own.bars[2] == first.bars[2] && own.bars[1].octaves == [Sheet.Octaves(staff: 0, from: 0, to: 960, up: 1)] && own.bars[1].voices[0].events.map { $0.pitches[0].step } == [46, 45, 37, 36], "a line made shorter: \(own.bars[1])")
    drawn(own, "a line that ends in the bar", NoteSign.named["8va"])
    again(own, "a line that ends in the bar")
    _ = try! own.put("15ma", on: Pick(bars: 0..<1, hand: 0))
    check(keys(own, Pick(bars: 0..<1, hand: 0)) == keys(first, Pick(bars: 0..<1, hand: 0)).map { $0 + 24 }, "15ma in place of 8va")
    for (id, hand) in [("8vb", 0), ("15mb", 0), ("8va", 1), ("15ma", 1), ("8vb", 1), ("8va", 0)] {
        var other = first
        _ = try! other.put(id, on: Pick(bars: 0..<2, hand: hand))
        drawn(other, "\(id), hand \(hand)", NoteSign.named[id])
        again(other, "\(id), hand \(hand)")
    }
    var high = sheet(["C8:1"], ["C3:1"])
    do { _ = try high.put("8va", on: Pick(bars: 0..<1, hand: 0)); check(false, "8va over the highest key") } catch { check(high == sheet(["C8:1"], ["C3:1"]), "refused, and nothing changed") }
    // Another clef for notes that were read in the wrong one: they stay where they stand.
    var bass = sheet(["C5:4 D5:4 E5:4 F5:4", "G5:4 F5:4 E5:4 D5:4", "C5:1"], ["C3:2 E3:2", "G3:1", "C3:1"], sharps: 1)
    _ = try! bass.put("bass", on: Pick([Spot(bar: 0, voice: 0, event: 2, pitch: nil)]), rereads: true)
    check(keys(bass, Pick(bars: 0..<3, hand: 0)) == [72, 74, 55, 57, 59, 57, 55, 54, 52], "read in the bass clef: \(keys(bass, Pick(bars: 0..<3, hand: 0)))")
    drawn(bass, "a clef within the bar")
    again(bass, "a clef within the bar")
    var part = first
    _ = try! part.put("bass", on: Pick(bars: 0..<2, hand: 0))
    check(part.bars[2].clefs.map(\.sign) == ["G"] && keys(part, Pick(bars: 0..<3)) == keys(first, Pick(bars: 0..<3)), "for two bars, and the old clef after them")
    // In a picture the heights of the other notes tell whether a clef was read wrong or only too late.
    for isLate in [true, false] {
        var page = sheet(["C4:4 E4:4 G3:4 C4:4", "C5:4 E5:4 G5:4 D5:4", "F5:4 E5:4 D5:4 C5:4"], ["C3:1", "C3:1", "C3:1"])
        for bar in 0..<3 { for event in 0..<4 { let step = page.bars[bar].voices[0].events[event].pitches[0].step; page.bars[bar].voices[0].events[event].spot = CGPoint(x: 100 + 200 * bar + 40 * event, y: 300 - 5 * (step - (bar == 0 && isLate ? 18 : 30)) + event % 2) } }
        check(page.keepsPlaces(Pick(bars: 0..<1, hand: 0), under: "F", in: CGSize(width: 900, height: 900)) == !isLate, "a clef that was read \(isLate ? "too late" : "wrong")")
    }
    // The signature was misread: the notes keep their places.
    var key = first
    key.setSharps(1, at: 0, follows: true)
    check(keys(key, Pick(bars: 0..<1, hand: 0)) == [72, 74, 76, 78], "F becomes F sharp with the signature")
    // A sign holds to the end of the bar.
    var sharp = sheet(["C5:4 D5:4 C5:4 C5:4", "C5:1"], ["C3:1", "C3:1"])
    let more = try! sharp.put("sharp", on: Pick([Spot(bar: 0, voice: 0, event: 0, pitch: 0)]), onwards: true)
    check(keys(sharp, Pick(bars: 0..<2, hand: 0)) == [73, 74, 73, 73, 72] && more.text != nil, "a sharp to the end of the bar")
}

/// Repeats as they are played.
func order() {
    func bars(_ count: Int, _ how: (inout Sheet) -> Void) -> [Int] {
        var own = sheet(Array(repeating: "C5:1", count: count), Array(repeating: "C3:1", count: count))
        how(&own)
        again(own, "repeats")
        drawn(own, "repeats")
        return own.order.map { $0 + 1 }
    }
    func put(_ own: inout Sheet, _ id: String, _ bars: ClosedRange<Int>) { _ = try! own.put(id, on: Pick(bars: bars.lowerBound - 1..<bars.upperBound)) }
    check(bars(3) { _ in } == [1, 2, 3], "without a repeat")
    var got = bars(4) { put(&$0, "repeat-end", 2...2) }
    check(got == [1, 2, 1, 2, 3, 4], "a repeat from the beginning: \(got)")
    got = bars(5) { put(&$0, "repeat-begin", 2...2); put(&$0, "repeat-end", 3...3) }
    check(got == [1, 2, 3, 2, 3, 4, 5], "a repeat in the middle: \(got)")
    got = bars(5) { put(&$0, "ending-1", 2...3); put(&$0, "ending-2", 4...4) }
    check(got == [1, 2, 3, 1, 4, 5], "two endings: \(got)")
    got = bars(6) { put(&$0, "repeat-begin", 2...2); put(&$0, "ending-1", 3...3); put(&$0, "ending-2", 4...4); put(&$0, "repeat-begin", 5...5); put(&$0, "repeat-end", 6...6) }
    check(got == [1, 2, 3, 2, 4, 5, 6, 5, 6], "endings and another repeat: \(got)")
    got = bars(4) { put(&$0, "Fine", 2...2); put(&$0, "D.C. al Fine", 4...4) }
    check(got == [1, 2, 3, 4, 1, 2], "D.C. al Fine: \(got)")
    got = bars(6) { put(&$0, "segno", 2...2); put(&$0, "To Coda", 3...3); put(&$0, "D.S. al Coda", 5...5); put(&$0, "coda", 6...6) }
    check(got == [1, 2, 3, 4, 5, 2, 3, 6], "D.S. al Coda: \(got)")
    got = bars(5) { put(&$0, "repeat-end", 2...2); put(&$0, "Fine", 3...3); put(&$0, "D.C. al Fine", 5...5) }
    check(got == [1, 2, 1, 2, 3, 4, 5, 1, 2, 3], "after D.C. without the repeats: \(got)")
    // A da capo that names another piece is no jump on this page.
    func bar(_ text: String? = nil, _ name: String = "words") -> Sheet.Bar { var own = Sheet.Bar(); own.signs = text.map { [Sheet.Sign(name: name, staff: 0, tick: 0, text: $0)] }; return own }
    func order(_ title: String, _ first: String?, _ last: String) -> Int {
        var own = sheet(["C5:1"], ["C3:1"])
        (own.title, own.bars) = (title, [bar(first), bar(), bar(last, "jump")])
        return own.order.count
    }
    for (title, first, last, back) in [("Bourrée II", nil, "[Bourrée I da capo]", false), ("Trio", nil, "Menuett da capo.", false), ("Menuet II", nil, "Menuet I da capo", false), ("Water Music", "Minuet", "play repeat signs after D.C.", false),
                                       ("Sonata", "MENUETTO.", "Menuetto D.C.", true), ("Sonata", "Scherzo", "Scherzo D. C.", true), ("Menuet", nil, "Menuetto da capo", true), ("Mazurka", nil, "D.C.", true), ("Study", "Fine", "Minore D.C. al Fine", true), ("Minuetto", nil, "Da Capo il Maggiore", true)] as [(String, String?, String, Bool)] {
        check((order(title, first, last) > 3) == back, "\(title), “\(last)”: \(back ? "goes back to the beginning" : "no jump on this page")")
    }
    // The clock goes through the page as the music does.
    var own = sheet(["C5:1", "D5:1", "E5:1"], ["C3:1", "C3:1", "C3:1"])
    own.tempo = 120
    put(&own, "repeat-end", 2...2)
    try! own.write("metronome", "quarter", 60, on: Pick(bars: 2..<3))
    let clock = own.clock(tempo: 120)
    check(abs(clock.end - 12) < 0.001 && [0.5, 2.5, 4.5, 6.5, 9].map { Int(clock.tick($0).rounded()) } == [480, 2400, 480, 2400, 4320], "the clock: \(clock.end) \([0.5, 2.5, 4.5, 6.5, 9].map { clock.tick($0) })")
}

func others() {
    var own = sheet(["C5:4 E5:4 G5:4 C5:4", "C5:4 E5:4 G5:4 C6:4", "D5:4 F5:4 A5:4 D6:4"], ["C3:2 C3:2", "C3:1", "D3:1"])
    let first = own
    let alike = own.alike(Pick([Spot(bar: 0, voice: 0, event: 0, pitch: nil), Spot(bar: 0, voice: 0, event: 1, pitch: nil), Spot(bar: 0, voice: 0, event: 2, pitch: nil)]))
    check(Set(alike.notes.map(\.bar)) == [0, 1, 2] && alike.notes.count == 9, "all like this: \(alike.notes.count)")
    try! own.deleteBars(0..<1)
    check(own.bars.count == 2 && own.time(at: 0) == Sheet.Time() && own.clef(1, at: 0).sign == "F" && own.sharps(at: 0) == 0, "bars that are not part of the piece")
    do { try own.deleteBars(0..<2); check(false, "all bars gone") } catch { check(own.bars.count == 2, "one bar stays") }
    own = first
    own.delete(Pick([Spot(bar: 0, voice: 0, event: 1, pitch: nil), Spot(bar: 0, voice: 0, event: 2, pitch: nil)]))
    check(keys(own, Pick(bars: 0..<1, hand: 0)) == [72, 72], "two notes deleted")
    own = first
    let later = try! own.shift(Pick([Spot(bar: 0, voice: 0, event: 0, pitch: nil)]), later: true)
    check(keys(own, Pick(bars: 0..<1, hand: 0)) == [76, 72, 79, 72] && later.notes.first?.event == 1, "a note later")
    _ = try! own.shift(later, later: false)
    check(own == first, "and back")
    // Fingers belong to the own key, chord symbols go along.
    _ = try! own.put("finger-3", on: Pick([Spot(bar: 0, voice: 0, event: 0, pitch: nil)]))
    try! own.write("harmony", "C7/Bb", on: Pick(bars: 0..<1))
    let other = try! own.transposed(to: -3)
    check(other.bars[0].signs?.first?.text == "E♭7/D♭" && !other.bars.contains { $0.voices.contains { $0.events.contains { $0.pitches.contains { $0.finger != nil } } } }, "another key: \(other.bars[0].signs ?? [])")
    // The keys of a tremolo and a glissando are no mistakes.
    var trem = sheet(["C5:2 G5:2", "C5:1"], ["C3:1", "C3:1"])
    _ = try! trem.put("tremolo-to-3", on: Pick([Spot(bar: 0, voice: 0, event: 0, pitch: nil)]))
    let piece = try! trem.engraved(engraver).piece
    check(piece.belongs(79, at: 100) && piece.belongs(72, at: 1700) && !piece.belongs(74, at: 100) && !piece.belongs(79, at: 2500), "keys of a tremolo: \(piece.extras)")
}

/// What the app corrects by itself: made, taken back, and beside its bars when others go.
func fixes() {
    var own = sheet(["C5:1", "C5:4 D5:4 E5:4 F5:4", "G5:4 F5:4 E5:4 D5:4", "C5:2 E5:2"], ["C3:1", "C3:2 E3:2", "G3:1", "C3:1"])
    for bar in own.bars.indices { for voice in 0...1 { for event in own.bars[bar].voices[voice].events.indices { own.bars[bar].voices[voice].events[event].spot = CGPoint(x: 100 + 200 * bar + 40 * event, y: 100 + 100 * voice) } } }
    func note(_ bar: Int, _ event: Int) -> ScanRepair.Change.Note { .init(bar: bar, voice: 0, spot: CGPoint(x: 100 + 200 * bar + 40 * event, y: 100), rank: 0, steps: 7, was: 0, now: 0) }
    // From the third note of bar 2 to the first of bar 4.
    let line = ScanRepair.Change(id: 0, kind: .octaveLine, bars: 1...3, staff: 0, text: "8va in @.", notes: [note(1, 2), note(1, 3), note(2, 0), note(2, 1), note(2, 2), note(2, 3), note(3, 0)])
    let doubt = ScanRepair.Change(id: 1, kind: .sign, bars: 3...3, staff: 0, text: "No flat to be seen before E in @. It may be a finger number.", notes: [.init(bar: 3, voice: 0, spot: CGPoint(x: 740, y: 100), rank: 0, steps: 0, was: 0, now: -1)])
    let first = own
    var all = ScanFixes([line], [doubt], in: &own)
    check(keys(own, Pick(bars: 1..<4, hand: 0)) == [72, 74, 88, 89, 91, 89, 88, 86, 84, 76].enumerated().map { $0.offset >= 2 && $0.offset <= 8 ? [88, 89, 91, 89, 88, 86, 84][$0.offset - 2] : $0.element }, "8va by the app: \(keys(own, Pick(bars: 1..<4, hand: 0)))")
    check(own.bars.map(\.octaves) == [nil, [Sheet.Octaves(staff: 0, from: 960, to: nil, up: 1)], [Sheet.Octaves(staff: 0, from: 0, to: nil, up: 1)], [Sheet.Octaves(staff: 0, from: 0, to: 960, up: 1)]], "its line on the page: \(own.bars.map(\.octaves))")
    drawn(own, "8va by the app", NoteSign.named["8va"])
    again(own, "8va by the app")
    let made = own
    all.toggle(1, in: &own)
    check(keys(own, Pick(bars: 3..<4, hand: 0)) == [84, 75] && all.items[1].isMade, "a doubt that the user confirms")
    all.toggle(1, in: &own)
    all.set(false, in: &own)
    check(own == first && !all.items[0].isMade, "the switch off: as it was read")
    all.set(true, in: &own)
    check(own == made && all.items[0].isMade && !all.items[1].isMade, "the switch on again, without the doubt")
    var less = own
    try! less.deleteBars(0..<1)
    all.follow(from: own, to: less)
    check(all.items.map { $0.words(in: less) } == ["8va in bars 1 to 3, right hand.", "No flat to be seen before E in bar 3, right hand. It may be a finger number."] && all.items[0].change.bars == 0...2, "after a bar before it is gone: \(all.items.map { $0.words(in: less) })")
    // With an upbeat in front the first full bar is bar 1.
    var upbeat = own
    upbeat.insertBar(after: -1)
    (upbeat.bars[0].ticks, upbeat.bars[0].time, upbeat.bars[0].sharps) = (480, Sheet.Time(), 0)
    upbeat.bars[0].voices = (0...1).map { Sheet.Voice(staff: $0, events: [Sheet.Event(length: Sheet.Length(type: 4))]) }
    var other = first, beside = ScanFixes([line], [], in: &other)
    beside.follow(from: own, to: upbeat)
    check(beside.items[0].words(in: upbeat) == "8va in bars 2 to 4, right hand." && beside.items[0].change.bars == 2...4, "with an upbeat: \(beside.items[0].words(in: upbeat))")
    all.toggle(0, in: &less)
    check(keys(less, Pick(bars: 0..<3, hand: 0)) == keys(first, Pick(bars: 1..<4, hand: 0)) && less.bars.allSatisfy { $0.octaves == nil }, "and taken back there")
    var one = first, two = first, pages = ScanFixes([line], [], in: &one)
    pages.add(ScanFixes([line], [doubt], in: &two), bars: 20, down: 1000)
    check(pages.items.map(\.id) == [0, 1, 2] && pages.items[1].change.bars == 21...23 && pages.items[1].change.notes[0].spot.y == 1100, "the second page: \(pages.items)")
}

/// Groups of every number, from one number to another, one inside another; drawn, written to a file and read again.
func groups() {
    /// So many notes up and down from C5.
    func run(_ count: Int, _ type: Int) -> String { (0..<count).map { "\(["C5", "D5", "E5", "F5", "G5", "F5", "E5", "D5"][$0 % 8]):\(type)" }.joined(separator: " ") }
    func all(_ sheet: Sheet, _ range: Range<Int>? = nil) -> Pick { Pick(Set((range ?? 0..<sheet.bars[0].voices[0].events.count).map { Spot(bar: 0, voice: 0, event: $0, pitch: nil) })) }
    /// "0-11 12:8" for each, the outer ones first.
    func stands(_ sheet: Sheet) -> String {
        let events = sheet.bars[0].voices[0].events, own = Sheet.Tuplets(events)
        return own.all.indices.map { index in let group = events[own.all[index].lowerBound].length.groups[own.depths[index]]; return "\(own.all[index].lowerBound)-\(own.all[index].upperBound) \(group.actual):\(group.normal)" }.joined(separator: ", ")
    }
    func beams(_ sheet: Sheet) -> Int { sheet.bars[0].voices[0].events.dropFirst().filter { $0.beam != true }.count + 1 }
    func shown(_ sheet: Sheet, _ what: String) { drawn(sheet, what); again(sheet, what) }
    func made(_ right: String, _ choice: Range<Int>?, _ count: Int, _ wanted: String, time: Int? = nil, excess: Int = 0, line: Int = #line) -> Sheet {
        var own = right.contains(":") ? sheet([right], ["C3:1"]) : Sheet()
        let what = "\(count) of \(right.prefix(60)) (line \(line))"
        do { let text = try own.group(count, inTimeOf: time, on: all(own, choice)); check(!text.isEmpty, what) } catch { check(false, "\(what): \(error)") }
        check(stands(own) == wanted, "\(what): \(stands(own)), not \(wanted)")
        check(own.excess(0) == excess, "\(what): \(own.excess(0)) ticks too many, not \(excess)")
        shown(own, what)
        return own
    }
    // The twelve that were read as four triplets under two beams of six: one group under one beam.
    var twelve = sheet([run(12, 16).replacingOccurrences(of: ":16", with: ":16t") + " D5:2"], ["C3:1"])
    for index in 0..<12 { twelve.bars[0].voices[0].events[index].beam = index % 6 > 0 }
    let four = twelve
    check(stands(four) == "0-2 3:2, 3-5 3:2, 6-8 3:2, 9-11 3:2", "four triplets: \(stands(four))")
    check(four.offer(on: all(four, 0..<12)) == Sheet.Group(actual: 12, normal: 8, unit: 16), "offered for them: \(String(describing: four.offer(on: all(four, 0..<12))))")
    _ = try! twelve.group(12, on: all(twelve, 0..<12))
    check(stands(twelve) == "0-11 12:8" && beams(twelve) == 2 && twelve.excess(0) == 0, "one group of 12: \(stands(twelve)), \(beams(twelve)) beams, \(twelve.excess(0))")
    check(twelve.group(of: all(twelve, 0..<12)) == Sheet.Group(actual: 12, normal: 8, unit: 16) && twelve.group(of: all(twelve, 4..<5))?.actual == 12, "and says so")
    shown(twelve, "twelve")
    // From the first note alone, too; and back into four.
    var other = four
    _ = try! other.group(12, on: all(other, 0..<1))
    check(other == twelve, "twelve from its first note: \(stands(other))")
    _ = try! other.group(3, on: all(other, 0..<12))
    check(stands(other) == stands(four) && other.excess(0) == 0, "in four again: \(stands(other))")
    // The wrong time that was put there by hand: 12 in the time of 4.
    var short = four
    for index in 0..<12 { (short.bars[0].voices[0].events[index].length.actual, short.bars[0].voices[0].events[index].length.normal) = (12, 4) }
    _ = try! short.group(12, on: all(short, 0..<12))
    check(short.excess(0) == 0 && stands(short) == "0-11 12:8", "12 in the time of 4 becomes 12 in that of 8: \(stands(short))")
    try! short.setTime(ofGroups: 4, on: all(short, 3..<4))
    check(stands(short) == "0-11 12:4" && short.excess(0) == -480, "and in that of 4 again, from one of its notes: \(stands(short))")
    // Every number, with what it is in the time of.
    _ = made("C5:8 D5:8 E5:8 C5:4 D5:4 E5:4", 0..<3, 3, "0-2 3:2")
    _ = made("C5:4 D5:4 E5:4 C5:2", 0..<3, 3, "0-2 3:2")
    _ = made("C5:8 D5:8 E5:2 C5:4", 0..<2, 2, "0-1 2:3", time: 3, excess: 240)
    _ = made(run(5, 16) + " C5:4 D5:4 E5:4", 0..<5, 5, "0-4 5:4")
    _ = made(run(6, 16) + " C5:4 D5:4 E5:4", 0..<6, 6, "0-5 6:4")
    _ = made(run(7, 16) + " C5:4 D5:4 E5:4", 0..<7, 7, "0-6 7:4")
    _ = made(run(7, 32) + " C5:4 D5:4 E5:4", 0..<7, 7, "0-6 7:8")
    _ = made(run(9, 32) + " C5:4 D5:4 E5:4", 0..<9, 9, "0-8 9:8")
    _ = made(run(11, 16) + " C5:2", 0..<11, 11, "0-10 11:8")
    _ = made(run(22, 32) + " C5:2", 0..<22, 22, "0-21 22:16")
    _ = made(run(40, 32), nil, 40, "0-39 40:32")
    _ = made(run(128, 128), nil, 128, "0-127 128:96", time: 96, excess: -480)
    _ = made(run(128, 64), nil, 128, "0-127 128:64")
    _ = made(run(100, 64), nil, 100, "0-99 100:64")
    // Of other lengths: a quarter and an eighth, a dotted eighth with a sixteenth and an eighth, rests in it.
    _ = made("C5:4 D5:8 C5:4 D5:4 E5:4", 0..<2, 3, "0-1 3:2")
    _ = made("C5:8. D5:16 E5:8 C5:4 D5:4 E5:4", 0..<3, 3, "0-2 3:2")
    _ = made("C5:16 D5:16 E5:16 F5:16 E5:8 C5:4 D5:4 E5:4", 0..<5, 3, "0-4 3:2")
    _ = made("-:8 D5:8 E5:8 C5:4 D5:4 E5:4", 0..<3, 3, "0-2 3:2")
    _ = made("C5:16 -:8 E5:16 F5:16 C5:4 D5:4 E5:4", 0..<5, 5, "0-3 5:4")
    // One note stands for as many as are needed.
    _ = made("C5:8 D5:8 E5:8 C5:4 D5:4 E5:4", 0..<1, 3, "0-2 3:2")
    _ = made(run(5, 16) + " C5:4 D5:4 E5:4", 0..<1, 5, "0-4 5:4")
    // Several one after the other, and one that is over.
    _ = made(run(6, 8) + " C5:2", 0..<6, 3, "0-2 3:2, 3-5 3:2")
    _ = made(run(7, 8) + " C5:4 D5:8", 0..<7, 3, "0-2 3:2, 3-5 3:2")
    // One inside another: the last of five eighths is itself three sixteenths; a triplet of quarters whose first is five sixteenths.
    var five = made("C5:8 D5:8 E5:8 F5:8 G5:16 F5:16 E5:16 C5:2", 4..<7, 3, "4-6 3:2", excess: 240)
    check(five.offer(on: all(five, 0..<7)) == Sheet.Group(actual: 5, normal: 4, unit: 8), "five with three in it are offered: \(String(describing: five.offer(on: all(five, 0..<7))))")
    _ = try! five.group(5, on: all(five, 0..<7))
    check(stands(five) == "0-6 5:4, 4-6 3:2" && five.excess(0) == 0, "three in five: \(stands(five)), \(five.excess(0))")
    shown(five, "three in five")
    var inner = made("C5:8 D5:8 E5:8 F5:8 G5:16 F5:16 E5:16 C5:2", 0..<7, 11, "0-6 11:8", excess: 0)
    _ = try! inner.group(3, on: all(inner, 4..<7))
    check(stands(inner) == "0-6 11:8, 4-6 3:2" , "three inside of eleven: \(stands(inner))")
    shown(inner, "three inside of eleven")
    var deep = made("C5:16 D5:16 E5:16 F5:16 G5:16 D5:4 E5:4 C5:2", 0..<5, 5, "0-4 5:4", excess: 480)
    _ = try! deep.group(3, on: all(deep, 0..<7))
    check(stands(deep) == "0-6 3:2, 0-4 5:4" && deep.excess(0) == 0, "five in three: \(stands(deep)), \(deep.excess(0))")
    shown(deep, "five in three")
    _ = try! deep.group(3, inside: true, on: all(deep, 0..<3))
    check(stands(deep) == "0-6 3:2, 0-4 5:4, 0-2 3:2", "three in five in three: \(stands(deep))")
    shown(deep, "three in five in three")
    try! deep.ungroup(all(deep, 1..<2))
    check(stands(deep) == "0-6 3:2, 0-4 5:4", "the inner one goes: \(stands(deep))")
    try! deep.ungroup(all(deep, 1..<2))
    try! deep.ungroup(all(deep, 1..<2))
    check(stands(deep) == "" && deep == sheet(["C5:16 D5:16 E5:16 F5:16 G5:16 D5:4 E5:4 C5:2"], ["C3:1"]), "plain notes again: \(stands(deep))")
    check((try? deep.ungroup(all(deep))) == nil, "no group to take away")
    // Triplets out of twelve, one after the other, and one kept inside of it when asked for.
    var parts = twelve
    for from in [0, 3, 6, 9] { _ = try! parts.group(3, on: all(parts, from..<from + 3)) }
    check(stands(parts) == stands(four) && parts.excess(0) == 0, "twelve in parts: \(stands(parts))")
    parts = twelve
    _ = try! parts.group(3, inside: true, on: all(parts, 0..<3))
    check(stands(parts) == "0-11 12:8, 0-2 3:2", "three kept inside of twelve: \(stands(parts))")
    shown(parts, "three inside of twelve")
    // Triplets that stand around three quarters, and all taken together with them.
    var kept = four
    _ = try! kept.group(4, inTimeOf: 3, inside: true, on: all(kept, 0..<12))
    check(stands(kept) == "0-11 4:3, 0-2 3:2, 3-5 3:2, 6-8 3:2, 9-11 3:2", "four triplets as a group of four: \(stands(kept))")
    shown(kept, "four triplets as a group of four")
    // The bar says that seven are in the time of eight, though four is usual.
    _ = made(run(7, 16) + " C5:2", 0..<7, 7, "0-6 7:8")
    // Two groups of five: the first one is not made shorter for both.
    var two = made(run(10, 16) + " C5:2", 0..<5, 5, "0-4 5:4", excess: 120)
    _ = try! two.group(5, on: all(two, 5..<10))
    check(stands(two) == "0-4 5:4, 5-9 5:4" && two.excess(0) == 0, "the second five: \(stands(two))")
    // In 6/8 two or four are in the time of three.
    var six = sheet(["C5:8 D5:8 E5:8 F5:8 G5:8"], ["C3:2."])
    six.bars[0].time = Sheet.Time(beats: 6, unit: 8)
    _ = try! six.group(2, on: all(six, 0..<2))
    check(stands(six) == "0-1 2:3" && six.excess(0) == 0, "two in 6/8: \(stands(six))")
    shown(six, "two in 6/8")
    // Over a bar line, with a tie there or without one, with another group inside, and over two of them; drawn as a whole and in lines that begin between its bars.
    func across(_ right: [String], _ from: (Int, Int), _ to: (Int, Int), _ count: Int, tied: Bool = false, _ wanted: String, line: Int = #line) -> Sheet {
        var own = sheet(right, right.map { _ in "C3:1" })
        if tied { own.bars[from.0].voices[0].events[own.bars[from.0].voices[0].events.count - 1].pitches[0].isTied = true }
        let what = "\(count) over the bar line (line \(line))", choice = own.choice(from: Spot(bar: from.0, voice: 0, event: from.1, pitch: 0), to: Spot(bar: to.0, voice: 0, event: to.1, pitch: 0))
        do { let text = try own.group(count, on: choice); check(text == wanted, "\(what): \(text)") } catch { check(false, "\(what): \(error)") }
        check(own.bars.indices.allSatisfy { own.looseTuplets($0).isEmpty }, "\(what): notes stand alone")
        shown(own, what)
        return own
    }
    var over = across(["C5:2 C5:4 D5:4 E5:8", "E5:8 F5:4 G5:4 A5:2"], (0, 2), (1, 1), 3, tied: true, "One group: 3 quarters in the time of 2, over the bar line.")
    check((0...1).allSatisfy { over.excess($0) == 0 }, "three quarters over the bar line: \(over.excess(0)), \(over.excess(1))")
    _ = try! over.group(3, inside: true, on: Pick([Spot(bar: 1, voice: 0, event: 1, pitch: 0)]))
    shown(over, "a group that is begun inside of one over the bar line")
    _ = across(["C5:2. D5:8 E5:8", "F5:8 E5:8 D5:8 C5:2 C5:8"], (0, 1), (1, 0), 3, "One group: 3 eighths in the time of 2, over the bar line.")
    _ = across(["C5:2. D5:8 E5:8", "F5:8 E5:8 D5:8 C5:8 C5:2"], (0, 1), (1, 3), 3, "2 groups, each 3 eighths in the time of 2, over the bar line.")
    _ = across(["C5:2. D5:8 E5:8", Array(repeating: "F5:8", count: 8).joined(separator: " "), "E5:8 D5:8 C5:2 C5:4"], (0, 1), (2, 1), 12, "One group: 12 eighths in the time of 8, over the bar line.")
    // The same tap in every bar and both hands.
    var both = sheet(["C5:8 D5:8 E5:8 C5:2.", "C5:8 D5:8 E5:8 C5:2."], ["C3:8 D3:8 E3:8 C3:2.", "C3:1"])
    _ = try! both.group(3, on: Pick(Set([(0, 0), (0, 1), (1, 0)].flatMap { bar, voice in (0..<3).map { Spot(bar: bar, voice: voice, event: $0, pitch: nil) } })))
    check((0...1).allSatisfy { both.excess($0) == 0 }, "three in both hands and two bars")
    shown(both, "three in both hands")
}

/// The steps of what is chosen, and that it stays where it is after a change.
func focus() {
    // Two rows of two bars; bar 2 has a second voice in the right hand, bar 3 a chord in the left one.
    var own = sheet(["C5:4 D5:8 E5:8 F5:2", "C5+E5+G5:4 A5:4 G5:2", "C5:2 D5:4 E5:4", "F5:1"], ["C3:2 G3:2", "C3:1", "C3+E3+G3:2 -:2", "F3:4 G3:4 A3:4 B3:4"])
    own.bars[1].voices.append(Sheet.Voice(staff: 0, events: [Sheet.Event(pitches: [Sheet.Pitch(step: 32, alter: 0)], length: Sheet.Length(type: 1))]))
    let begins = own.begins, rows = PageRows(bars: [0..<2, 2..<4]) { Double($1 - begins[2 * $0]) }
    func at(_ bar: Int, _ voice: Int, _ event: Int, _ pitch: Int? = 0) -> Pick { Pick([Spot(bar: bar, voice: voice, event: event, pitch: pitch)]) }
    func step(_ size: Step.Size, _ isUpright: Bool, _ isOn: Bool) -> Step { Step(size: size, isUpright: isUpright, isOn: isOn) }
    func way(_ from: Pick, _ steps: [Step], _ wanted: [Pick], _ what: String) {
        var now = from, tick: Int?
        for (index, step) in steps.enumerated() {
            let out = own.stepped(now, step, rows: rows, tick: step.isUpright ? tick : nil)
            check(out.choice == wanted[index], "\(what), \(index + 1). step, \(step.name): \(own.said(of: out.choice)) \(out.choice.notes), not \(own.said(of: wanted[index])) \(wanted[index].notes)")
            check((out.text == nil) == (out.choice != now), "\(what), \(index + 1). step: goes on without a word, or stays with one: \(out.text ?? "none")")
            (now, tick) = (out.choice, out.tick)
        }
    }
    let right = step(.note, false, true), left = step(.note, false, false), up = step(.note, true, false), down = step(.note, true, true)
    way(at(0, 0, 0), Array(repeating: right, count: 5), [at(0, 0, 1), at(0, 0, 2), at(0, 0, 3), at(1, 0, 0, 2), at(1, 0, 1)], "by note over the bar line")
    way(at(1, 0, 1), Array(repeating: left, count: 5), [at(1, 0, 0, 2), at(0, 0, 3), at(0, 0, 2), at(0, 0, 1), at(0, 0, 0)], "and back")
    way(at(0, 0, 0), [left], [at(0, 0, 0)], "nothing before the first note")
    way(at(3, 1, 3), [right], [at(3, 1, 3)], "nothing after the last one")
    way(at(0, 0, 0), Array(repeating: step(.beat, false, true), count: 5), [at(0, 0, 1), at(0, 0, 3), at(1, 0, 0, 2), at(1, 0, 1), at(1, 0, 2)], "by beat")
    way(at(1, 0, 2), Array(repeating: step(.beat, false, false), count: 5), [at(1, 0, 1), at(1, 0, 0, 2), at(0, 0, 3), at(0, 0, 1), at(0, 0, 0)], "by beat to the left")
    way(at(0, 0, 2), Array(repeating: step(.bar, false, true), count: 3) + [step(.bar, false, true)], [at(1, 0, 0, 2), at(2, 0, 0), at(3, 0, 0), at(3, 0, 0)], "by bar")
    way(at(1, 0, 2), Array(repeating: step(.bar, false, false), count: 3), [at(1, 0, 0, 2), at(0, 0, 0), at(0, 0, 0)], "by bar to the left, first to its beginning")
    // The chord, the second voice under it and the left hand, from the top down and up again.
    way(at(1, 0, 0, 2), [down, down, down, down, down, up, up, up, up, up], [at(1, 0, 0, 1), at(1, 0, 0, 0), at(1, 2, 0), at(1, 1, 0), at(1, 1, 0), at(1, 2, 0), at(1, 0, 0, 0), at(1, 0, 0, 1), at(1, 0, 0, 2), at(1, 0, 0, 2)], "up and down by note")
    way(at(1, 0, 0, nil), [up], [at(1, 0, 0, 2)], "from a whole chord to its highest")
    way(at(1, 0, 0, nil), [down], [at(1, 0, 0, 0)], "from a whole chord to its lowest")
    way(at(1, 0, 0, nil), [right, right, left, left], [at(1, 0, 1, nil), at(1, 0, 2, nil), at(1, 0, 1, nil), at(1, 0, 0, nil)], "whole chords stay whole")
    // The way back leads to the note where it began, though the other hand's note began earlier.
    way(at(1, 0, 1), [step(.hand, true, true), step(.hand, true, false)], [at(1, 1, 0), at(1, 0, 1)], "to the other hand and back")
    way(at(0, 0, 0), Array(repeating: step(.hand, true, true), count: 4), [at(0, 1, 0), at(2, 0, 0), at(2, 1, 0, 0), at(2, 1, 0, 0)], "by hand, on to the next row")
    way(at(2, 0, 0), Array(repeating: step(.hand, true, false), count: 3), [at(0, 1, 0), at(0, 0, 0), at(0, 0, 0)], "by hand up")
    way(at(1, 0, 2), [step(.row, true, true), step(.row, true, false), step(.row, true, false)], [at(3, 0, 0), at(1, 0, 0, 2), at(1, 0, 0, 2)], "by row")
    way(Pick(bars: 0..<1), [step(.bar, false, true), step(.row, true, true), step(.hand, true, false), step(.hand, true, true), step(.bar, false, true)], [Pick(bars: 1..<2), Pick(bars: 3..<4), Pick(bars: 3..<4, hand: 0), Pick(bars: 3..<4, hand: 1), Pick(bars: 3..<4, hand: 1)], "bars stay bars")
    way(Pick(bars: 1..<2), [right], [at(1, 0, 0, 2)], "from a bar to its first note")
    check(own.stepped(Pick(), right, rows: rows, seen: 2).choice == at(2, 0, 0), "from nothing to the first note that is seen")
    // Small notes one by one, but no beat.
    let small = own
    own = sheet(["C5:4 D5:g8 E5:4 F5:2"], ["C3:1"])
    way(at(0, 0, 0), [right, right], [at(0, 0, 1), at(0, 0, 2)], "small notes")
    way(at(0, 0, 0), [step(.beat, false, true)], [at(0, 0, 2)], "a beat past a small note")
    own = small
    // An upbeat of one quarter: its beat is its beginning.
    own = sheet(["C5:8 D5:8", "E5:4 F5:4 G5:2"], ["-:4", "C3:1"])
    own.bars[0].ticks = 480
    way(at(0, 0, 0), Array(repeating: step(.beat, false, true), count: 2), [at(1, 0, 0), at(1, 0, 1)], "from an upbeat")
    own = small

    // Every button: what was chosen is chosen after it.
    for (choice, what) in [(at(0, 0, 1), "one note"), (at(1, 0, 0, 1), "a note of a chord"), (at(1, 0, 0, nil), "a chord"), (Pick(Set((0...2).map { Spot(bar: 0, voice: 0, event: $0, pitch: nil) })), "three notes"), (Pick(bars: 1..<3), "bars")] {
        for sign in NoteSign.all where ![.words, .order].contains(sign.group) {
            var new = own
            guard let out = try? new.put(sign.id, on: choice), new.chosen(Pick(bars: 0..<4)).count == own.chosen(Pick(bars: 0..<4)).count else { continue }
            check(new.follow(choice, from: own) == choice, "\(sign.name) on \(what): \(new.follow(choice, from: own).notes)")
            check(out.choice == choice || Set(out.choice.notes.map(\.place)) == Set(choice.notes.map(\.place)), "\(sign.name) on \(what) chooses \(out.choice.notes)")
        }
    }
    func after(_ choice: Pick, _ change: (inout Sheet) -> Void) -> Pick { var new = own; change(&new); return new.follow(choice, from: own) }
    // The middle note of a chord goes past its highest: it stays chosen, not the one that has its place.
    check(after(at(1, 0, 0, 1)) { try! $0.move(at(1, 0, 0, 1), steps: 3) } == at(1, 0, 0, 2), "a note that passes another one")
    check(after(at(1, 0, 0, 0)) { _ = $0.addNotes(at(1, 0, 0, 0)) } == at(1, 0, 0, 0), "a note above it")
    check(after(at(0, 0, 2)) { _ = $0.insert(after: Spot(bar: 0, voice: 0, event: 0, pitch: nil)) } == at(0, 0, 3), "another note before it")
    check(after(at(0, 0, 2)) { _ = $0.insert(after: Spot(bar: 0, voice: 0, event: 2, pitch: nil)) } == at(0, 0, 2), "another note after it")
    check(after(at(2, 0, 1)) { try! $0.deleteBars(0..<1) } == at(1, 0, 1), "a bar before it is gone")
    check(after(at(2, 0, 1)) { $0.insertBar(after: 0) } == at(3, 0, 1), "a new bar before it")
    check(after(Pick(bars: 1..<3)) { try! $0.deleteBars(1..<3) } == Pick(bars: 1..<2), "the bars that are gone: the one that stands there")
    check(after(Pick(bars: 3..<4)) { try! $0.deleteBars(3..<4) } == Pick(bars: 2..<3), "the last bar is gone: the one before it")
    check(after(at(0, 0, 1)) { $0.delete(at(0, 0, 1)) } == at(0, 0, 1), "a note that is gone: the one that stands there")
    check(after(at(0, 0, 3)) { $0.delete(at(0, 0, 3)) } == at(0, 0, 2), "the last note is gone: the one before it")
    var less = own
    less.delete(at(0, 0, 1))
    check(own.follow(at(0, 0, 1), from: less) == at(0, 0, 2), "Undo: the same note, at its old place")

    // What the page says of it.
    check(own.said(of: at(1, 0, 0, 1)) == "E5, bar 2, right hand", own.said(of: at(1, 0, 0, 1)))
    check(own.said(of: Pick(Set((0...3).map { Spot(bar: 0, voice: 0, event: $0, pitch: nil) }))) == "4 notes, bar 1, right hand", "four notes")
    check(own.said(of: Pick(bars: 0..<2, hand: 1)) == "Bars 1 to 2, left hand", own.said(of: Pick(bars: 0..<2, hand: 1)))
    // All from one to another, whichever was first.
    let one = Spot(bar: 0, voice: 0, event: 1, pitch: 0), other = Spot(bar: 2, voice: 0, event: 1, pitch: 0)
    check(own.choice(from: one, to: other) == own.choice(from: other, to: one) && own.choice(from: one, to: other).notes.count == 8, "from here to there, both ways: \(own.choice(from: one, to: other).notes.count)")
    // The finger that draws sideways finds the note under it.
    check(own.near(970, staff: 0, number: 0, in: 0..<2, x: { Double($0) }) == Spot(bar: 0, voice: 0, event: 3, pitch: nil), "the nearest note across the page")

    // Fingers: a change on the key, three of them, two at once.
    own = sheet(["C5:4 D5:8 E5:8 F5:2"], ["C3:2 G3:2"])
    for finger in ["2-1", "3-2-1", "2+1", "4-5-4-5"] {
        var new = own
        new.changeNotes(at(0, 0, 0)) { $1.finger = finger }
        drawn(new, "finger \(finger)")
        again(new, "finger \(finger)")
        check(new.standing(at(0, 0, 0)).map(\.name) == ["Finger \(finger)"], "it says finger \(finger)")
        check(played(new) == played(own), "finger \(finger) sounds otherwise")
    }
}

/// What is chosen may be gone: the empty last bar that "Done" takes out, a bar that was deleted, bars that Undo takes back. Nothing ends the app then, and nothing changes.
func gone() {
    var long = sheet(["C5:4 D5:4 E5:4 F5:4", "G5:4 F5:4 E5:4 D5:4", "C5:1", "D5:1"], ["C3:1", "G3:1", "C3:1", "G3:1"]), empty = long
    empty.insertBar(after: 3)
    let one = sheet(["C5:1"], ["C3:1"])
    func at(_ bar: Int) -> Spot { Spot(bar: bar, voice: 0, event: 0, pitch: nil) }
    func ask(_ sheet: Sheet, _ choice: Pick, _ what: String, isGone: Bool) {
        for sign in NoteSign.all {
            var own = sheet
            _ = own.has(sign.id, choice)
            let isDone = (try? own.put(sign.id, on: choice)) != nil
            if isGone { check(own == sheet, "\(what), \(sign.name): changes something") } else if isDone { _ = try! own.whole() }
            for text in ["", "1.-3.", "mfp"] { var own = sheet; try? own.write(sign.id, text, on: choice); if isGone { check(own == sheet, "\(what), \(sign.name) “\(text)”: changes something") } }
        }
        for change in [{ try $0.move(choice, steps: 1) }, { _ = try $0.shift(choice, later: true) }, { $0.delete(choice) }, { _ = try $0.group(3, on: choice) }, { try $0.ungroup(choice) }, { _ = $0.addNotes(choice) }, { $0.changeNotes(choice) { $1.finger = "1" } }] as [(inout Sheet) throws -> Void] {
            var own = sheet
            try? change(&own)
            if isGone { check(own == sheet, "\(what): changes something") }
        }
        _ = (sheet.standing(choice), sheet.alike(choice), sheet.bars(of: choice), sheet.choice(from: at(0), to: choice.notes.first ?? at(choice.bars!.lowerBound)))
        for bar in choice.bars ?? 0..<12 { var own = sheet; _ = (own.excess(bar), own.looseTuplets(bar), own.fit(bar)); if isGone, !sheet.bars.indices.contains(bar) { check(own == sheet, "\(what): a bar that is gone is made to fit") } }
    }
    for (sheet, what) in [(long, "four bars"), (one, "one bar")] {
        let count = sheet.bars.count
        ask(sheet, Pick(bars: count..<count + 1), what + ", the bar after the last", isGone: true)
        ask(sheet, Pick(bars: 9..<12), what + ", bars far behind", isGone: true)
        ask(sheet, Pick([at(count)]), what + ", a note after the last bar", isGone: true)
        ask(sheet, Pick(bars: count - 1..<count + 3), what + ", bars of which some are gone", isGone: false)
        ask(sheet, Pick(bars: count - 1..<count), what + ", the last bar", isGone: false)
    }
    // The empty last bar, chosen and then taken out, as by "Done".
    ask(empty, Pick(bars: 4..<5), "the empty last bar", isGone: false)
    ask(empty, Pick([at(4)]), "a rest in the empty last bar", isGone: false)
    while empty.bars.last!.isBare { empty.bars.removeLast() }
    check(empty.bars.count == 4, "the empty bar goes")
    ask(empty, Pick(bars: 4..<5), "the empty last bar, taken out", isGone: true)
    ask(empty, Pick([at(4)]), "its rest, taken out", isGone: true)
    // The chosen bar deleted; and what Undo brings back.
    let before = long
    try! long.deleteBars(3..<4)
    ask(long, Pick(bars: 3..<4), "a deleted bar", isGone: true)
    ask(before, Pick(bars: 3..<4), "brought back", isGone: false)
    var last = one
    check((try? last.deleteBars(0..<1)) == nil && last == one, "the only bar stays")
    // A repeat over a block whose end is gone.
    var block = long
    _ = try? block.put("repeat", on: Pick(bars: 1..<9))
    check(block.bars[1].opens == true && block.bars[2].closes != nil, "a repeat to the last bar that is there")
}

/// The corrections of a page that was read badly, one after the other. FOLDER: two pieces as the app keeps them, which are not in the repository.
func page(_ folder: String) {
    func load(_ name: String) -> Sheet {
        var own = try! JSONDecoder().decode(Work.self, from: Data(contentsOf: URL(fileURLWithPath: folder + "/" + name + ".json"))).sheet
        own.set(slurs: own.slurs)
        return own
    }
    func at(_ bar: Int, _ staff: Int, _ event: Int, _ sheet: Sheet) -> Spot { Spot(bar: bar - 1, voice: sheet.bars[bar - 1].voices.firstIndex { $0.staff == staff }!, event: event, pitch: nil) }
    func beams(_ sheet: Sheet, _ bar: Int) -> [String] { try! sheet.whole().all("part/measure")[bar - 1].all("note").filter { $0.text("staff") == "1" && $0.first("grace") == nil }.map { $0.first("beam")?.text ?? "-" } }
    func done(_ sheet: Sheet, _ what: String) { drawn(sheet, what); again(sheet, what) }
    var own = load("46ba1f9a")
    done(own, "the page as version 32 kept it")
    // A slur over the bar line in the left hand.
    var pick = own.choice(from: at(1, 1, 0, own), to: at(2, 1, 0, own)), old = own
    check(own.chosen(pick).count == 3, "three chords of the left hand: \(own.chosen(pick).count)")
    own.set(slurs: own.slurs.filter { own.bars[$0.from.bar].voices[$0.from.voice].staff == 0 || $0.from.bar > 1 })
    old = own
    pick = try! own.put("slur", on: pick).choice
    check(own.has("slur", pick) && own.slurs.count == old.slurs.count + 1 && own.slurs.contains(Sheet.Slur(from: at(1, 1, 0, own).place, to: at(2, 1, 0, own).place)), "a slur of the left hand over the bar line")
    done(own, "a slur of the left hand")
    _ = try! own.put("slur", on: pick)
    check(own == old, "and away again")
    // The reader had two short ones in its place.
    for (from, to) in [(at(1, 1, 0, own), at(1, 1, 1, own)), (at(1, 1, 1, own), at(2, 1, 0, own))] { _ = try! own.put("slur", on: own.choice(from: from, to: to)) }
    check(own.slurs.count == old.slurs.count + 2, "two short slurs")
    _ = try! own.put("slur", on: pick)
    check(own.slurs.count == old.slurs.count + 1 && own.has("slur", pick), "one slur in place of two short ones")
    own = old
    // Where one slur ends the next one begins.
    for slur in own.slurs where slur.from.bar >= 4 && slur.to.bar <= 7 && own.bars[slur.from.bar].voices[slur.from.voice].staff == 0 { own.take(away: Standing(what: .slur(slur), name: ""), of: Pick()) }
    let g = at(5, 0, 0, own), c = at(6, 0, 0, own), end = at(8, 0, 1, own)
    for (from, to) in [(g, c), (c, end)] { _ = try! own.put("slur", on: own.choice(from: from, to: to)) }
    check(own.slurs.filter { [g.place, c.place].contains($0.from) } == [Sheet.Slur(from: g.place, to: c.place), Sheet.Slur(from: c.place, to: end.place)], "two slurs, one after the other: \(own.slurs.filter { $0.from.bar >= 4 && $0.from.bar < 8 })")
    done(own, "two slurs one after the other")
    // One inside another, one across another; the outer one goes alone.
    let two = own
    _ = try! own.put("slur", on: own.choice(from: at(7, 0, 0, own), to: at(7, 0, 3, own)))
    _ = try! own.put("slur", on: own.choice(from: at(7, 0, 2, own), to: at(8, 0, 1, own)))
    done(own, "slurs inside and across each other")
    let here = own.standing(Pick([at(7, 0, 2, own)])).filter { $0.name.hasPrefix("Slur") }
    check(here.count == 3 && Set(here.map(\.name)).count == 3, "each slur by its name: \(here.map(\.name))")
    let outer = own.standing(Pick([at(7, 0, 1, own)])).first { if case .slur(let slur) = $0.what { slur.from == c.place } else { false } }!
    let all = own.slurs
    own.take(away: outer, of: Pick([at(7, 0, 1, own)]))
    check(own.slurs.count == all.count - 1 && !own.slurs.contains { $0.from == c.place } && own.slurs.filter { $0.from.bar == 6 && own.bars[6].voices[$0.from.voice].staff == 0 }.count == 2, "the outer slur alone is gone")
    own = two
    // Two eighths of a triplet without the third: the bar is too short, and their beam breaks.
    check(own.excess(4) != 0 && own.looseTuplets(4).count == 2, "bar 5 lacks a part: \(own.excess(4)), \(own.looseTuplets(4))")
    let told = own.fit(4)
    check(own.excess(4) == 0 && told != nil && beams(own, 5) == ["-", "begin", "continue", "continue", "end"], "bar 5 adds up, its four eighths under one beam: \(told ?? "nothing") \(beams(own, 5))")
    _ = try! own.put("separate", on: own.choice(from: at(5, 0, 2, own), to: at(5, 0, 3, own)))
    check(beams(own, 5) == ["-", "begin", "end", "begin", "end"], "two pairs: \(beams(own, 5))")
    done(own, "eighths in two pairs")
    let four = own.choice(from: at(5, 0, 2, own), to: at(5, 0, 5, own))
    _ = try! own.put("join", on: four)
    check(beams(own, 5) == ["-", "begin", "continue", "continue", "end"] && own.has("join", four), "and four under one beam: \(beams(own, 5))")
    done(own, "eighths under one beam")
    // Small notes without their stroke.
    let graces = own.alike(Pick([at(1, 0, 1, own)]))
    let count = own.chosen(Pick(bars: 0..<own.bars.count)).count { own.event($0.spot)!.isGrace }
    _ = try! own.put("grace-short", on: graces)
    check(graces.notes.count == count && own.has("grace-short", graces), "all \(count) small notes get their stroke at once: \(graces.notes.count)")
    done(own, "small notes with a stroke")
    // A sign that the reader took from a finger goes, and what the key has holds again.
    let sharp = at(6, 0, 1, own)
    own.changeNotes(Pick([sharp])) { $1.alter = 0 }
    check(own.has("natural", Pick([sharp])), "a natural sign that stands there is lit")
    _ = try! own.put("natural", on: Pick([sharp]))
    check(own.event(sharp)!.pitches[0].alter == 1 && !own.has("natural", Pick([sharp])) && !own.has("sharp", Pick([sharp])) && !own.shownSigns(5).values.contains { $0.isShown }, "tapped once more it is gone, and no sharp stands at a later F")
    done(own, "the natural sign gone")
    // Dynamics, hairpins, words, repeats, bar lines, the names of movements.
    let first = Pick([at(1, 0, 0, own)])
    for (id, on) in [("f", Pick(bars: 2..<3)), ("diminuendo", own.choice(from: at(2, 0, 1, own), to: at(2, 0, 6, own))), ("repeat-begin", Pick(bars: 8..<9)), ("repeat-end", Pick(bars: 7..<8)), ("light-light", Pick(bars: 27..<28)), ("accent", first)] {
        let before = own
        _ = try! own.put(id, on: on)
        check(own != before && own.has(id, on), "\(id) is there")
        done(own, id)
    }
    for (id, text, bar) in [("tempo", "Moderato", 0), ("words", "dolce", 16), ("words", "poco cresc.", 19), ("words", "decresc.", 22), ("movement", "Romanze", 24)] {
        try! own.write(id, text, on: Pick(bars: bar..<bar + 1))
        done(own, text)
        check(own.standing(Pick(bars: bar..<bar + 1)).contains { $0.name == "“\(text)”" }, "\(text) can be taken away")
    }
    check(try! own.engraved(engraver, flows: true, empty: true).lines.contains { $0.lowerBound == 24 }, "a movement begins a line")
    // Each slur of a whole piece can be taken away.
    own = load("1edc2b38")
    done(own, "the whole piece as version 32 kept it")
    for bar in own.bars.indices {
        for slur in own.standing(Pick(bars: bar..<bar + 1)) { if case .slur(let one) = slur.what {
            var other = own
            other.take(away: slur, of: Pick(bars: bar..<bar + 1))
            check(other.slurs == own.slurs.filter { $0 != one }, "bar \(bar + 1): \(slur.name) goes alone")
        } }
    }
    // The half bars at the end of a part and at the beginning of the next one are as long as they are.
    var parts = own
    try! parts.write("movement", "Romanze", on: Pick(bars: 34..<35))
    _ = try! parts.put("repeat-begin", on: Pick(bars: 43..<44))
    check(own.excess(34) != 0 && own.excess(43) != 0 && parts.excess(34) == 0 && parts.excess(43) == 0, "half bars: \([34, 43].map { (own.excess($0), parts.excess($0)) })")
    done(parts, "half bars at a movement and at a repeat")
    check(!["8va", "8vb"].contains { own.has($0, Pick([at(67, 0, 2, own)])) }, "a small note alone is under no octave line")
    // A repeat of a block with one tap; at the beginning of a movement without the first sign.
    var block = parts
    _ = try! block.put("repeat", on: Pick(bars: 8..<24))
    check(block.bars[8].opens == true && block.bars[23].closes != nil && block.has("repeat", Pick(bars: 8..<24)), "a block is repeated")
    _ = try! block.put("repeat", on: Pick(bars: 8..<24))
    check(block == parts, "and is not")
    _ = try! block.put("repeat", on: Pick(bars: 34..<43))
    check(block.bars[34].opens == nil && block.bars[42].closes != nil && block.has("repeat", Pick(bars: 34..<43)), "from the beginning of a movement: only the end")
    done(block, "a block repeated")
    // The stroke of every small note at once.
    var strokes = own
    strokes.stroke(true)
    check(!own.hasStrokes && strokes.hasStrokes && strokes.bars.flatMap(\.voices).flatMap(\.events).filter { $0.isGrace && $0.marks.contains("slash") }.count == own.bars.flatMap(\.voices).flatMap(\.events).filter(\.isGrace).count, "every small note has its stroke")
    done(strokes, "strokes")
    print("LOG", strokes.told(from: own))
    strokes.stroke(false)
    check(strokes == own, "and none")
    // Any words, whatever they are.
    var words = own
    try! words.write("words", "supercalafragalistically", on: Pick([at(3, 0, 0, own)]))
    done(words, "words of one's own")
    check(try! words.engraved(engraver, flows: true, empty: true).piece.lines.contains { $0.words.contains { $0.parts.contains { $0.text == "supercalafragalistically" } } }, "words of one's own stand there")
    // What the log says of each: the bar, the hand, what stood there and what came.
    print("LOG", words.told(from: own)); print("LOG", block.told(from: parts)); print("LOG", parts.told(from: own))
    var one = own
    one.changeNotes(Pick([at(5, 0, 0, own)])) { $1.alter = 1 }
    one.change(at(5, 0, 0, own)) { $0.length.type = 4 }
    print("LOG", one.told(from: own))
    // Every loudness and every ending, not only the frequent ones.
    for text in ["mfp", "sff", "ppppp", "fffff", "pppp", "ffff"] {
        var loud = own
        try! loud.write("loudness", text, on: Pick([at(3, 0, 0, own)]))
        check(loud.bars[2].signs?.contains { $0.name == text } == true, text + " is there")
        done(loud, text)
    }
    check((try? own.write("loudness", "loud", on: Pick([at(3, 0, 0, own)]))) == nil, "no letters of loudness")
    for (text, times) in [("3", [3]), ("1., 2.", [1, 2]), ("1.-3.", [1, 2, 3])] {
        var last = own
        try! last.write("ending", text, on: Pick(bars: 6..<8))
        check(Sheet.passes(last.bars[6].ending ?? "") == times && last.has("ending", Pick(bars: 6..<8)) == true, "ending " + text)
        done(last, "ending " + text)
        let drawn = try! last.engraved(engraver, flows: true, empty: true).piece.lines.flatMap(\.words).map { $0.parts.map(\.text).joined() }
        check(drawn.contains { $0.hasPrefix(text) }, "the page has the ending as it is written, \(text): \(drawn)")
    }
    // Notes beside the piece: shown, not asked for.
    var beside = own
    _ = try! beside.put("cue", on: own.choice(from: at(3, 0, 0, own), to: at(4, 0, 0, own)))
    done(beside, "notes beside the piece")
    let asked = { (sheet: Sheet) in try! sheet.engraved(engraver, flows: true, empty: true).piece.notes.count { $0.key > 0 && $0.touch != .grace } }
    check(asked(own) - asked(beside) == 6, "six notes are not asked for: \(asked(own) - asked(beside))")
    // Bars of an uneven metre that lack an eighth: they add up again, and their beams go by the groups that the other bars show.
    for (beats, unit, groups) in [(7, 8, [2, 2, 3]), (7, 8, [3, 2, 2]), (5, 8, [2, 3]), (5, 4, [])] as [(Int, Int, [Int])] {
        var odd = Sheet()
        let long = groups.map { Sheet.Event(pitches: [Sheet.Pitch(step: 28, alter: 0)], length: Sheet.Length(type: 4, dots: $0 == 3 ? 1 : 0)) }
        func short(_ count: Int) -> [Sheet.Event] { (0..<count).map { Sheet.Event(pitches: [Sheet.Pitch(step: 35 + $0 % 5, alter: 0)], length: Sheet.Length(type: 8)) } }
        let eighths = beats * 8 / unit
        odd.bars = (0..<4).map { number in
            var bar = Sheet.Bar()
            bar.voices = [Sheet.Voice(staff: 0, events: short(number == 2 ? eighths - 1 : eighths)), Sheet.Voice(staff: 1, events: groups.isEmpty ? (0..<beats).map { _ in Sheet.Event(pitches: [Sheet.Pitch(step: 28, alter: 0)], length: Sheet.Length(type: 4)) } : long)]
            return bar
        }
        (odd.bars[0].clefs, odd.bars[0].time, odd.bars[0].sharps) = ([.treble, .bass], Sheet.Time(beats: beats, unit: unit), 0)
        check(odd.excess(2) != 0, "\(beats)/\(unit): a bar lacks an eighth")
        let told = odd.fit(2)
        check(odd.excess(2) == 0 && told != nil, "\(beats)/\(unit) adds up: \(told ?? "nothing")")
        done(odd, "\(beats)/\(unit) \(groups)")
        // Where each beam begins, in eighths.
        let own = beams(odd, 1), begins = own.indices.filter { own[$0] == "begin" }
        let wanted = groups.isEmpty ? (0..<beats).map { 2 * $0 } : groups.reduce(into: [0]) { $0.append($0.last! + $1) }.dropLast()
        check(begins == Array(wanted), "\(beats)/\(unit) \(groups): beams begin at \(begins), not at \(wanted)")
    }
    // A slur more is one line in the log, though all others get new numbers.
    var slurred = own
    _ = try! slurred.put("slur", on: own.choice(from: at(3, 0, 1, own), to: at(3, 0, 3, own)))
    check(slurred.told(from: own).hasPrefix("+ slur ") || slurred.told(from: own).hasPrefix("- slur "), "only the slur is told: \(slurred.told(from: own))")
    // Two small notes stand under one beam, and one chosen apart has its flag.
    let small = Pick(Set(own.chosen(Pick(bars: 66..<67, hand: 0)).filter { own.event($0.spot)!.isGrace }.map(\.spot)))
    func smallBeams() -> [String] { try! own.whole().all("part/measure")[66].all("note").filter { $0.first("grace") != nil }.map { $0.first("beam")?.text ?? "-" } }
    check(small.notes.count == 2 && smallBeams() == ["begin", "end"], "two small notes under one beam: \(smallBeams())")
    for spot in small.notes { own.change(spot) { $0.beam = false } }
    check(smallBeams() == ["-", "-"], "and apart: \(smallBeams())")
    done(own, "small notes apart")
    for spot in small.notes { own.change(spot) { $0.beam = nil } }
    // Two notes of full size that were small ones on the page.
    var pair = own
    _ = try! pair.put("grace-short", on: Pick(Set((3...4).map { at(68, 0, $0, pair) })))
    done(pair, "two notes made small")
    // Lines as in the picture, though the reader changes the metre in them.
    let lines = try! own.engraved(engraver, most: 8, tolerant: true, flows: true, empty: true).lines
    print("the whole piece in \(lines.count) lines:", lines.map { "\($0.lowerBound + 1)–\($0.upperBound)" }.joined(separator: " "))
}

/// Every button of the editor's page is explained behind its info button.
func explained(_ source: String) {
    let text = try! String(contentsOf: URL(fileURLWithPath: source), encoding: .utf8), signs = Set(NoteSign.all.map(\.name)), all = EditorWays.names.union(signs)
    // Those of the questions that the page asks, and of the page behind "Title, key, metre".
    let others: Set = ["Done", "Leave", "Write it by hand", "Read it as it is", "Take it again", "Picture", "Notes follow the key"]
    var count = 0
    for name in text.matches(of: #/(SignButton|Button|Toggle)\("([^"\\]+)"/#).map({ String($0.output.2) }) + text.matches(of: #/accessibilityLabel\("([^"\\]+)"/#).map({ String($0.output.1) }) where !others.contains(name) {
        count += 1
        check(all.contains(name), "not explained: \(name)")
    }
    check(count > 30, "only \(count) buttons found")
}

if files.first == "-gone" { gone() } else if files.first == "-groups" { groups() } else if files.first == "-focus" { focus() } else if files.first == "-page" { page(files[1]) } else if files.first == "-ways" { explained(files[1]) } else if files.first == "-fixes" {
    // PICTURES READINGS: what the app corrects on each page, made, drawn, written and read, taken back one by one and all together.
    var pages = 0, made = 0, doubts = 0, kinds: [String: Int] = [:]
    for name in try! FileManager.default.contentsOfDirectory(atPath: files[1]).sorted() where name.hasPrefix("scan_") {
        let base = (name as NSString).deletingPathExtension
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: files[2] + "/" + base + ".musicxml")), var sheet = try? Sheet(file: data),
              let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: files[1] + "/" + name) as CFURL, nil), let picture = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
        sheet.repairRhythm()
        let first = sheet, own = ScanRepair.plain(sheet, file: data, picture: picture)
        var all = ScanFixes(own.changes, own.doubts, in: &sheet)
        (pages, made, doubts) = (pages + 1, made + own.changes.count, doubts + own.doubts.count)
        for change in own.changes + own.doubts { kinds[change.kind.rawValue, default: 0] += 1 }
        if own.changes.isEmpty, own.doubts.isEmpty { continue }
        print(base, all.items.map { $0.words(in: sheet) })
        check(keys(sheet, Pick(bars: 0..<sheet.bars.count)).sorted() == keys(own.sheet, Pick(bars: 0..<sheet.bars.count)).sorted(), "\(base): other notes than ScanRepair gives")
        drawn(sheet, base)
        again(sheet, base)
        // Each alone, out and in again.
        for index in all.items.indices where !all.items[index].change.notes.isEmpty {
            let before = sheet
            all.toggle(index, in: &sheet)
            check(sheet != before, "\(base), \(all.items[index].change.words): nothing happened")
            drawn(sheet, "\(base) with \(all.items[index].change.words) turned")
            all.toggle(index, in: &sheet)
            check(sheet == before, "\(base), \(all.items[index].change.words): out and in again is not the same: \(difference(sheet, before).prefix(300))")
        }
        all.set(false, in: &sheet)
        check(keys(sheet, Pick(bars: 0..<sheet.bars.count)) == keys(first, Pick(bars: 0..<sheet.bars.count)), "\(base): the switch off is not as it was read")
        check(sheet == first, "\(base): the switch off, signs: \(difference(sheet, first).prefix(300))")
    }
    print(pages, "pages,", made, "changes,", doubts, "doubts:", kinds.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
} else if files.first == "-rows" {
    // The lines of a picture by the places of the notes, against the marks for new lines that the reader writes.
    var pages = 0, wrong = 0, lines = 0
    for file in files.dropFirst() {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: file)), let root = Node.read(data), let sheet = try? Sheet(root) else { continue }
        let marks = Set([0] + (root.all("part").first { $0.every("staves").contains { Int($0.text) == 2 } } ?? root.all("part")[0]).all("measure").enumerated().filter { $0.element.all("print").contains { $0.attributes["new-system"] == "yes" || $0.attributes["new-page"] == "yes" } }.map(\.offset)).filter { $0 < sheet.bars.count }
        let spots = sheet.bars.flatMap { $0.voices.flatMap { $0.events.compactMap(\.spot) } }, size = CGSize(width: (spots.map(\.x).max() ?? 0) * 1.05, height: (spots.map(\.y).max() ?? 0) * 1.05)
        let rows = sheet.rows(in: size), own = Set(rows.map(\.bars.lowerBound))
        pages += 1
        lines += marks.count
        if own != marks { wrong += 1; print("  ", URL(fileURLWithPath: file).lastPathComponent, "by the notes", own.sorted(), "by the reader", marks.sorted()) }
        check(rows.map(\.bars).reduce(0) { $1.lowerBound == $0 ? $1.upperBound : -1 } == sheet.bars.count, "\(file): every bar in one line")
        for (index, row) in rows.enumerated() { check(row.frame.map { frame in spotsIn(sheet, row.bars).allSatisfy { frame.insetBy(dx: -1, dy: -1).contains($0) } } ?? true, "\(file): line \(index + 1) does not show all of its notes") }
    }
    print(pages, "pages,", lines, "lines,", wrong, "pages divided otherwise")
} else if files.first == "-files" {
    var read = 0, unread = 0, kinds: [String: Int] = [:]
    for file in files.dropFirst() {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: file)), let sheet = try? Sheet(file: data) else { unread += 1; continue }
        read += 1
        for bar in sheet.bars { for sign in bar.signs ?? [] { kinds[sign.name, default: 0] += 1 }; kinds["octave line", default: 0] += bar.octaves?.count ?? 0; if bar.closes != nil { kinds["repeat", default: 0] += 1 }; if bar.ending != nil { kinds["ending", default: 0] += 1 } }
        for own in sheet.chosen(Pick(bars: 0..<sheet.bars.count)) { for mark in sheet.event(own.spot)!.marks { kinds[mark, default: 0] += 1 }; kinds["finger", default: 0] += sheet.event(own.spot)!.pitches.filter { $0.finger != nil }.count }
        let name = URL(fileURLWithPath: file).lastPathComponent
        again(sheet, name)
        if CommandLine.arguments.contains("-draw") { drawn(sheet, name) }
    }
    print(read, "files read,", unread, "not;", kinds.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
} else {
    ornaments()
    octaves()
    fixes()
    order()
    others()
    groups()
    focus()
    buttons(sheet(["C5:4 E5+G5:4 C5:2", "G4:8 A4:8 B4:4 C5+E5:2", "C5:1"], ["C3:2 G3:2", "C3+E3+G3:1", "C3:1"]), "small")
    buttons(sheet(["C5:4 E5+G5:4 C5:2"], ["C3:2 G3:2"], sharps: -3), "one bar")
    for file in files { do { buttons(try Sheet(file: Data(contentsOf: URL(fileURLWithPath: file))), URL(fileURLWithPath: file).lastPathComponent) } catch { check(false, "\(file): \(error)") } }
    print("refused:"); for (text, count) in refused.sorted(by: { $0.key < $1.key }) { print("  ", count, text) }
}
print(failed == 0 ? "all \(done) right" : "\(failed) of \(done) BAD")
