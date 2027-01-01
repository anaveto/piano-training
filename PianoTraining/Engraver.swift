import CoreGraphics
import Foundation
import Verovio

/// An element of an XML text: MusicXML on the way in, a drawing on the way out.
final class Node {
    let name: String
    var attributes: [String: String]
    var text = ""
    var children: [Node] = []

    init(_ name: String, _ attributes: [String: String] = [:], text: String = "", _ children: [Node] = []) {
        self.name = name
        self.attributes = attributes
        self.text = text
        self.children = children
    }

    static func read(_ data: Data) -> Node? {
        final class Builder: NSObject, XMLParserDelegate {
            var open: [Node] = [], root: Node?
            func parser(_: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
                let node = Node(name, attributes)
                open.last?.children.append(node)
                open.append(node)
            }
            func parser(_: XMLParser, didEndElement: String, namespaceURI: String?, qualifiedName: String?) { root = open.popLast() }
            func parser(_: XMLParser, foundCharacters text: String) { open.last?.text += text }
            func parser(_: XMLParser, foundComment text: String) { open.last?.attributes["comment", default: ""] += text + ";" }
        }
        let parser = XMLParser(data: data), reader = Builder()
        parser.delegate = reader
        return parser.parse() ? reader.root : nil
    }

    func copy() -> Node { Node(name, attributes, text: text, children.map { $0.copy() }) }

    /// The elements at a path of names below this one.
    func all(_ path: String) -> [Node] {
        path.split(separator: "/").reduce([self]) { nodes, name in nodes.flatMap { $0.children.filter { $0.name == name } } }
    }
    func first(_ path: String) -> Node? {
        var node = self
        for name in path.split(separator: "/") {
            guard let next = node.children.first(where: { $0.name == name }) else { return nil }
            node = next
        }
        return node
    }
    func text(_ path: String) -> String? { first(path)?.text }
    func number(_ path: String) -> Int? { text(path).flatMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }.flatMap { Int32(exactly: $0.rounded()) }.map(Int.init) }
    /// How long a note lasts, in the file's own count: nothing where no number stands there that can be a length ("nan", "1e300", "-4"), as Sheet reads it.
    var duration: Double { decimal("duration", 0...1e9) ?? 0 }
    /// How many of these counts make a quarter note; nil where no number stands there that can be that: a good length would have no end, or none at all.
    /// Programs write the least common multiple of all tuplets of a piece: 2,550,240 in Chopin's op. 2, and 232,792,560 for all up to nineteen in a beat.
    var divisions: Double? { decimal("divisions", 0.001...2.5e8) }
    private func decimal(_ path: String, _ range: ClosedRange<Double>) -> Double? { text(path).flatMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }.flatMap { range.contains($0) ? $0 : nil } }
    /// This element and everything below with the name.
    func every(_ name: String) -> [Node] { (self.name == name ? [self] : []) + children.flatMap { $0.every(name) } }

    var xml: String {
        var out = ""
        write(to: &out)
        return out
    }
    private func write(to out: inout String) {
        func escaped(_ text: String) -> String {
            text.contains { "&<>\"".contains($0) } ? text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;") : text
        }
        out += "<" + name
        for (key, value) in attributes.sorted(by: { $0.key < $1.key }) { out += " \(key)=\"\(escaped(value))\"" }
        if children.isEmpty && text.isEmpty { return out += "/>" }
        out += ">" + escaped(text)
        for child in children { child.write(to: &out) }
        out += "</" + name + ">"
    }
}

/// A piece of music as MusicXML on two staves, 480 divisions to a quarter; every note has its MIDI key in the attribute
/// `key`. An octave line stands in the attribute `octaves` of the root: begin, end, staff, octaves up, for each.
struct Music {
    let root: Node

    struct Unfit: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    static let letters = Array("CDEFGAB").map(String.init), fifths = Array("FCGDAEB").map(String.init)
    fileprivate static let semitones = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
    static let signs = [0: "natural", 1: "sharp", -1: "flat", 2: "double-sharp", -2: "flat-flat"]
    static let marks = ["sharp": 1, "flat": -1, "natural": 0, "double-sharp": 2, "flat-flat": -2]

    var sharps: Int { root.every("key").first?.number("fifths") ?? 0 }

    fileprivate static func pitch(_ note: Node) -> (step: String, alter: Int, octave: Int) {
        (note.text("pitch/step")!, note.number("pitch/alter") ?? 0, note.number("pitch/octave")!)
    }

    /// A note moved along the line of fifths, which keeps letter and sign right; with three signs it takes the next letter.
    static func along(_ step: String, _ alter: Int, _ steps: Int) -> (step: String, alter: Int) {
        var place = fifths.firstIndex(of: step)! + 7 * alter + steps
        while place >= 21 { place -= 12 }
        while place < -14 { place += 12 }
        return (fifths[(place + 14) % 7], (place + 14) / 7 - 2)
    }

    /// What a singer has above the piano, which is not printed.
    static func sung(_ root: Node) -> [(key: Int, start: Int, end: Int)] {
        (root.attributes["sung"] ?? "").split(separator: " ").compactMap { word in
            let own = word.split(separator: ":").compactMap { Int($0) }
            return own.count == 3 ? (own[0], own[1], own[2]) : nil
        }
    }

    /// The same music in the key with this signature, at most 7 semitones up or down: of two ways the one closer to the staves. Where both leave the keyboard, the
    /// other way round, however far. A signature inside moves along.
    func transposed(to sharps: Int) throws -> Music {
        let steps = sharps - self.sharps
        if steps == 0 { return self }
        let root = root.copy(), notes = root.every("note")
        // Along the line of fifths each stretch with a signature of its own goes as far as that does: with more than seven signs it is written in the other way.
        var way: [Int] = [], here = steps
        for bar in root.every("measure") {
            for e in bar.children {
                for own in e.name == "attributes" ? e.every("fifths") : [] {
                    let old = Int(own.text) ?? 0, new = old + steps
                    here = (new > 7 ? new - 12 : new < -7 ? new + 12 : new) - old
                    own.text = "\(old + here)"
                }
                if e.name == "note" { way.append(here) }
            }
        }
        // Letters above the lowest line of the staff, of each note under the clef that holds there.
        var places: [Int] = [], clefs: [String: Int] = [:]
        for bar in root.every("measure") {
            for e in bar.children {
                if e.name == "attributes" {
                    for clef in e.all("clef") {
                        clefs[clef.attributes["number"] ?? "1"] = (["G": 32, "F": 24, "C": 28][clef.text("sign") ?? "G"] ?? 32) + 7 * (clef.number("clef-octave-change") ?? 0) - 2 * ((clef.number("line") ?? 0) - 1)
                    }
                } else if e.name == "note", e.first("pitch") != nil {
                    let (step, _, octave) = Self.pitch(e)
                    places.append(Self.letters.firstIndex(of: step)! + 7 * octave - clefs[e.text("staff") ?? "1"]!)
                }
            }
        }
        let keys = notes.compactMap { $0.attributes["key"].flatMap(Int.init) }
        func outside(_ shift: Int) -> Int {
            let far = Int((Double(shift * 7) / 12).rounded(.toNearestOrEven))
            return places.map { max(0, $0 + far - 9, -1 - $0 - far) }.reduce(0, +) + (keys.max()! + shift > 108 || keys.min()! + shift < 21 ? 1_000_000 : 0)
        }
        let up = ((7 * steps) % 12 + 12) % 12
        func order(_ shift: Int) -> (Int, Int, Int, Int) { (outside(shift) >= 1_000_000 ? 1 : 0, abs(shift) > 7 ? 1 : 0, outside(shift), abs(shift)) }
        let shift = [up, up - 12].min { order($0) < order($1) }!
        if outside(shift) >= 1_000_000 { throw Unfit("off the keyboard") }
        for (note, steps) in zip(notes, way) {
            note.children.removeAll { $0.name == "accidental" }
            guard let pitch = note.first("pitch") else { continue }
            let (step, alter, octave) = Self.pitch(note), new = Self.along(step, alter, steps)
            let sounding = Self.semitones[step]! + alter + 12 * (octave + 1) + shift
            for mark in note.every("accidental-mark") {      // the neighbour that an ornament goes to
                guard let sign = Self.marks[mark.text] else { continue }
                let near = Self.letters[(Self.letters.firstIndex(of: step)! + (mark.attributes["placement"] == "below" ? 6 : 1)) % 7]
                mark.text = Self.signs[Self.along(near, sign, steps).alter]!
            }
            pitch.children = [Node("step", text: new.step), Node("alter", text: "\(new.alter)"),
                              Node("octave", text: "\((sounding - new.alter - Self.semitones[new.step]!) / 12 - 1)")]
            note.attributes["key"] = "\(Int(note.attributes["key"]!)! + shift)"
        }
        Self.freeStems(root)
        root.attributes["sung"] = root.attributes["sung"].map { _ in Self.sung(root).map { "\($0.key + shift):\($0.start):\($0.end)" }.joined(separator: " ") }
        for e in root.every("key") { e.children.removeAll { $0.name == "mode" } }
        try Self.writeSigns(root.first("part")!, sharps)
        return Music(root: root)
    }

    /// The way of the stems, and the side and height of what goes with them, belong to the places that the notes had. Where a staff has one voice they are
    /// left to the engraving; of two voices the upper one keeps its stems up and the lower one down. A voice that goes over both staves keeps its own.
    static func freeStems(_ root: Node) {
        for bar in root.every("measure") {
            let notes = bar.all("note").filter { $0.attributes["print-object"] != "no" }
            var voices: [String: Set<String>] = [:], staves: [String: Set<String>] = [:]
            for note in notes {
                let staff = note.text("staff") ?? "1", voice = note.text("voice") ?? "1"
                voices[staff, default: []].insert(voice)
                staves[voice, default: []].insert(staff)
            }
            for note in notes {
                note.first("rest")?.children = []
                guard note.first("grace") == nil, voices[note.text("staff") ?? "1"]!.count == 1, staves[note.text("voice") ?? "1"]!.count == 1 else { continue }
                note.children.removeAll { $0.name == "stem" && ["up", "down"].contains($0.text) }
                for sign in note.all("notations").flatMap({ $0.children + $0.all("articulations").flatMap(\.children) }) where sign.name != "fermata" {
                    sign.attributes["placement"] = nil
                    sign.attributes["orientation"] = nil
                }
            }
        }
    }

    /// The sign that each letter has in the key with so many sharps, or flats below 0.
    private static func signature(_ sharps: Int) -> [String: Int] {
        var out = Dictionary(uniqueKeysWithValues: fifths.map { ($0, 0) })
        // From the eighth sign on the first letters have two.
        for i in 0..<min(14, abs(sharps)) { out[sharps > 0 ? fifths[i % 7] : fifths[6 - i % 7], default: 0] += sharps.signum() }
        return out
    }

    /// Accidentals by the usual rule: where the note last stood otherwise in the bar, or, as a reminder, in the bar before. A new key reminds of nothing.
    static func writeSigns(_ part: Node, _ sharps: Int) throws {
        struct Place: Hashable { let staff: String, step: String, octave: Int }
        var signature = signature(sharps), sharps = sharps
        let head: Set = ["grace", "chord", "pitch", "duration", "tie", "voice", "type", "dot"]
        var before: [Place: Int] = [:]
        for bar in part.all("measure") {
            if let new = bar.first("attributes/key")?.number("fifths"), new != sharps { (sharps, signature, before) = (new, Self.signature(new), [:]) }
            var now: [Place: Int] = [:], time = 0, last = 0, row: [(begin: Int, main: Int, index: Int, note: Node)] = []
            for e in bar.children {
                switch e.name {
                case "note":
                    let length = e.number("duration") ?? 0, chord = e.first("chord") != nil, begin = chord ? last : time
                    if !chord { (last, time) = (time, time + length) }
                    if e.first("pitch") != nil { row.append((begin, e.first("grace") == nil ? 1 : 0, row.count, e)) }
                case "backup": time -= e.number("duration")!
                case "forward": time += e.number("duration")!
                default: break
                }
            }
            // F and F♯ struck together stand on one place: both have their sign, and so has the next note there.
            struct Moment: Hashable { let begin: Int, main: Int, place: Place }
            var heads: [Moment: Set<Int>] = [:], isOpen: Set<Place> = []
            for (begin, main, _, note) in row { let p = pitch(note); heads[Moment(begin: begin, main: main, place: Place(staff: note.text("staff") ?? "", step: p.step, octave: p.octave)), default: []].insert(p.alter) }
            for (begin, main, _, note) in row.sorted(by: { ($0.begin, $0.main, $0.index) < ($1.begin, $1.main, $1.index) }) {
                let (step, alter, octave) = pitch(note), place = Place(staff: note.text("staff") ?? "", step: step, octave: octave)
                guard let sign = signs[alter] else { throw Unfit("sign") }
                let isTwo = heads[Moment(begin: begin, main: main, place: place)]!.count > 1, isUnsure = isTwo || isOpen.contains(place)
                if isTwo { isOpen.insert(place) } else { isOpen.remove(place) }
                // A tie carries its sign over the bar line, for itself only; one that the page has there all the same is seen.
                let asked = note.attributes.removeValue(forKey: "sign"), isHeld = note.all("tie").contains { $0.attributes["type"] == "stop" }
                if isHeld, asked != "yes" { continue }
                let usual = now[place] ?? signature[step]!, reminder = now[place] == nil && before[place] ?? alter != alter
                if isHeld || alter == usual && !isUnsure, let asked {
                    if asked == "yes" { note.children.insert(Node("accidental", ["cautionary": "yes"], text: sign), at: note.children.lastIndex { head.contains($0.name) }! + 1) }
                } else if alter != usual || reminder || isUnsure { note.children.insert(Node("accidental", text: sign), at: note.children.lastIndex { head.contains($0.name) }! + 1) }
                now[place] = alter
            }
            before = Dictionary(row.map { let p = pitch($0.note); return (Place(staff: $0.note.text("staff") ?? "", step: p.step, octave: p.octave), p.alter) }) { $1 }
                .merging(now) { $1 }
        }
    }
}

extension Music {
    /// A page leaves out the numbers of tuplets that go on, and a passage out of it can lack the bar that has them: the first group of each kind, so many notes in so long a time, gets its number.
    /// The parts of one that goes over a bar line have theirs at the bracket (`partGroups`).
    static func numberTuplets(_ root: Node) {
        struct Kind: Hashable { let notes: Int, length: Int }
        struct Group { let mark: Node, notes: Int, start: Int, staff: String; var isBeamed = true }
        var open: [String: Group] = [:], first: [Kind: [Group]] = [:], begin = 0
        func close(_ own: Group, _ length: Int) {
            let kind = Kind(notes: own.notes, length: length), start = first[kind]?.first?.start ?? .max
            if own.start < start { first[kind] = [own] } else if own.start == start { first[kind]!.append(own) }
        }
        for bar in root.first("part")?.all("measure") ?? [] {
            var now = 0, last = 0, end = 0
            for e in bar.children {
                let isMain = e.first("grace") == nil && e.first("chord") == nil, length = isMain ? e.number("duration") ?? 0 : 0
                switch e.name {
                case "backup": now -= length
                case "forward": now += length
                case "note":
                    let voice = (e.text("voice") ?? "1") + ":", marks = e.all("notations/tuplet")
                    if isMain { (last, now) = (now, now + length) }
                    if let notes = e.number("time-modification/actual-notes") {
                        for mark in marks where mark.attributes["type"] == "start" && mark.attributes["over"] == nil { open[voice + (mark.attributes["number"] ?? "1")] = Group(mark: mark, notes: notes, start: begin + last, staff: e.text("staff") ?? "1") }
                    }
                    if isMain, e.first("beam") == nil { for name in open.keys where name.hasPrefix(voice) { open[name]!.isBeamed = false } }
                    for mark in marks where mark.attributes["type"] == "stop" {
                        if let own = open.removeValue(forKey: voice + (mark.attributes["number"] ?? "1")) { close(own, begin + now - own.start) }
                    }
                default: break
                }
                end = max(end, now)
            }
            begin += end
        }
        // Those that end in another voice.
        for (_, own) in open.sorted(by: { $0.key < $1.key }) { close(own, 0) }
        for groups in first.values where groups.allSatisfy({ $0.mark.attributes["show-number"] == "none" }) {
            // Two voices of one staff share it.
            var staves: Set<String> = []
            for own in groups where staves.insert(own.staff).inserted {
                own.mark.attributes["show-number"] = nil
                if !own.isBeamed { own.mark.attributes["bracket"] = "yes" }
            }
        }
    }

    /// Three staves as two, one for each hand.
    var folded: Music {
        guard let hands = root.attributes["hands"]?.split(separator: " ").compactMap({ Int($0) }), hands.count > 2 else { return self }
        let root = root.copy()
        root.attributes["hands"] = nil
        root.attributes["octaves"] = root.attributes["octaves"].map { text in
            text.split(separator: " ").enumerated().map { $0.offset % 4 == 2 ? "\(hands[Int($0.element)!])" : String($0.element) }.joined(separator: " ")
        }
        for e in root.every("measure").flatMap(\.children) {
            if let staff = e.first("staff"), let number = Int(staff.text) { staff.text = "\(hands[number - 1] + 1)" }
            e.first("staves")?.text = "2"
            // The clef of a hand is that of its first staff.
            e.children.removeAll { $0.name == "clef" && hands.firstIndex(of: hands[Int($0.attributes["number"] ?? "1")! - 1])! + 1 != Int($0.attributes["number"] ?? "1")! }
            for clef in e.all("clef") { clef.attributes["number"] = "\(hands[Int(clef.attributes["number"] ?? "1")! - 1] + 1)" }
        }
        return Music(root: root)
    }

    /// How music in four voices stands on the page, from the easiest to the hardest.
    enum Layout: Int, CaseIterable {
        case two, three, four, clefs
        /// The hand that plays each staff.
        var hands: [Int] { switch self { case .two: [0, 1]; case .three: [0, 0, 1]; case .four, .clefs: [0, 0, 1, 1] } }
        /// The clef of each staff: its sign, its line, and the octaves that it adds.
        fileprivate var clefs: [(String, Int, Int)] {
            switch self {
            case .two: [("G", 2, 0), ("F", 4, 0)]
            case .three: [("G", 2, 0), ("G", 2, 0), ("F", 4, 0)]
            case .four: [("G", 2, 0), ("G", 2, 0), ("G", 2, -1), ("F", 4, 0)]
            case .clefs: [("G", 2, 0), ("C", 3, 0), ("C", 4, 0), ("F", 4, 0)]
            }
        }
    }

    /// The upper staff, where nothing else is written.
    func alone() -> Music {
        let root = root.copy()
        for e in root.every("attributes") { e.children.removeAll { $0.name == "staves" || $0.name == "clef" && $0.attributes["number"] == "2" } }
        root.attributes["hands"] = "0"
        return Music(root: root)
    }

    /// Soprano, alto, tenor and bass, two on each staff, as a score with more staves.
    func opened(_ layout: Layout) throws -> Music {
        if layout == .two { return self }
        let root = root.copy(), part = root.first("part")!, count = layout.hands.count
        var voices: [Set<Int>] = [[], []]
        for note in part.every("note") { voices[(note.number("staff") ?? 1) - 1].insert(note.number("voice") ?? 1) }
        guard voices.allSatisfy({ $0.count == 2 }) else { throw Unfit("not four voices") }
        let order = voices.flatMap { $0.sorted() }
        for bar in part.all("measure") {
            var rows = [[(begin: Int, length: Int, note: Node)]](repeating: [], count: 4), kept: [Node] = [], now = 0, longest = 0
            for e in bar.children {
                switch e.name {
                case "note":
                    let length = e.number("duration") ?? 0, staff = (e.number("staff") ?? 1) - 1
                    guard e.first("chord") == nil, let own = order[(2 * staff)...].firstIndex(of: e.number("voice") ?? 1) else { throw Unfit("chord in a voice") }
                    rows[own].append((now, length, e))
                    now += length
                case "backup": now -= e.number("duration")!
                case "forward": now += e.number("duration")!
                case "direction": break
                default: kept.append(e)
                }
                longest = max(longest, now)
            }
            for e in kept where e.name == "attributes" {
                if e.first("clef") == nil { continue }
                e.children.removeAll { ["clef", "staves"].contains($0.name) }
                let place = (e.children.lastIndex { ["divisions", "key", "time"].contains($0.name) } ?? -1) + 1
                e.children.insert(contentsOf: [Node("staves", text: "\(count)")] + layout.clefs.enumerated().map { number, clef in
                    Node("clef", ["number": "\(number + 1)"], [Node("sign", text: clef.0), Node("line", text: "\(clef.1)")] + (clef.2 == 0 ? [] : [Node("clef-octave-change", text: "\(clef.2)")]))
                }, at: place)
            }
            var written: [Node] = []
            for (voice, row) in rows.enumerated() {
                let staff = min(voice, count - 1)
                var at = 0
                if voice > 0 { written.append(Node("backup", [:], [Node("duration", text: "\(longest)")])) }
                for (begin, length, note) in row {
                    if begin > at { written.append(Node("forward", [:], [Node("duration", text: "\(begin - at)")])) }
                    note.children.removeAll { ["stem", "accidental"].contains($0.name) }
                    note.first("staff")?.text = "\(staff + 1)"
                    note.first("voice")?.text = "\(4 * staff + voice - staff + 1)"
                    written.append(note)
                    at = begin + length
                }
                if at < longest { written.append(Node("forward", [:], [Node("duration", text: "\(longest - at)")])) }
            }
            bar.children = kept.filter { $0.name != "barline" } + written + kept.filter { $0.name == "barline" }
        }
        try Self.writeSigns(part, sharps)
        root.attributes["hands"] = layout.hands.map(String.init).joined(separator: " ")
        return Music(root: root)
    }
}

/// Engraves music on one line, for the app to draw and to judge. Verovio makes the drawing; `readBack` reads every note from
/// it as a player does and compares it with the key that the app waits for.
final class Engraver {
    static let space = 180, width = 130
    private static let margin = 500
    struct Wide: Error {}

    private let toolkit: UnsafeMutableRawPointer
    /// The toolkit holds one piece at a time, and several pages ask for theirs at once.
    private let turn = NSLock()

    /// `fonts`: the folder with Verovio's data.
    init?(fonts: URL) {
        guard let toolkit = vrvToolkit_constructorResourcePath(fonts.path) else { return nil }
        self.toolkit = toolkit
        enableLog(false)
        let options = """
            {"pageWidth": \(Self.page(1)), "pageHeight": 6000, "scale": 40, "adjustPageHeight": true, "breaks": "auto", "header": "none", \
            "footer": "none", "svgViewBox": true, "font": "Bravura", "minLastJustification": 0.0, "mnumInterval": 0, "staffLineWidth": 0.22, "fingeringScale": 1.0}
            """
        guard vrvToolkit_setOptions(toolkit, options) else { return nil }
    }
    deinit { vrvToolkit_destructor(toolkit) }

    private static func page(_ share: Double) -> Int { (Int(Double(width * space) * share) + 2 * margin) / 10 }
    /// How much of the page's width the music takes.
    private var share = 1.0

    /// Lines of the note editor as they were made: a change in one bar engraves its line alone anew.
    private var made: [String: Result<Piece, Error>] = [:]

    /// Throws `Wide` for what does not fit on the line, and `Music.Unfit` for what the app cannot show or judge.
    /// `share`: how much of the width it takes. `keeps`: the same music comes again soon. `checks`: the notes are read back from the drawing.
    func engrave(_ music: Music, exercise: Int, key: MusicKey, share: Double = 1, keeps: Bool = false, checks: Bool = true) throws -> Piece {
        turn.lock()
        defer { turn.unlock() }
        guard keeps, checks else { return try make(music, exercise: exercise, key: key, share: share, checks: checks) }
        let name = "\(share) \(key.rawValue) \(exercise) " + music.root.xml
        if let own = made[name] { return try own.get() }
        let new = Result { try make(music, exercise: exercise, key: key, share: share) }
        // Some pages of music; an old one is not worth a list of its own.
        if made.count > 400 { made = [:] }
        made[name] = new
        return try new.get()
    }

    private func make(_ music: Music, exercise: Int, key: MusicKey, share: Double, checks: Bool = true) throws -> Piece {
        if share != self.share, vrvToolkit_setOptions(toolkit, "{\"pageWidth\": \(Self.page(share))}") { self.share = share }
        let root = music.root.copy(), score = Timed(root)
        if score.total > 32767 { throw Music.Unfit("too long") }
        for (index, entry) in score.order.enumerated() { entry.note.attributes["id"] = "n\(index)" }
        let sung = Music.sung(root)
        root.attributes["sung"] = nil
        let swings = Music.swings(root), isEither = Music.isEither(root)
        root.attributes["swing"] = nil
        let written = (root.attributes.removeValue(forKey: "octaves") ?? "").split(separator: " ").map { Int($0)! }
        let octaves = written + (try OctaveLines.added(to: root, score, beside: written, sharps: music.sharps))
        let showsTempo = root.attributes.removeValue(forKey: "tempo") != nil
        // The bar goes on from the line before: it may begin with silence that nothing shows.
        let continues = root.attributes.removeValue(forKey: "continues") != nil
        let hands = (root.attributes.removeValue(forKey: "hands") ?? "0 1").split(separator: " ").map { Int($0)! }
        let notes = score.judged(), time = root.every("time").first!
        let beats = time.number("beats")!, unit = time.number("beat-type")!, full = beats * 4 * Piece.quarter / unit, counted = score.counted()
        // 4+2+3 eighths stand on the page as the composer writes them.
        for time in root.every("time") { if let groups = time.attributes.removeValue(forKey: "groups") { time.children.first { $0.name == "beats" }?.text = groups } }
        guard vrvToolkit_loadData(toolkit, root.xml) else { throw Music.Unfit("not read by Verovio") }
        if vrvToolkit_getPageCount(toolkit) != 1 { throw Wide() }
        guard let text = vrvToolkit_renderToSVG(toolkit, 1, false), let svg = Node.read(Data(bytes: text, count: strlen(text))) else { throw Music.Unfit("no drawing") }
        var drawing = Reader(notes: notes, starts: score.order.map(\.start), tied: score.order.map { Timed.tie($0.note, "stop") }, sharps: score.signatures, rows: hands.count, showsTempo: showsTempo)
        let line = try drawing.read(svg, total: score.total, octaveLines: stride(from: 0, to: octaves.count, by: 4).map { Array(octaves[$0..<$0 + 4]) }, margin: Self.margin, checks: checks, continues: continues)
        return Piece(exercise: exercise, key: key, beats: beats, unit: unit, upbeat: score.bars[0].length == full ? 0 : score.bars[0].length,
                     ticks: score.total, notes: hands.count == 2 ? notes : notes.map { .init(key: $0.key, start: $0.start, end: $0.end, staff: hands[$0.staff], voice: $0.voice, touch: $0.touch, row: $0.staff, ties: $0.ties, marks: $0.marks, ornament: $0.ornament, leans: $0.leans) }, lines: [line], signs: score.signs.sorted { $0.start < $1.start }, sung: sung, swings: swings, isEither: isEither, counted: counted)
    }
}

/// The one rule for octave lines in music that is engraved: notes beyond the third ledger line stand an octave nearer or two, above a treble clef under a line,
/// below a bass clef over one. A line goes over whole beats, bars where it can, and over a single note only from the fifth ledger line on.
private enum OctaveLines {
    /// The notes of a staff from one beat to the next, or farther where one of them sounds on; `place`: from the lowest line of the staff.
    private struct Part { let start: Int, end: Int, isBar: Bool, isMiddle: Bool; var notes: [(note: Node, start: Int, end: Int, place: Int)] = [], ways: Set<Int> = [] }

    /// How hard notes are to read at these places, by their ledger lines.
    private static func weight(_ places: [Int]) -> Double {
        places.map { place in
            let lines = Double(max(0, place - 8, -place) / 2)
            return lines > 3 ? 0.3 + 1.2 * (lines - 3) : 0.04 * lines
        }.reduce(0, +)
    }

    /// Writes the notes nearer to the staff, and gives begin, end, staff and octaves up of each new line. `written`: the lines that the music has; those bars stay as they are.
    static func added(to root: Node, _ score: Timed, beside written: [Int], sharps: Int) throws -> [Int] {
        guard root.every("staves").first.flatMap({ Int($0.text) }) ?? 2 == 2, let part = root.first("part") else { return [] }
        // The clefs with their lowest line, and the beats.
        var clefs: [(tick: Int, staff: Int, low: Int, way: Int)] = [], beats: [(tick: Int, isBar: Bool, isMiddle: Bool)] = [], beat = 480
        let measures = part.all("measure")
        for (bar, measure) in zip(score.bars, measures) {
            var now = bar.start
            for e in measure.children {
                switch e.name {
                case "note": if e.first("chord") == nil { now += e.number("duration") ?? 0 }
                case "backup": now -= e.number("duration") ?? 0
                case "forward": now += e.number("duration") ?? 0
                case "attributes":
                    if let time = e.first("time"), let count = time.number("beats"), let unit = time.number("beat-type") { beat = (unit > 4 && count > 3 && count % 3 == 0 ? 3 : 1) * 1920 / unit }
                    for clef in e.all("clef") {
                        let sign = clef.text("sign") ?? "G", low = (["G": 32, "F": 24, "C": 28][sign] ?? 32) - 2 * ((clef.number("line") ?? 2) - 1) + 7 * (clef.number("clef-octave-change") ?? 0)
                        clefs.append((now, (clef.attributes["number"] == "2") ? 1 : 0, low, sign == "G" ? 1 : sign == "F" ? -1 : 0))
                    }
                default: break
                }
            }
            beats += stride(from: bar.start, to: max(bar.start + 1, bar.start + bar.length), by: max(1, beat)).map { ($0, $0 == bar.start, 2 * ($0 - bar.start) == bar.length) }
        }
        var out: [Int] = []
        for staff in 0...1 {
            let own = clefs.filter { $0.staff == staff }.sorted { $0.tick < $1.tick }
            let notes = score.order.filter { $0.note.first("pitch") != nil && ($0.note.number("staff") ?? 1) == staff + 1 }
            guard !own.isEmpty, !notes.isEmpty else { continue }
            let open = beats.filter { beat in !notes.contains { $0.start < beat.tick && $0.start + $0.length > beat.tick || $0.start == beat.tick && Timed.tie($0.note, "stop") } }
            var parts = open.enumerated().map { Part(start: $1.tick, end: $0 + 1 < open.count ? open[$0 + 1].tick : max(score.total, $1.tick) + 1, isBar: $1.isBar, isMiddle: $1.isMiddle) }
            for (start, length, note) in notes {
                guard let index = parts.lastIndex(where: { $0.start <= start }), let clef = own.last(where: { $0.tick <= start }) ?? own.first,
                      let letter = note.text("pitch/step").flatMap({ Music.letters.firstIndex(of: $0) }), let octave = note.number("pitch/octave") else { continue }
                parts[index].notes.append((note, start, start + length, letter + 7 * octave - clef.low))
                parts[index].ways.insert(clef.way)
            }
            // The easiest way through all parts: the weight of their notes, and that of each begin and end of a line.
            var best: [Int: (weight: Double, ups: [Int])] = [0: (0, [])]
            for part in parts {
                let isWritten = stride(from: 0, to: written.count, by: 4).contains { written[$0 + 2] == staff && written[$0] < part.end && written[$0 + 1] > part.start }
                let change = part.isBar ? 1 : part.isMiddle ? 1.1 : 1.3, places = part.notes.map(\.place)
                var next: [Int: (weight: Double, ups: [Int])] = [:]
                for up in -2...2 {
                    if up != 0 {
                        guard !isWritten, part.ways.isSubset(of: [up.signum()]) else { continue }
                        // The others stay on the staff or next to it.
                        if let low = places.min(), let high = places.max(), up > 0 ? low - 7 * up < -3 : high - 7 * up > 11 { continue }
                    }
                    let here = weight(places.map { $0 - 7 * up }) + (up == 0 ? 0 : places.isEmpty ? 0.5 : abs(up) == 2 ? 0.6 : 0)
                    for (last, way) in best {
                        let all = way.weight + here + (last == up ? 0 : (last == 0 ? 0 : change) + (up == 0 ? 0 : change))
                        if all < next[up]?.weight ?? .infinity { next[up] = (all, way.ups + [up]) }
                    }
                }
                best = next
            }
            guard var ups = best.min(by: { ($0.value.weight + ($0.key == 0 ? 0 : 1), abs($0.key)) < ($1.value.weight + ($1.key == 0 ? 0 : 1), abs($1.key)) })?.value.ups else { continue }
            // Many notes with few ledger lines are no reason for a line.
            var last = 0, from = 0
            while from < ups.count {
                let to = ups[from...].firstIndex { $0 != ups[from] } ?? ups.count
                if ups[from] != 0, !parts[from..<to].contains(where: { $0.notes.contains { $0.place > 15 || $0.place < -7 } }) { for index in from..<to { ups[index] = 0 } }
                from = to
            }
            for (part, up) in zip(parts, ups) {
                defer { last = up }
                if up == 0 || part.notes.isEmpty { continue }
                let begin = part.notes.map(\.start).min()!, end = max(begin + 1, part.notes.map(\.end).max()!)
                if last == up, out.count >= 4, out[out.count - 2] == staff { out[out.count - 3] = end } else { out += [begin, end, staff, up] }
                for (note, _, _, _) in part.notes { note.first("pitch")!.children.first { $0.name == "octave" }!.text = "\(note.number("pitch/octave")! - up)" }
            }
        }
        if out.isEmpty { return [] }
        // One between the staves has its room from a hairpin that is not drawn.
        for index in stride(from: 0, to: out.count, by: 4) where out[index + 3].signum() == (out[index + 2] == 0 ? -1 : 1) {
            for (type, tick) in [("crescendo", out[index]), ("stop", out[index + 1])] {
                guard let bar = score.bars.lastIndex(where: { type == "stop" ? $0.start < tick : $0.start <= tick }) else { continue }
                var now = 0
                for e in measures[bar].children { if e.name == "note" ? e.first("chord") == nil : e.name == "forward" { now += e.number("duration") ?? 0 } else if e.name == "backup" { now -= e.number("duration") ?? 0 } }
                let there = tick - score.bars[bar].start, staff = out[index + 2]
                func go(_ way: Int) { if way != 0 { measures[bar].children.append(Node(way < 0 ? "backup" : "forward", [:], [Node("duration", text: "\(abs(way))")])) } }
                go(there - now)
                measures[bar].children.append(Node("direction", ["placement": staff == 0 ? "below" : "above"], [Node("direction-type", [:], [Node("wedge", ["type": type, "number": "\(12 + staff)", "id": "octave-\((written.count + index) / 4)"])]), Node("staff", text: "\(staff + 1)")]))
                go(now - there)
            }
        }
        // On other places other signs, and stems that go the other way.
        for note in root.every("note") {
            if note.first("accidental")?.attributes["cautionary"] == "yes" { note.attributes["sign"] = "yes" }
            note.children.removeAll { $0.name == "accidental" }
        }
        Music.freeStems(root)
        try Music.writeSigns(part, sharps)
        return out
    }
}

/// The notes of the music in the order of the text, with their times.
private struct Timed {
    private(set) var order: [(start: Int, length: Int, note: Node)] = [], bars: [(start: Int, length: Int)] = [], total = 0, signs: [Piece.Sign] = []
    /// Where sf and its like ask for an accent.
    private var forced: Set<Int> = []
    /// The metre of each bar, and its signature.
    private var times: [Node] = [], sharps: [Int] = []
    /// The bar of each note in the order: a small note before a bar line stands at the time of the next bar.
    private var homes: [Int] = []
    /// The signature that holds for each note.
    var signatures: [Int] { homes.map { sharps[$0] } }

    init(_ root: Node) {
        var open: [String: (kind: Piece.Sign.Kind, staff: Int, start: Int)] = [:]
        /// Dynamics, hairpins and pedal at a time.
        func read(_ direction: Node, _ now: Int) {
            let staff = (direction.number("staff") ?? 1) - 1
            func add(_ kind: Piece.Sign.Kind) { signs.append(.init(kind: kind, staff: staff, start: now, end: now)) }
            for sign in direction.all("direction-type").flatMap(\.children) {
                let type = sign.attributes["type"] ?? "", number = sign.attributes["number"] ?? "1"
                switch sign.name {
                case "dynamics":
                    for name in sign.children.map({ $0.name == "other-dynamics" ? $0.text : $0.name }) {
                        signs += Piece.Sign.read(name, staff: staff, at: now)
                        if Piece.Sign.letters(name)?.isAccent == true { forced.insert(now) }
                    }
                case "wedge" where sign.attributes["id"]?.hasPrefix("octave-") == true: break
                case "wedge" where type == "stop":
                    if let begun = open.removeValue(forKey: number), begun.start < now { signs.append(.init(kind: begun.kind, staff: begun.staff, start: begun.start, end: now)) }
                case "wedge" where type == "crescendo" || type == "diminuendo": open[number] = (type == "crescendo" ? .louder : .softer, staff, now)
                case "pedal":
                    if type == "stop" || type == "change" { add(.up) }
                    if type == "start" || type == "change" { add(.down) }
                default: break
                }
            }
        }
        for bar in root.all("part/measure") {
            var now = 0, longest = 0, last = 0
            for e in bar.children {
                switch e.name {
                case "note":
                    let length = e.number("duration") ?? 0, chord = e.first("chord") != nil
                    if e.attributes["print-object"] != "no" { order.append((total + (chord ? last : now), length, e)); homes.append(bars.count) }
                    if !chord { (last, now) = (now, now + length) }
                case "backup": now -= e.number("duration")!
                case "forward": now += e.number("duration")!
                case "direction": read(e, total + now)
                default: break
                }
                longest = max(longest, now)
            }
            bars.append((total, longest))
            times.append(bar.first("attributes/time") ?? times.last ?? root.every("time").first!)
            sharps.append(bar.first("attributes/key/fifths").flatMap { Int($0.text) } ?? sharps.last ?? 0)
            total += longest
        }
    }

    /// How each bar is counted: in the groups that are written, else by the notes, rests and beams of all bars with its metre, and by its own where they take turns.
    func counted() -> [(start: Int, metre: Metre)] {
        let kinds = times.map { [$0.number("beats")!, $0.number("beat-type")!] }, spans = spans(kinds)
        var found: [[Int]: [Int: Metre]] = [:]
        return bars.indices.map { bar in
            let kind = kinds[bar]
            if let groups = times[bar].attributes["groups"] { return (bars[bar].start, Metre(groups.split(separator: "+").compactMap { Int($0) }, kind[1])) }
            if found[kind] == nil {
                let own = bars.indices.filter { kinds[$0] == kind }.map { ($0, spans[$0]) }
                found[kind] = Dictionary(uniqueKeysWithValues: zip(own.map(\.0), Metre(kind[0], kind[1], notes: own.flatMap(\.1)).each(own.map(\.1))))
            }
            let metre = found[kind]![bar]!
            return (bars[bar].start, times[bar].attributes["symbol"] == "cut" ? metre.halved : metre)
        }
    }
    /// From where to where in its bar each note, rest and beam goes. In 9/8 a beam over the sixteenths of a quarter says nothing: programs draw it so by themselves.
    private func spans(_ kinds: [[Int]]) -> [[Range<Int>]] {
        var spans: [[Range<Int>]] = Array(repeating: [], count: bars.count), open: [String: (from: Int, count: Int)] = [:], bar = 0
        for (start, length, note) in order where note.first("grace") == nil {
            while bar + 1 < bars.count, start >= bars[bar + 1].start { bar += 1 }
            let whole = kinds[bar][0] * 4 * Piece.quarter / kinds[bar][1]
            // An upbeat is the end of a bar.
            let into = start - bars[bar].start + (bar == 0 ? max(0, whole - bars[0].length) : 0), voice = note.text("voice") ?? "1"
            if length < whole || note.first("pitch") != nil { spans[bar].append(into..<into + length) }
            guard note.first("chord") == nil else { continue }
            for beam in note.all("beam") where beam.attributes["number"] ?? "1" == "1" {
                if beam.text == "begin" { open[voice] = (into, 1) } else { open[voice]?.count += 1 }
                guard beam.text == "end", let begun = open.removeValue(forKey: voice), begun.from < into, kinds[bar] != [9, 8] || begun.count == 2 || into + length - begun.from != 480 else { continue }
                spans[bar].append(begun.from..<into + length)
            }
        }
        return spans
    }

    static func tie(_ note: Node, _ kind: String) -> Bool { note.all("tie").contains { $0.attributes["type"] == kind } }

    /// What the app waits for. A tied note is one key held: the first note gets the whole time, the others none.
    func judged() -> [Piece.Note] {
        struct Place: Hashable { let staff: Int, voice: Int }
        struct Spot: Hashable { let place: Place, start: Int }
        struct Key: Hashable { let key: Int, start: Int }
        func has(_ note: Node, _ path: String) -> Bool { note.all("notations").contains { $0.first(path) != nil } }
        func place(_ note: Node) -> Place { Place(staff: (note.number("staff") ?? 1) - 1, voice: note.number("voice") ?? 1) }
        let keys = order.map { $0.note.first("pitch") == nil ? 0 : Int($0.note.attributes["key"]!)! }, places = order.map { place($0.note) }
        // From one voice to another the end may stand before the beginning.
        var slurs: [(voice: Int, start: Int, end: Int)] = [], open: [String: (voice: Int, start: Int)] = [:], early: [String: Int] = [:]
        for (index, entry) in order.enumerated() {
            for kind in ["stop", "start"] {
                for slur in entry.note.all("notations/slur") where slur.attributes["type"] == kind {
                    let number = slur.attributes["number"] ?? "1"
                    if kind == "start" { if let end = early.removeValue(forKey: number), end > entry.start { slurs.append((places[index].voice, entry.start, end)) } else { open[number] = (places[index].voice, entry.start) } }
                    else if let begun = open.removeValue(forKey: number) { slurs.append((begun.voice, begun.start, entry.start)) } else { early[number] = entry.start }
                }
            }
        }
        var dots: Set<Spot> = [], lines: Set<Spot> = [], between: Set<Spot> = [], accents: Set<Spot> = [], rolled: Set<Key> = [], tied: [Key: [Int]] = [:], small: [[Int]: [Bool]] = [:]
        for (index, entry) in order.enumerated() {
            func bears(_ names: String...) -> Bool { names.contains { has(entry.note, "articulations/" + $0) } }
            let spot = Spot(place: places[index], start: entry.start)
            if bears("staccato", "staccatissimo", "spiccato") { dots.insert(spot) }
            if bears("tenuto") { lines.insert(spot) }
            if bears("detached-legato") { between.insert(spot) }
            if bears("accent", "strong-accent") { accents.insert(spot) }
            if let grace = entry.note.first("grace"), entry.note.first("chord") == nil { small[[places[index].voice, entry.start, homes[index]], default: []].append(grace.attributes["steal-time-following"] != nil && grace.attributes["slash"] != "yes") }
            if has(entry.note, "arpeggiate") { rolled.insert(Key(key: places[index].staff, start: entry.start)) }
            if Self.tie(entry.note, "stop") { tied[Key(key: keys[index], start: entry.start), default: []].append(index) }
        }
        let signs = ornaments(keys, places.map { [$0.staff, $0.voice] })
        var notes = [Piece.Note?](repeating: nil, count: order.count)
        // By time: a tie may lead into a voice that is written before its own.
        for index in order.indices.sorted(by: { (order[$0].start, $0) < (order[$1].start, $1) }) where notes[index] == nil {
            let entry = order[index], start = entry.start, place = places[index]
            var end = start + entry.length
            func set(_ i: Int, _ start: Int, _ end: Int, _ touch: Piece.Touch) {
                notes[i] = Piece.Note(key: keys[i], start: start, end: end, staff: places[i].staff, voice: places[i].voice, touch: touch)
                if has(order[i].note, "fermata") { notes[i]!.marks.insert(.fermata) }
            }
            if entry.note.first("grace") != nil { set(index, start, start, .grace); continue }
            // Beside the piece: not judged either, but it has its time.
            if keys[index] > 0, entry.note.first("cue") != nil { set(index, start, end, .grace); continue }
            if keys[index] == 0 { set(index, start, end, .plain); continue }
            var chain: [Int] = [], at = index
            while Self.tie(order[at].note, "start") {
                let after = (tied[Key(key: keys[index], start: order[at].start + order[at].length)] ?? []).filter { notes[$0] == nil && !chain.contains($0) }
                // Two voices may be tied to one note: the other one holds it.
                guard let next = after.first(where: { places[$0].voice == place.voice }) ?? after.first else { break }
                chain.append(next)
                at = next
                end = order[at].start + order[at].length
            }
            for i in chain { set(i, start, start, .plain) }
            let slurred = slurs.contains { $0.voice == place.voice && $0.start <= start && start < $0.end && end <= $0.end }
            let last = slurs.contains { $0.voice == place.voice && start == $0.end && dots.contains(Spot(place: place, start: $0.start)) }
            let spot = Spot(place: place, start: start), dotted = dots.contains(spot), lined = lines.contains(spot)
            // The sign may stand at a note that is tied to this one.
            let sign = ([index] + chain).compactMap { signs[$0] }.first
            set(index, start, end, sign != nil ? .ornament : rolled.contains(Key(key: place.staff, start: start)) ? .rolled
                : dotted && (slurred || last || lined) || between.contains(spot) ? .portato : slurred ? .legato : dotted ? .staccato : lined ? .tenuto : .plain)
            if accents.contains(spot) || forced.contains(start) { notes[index]!.marks.insert(.accent) }
            // One small note by itself, to which the file gives its time; of two or more none is long.
            if small[[place.voice, start, homes[index]]] == [true] { notes[index]!.leans = Int((Double(entry.length) * Sheet.leaning(entry.note.all("dot").count)).rounded()) }
            notes[index]!.ties = chain.map { order[$0].start }
            if chain.contains(where: { notes[$0]!.marks.contains(.fermata) }) { notes[index]!.marks.insert(.fermata) }
            notes[index]!.ornament = sign
        }
        return notes.map { $0! }
    }

    /// The notes with an ornament. The sign of a chord stands at its first note and is for the highest one, as the app plays it; a tremolo is for all of them.
    /// Under the line of a long trill each note has one.
    private func ornaments(_ keys: [Int], _ places: [[Int]]) -> [Int: Piece.Ornament] {
        var signs: [Int: Set<String>] = [:], lines: [[Int]: [Int]] = [:]
        for index in order.indices where keys[index] > 0 && order[index].note.first("chord") == nil && order[index].note.first("grace") == nil {
            let chord = [index] + order.indices[(index + 1)...].prefix { order[$0].note.first("chord") != nil }, top = chord.max { keys[$0] < keys[$1] }!
            let here = chord.flatMap { order[$0].note.all("notations") }.flatMap { $0.all("ornaments") }
            var own = chord.map { order[$0].note }.filter { $0.all("notations").contains { $0.first("ornaments") != nil } }.reduce(into: Set<String>()) { $0.formUnion(Sheet.marks($1)) }
            // The second chord of a tremolo between two has no strokes of its own.
            if here.contains(where: { $0.first("tremolo") != nil }) { own.insert("tremolo-") }
            if own.contains("wavy-line-end"), let line = lines.removeValue(forKey: places[index]) { for note in line where signs[note] == nil { signs[note] = ["wavy-line"] } }
            lines[places[index]]?.append(top)
            if own.contains("wavy-line"), !own.contains("wavy-line-end") { lines[places[index]] = [] }
            guard !here.isEmpty else { continue }
            for note in own.contains(where: { $0.hasPrefix("tremolo-") }) ? chord : [top] { signs[note] = own }
        }
        return signs.reduce(into: [:]) { $0[$1.key] = ornament($1.key, keys[$1.key], $1.value) }
    }

    /// The key beside a note is the next one of the scale, with the sign that its letter has in the bar or in the key, or as a sign at the ornament says. The one below may
    /// also be a half step away, as a leading note is (Grove's Dictionary, "Mordent").
    private func ornament(_ index: Int, _ key: Int, _ marks: Set<String>) -> Piece.Ornament {
        func has(_ names: String...) -> Bool { !marks.isDisjoint(with: names) }
        let (step, alter, octave) = Music.pitch(order[index].note), at = order[index].start, bar = bars.lastIndex { $0.start <= at }!
        func near(_ way: Int) -> Set<Int> {
            let place = Music.letters.firstIndex(of: step)! + way, letter = Music.letters[(place + 7) % 7], high = octave + (place < 0 ? -1 : place / 7)
            let natural = Music.semitones[letter]! + 12 * (high - octave) - Music.semitones[step]! - alter
            if abs(way) == 1, let sign = marks.first(where: { $0.hasPrefix(way > 0 ? "above " : "below ") }).flatMap({ Music.marks[$0.components(separatedBy: " ")[1]] }) { return [key + natural + sign] }
            let same = order.filter { $0.start >= bars[bar].start && $0.start < bars[bar].start + bars[bar].length && $0.note.text("pitch/step") == letter }.map { (start: $0.start, pitch: Music.pitch($0.note)) }
            let fifth = Music.fifths.firstIndex(of: letter)!, signed = sharps[bar] > 0 ? (fifth < sharps[bar] ? 1 : 0) : (6 - fifth < -sharps[bar] ? -1 : 0)
            let written = same.last { $0.start <= at && $0.pitch.octave == high }?.pitch.alter ?? signed
            return Set(Piece.Ornament.steps([written, signed] + same.map(\.pitch.alter), natural: natural, way: way).map { key + $0 })
        }
        func below() -> Set<Int> { marks.contains { $0.hasPrefix("below ") } ? near(-1) : near(-1).union([key - 1]) }
        // The short trill is written like any other one in Bach's time.
        let trill = has("trill-mark", "wavy-line", "wavy-line-end", "inverted-mordent"), turn = has("turn", "delayed-turn"), other = has("inverted-turn", "delayed-inverted-turn"), mordent = has("mordent"), slide = has("schleifer")
        guard trill || turn || other || mordent || slide else { return marks.contains { $0.hasPrefix("tremolo-") } ? Piece.Ornament() : .any(key) }
        return Piece.Ornament(above: trill || turn || other ? near(1) : [], below: slide ? below().union(near(-2)) : below(),
                              order: mordent || slide || other && (trill || turn) ? .free : other ? .below : turn ? .above : .ending)
    }
}

/// Reads Verovio's drawing.
private struct Reader {
    let notes: [Piece.Note], starts: [Int], tied: [Bool]
    /// For each note the signs of its key: the step within the octave, and the sign.
    private let signatures: [[Int: Int]], rows: Int

    private var glyphs: [Piece.Glyph] = [], strokes: [Piece.Stroke] = [], shapes: [Piece.Shape] = []
    private var staves: [(y: Int, left: Int, right: Int, width: Int)] = [], columns: [Int: Int] = [:], seen: [Int] = [], bars: [Int] = []
    private var heads: [(note: Int, x: Int, y: Int)] = [], signs: [Int: Int] = [:], clefs: [(x: Int, y: Int, code: Int)] = []
    private var octaves: [(left: Int, right: Int, y: Int, code: Int)] = [], words: [Piece.Word] = []
    /// Octave lines by their times, and the height of the room between the staves that a hairpin kept for one of them.
    private var given: [[Int]] = [], rooms: [Int: Int] = [:]
    /// Around which point the signs are turned upright that are drawn now: the wave of a rolled chord.
    private var turned: (x: Int, y: Int)?

    private static let space = Engraver.space
    private static let alter = [0xE260: -1, 0xE261: 0, 0xE262: 1, 0xE263: 2, 0xE264: -2]
    /// The step (from C0) of the line that the clef names.
    private let left: Set<String>

    /// `sharps`: the key that holds for each note.
    init(notes: [Piece.Note], starts: [Int], tied: [Bool], sharps: [Int], rows: Int, showsTempo: Bool) {
        (self.notes, self.starts, self.tied, self.rows) = (notes, starts, tied, rows)
        left = Set(["sb", "pb", "mNum", "section", "scoreDef"] + (showsTempo ? [] : ["tempo"]))
        // C is 0: F C G D A E B is 3 0 4 1 5 2 6.
        let order = [3, 0, 4, 1, 5, 2, 6]
        let all = Dictionary(uniqueKeysWithValues: Set(sharps).map { own in (own, Dictionary(uniqueKeysWithValues: (own > 0 ? order.prefix(own) : order.suffix(-own)).map { ($0, own.signum()) })) })
        signatures = sharps.map { all[$0]! }
    }

    private static func numbers(_ text: String) -> [Int] {
        var out: [Int] = [], number = ""
        func whole(_ text: String) -> Int { Int(text) ?? Int(Double(text)!.rounded(.toNearestOrEven)) }
        for c in text.utf8 {
            switch c {
            case 48...57, 46: number.unicodeScalars.append(Unicode.Scalar(c))
            case 45:
                if number.contains(where: \.isNumber) { out.append(whole(number)) }
                number = "-"
            default:
                if number.contains(where: \.isNumber) { out.append(whole(number)) }
                number = ""
            }
        }
        if number.contains(where: \.isNumber) { out.append(whole(number)) }
        return out
    }

    private mutating func line(_ owner: Int, _ p: ArraySlice<Int>, _ width: Int) {
        let i = p.startIndex, (x1, y1, x2, y2) = (p[i], p[i + 1], p[i + 2], p[i + 3])
        if x1 == x2 || y1 == y2 { strokes.append(.init(note: owner, x1: x1, y1: y1, x2: x2, y2: y2, width: width)) }
        else {
            shapes.append(.init(note: owner, curved: false, points: [CGPoint(x: x1, y: y1 - width / 2), CGPoint(x: x2, y: y2 - width / 2),
                                                                    CGPoint(x: x2, y: y2 + width / 2), CGPoint(x: x1, y: y1 + width / 2)]))
        }
    }

    /// A dashed line as short ones.
    private static func dashes(_ p: ArraySlice<Int>, _ array: [Int]) -> [[Int]] {
        let i = p.startIndex, (x1, y1, x2, y2) = (Double(p[i]), Double(p[i + 1]), Double(p[i + 2]), Double(p[i + 3]))
        let on = Double(array[0]), off = Double(array.last!), length = max(abs(x2 - x1), abs(y2 - y1), 1)
        func round(_ x: Double) -> Int { Int(x.rounded(.toNearestOrEven)) }
        return stride(from: 0, to: length, by: on + off).map { at in
            let a = at / length, b = min(1, (at + on) / length)
            return [round(x1 + a * (x2 - x1)), round(y1 + a * (y2 - y1)), round(x1 + b * (x2 - x1)), round(y1 + b * (y2 - y1))]
        }
    }

    private mutating func walk(_ e: Node, _ above: Int, _ kind: String) throws {
        let classes = e.attributes["class"] ?? "", name = String(classes.prefix { $0 != " " }), before = strokes.count
        if name == "hairpin", let id = e.attributes["id"], id.hasPrefix("octave-"), let number = Int(id.dropFirst(7)) {
            let points = e.every("polyline").flatMap { Self.numbers($0.attributes["points"] ?? "") }, all = stride(from: 1, to: points.count, by: 2).map { points[$0] }
            if let top = all.min(), let bottom = all.max() { rooms[number] = (top + bottom) / 2 }
            return
        }
        if left.contains(name) || classes.contains("placeholder") { return }
        var owner = above
        if ["note", "rest", "mRest"].contains(name), let id = e.attributes["id"], id.first == "n", let index = Int(id.dropFirst()), notes.indices.contains(index) {
            owner = index
            seen.append(index)
        }
        // The stem and the dots of a chord belong to its highest note, as -2 less its number: they stay black.
        if name == "chord", let top = e.children.compactMap({ $0.attributes["id"].flatMap { $0.first == "n" ? Int($0.dropFirst()) : nil } }).filter(notes.indices.contains).max() { owner = -2 - top }
        let above_ = turned
        defer { turned = above_ }
        if let turn = e.attributes["transform"], turn.hasPrefix("rotate(-90") { let own = Self.numbers(String(turn.dropFirst(10))); if own.count == 2 { turned = (own[0], own[1]) } }
        func value(_ key: String) -> Int { Int((Double(e.attributes[key] ?? "") ?? 0).rounded(.toNearestOrEven)) }
        let width = Int(Double(e.attributes["stroke-width"] ?? "") ?? 0)
        switch e.name {
        case "use":
            // For "spiccato", "used for a stroke articulation, as opposed to a dot or a wedge" (MusicXML), Verovio takes the wedge of staccatissimo (artic.cpp, E4A6 above and E4A7 below).
            let drawn = Int(e.attributes["xlink:href"]!.dropFirst().prefix(4), radix: 16)!, code = [0xE4A6: 0xE4AA, 0xE4A7: 0xE4AB][drawn] ?? drawn, transform = e.attributes["transform"]!
            let parts = transform.components(separatedBy: "scale("), at = Self.numbers(parts[0])
            let scale = parts[1].dropLast().components(separatedBy: ", ")
            guard scale[0] == scale[1], let size = ["0.72": 0, "0.54": 0x2000, "0.36": 0x4000][scale[0]] else { throw Music.Unfit("sign of size \(scale) in \(kind)") }
            if let turned { glyphs.append(.init(note: owner, code: Piece.Glyph.upright + code + size, x: turned.x + at[1] - turned.y, y: turned.y - at[0] + turned.x)) } else { glyphs.append(.init(note: owner, code: code + size, x: at[0], y: at[1])) }
            if kind == "notehead" { heads.append((owner, at[0], at[1])) }
            else if kind == "accid", owner >= 0, let alter = Self.alter[code] { signs[owner] = alter }
            else if kind == "clef" || (0xE050...0xE07F).contains(code) { clefs.append((at[0], at[1], code)) }
            else if kind == "octave" { octaves.append((at[0], at[0], at[1], code)) }
            if owner >= 0, kind == "notehead" || name == "rest" || kind == "rest", notes[owner].touch != .grace || notes[owner].end > notes[owner].start {
                columns[starts[owner]] = min(columns[starts[owner]] ?? at[0], at[0])
            }
        case "path":
            let d = e.attributes["d"]!, points = Self.numbers(d)
            if d.contains(where: { $0 == "C" || $0 == "c" }) {
                shapes.append(.init(note: owner, curved: true, points: stride(from: 0, to: points.count, by: 2).map { CGPoint(x: points[$0], y: points[$0 + 1]) }))
            } else if points.count != 4 { throw Music.Unfit("path of \(points.count) numbers") }
            else if kind == "staff" { staves.append((points[1], points[0], points[2], width)) }
            else if let array = e.attributes["stroke-dasharray"] { for part in Self.dashes(points[...], Self.numbers(array)) { line(owner, part[...], width) } }
            else { line(owner, points[...], width) }
        case "polyline":
            let points = Self.numbers(e.attributes["points"]!)
            for i in stride(from: 0, to: points.count - 2, by: 2) {
                if let array = e.attributes["stroke-dasharray"] { for part in Self.dashes(points[i..<i + 4], Self.numbers(array)) { line(owner, part[...], width) } }
                else { line(owner, points[i..<i + 4], width) }
            }
        case "polygon":
            let points = Self.numbers(e.attributes["points"]!)
            shapes.append(.init(note: owner, curved: false, points: stride(from: 0, to: points.count, by: 2).map { CGPoint(x: points[$0], y: points[$0 + 1]) }))
        case "rect":
            let (x, y, w, h) = (value("x"), value("y"), value("width"), value("height"))
            // The frame of a letter or a number.
            if e.attributes["fill-opacity"] == "0" {
                for (x1, y1, x2, y2) in [(x, y, x + w, y), (x, y + h, x + w, y + h), (x, y, x, y + h), (x + w, y, x + w, y + h)] { strokes.append(.init(note: owner, x1: x1, y1: y1, x2: x2, y2: y2, width: width)) }
                break
            }
            strokes.append(.init(note: owner, x1: x + w / 2, y1: y, x2: x + w / 2, y2: y + h, width: w))
        case "ellipse":
            let r = value("rx")
            // A dotted bar line: its points stand for the line, whose place is that of a bar line.
            if kind == "barLine" { strokes.append(.init(note: owner, x1: value("cx"), y1: value("cy") - r, x2: value("cx"), y2: value("cy") + r, width: 2 * r)); break }
            if name != "dots" && kind != "dots" { throw Music.Unfit("ellipse in \(kind)") }
            glyphs.append(.init(note: owner, code: 0xE1E7 + (r < 30 ? 0x2000 : 0), x: value("cx") - r, y: value("cy")))      // an augmentation dot
        case "text":
            var parts: [Piece.Word.Part] = []
            func read(_ node: Node, _ size: Double, _ isMusic: Bool, _ isBold: Bool, _ isItalic: Bool) {
                let own = node.attributes, size = own["font-size"].flatMap { Double($0.dropLast(2)) } ?? size, isMusic = own["font-family"].map { $0 == "Bravura" } ?? isMusic
                let isBold = own["font-weight"].map { $0 == "bold" } ?? isBold, isItalic = own["font-style"].map { $0 == "italic" } ?? isItalic
                if node.children.isEmpty { if !node.text.isEmpty, size > 0 { parts.append(.init(text: node.text, size: size, isMusic: isMusic, isBold: isBold, isItalic: isItalic)) } } else { node.children.forEach { read($0, size, isMusic, isBold, isItalic) } }
            }
            read(e, 0, false, false, false)
            if !parts.isEmpty { words.append(.init(x: value("x"), y: value("y"), anchor: ["middle": 0.5, "end": 1][e.attributes["text-anchor"] ?? ""] ?? 0, parts: parts)) }
            return
        case "tspan": throw Music.Unfit("text in \(kind)")
        default: break
        }
        for child in e.children { try walk(child, owner, name.isEmpty ? kind : name) }
        if name == "octave", let last = octaves.indices.last { octaves[last].right = max(octaves[last].right, strokes[before...].map { max($0.x1, $0.x2) }.max() ?? 0) }
        if name == "barLine" { bars.append(strokes[before...].map(\.x1).min() ?? 1_000_000) }
    }

    mutating func read(_ svg: Node, total: Int, octaveLines: [[Int]], margin: Int, checks: Bool = true, continues: Bool = false) throws -> Piece.Line {
        guard let definition = svg.first("svg"), let box = definition.attributes["viewBox"] else { throw Music.Unfit("no drawing") }
        let systems = svg.every("g").filter { ($0.attributes["class"] ?? "").prefix { $0 != " " } == "system" }
        if systems.count != 1 { throw Engraver.Wide() }
        for child in systems[0].children { try walk(child, -1, "") }
        let space = Self.space, all = Set(staves.map(\.y)).sorted()
        guard all.count == 5 * rows, (0..<all.count - 1).allSatisfy({ $0 % 5 == 4 || all[$0 + 1] - all[$0] == space }) else { throw Music.Unfit("staves \(all)") }
        for row in all {
            let mine = staves.filter { $0.y == row }
            strokes.append(.init(note: -1, x1: mine.map(\.left).min()!, y1: row, x2: mine.map(\.right).max()!, y2: row, width: mine[0].width))
        }
        guard Set(seen).count == notes.count, seen.count == notes.count else { throw Music.Unfit(Set(seen).count < notes.count ? "note not drawn" : "note drawn twice") }
        var height = Self.numbers(box)[3] - 2 * margin, tops = (0..<rows).map { all[5 * $0] }
        given = octaveLines
        for (number, octaveLine) in octaveLines.enumerated() { try draw(octaveLine, rooms[number], &height, &tops) }
        if checks { try readBack(tops) }
        let right = staves.map(\.right).max()!
        // Words that would go on beyond the line end with it.
        for index in words.indices where words[index].anchor == 0 { words[index].x = max(0, min(words[index].x, right + margin - Int(words[index].parts.reduce(0) { $0 + 0.5 * $1.size * Double($1.text.count) }))) }
        // A rest for the whole first bar stands in its middle: the bar begins as far to its left as it ends to its right.
        if columns[0] == nil, let rest = glyphs.first(where: { $0.note >= 0 && notes[$0.note].key == 0 && notes[$0.note].start == 0 }), let end = bars.filter({ $0 > rest.x }).min() {
            columns[0] = max(staves.map(\.left).min()!, 2 * rest.x + space - end)
        }
        // A note of a second voice may stand a little to the left of the one before it in time: the bar does not go back.
        var kept: [Piece.Column] = [], back = 0
        for (tick, x) in columns.sorted(by: { $0.key < $1.key }) {
            if x > kept.last?.x ?? .min { kept.append(.init(tick: tick, x: x)) } else if kept.last!.x - x > space {
                back += 1
                // It is the one before that stands too far to the right, such as a rest of another voice: that one is left out.
                if kept.count > 1, x > kept[kept.count - 2].x { kept[kept.count - 1] = .init(tick: tick, x: x) }
            }
        }
        if kept.first?.tick != 0 { if checks, !continues { throw Music.Unfit("nothing at the beginning") } else { kept.insert(.init(tick: 0, x: min(staves.map(\.left).min()! + 2 * space, (kept.first?.x ?? .max) - 1)), at: 0) } }
        if checks, back > 1 { throw Music.Unfit("times out of order") }
        return Piece.Line(start: 0, end: total, height: height, staves: tops, columns: kept + [.init(tick: total, x: right)], glyphs: glyphs, strokes: strokes, shapes: shapes, words: words)
    }

    /// An octave line: from its first note to its last, clear of everything there. `room`: its height between the staves.
    private mutating func draw(_ octaveLine: [Int], _ room: Int?, _ height: inout Int, _ tops: inout [Int]) throws {
        let space = Self.space, (start, stop, staff, up) = (octaveLine[0], octaveLine[1], octaveLine[2], octaveLine[3])
        let under = heads.filter { start <= starts[$0.note] && starts[$0.note] < stop && notes[$0.note].staff == staff }.map(\.x)
        if under.isEmpty { return }
        if abs(up) > 3 { throw Music.Unfit("octave line") }
        let a = under.min()! - space / 2, b = under.max()! + space * 3 / 2, one = up.signum()
        if (up > 0) != (staff == 0) {
            // Over a note alone the hairpin has no width, and keeps no room: then as near to the notes as it can.
            let own = heads.filter { start <= starts[$0.note] && starts[$0.note] < stop && notes[$0.note].staff == staff }.map(\.y), room = room ?? (up > 0 ? min(own.min()!, tops[1]) - 3 * space / 2 : max(own.max()!, tops[0] + 4 * space) + 3 * space / 2)
            // There the sign says in full which way it goes.
            glyphs.append(.init(note: -1, code: [1: 0xE511, 2: 0xE515, 3: 0xE518, -1: 0xE51C, -2: 0xE51D, -3: 0xE51E][up]!, x: a, y: room + space * 3 / 5))
            let from = a + space * (abs(up) == 1 ? 3 : 4)
            if from < b { for part in Self.dashes([from, room, b, room], [90, 90]) { strokes.append(.init(note: -1, x1: part[0], y1: part[1], x2: part[2], y2: part[3], width: 20)) } }
            strokes.append(.init(note: -1, x1: max(from, b), y1: room, x2: max(from, b), y2: room + one * space, width: 20))
            return
        }
        var near = [up > 0 ? tops[0] : tops[1] + 4 * space]
        near += glyphs.filter { a - space < $0.x && $0.x < b }.map { $0.y - one * space }
        near += strokes.filter { $0.x1 < b && $0.x2 > a && $0.x2 - $0.x1 < 20 * space }.flatMap { [$0.y1, $0.y2] }
        near += shapes.filter { $0.points.map(\.x).min()! < CGFloat(b) && $0.points.map(\.x).max()! > CGFloat(a) }.flatMap { $0.points.map { Int($0.y) } }
        var y = up > 0 ? near.min()! - space : near.max()! + 2 * space
        if up > 0, y < 2 * space {       // room above
            let down = 2 * space - y
            y += down
            height += down
            tops = tops.map { $0 + down }
            glyphs = glyphs.map { .init(note: $0.note, code: $0.code, x: $0.x, y: $0.y + down) }
            strokes = strokes.map { .init(note: $0.note, x1: $0.x1, y1: $0.y1 + down, x2: $0.x2, y2: $0.y2 + down, width: $0.width) }
            shapes = shapes.map { .init(note: $0.note, curved: $0.curved, points: $0.points.map { CGPoint(x: $0.x, y: $0.y + CGFloat(down)) }) }
            heads = heads.map { ($0.note, $0.x, $0.y + down) }
            clefs = clefs.map { ($0.x, $0.y + down, $0.code) }
            octaves = octaves.map { ($0.left, $0.right, $0.y + down, $0.code) }
            words = words.map { $0.moved(down) }
            rooms = rooms.mapValues { $0 + down }
        }
        height = max(height, y + space)
        let code = [0xE510, 0xE514, 0xE517][abs(up) - 1], level = y - (up > 0 ? space * 5 / 4 : 0)
        glyphs.append(.init(note: -1, code: code, x: a, y: y))
        for part in Self.dashes([a + space * (abs(up) == 1 ? 2 : 3), level, b, level], [90, 90]) {
            strokes.append(.init(note: -1, x1: part[0], y1: part[1], x2: part[2], y2: part[3], width: 20))
        }
        strokes.append(.init(note: -1, x1: b, y1: level, x2: b, y2: level + one * space, width: 20))
    }

    private func readBack(_ tops: [Int]) throws {
        struct Place: Hashable { let staff: Int, step: Int, bar: Int }
        // Under a single staff there is no other one that an octave line could belong to.
        let space = Self.space, middle = tops.count > 1 ? (tops[0] + 4 * space + tops[1]) / 2 : .max
        let table = Dictionary(grouping: clefs) { clef in tops.indices.min { abs(clef.y - tops[$0] - 2 * space) < abs(clef.y - tops[$1] - 2 * space) }! }.mapValues { $0.sorted { $0.x < $1.x } }
        struct Moment: Hashable { let staff: Int, step: Int, start: Int, key: Int }
        // The sign of one of two equal notes that stand side by side holds for both.
        var together: [Moment: Int] = [:]
        for head in heads { if let sign = signs[head.note] { together[Moment(staff: notes[head.note].staff, step: head.y, start: notes[head.note].start, key: notes[head.note].key)] = sign } }
        var raised: [Place: Int] = [:]
        for (_, head) in heads.enumerated().sorted(by: { ($0.element.x, $0.offset) < ($1.element.x, $1.offset) }) {
            let note = notes[head.note]
            guard let clef = table[note.staff]?.last(where: { $0.x < head.x }), let named = Piece.clefSteps[clef.code] else { throw Music.Unfit("clef") }
            if (clef.y - head.y) % (space / 2) != 0 { throw Music.Unfit("note between the lines") }
            let step = named + (clef.y - head.y) / (space / 2)
            guard step >= 0 else { throw Music.Unfit("below the piano") }
            let place = Place(staff: note.staff, step: step, bar: bars.filter { $0 < head.x }.count)
            if let sign = signs[head.note] ?? together[Moment(staff: note.staff, step: head.y, start: note.start, key: note.key)] { raised[place] = sign }
            let usual = signatures[head.note][step % 7] ?? 0, alter = raised[place] ?? usual, natural = 12 * (step / 7 + 1) + [0, 2, 4, 5, 7, 9, 11][step % 7]
            var shift = 12 * (given.first { $0[2] == note.staff && $0[0] <= starts[head.note] && starts[head.note] < $0[1] }?[3] ?? 0)
            for line in octaves where line.left <= head.x && head.x < line.right && (note.staff == 0 ? line.y < middle : line.y > tops[0] + 4 * space) {
                shift = (line.code < 0xE514 ? 12 : 24) * (line.y < tops[note.staff] + 2 * space ? 1 : -1)
            }
            let read = natural + alter + shift
            if read != note.key, natural + shift + usual != note.key, !tied[head.note] {
                throw Music.Unfit("read back: " + ((read - note.key) % 12 == 0 ? "octave" : abs(read - note.key) < 3 ? "sign" : "pitch"))
            }
        }
    }
}
