// Checks changes to a sheet, writing by hand and in time, playing in free tempo, the store of pieces and the course of passages.
//   tools/session/build.sh OUT tools/check-pieces.swift -O
//   check-pieces FOLDER [FILE...]     FOLDER: empty; FILE: MusicXML, of which "read-" ones came from pictures. Needs Verovio's data beside it.
import Foundation

// Without check-ups (tools/check-skills.swift has them).
UserDefaults.standard.register(defaults: ["checkUp": false])
var failed = 0
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}

func keys(_ sheet: Sheet) -> [[Int]] {
    var out: [[Int]] = [], begun = 0
    for bar in sheet.bars.indices {
        let whole = sheet.ticks(of: bar)
        for voice in sheet.bars[bar].voices {
            let starts = Sheet.starts(voice.events, bar: whole)
            for (index, event) in voice.events.enumerated() { for pitch in event.pitches { out.append([begun + starts[index], pitch.key, starts[index + 1] - starts[index]]) } }
        }
        begun += whole
    }
    return out.sorted { $0.lexicographicallyPrecedes($1) }
}

/// What a round of the ladder comes to: in free tempo it was played to its end.
func turn(_ climb: Climb, _ isClean: Bool) -> Climb.Turn { if case .free = climb.round { .free } else { isClean ? .clean : .mistake } }

@MainActor func go() throws {
    let folder = URL(fileURLWithPath: CommandLine.arguments[1]), files = CommandLine.arguments.dropFirst(2).map { URL(fileURLWithPath: $0) }
    let engraver = Engraver(fonts: URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appending(path: "data"))!
    typealias Spot = Sheet.Spot
    func empty(_ time: Sheet.Time = .init(), sharps: Int = 0) -> Sheet {
        var sheet = Sheet()
        sheet.bars = [Sheet.Bar(clefs: [.treble, .bass], time: time, sharps: sharps)]
        return sheet
    }

    // Files as other programs write them, voice by voice.
    func score(_ bars: [String]) throws -> Sheet {
        func note(_ e: String) -> String {
            let p = e.split(separator: " ").map(String.init)
            let rests = ["r": "<rest/>", "R": "<rest measure='yes'/>", "hidden": "<rest/>"], slur = p.count > 4 ? "<notations><slur type='\(p[4])' number='1'/></notations>" : ""
            if p[0] == "unseen" { return note(p.dropFirst().joined(separator: " ")).replacingOccurrences(of: "<note>", with: "<note print-object='no'>") }
            if p[0] == "small" { return "<note><grace/><pitch><step>\(p[1].prefix(1))</step><octave>\(p[1].suffix(1))</octave></pitch><voice>\(p[2])</voice><type>eighth</type><staff>\(p[3])</staff></note>" }
            return "<note\(p[0] == "hidden" ? " print-object='no'" : "")>\(rests[p[0]] ?? "<pitch><step>\(p[0].prefix(1))</step><octave>\(p[0].suffix(1))</octave></pitch>")<duration>\(p[1])</duration><voice>\(p[2])</voice>\(p[0] == "R" ? "" : "<type>\(p[1] == "4" ? "whole" : "half")</type>")<staff>\(p[3])</staff>\(slur)</note>"
        }
        func one(_ e: String) -> String {
            let p = e.split(separator: " ").map(String.init)
            switch p[0] {
            case "back": return "<backup><duration>\(p[1])</duration></backup>"
            case "on": return "<forward><duration>\(p[1])</duration></forward>"
            case "clef": return "<attributes><clef number='2'><sign>\(p[1])</sign><line>\(p[1] == "G" ? 2 : 4)</line></clef></attributes>"
            case "up", "down", "stop": return "<direction><direction-type><octave-shift type='\(p[0])' size='8'/></direction-type><staff>\(p[1])</staff></direction>"
            case "words": return "<direction><direction-type><words>\(e.dropFirst(6))</words></direction-type></direction>"
            default: return note(e)
            }
        }
        let first = "<attributes><divisions>1</divisions><time><beats>4</beats><beat-type>4</beat-type></time><staves>2</staves><clef number='1'><sign>G</sign><line>2</line></clef><clef number='2'><sign>F</sign><line>4</line></clef></attributes>"
        let text = bars.enumerated().map { "<measure number='\($0 + 1)'>\($0 == 0 ? first : "")\($1.split(separator: ",").map { one($0.trimmingCharacters(in: .whitespaces)) }.joined())</measure>" }.joined()
        return try Sheet(file: Data("<score-partwise><part-list><score-part id='P1'><part-name/></score-part></part-list><part id='P1'>\(text)</part></score-partwise>".utf8))
    }
    let bass = "back 4, C3 4 5 2"
    var read = try score(["C5 4 1 1, stop 1, back 4, r 2 2 1, down 1, E5 2 2 1, \(bass)", "C5 4 1 1, \(bass)", "C5 2 1 1, down 1, E5 2 1 1, \(bass)", "C5 4 1 1, \(bass)", "down 1, C5 2 1 1, stop 1, C5 2 1 1, \(bass)"])
    check(read.bars.map(\.octaves) == [[.init(staff: 0, from: 960, to: nil, up: 1)], nil, [.init(staff: 0, from: 960, to: nil, up: 1)], nil, [.init(staff: 0, from: 0, to: 960, up: 1)]], "octave lines go by their time, one without an end to the end of its bar: \(read.bars.map { $0.octaves?.count ?? 0 })")
    read = try score(["words &lt;b&gt;&lt;font face=\"FreeSans\"/&gt;D.C.&lt;/b&gt;, C5 4 1 1, \(bass)"])
    check(read.bars[0].signs?.first?.text == "D.C.", "words without the marks of their letters: \(read.bars[0].signs?.first?.text ?? "none")")
    read = try score(["C5 4 1 1, \(bass), back 4, r 2 6 2, clef G, A4 2 6 2", "C5 4 1 1, back 4, clef F, C3 4 5 2"])
    check(try read.engraved(engraver, tolerant: true, flows: true).missing.isEmpty, "a clef inside a bar and one at the next bar line: no bar stays empty")
    read = try score(["C5 4 1 1, back 4, C3 2 5 2, clef F, G2 2 5 2, back 4, r 1 6 2, clef G, C5 1 6 2, r 2 6 2"])
    check((try? read.engraved(engraver)) != nil, "two clefs under a long note, each in another voice, stand in the order of their times")
    read = try score(["C5 4 1 1, back 4, unseen D5 2 1 1, unseen E5 2 1 1, \(bass)"])
    check(read.bars[0].voices.map { $0.events.flatMap { $0.pitches.map(\.key) } } == [[72], [48]], "a note that is not to be printed is none")
    read = try score(["back 6, C5 2 1 1, clef G, on 4, E5 4 1 1, \(bass)"])
    check(read.bars[0].clefs.filter { $0.staff == 1 }.map(\.sign) == ["G"], "a clef before its bar stands at the bar's beginning: \(read.bars[0].clefs.map(\.sign))")

    /// Where the notes of a bar begin, voice by voice.
    func begins(_ bar: Int) -> [[Int]] {
        read.bars[bar].voices.map { voice in zip(Sheet.starts(voice.events, bar: read.ticks(of: bar)), voice.events).filter { !$0.1.pitches.isEmpty && !$0.1.isGrace }.map(\.0) }
    }
    read = try score(["R 4 1 1, back 4, C5 2 1 1, E5 2 1 1, \(bass)", "C5 2 1 1, E5 2 1 1, back 4, R 4 1 1, \(bass)", "back 6, C5 2 1 1, on 4, R 4 1 1, back 2, E5 2 1 1, \(bass)", "on 2, small E5 1 1, D5 2 1 1, \(bass)"])
    check(begins(0) == [[0, 960], [0]] && begins(1) == begins(0) && read.fitted.bars.allSatisfy { ($0.ticks ?? 1920) == 1920 }, "a rest for the bar beside notes of its voice moves none of them: \(begins(0)) \(begins(1))")
    check(begins(2) == begins(0), "a note before its bar stands at its beginning: \(begins(2))")
    check(begins(3) == [[960], [0]], "a small note after silence: the next note keeps its time: \(begins(3))")

    // Groups of 2 to 128 notes. A file cuts each to whole ticks and makes it good behind the group ("end"), as soon as a tick is lost ("soon"), or not at all ("even"):
    // that is no silence, but a quarter that nobody plays is.
    var wrong: [String] = [], unmended: [String] = []
    for count in 2...128 {
        for whole in [480, 960] {
            for way in ["end", "soon", "even"] {
                for silence in [0, 480] {
                    let base = (0...6).map { 1 << $0 }.last { $0 < count }!, one = Double(whole) / Double(count), type = 1920 / whole * base
                    guard type <= 128 else { continue }
                    let names = [1: "whole", 2: "half", 4: "quarter", 8: "eighth", 16: "16th", 32: "32nd", 64: "64th", 128: "128th"]
                    func note(_ step: String, _ length: Int, _ type: Int, _ more: String = "", staff: Int = 1) -> String {
                        "<note><pitch><step>\(step)</step><octave>\(staff == 1 ? 5 : 3)</octave></pitch><duration>\(length)</duration><voice>\(4 * staff - 3)</voice><type>\(names[type]!)</type>\(more)<staff>\(staff)</staff></note>"
                    }
                    func on(_ length: Int) -> String { length > 0 ? "<forward><duration>\(length)</duration></forward>" : "" }
                    var text = "", now = 0, old: [Sheet.Event] = []
                    for index in 0..<count {
                        let from = Int((Double(index) * one).rounded()), length = way == "even" ? Int((Double(index + 1) * one).rounded()) - from : Int(one), begin = way == "soon" ? Int(Double(index) * one) : now
                        if begin > now { old.append(.init(gap: begin - now)) }
                        text += on(begin - now) + (index == count / 2 ? "<direction><direction-type><dynamics><p/></dynamics></direction-type></direction>" : "")
                            + note("C", length, type, "<time-modification><actual-notes>\(count)</actual-notes><normal-notes>\(base)</normal-notes></time-modification>")
                        old.append(.init(pitches: [.init(step: 35, alter: 0)], length: .init(type: type, actual: count, normal: base)))
                        now = begin + length
                    }
                    text += on(whole + silence - now)
                    if whole + silence > now { old.append(.init(gap: whole + silence - now)) }
                    for _ in 0..<(1920 - whole - silence) / 480 { text += note("D", 480, 4); old.append(.init(pitches: [.init(step: 36, alter: 0)], length: .init(type: 4))) }
                    text += "<backup><duration>1920</duration></backup>" + (0..<4).map { _ in note("C", 480, 4, staff: 2) }.joined()
                    let own = try Sheet(file: Data("<score-partwise><part-list><score-part id='P1'><part-name/></score-part></part-list><part id='P1'><measure number='1'><attributes><divisions>480</divisions><time><beats>4</beats><beat-type>4</beat-type></time><staves>2</staves><clef number='1'><sign>G</sign><line>2</line></clef><clef number='2'><sign>F</sign><line>4</line></clef></attributes>\(text)</measure></part></score-partwise>".utf8))
                    let events = own.bars[0].voices[0].events, starts = Sheet.starts(events, bar: 1920), what = "\(count) in \(whole) \(way)\(silence > 0 ? " and silence" : "")"
                    if events.compactMap(\.gap) != (silence > 0 ? [silence] : []) || starts.last != 1920 || own.bars[0].signs?.map(\.tick) != [starts[count / 2]] { wrong.append(what) }
                    // The same as an earlier version kept it.
                    var kept = own
                    kept.bars[0].voices[0].events = old
                    kept.mend()
                    if kept.bars[0].voices[0].events.map(\.gap) != events.map(\.gap) { unmended.append(what) }
                }
            }
        }
    }
    check(wrong.isEmpty, "groups of 2 to 128 notes: no silence from rounding, a real one stays, a sign stands at its note: \(wrong.count) wrong \(wrong.prefix(8))")
    check(unmended.isEmpty, "the same in pieces that were kept with their rounding: \(unmended.count) wrong \(unmended.prefix(8))")

    // A turn that the file has once as a sign and once as notes that it does not print, which an earlier version kept as notes.
    func turned(_ steps: [Int], _ mark: String = "inverted-mordent", type: Int = 64) -> Int {
        var sheet = empty()
        sheet.bars[0].voices[0].events = [.init(pitches: [.init(step: 35, alter: 0)], length: .init(type: 4)), .init(pitches: [.init(step: 36, alter: 0)], length: .init(type: 8, actual: 3, normal: 2), marks: [mark])]
        sheet.bars[0].voices.insert(.init(staff: 0, events: [.init(gap: 480)] + steps.map { .init(pitches: [.init(step: $0, alter: 0)], length: .init(type: type, dots: 2)) }), at: 1)
        sheet.mend()
        return sheet.bars[0].voices.count
    }
    check([turned([36, 37, 36]), turned([36, 37, 36], "staccato"), turned([36, 40, 36]), turned([36, 37]), turned([36, 37, 36], type: 16)] == [2, 3, 3, 3, 3], "the played notes of an ornament go, a voice of other notes stays")
    read = try score(["r 2 1 1, E5 2 1 1, back 4, C5 2 1 1, D5 2 1 1, back 2, r 2 1 1, \(bass)"])
    check(begins(0) == [[960], [0, 960], [0]] && (read.fitted.bars[0].ticks ?? 1920) == 1920, "a voice that goes back over its notes is two: \(begins(0))")
    read = try score(["C5 2 1 1 start, E5 2 1 1, \(bass)", "hidden 4 1 1 stop, \(bass)", "C5 4 1 1, back 4, r 2 5 2 start, C3 2 5 2", "C5 4 1 1, back 4, C3 2 5 2, r 2 5 2 stop"])
    check(read.slurs.map { [$0.from.bar, $0.from.event, $0.to.bar, $0.to.event] } == [[0, 0, 0, 1], [2, 1, 3, 0]], "slurs that end at rests end at the notes beside them: \(read.slurs)")
    read = try score((0..<20).map { "C5 2 1 1 start, E5 2 1 1 stop, back 4, C3 4 5 2\($0 == 0 ? " start" : $0 == 19 ? " stop" : "")" })
    let file = try read.file(), again = try Sheet(file: file), ends = Node.read(file)!.every("note").flatMap { $0.all("notations/slur") }.map { ($0.attributes["type"] == "start", $0.attributes["number"]!) }
    var open: Set<String> = [], twice = 0
    for (isStart, number) in ends { if isStart { twice += open.insert(number).inserted ? 0 : 1 } else { open.remove(number) } }
    check(read.slurs.count == 21 && again.slurs == read.slurs && twice == 0 && open.isEmpty, "a slur over twenty others, written and read again: no number stands for two at once (\(twice))")

    // Writing on with the keys.
    var sheet = empty(sharps: 2), at = Spot(bar: 0, voice: 0, event: 0, pitch: nil)
    func write(_ keys: [Int], _ length: Sheet.Length) { at = sheet.write(keys.map { Sheet.Pitch(key: $0, sharps: sheet.sharps(at: at.bar)) }, length, at: at) }
    for key in [62, 64, 66, 67] { write([key], .init(type: 8)) }
    write([69, 74], .init(type: 2))
    write([71], .init(type: 1))
    check(keys(sheet).map { [$0[0], $0[1]] } == [[0, 62], [240, 64], [480, 66], [720, 67], [960, 69], [960, 74], [1920, 71]], "writes on, one bar after the other")
    check(sheet.bars[0].voices[0].events[2].pitches == [Sheet.Pitch(step: 31, alter: 1)], "F♯ in D major is written so")
    check(sheet.bars.indices.allSatisfy { sheet.excess($0) == 0 }, "every bar is full")
    sheet = empty(); at = Spot(bar: 0, voice: 1, event: 0, pitch: nil)
    for key in [48, 52, 55] { write([key], .init(type: 8, actual: 3, normal: 2)) }
    write([60], .init(type: 4, dots: 1))
    write([59], .init(type: 1))
    check(sheet.excess(0) == 0 && sheet.excess(1) == 0 && sheet.bars.count == 2, "triplets, and a whole note tied over the bar line")
    let long = keys(sheet).filter { $0[1] == 59 }
    check(long.map { $0[2] }.reduce(0, +) == 1920, "the tied note keeps its length: \(long)")
    let drawn = try sheet.engraved(engraver).piece
    check(drawn.notes.filter { $0.key == 59 && $0.end > $0.start }.count == 1, "it is one key held")
    write([], .init(type: 4))
    check(sheet.bars.count == 2 && sheet.excess(1) == 0, "a rest is written on")

    // Changes to one note.
    sheet = empty(sharps: 1); at = Spot(bar: 0, voice: 0, event: 0, pitch: nil)
    for key in [64, 65, 67, 69] { write([key], .init(type: 4)) }
    let second = Spot(bar: 0, voice: 0, event: 1, pitch: 0)
    sheet.move(second, steps: 1); check(sheet.event(second)!.pitches[0].key == 67, "a step up in G major from F: G")
    sheet.move(second, steps: -1); check(sheet.event(second)!.pitches[0].key == 66, "a step down again: F♯, as the signature says")
    sheet.changePitches(second) { $0.alter = 0 }; check(sheet.event(second)!.pitches[0].key == 65, "natural")
    sheet.move(second, steps: 7); check(sheet.event(second)!.pitches[0].key == 77, "an octave up")
    sheet.set(second, keys: [72, 76, 79]); check(sheet.event(second)!.pitches.map(\.key) == [72, 76, 79], "the keys pressed in its place")
    sheet.delete(Spot(bar: 0, voice: 0, event: 1, pitch: 1)); check(sheet.event(second)!.pitches.map(\.key) == [72, 79], "one note of a chord deleted")
    let more = sheet.insert(after: second); check(sheet.excess(0) == 480 && more.event == 2, "a note too many: the bar is a quarter too long")
    check((try? sheet.fitted.engraved(engraver)) != nil, "a bar that is too long can be shown")
    sheet.delete(more); check(sheet.excess(0) == 0, "and is right again without it")
    for event in 0..<3 { sheet.change(Spot(bar: 0, voice: 0, event: event, pitch: nil)) { $0.length = .init(type: 8) } }
    let three = Pick(Set((0..<3).map { Spot(bar: 0, voice: 0, event: $0, pitch: nil) }))
    _ = try sheet.group(3, on: three); check(sheet.bars[0].voices[0].events.prefix(3).allSatisfy { $0.length.isTuplet } && sheet.excess(0) == -960, "three eighths become a triplet")
    try sheet.ungroup(Pick([Spot(bar: 0, voice: 0, event: 2, pitch: nil)])); check(!sheet.bars[0].voices[0].events.contains { $0.length.isTuplet }, "and plain again from its last note")
    sheet.insertBar(after: 0); sheet.setSharps(-3, at: 1); sheet.setTime(.init(beats: 3, unit: 4), at: 1); sheet.insertBar(after: 1); sheet.deleteBar(1)
    check(sheet.sharps(at: 1) == -3 && sheet.time(at: 1).beats == 3, "key and metre stay when their bar is deleted")

    // Another voice, which has only a rest at first: the editor shows it, all other pages leave it out.
    var two = empty(); two.bars[0].voices[0].events = (0..<4).map { .init(pitches: [.init(step: 35 + $0, alter: 0)], length: .init(type: 4)) }
    two.bars[0].voices.append(.init(staff: 0, events: [.init(length: .init(type: 0))]))
    let shown = try two.engraved(engraver, empty: true), plain = try two.engraved(engraver)
    check(shown.spots.contains { $0.voice == two.bars[0].voices.count - 1 } && !plain.spots.contains { $0.voice == two.bars[0].voices.count - 1 }, "a new voice shows its rest in the editor: \(shown.spots.count) signs, elsewhere \(plain.spots.count)")

    // More notes than a line has room for: the bar goes over several lines, whole.
    func run(_ count: Int, _ type: Int, isGrace: Bool = false) -> [Sheet.Event] { (0..<count).map { .init(pitches: [.init(step: 35 + $0 % 8, alter: 0)], length: .init(type: type), isGrace: isGrace) } }
    var full = empty(); full.bars += [Sheet.Bar(), Sheet.Bar()]
    full.bars[0].voices[0].events = run(4, 4)
    full.bars[1].voices[0].events = run(128, 128)
    full.bars[2].voices[0].events = run(1, 2) + run(1, 2) + run(90, 16, isGrace: true)
    for bar in 0..<3 { full.bars[bar].voices[1].events = [.init(pitches: [.init(step: 21, alter: 0, isTied: bar < 2)], length: .init(type: 1))] }
    full.bars[1].voices[0].events[10].slurBegins = 1; full.bars[1].voices[0].events[100].slurEnds = 1
    let packed = try full.engraved(engraver), low = packed.piece.notes.filter { $0.key == 48 }, heads = packed.piece.lines.reduce(0) { $0 + $1.heads.count }
    check(packed.lines.map(\.lowerBound) == [0, 1, 1, 2, 2] && heads == 4 + 128 + 92 + 3 && packed.piece.ticks == 5760 && packed.unread.isEmpty, "very full bars go over several lines, with every note: bars \(packed.lines.map { $0.lowerBound + 1 }), \(heads) heads")
    check(low.map { [$0.start, $0.end, $0.last ?? $0.start] }.first == [0, 5760, 3840], "a note sounds on over the lines of its bar: \(low.map { [$0.start, $0.end, $0.last ?? -1] })")
    check(packed.piece.notes.filter { $0.start >= 1920 && $0.start < 3840 && $0.touch == .legato }.count == 90, "a slur goes on over them: \(packed.piece.notes.filter { $0.touch == .legato }.count) notes")

    // Tremolos between two notes within triplets: each two are as long as one note of the triplet, and a half note beside them.
    var turned = empty()
    turned.bars[0].voices[0].events = (0..<6).map { .init(pitches: [.init(step: $0 % 2 == 0 ? 35 : 39, alter: 0)], length: .init(type: 8, actual: 3, normal: 2), marks: $0 % 2 == 0 ? ["tremolo-to-3"] : []) } + run(1, 2)
    let written = try turned.file(), marks = Node.read(written)!.every("tremolo").compactMap { $0.attributes["type"] }, reread = try Sheet(file: written)
    check(marks == ["start", "stop", "start", "stop", "start", "stop"] && reread.bars[0].voices[0] == turned.bars[0].voices[0] && (try? turned.engraved(engraver))?.piece.notes.filter { $0.key > 0 }.map(\.start) == [0, 160, 320, 480, 640, 800, 960], "tremolos within a triplet are drawn, written and read again: \(marks)")

    // Playing in time: what is written down is what was meant.
    for file in files where !file.lastPathComponent.hasPrefix("read-") {
        guard var own = try? Sheet(file: Data(contentsOf: file)) else { continue }
        own = own.excerpt(0..<min(8, own.bars.count))
        guard own.time(at: 0) == Sheet.Time(), own.bars.allSatisfy({ $0.time == nil || $0.time == Sheet.Time() }), own.bars.allSatisfy({ $0.ticks == nil }) else { continue }
        let tempo = 80, tick = 1 / (8 * Double(tempo)), sounding = own.sounding(tempo: tempo)
        // 15 ms off here and there, and each key let go a little early.
        let played = sounding.map { Sheet.Played(key: $0.key, on: ($0.on + .random(in: -0.015...0.015)) / tick, off: ($0.on + ($0.off - $0.on) * 0.92) / tick) }
        var new = empty(sharps: own.sharps(at: 0))
        new.write(played: played, from: 0)
        func onsets(_ sheet: Sheet) -> Set<[Int]> { Set(sheet.sounding(tempo: tempo).map { [Int((($0.on / tick) / 20).rounded()), $0.key] }) }
        let a = onsets(own), b = onsets(new)
        print("     \(file.lastPathComponent): \(a.intersection(b).count) of \(a.count) notes at their time, \(b.subtracting(a).count) others; \(new.bars.indices.filter { new.excess($0) != 0 }.count) bars that do not fit; engraved: \((try? new.engraved(engraver)) != nil)")
        if new.bars.indices.contains(where: { new.excess($0) != 0 }) || (try? new.engraved(engraver)) == nil { failed += 1 }
    }

    // Pictures: bars that did not fit, before and after the triplets were found.
    for file in files where file.lastPathComponent.hasPrefix("read-") {
        var own = try Sheet(file: Data(contentsOf: file))
        let before = own.bars.indices.filter { own.excess($0) != 0 }
        own.repairRhythm()
        let after = own.bars.indices.filter { own.excess($0) != 0 }
        for bar in after {
            print("       bar \(bar + 1), \(own.excess(bar)) of \(own.ticks(of: bar)) too much:", own.bars[bar].voices.map { voice in "[\(voice.staff)] " + voice.events.map { $0.gap.map { "gap\($0)" } ?? "\($0.length.type)\($0.length.dots > 0 ? "." : "")\($0.length.isTuplet ? "t" : "")\($0.pitches.isEmpty ? "r" : "x\($0.pitches.count)")\($0.isGrace ? "g" : "")" }.joined(separator: " ") }.joined(separator: " | "))
        }
        print("     \(file.lastPathComponent): \(own.bars.count) bars; do not fit: \(before.map { $0 + 1 }), after the repair \(after.map { $0 + 1 }), repaired \(own.bars.indices.filter { own.bars[$0].isRepaired }.map { $0 + 1 }); places in the picture \(own.bars.flatMap { $0.voices.flatMap { $0.events } }.filter { $0.spot != nil }.count)")
        check((try? own.fitted.engraved(engraver, tolerant: true)) != nil, "it is engraved")
    }

    // Free tempo.
    sheet = empty(); at = Spot(bar: 0, voice: 0, event: 0, pitch: nil)
    for key in [60, 62, 64, 65, 67, 69, 71, 72, 74, 76, 77, 79] { write([key], .init(type: 4)) }
    sheet.bars[1].voices[1].events = [Sheet.Event(pitches: [Sheet.Pitch(key: 48, sharps: 0), Sheet.Pitch(key: 52, sharps: 0)], length: .init(type: 1))]
    while sheet.bars.last == Sheet.Bar() { sheet.bars.removeLast() }
    let piece = try sheet.engraved(engraver).piece
    /// `isDone`: the player says so after the last key.
    func play(_ keys: [Int], isDone: Bool = true) -> Passage {
        let passage = Passage(piece, Settings(), tempo: 60, extract: ("x", "Pieces", 0))
        passage.free()
        var now = 100.0
        for (index, key) in keys.enumerated() {
            // The left hand's chord comes with the right hand's note.
            now += [48, 52].contains(key) || index > 0 && [48, 52].contains(keys[index - 1]) ? 0.02 : 0.5
            passage.follow(key, at: now, velocity: 60)
        }
        if isDone { passage.finish(at: now + 1) }
        return passage
    }
    /// The keys that are green, and whether anything else shows.
    func green(_ passage: Passage) -> [Int] { piece.notes.indices.filter { passage.shown($0) == .right }.map { piece.notes[$0].key }.sorted() }
    func isPlain(_ passage: Passage) -> Bool { passage.shownExtras.isEmpty && piece.notes.indices.allSatisfy { [nil, .right].contains(passage.shown($0)) } }
    let right = [60, 62, 64, 65, 48, 52, 67, 69, 71, 72, 74, 76, 77, 79]
    var passage = play(right, isDone: false)
    check(!passage.isDone && passage.waiting == nil && green(passage) == right.sorted(), "free tempo: all green at its last note, and it is not over")
    passage = play(right)
    check(passage.isDone && passage.score.points == 14 && passage.score.count == 14 && passage.longest == 1, "free tempo: all right when the player is done; \(passage.ownTempo ?? 0) quarters a minute")
    passage = play([60, 62, 63, 64, 65, 67, 52, 48, 69, 71, 72, 74, 76, 77, 79])
    check(passage.score.points == 14 && passage.score.count == 14 && isPlain(passage), "one other key on the way: nothing is wrong")
    passage = play([60, 62, 65, 67, 48, 52, 69, 71, 72, 74, 76, 77, 79])
    check(passage.score.points == 13 && passage.score.count == 14 && isPlain(passage) && !green(passage).contains(64), "one left out: it stays black, and its bar has \(passage.shares(sheet.begins).map { $0 ?? -1 })")
    passage = play(right + right + right.prefix(3), isDone: false)
    check(green(passage) == [60, 62, 64] && passage.place > 0, "played twice and begun once more: green shows the last time, \(green(passage))")
    passage = play(Array(right.prefix(9)) + [67, 48, 52, 69, 71, 72] + [67, 48, 52, 69, 71, 72, 74], isDone: false)
    check(green(passage) == [48, 52, 60, 62, 64, 65, 67, 69, 71, 72, 74], "the second bar three times, then on: \(green(passage))")
    passage = play([60, 62, 74, 76], isDone: false)
    check(green(passage) == [60, 62], "two keys that fit what comes later: nothing jumps ahead, \(green(passage))")
    passage = play([60, 62, 74, 76, 77, 79], isDone: false)
    check(green(passage) == [60, 62, 74, 76, 77, 79], "on in the third bar: green there, too, \(green(passage))")
    check(play([60, 62, 60, 61, 64]).shares(sheet.begins).map { $0 ?? -1 } == [1, -1, -1], "what was not reached says nothing: \(play([60, 62, 60, 61, 64]).shares(sheet.begins))")
    check(play([]).score.count == 0 && play([]).isDone, "done without a key")

    // The store.
    Pieces.shared = Pieces(folder.appending(path: "pieces"))
    let id = Pieces.newID()
    Pieces.shared.save(Work(id: id, sheet: sheet, source: .hand))
    let excerpt = Pieces.shared.add(0..<2, of: id)!
    Pieces.shared.flush()
    check(Pieces(folder.appending(path: "pieces")).all == Pieces.shared.all, "a piece is read back as it was saved")
    let items = Pieces.shared.items
    check(items.count == 17 && Set(items.compactMap { Pieces.shared.find($0)?.key?.sharps }) == Set(-7...7) && Array(items.prefix(2)) == ["\(excerpt.id):7", "\(excerpt.id):heart"], "all 15 keys, its own first, then by heart, at last within the piece: \(items.compactMap { Pieces.shared.find($0)?.key?.name })")
    for item in items {
        let own = try Pieces.shared.sheet(item), high = keys(own).map { $0[1] }
        check((try? own.engraved(engraver)) != nil && (item.hasSuffix("in") || abs(high[0] - 60) <= 7), "\(Pieces.shared.name(item)!), \(own.bars.count) bars")
    }
    // Its theme in both hands.
    for apart in [1, 2] {
        let both = Pieces.shared.add(0..<2, of: id, apart: apart)!, own = Pieces.shared[id]!
        let all = Pieces.shared.items(of: both, own), theme = keys(sheet.excerpt(0..<2)).reduce(into: [Int: Int]()) { $0[$1[0]] = max($0[$1[0]] ?? 0, $1[1]) }
        var ok = all.count == 16 && both.id != excerpt.id
        for item in all {
            let passage = try Pieces.shared.sheet(item), voices = (0...1).map { staff in passage.bars.flatMap { bar in bar.voices.filter { $0.staff == staff }.flatMap { $0.events.map { $0.pitches.map(\.key) } } } }
            ok = ok && voices[1] == voices[0].map { $0.map { $0 - 12 * apart } } && voices[0].allSatisfy { $0.count < 2 } && (try? passage.engraved(engraver)) != nil
            if item == all[0] { ok = ok && keys(passage).filter { theme[$0[0]] == $0[1] }.count >= min(4, theme.count) }
        }
        check(ok, Pieces.shared.name(all[0])! + ", in 15 keys")
        var piece = own
        piece.excerpts.removeAll { $0.id == both.id }
        Pieces.shared.save(piece)
    }
    for rhythm in Sheet.Rhythm.allCases {
        var runs = empty(); at = Spot(bar: 0, voice: 0, event: 0, pitch: nil); sheet = runs
        for key in [60, 62, 64, 65, 67, 69, 71, 72] { write([key], .init(type: 8)) }
        runs = sheet
        runs.play(rhythm)
        check(runs != sheet && runs.excess(0) == 0 && (try? runs.engraved(engraver)) != nil, "the rhythm “\(rhythm.rawValue)”: \(Sheet.starts(runs.bars[0].voices[0].events, bar: 1920))")
    }

    // Weeks of practice, one turn a day (Climbing.swift): each hand, both, all keys, by heart.
    let course = Course(.passages, Settings(), folder.appending(path: "course")), push = Settings().push
    var day = 0, turns: [String] = [], hearts: [Double] = [], skill: [String: Double] = [:]
    course.today = { day }
    Speeds.shared = Speeds(isKept: false); Speeds.shared.today = { day }
    course.steer(0.8...0.9)
    for _ in 0..<120 {
        var today: String?
        while case .climb(let exercise, var climb)? = course.nextTurn(push), today ?? exercise.id == exercise.id {
            if today == nil { turns.append(exercise.variation ?? "keys") }
            if today == nil, exercise.variation == "heart" { hearts.append(course.hidden(exercise)) }
            while !climb.isOver {
                let place = "\(exercise.id):\(climb.key)", able = skill[place] ?? 0.6 * Double(exercise.goal), right = Double(climb.tempo) <= able, tempo = climb.tempo, own = turn(climb, right)
                climb.seconds += 20
                _ = climb.count(own, push, isLate: Speeds.shared.climbs(today: exercise.id).filter { $0.key != climb.key }.reduce(climb.seconds) { $0 + $1.seconds } >= 600)
                _ = Speeds.shared.keep(climb, of: exercise.id, clean: own == .clean ? tempo : nil)
                skill[place] = able * 1.004
            }
            course.climbed(exercise, climb)
            today = exercise.id
        }
        day += 1
    }
    let order = turns.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
    print("     \(turns.count) turns in \(day) days: \(order.map { name in "\(name) \(turns.filter { $0 == name }.count)" }.joined(separator: ", ")); by heart hidden: \(hearts.map { Int($0 * 100) }) %")
    check(Array(order.prefix(4)) == ["right", "left", "own", "keys"] && order.contains("heart"), "each hand, both in its key, all keys, then by heart")
    check(!hearts.isEmpty && hearts.last == 1 && hearts == hearts.sorted(), "by heart more is hidden from turn to turn")
    check(course.pace(of: excerpt.id) >= 0.95, "at its tempo in all keys in the end: \(Int(100 * course.pace(of: excerpt.id))) %")

    // Switched off, and chosen again; deleted, and another one made.
    var own = Pieces.shared[id]!; own.excerpts[0].isOn = false; Pieces.shared.save(own)
    check(Pieces.shared.items.isEmpty && Pieces.shared.add(0..<2, of: id)?.id == excerpt.id && Pieces.shared.items.count == 17, "a passage that was off is on when it is chosen again")
    own = Pieces.shared[id]!; own.excerpts = []; Pieces.shared.save(own); course.forget(passages: [excerpt.id + ":"])
    let other = Pieces.shared.add(1..<3, of: id)!; course.adopt(Settings())
    check(other.id != excerpt.id && course.items(.known).isEmpty && course.pace(of: other.id) < 1, "a new passage does not take the progress of a deleted one: known \(course.items(.known).count)")

    // What makes passages hard, by the files' names.
    for file in files where !file.lastPathComponent.hasPrefix("read-") {
        guard let own = try? Sheet(file: Data(contentsOf: file)) else { continue }
        var found: [String: Int] = [:]
        for first in stride(from: 0, to: own.bars.count, by: 4) { for find in own.finds(first..<min(first + 4, own.bars.count)) { found[find.name, default: 0] += 1 } }
        print("     \(own.title) (\(own.bars.count) bars): \(found.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    }
    print(failed == 0 ? "all right" : "\(failed) BAD")
    exit(failed == 0 ? 0 : 1)
}

try MainActor.assumeIsolated { try go() }
