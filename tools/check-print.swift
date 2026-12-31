// Checks the printed pages: every file whole, the words, the pages and their turns, the booklet, the file kept with a piece.
//   tools/session/build.sh OUT tools/check-print.swift
//   check-print RESOURCES FOLDER [FILE...]     RESOURCES: the app's fonts and data/; FOLDER: empty.
// Without files the checks of the program; with files a line for each, with what is not on its pages, then the sums.
import CoreGraphics
import Foundation

var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}

/// What the file has, counted without the app's own reading of it.
struct Counted {
    var bars = 0, notes = 0, fingers = 0, words = 0, dynamics = 0, hairpins = 0, slurs = 0, pedals = 0, octaves = 0, repeats = 0, endings = 0, tempos = 0, trills = 0, fermatas = 0
    var texts: [String] = []
}

func plain(_ text: String) -> String { String(text.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }).lowercased() }

/// Of a variant only the first reading counts, as Verovio prints it.
func shown(_ node: Node) -> [Node] {
    let own = ["app", "choice"].contains(node.name) ? [node.children.first { $0.name == "lem" } ?? node.children.first].compactMap { $0 } : node.children
    return [node] + own.flatMap(shown)
}

func countMEI(_ root: Node) -> Counted {
    var out = Counted()
    for node in root.every("music").flatMap(shown) {
        switch node.name {
        case "measure": out.bars += 1
        case "note": if node.attributes["visible"] != "false" { out.notes += 1 }
        case "fing": out.fingers += 1
        case "dynam": out.dynamics += 1
        case "hairpin": out.hairpins += 1
        case "slur": out.slurs += 1
        case "pedal": out.pedals += 1
        case "octave": out.octaves += 1
        case "trill", "mordent", "turn": out.trills += 1
        case "dir", "tempo": let text = plain(shown(node).map(\.text).joined()); if !text.isEmpty { out.words += 1; out.texts.append(text) }
        case "fermata": out.fermatas += 1
        default: break
        }
    }
    return out
}

func count(_ root: Node) -> Counted {
    if root.name == "mei" { return countMEI(root) }
    var out = Counted()
    out.bars = root.all("part").map { $0.all("measure").count }.max() ?? 0
    for note in root.every("note") where note.attributes["print-object"] != "no" {
        if note.first("pitch") != nil || note.first("unpitched") != nil { out.notes += 1 }
        for notations in note.all("notations") where notations.attributes["print-object"] != "no" {
            // Several at one note are one finger after the other.
            out.fingers += notations.all("technical/fingering").contains { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ? 1 : 0
            out.slurs += notations.all("slur").filter { $0.attributes["type"] == "start" }.count
            out.trills += notations.all("ornaments").flatMap(\.children).filter { ["trill-mark", "mordent", "inverted-mordent", "turn", "inverted-turn"].contains($0.name) }.count
            out.fermatas += notations.all("fermata").count
        }
    }
    for kind in root.every("direction-type").flatMap(\.children) {
        switch kind.name {
        case "words" where ["pppp", "ppp", "pp", "p", "mp", "mf", "f", "ff", "fff", "ffff", "fp", "sf", "sfz", "sff", "sffz", "sfp", "sfpp", "rf", "rfz", "fz"].contains(kind.text.trimmingCharacters(in: .whitespacesAndNewlines)): out.dynamics += 1
        case "words", "rehearsal": if !plain(kind.text).isEmpty { out.words += 1; out.texts.append(plain(kind.text)) }
        case "dynamics": out.dynamics += 1
        case "wedge": if ["crescendo", "diminuendo"].contains(kind.attributes["type"]) { out.hairpins += 1 }
        case "pedal": if ["start", "stop", "change"].contains(kind.attributes["type"]) { out.pedals += 1 }
        case "octave-shift": if ["up", "down"].contains(kind.attributes["type"]) { out.octaves += 1 }
        case "metronome": if kind.attributes["print-object"] != "no" { out.tempos += 1 }
        default: break
        }
    }
    let first = root.all("part").first
    out.repeats = first?.every("repeat").count ?? 0
    out.endings = first?.every("ending").filter { $0.attributes["type"] == "start" }.count ?? 0
    return out
}

/// What stands on the pages.
func drawn(_ score: PrintedScore) -> [String: Int] {
    var ids: [String: Set<String>] = [:]
    for line in score.pages.flatMap({ $0 }) { for group in score.lines[line.line].groups where !group.id.isEmpty { ids[group.kind, default: []].insert(group.id) } }
    return ids.mapValues(\.count)
}

var sums: [String: (file: Int, page: Int)] = [:], times: [Double] = [], pageCount = 0, turns = 0, resting = 0, whole = 0, files = 0, touching = 0, wordCount = 0
func measure(_ file: URL, paper: PrintedScore.Paper = .a4) {
    files += 1
    let name = file.deletingPathExtension().lastPathComponent
    do {
        let data = try Data(contentsOf: file), root = Node.read(try Zip.score(data))
        guard let root else { return check(false, "\(name) is no score") }
        let own = count(root), start = Date()
        let score = try PrintedScore(data, title: "", composer: "", paper: paper), pdf = try score.pdf()
        times.append(Date().timeIntervalSince(start))
        let ids = drawn(score), placed = score.pages.flatMap { $0 }.map(\.line), bars = placed.reduce(0) { $0 + score.lines[$1].bars.count }
        let texts = plain(score.pages.flatMap { $0 }.flatMap { score.lines[$0.line].groups }.map(\.words).joined())
        var lost: [String] = []
        func compare(_ what: String, _ inFile: Int, _ onPage: Int) {
            let old = sums[what] ?? (0, 0)
            sums[what] = (old.file + inFile, old.page + min(inFile, onPage))
            if onPage < inFile { lost.append("\(what) \(onPage) of \(inFile)") }
        }
        compare("bars", own.bars, bars)
        compare("notes", own.notes, ids["note"] ?? 0)
        compare("fingerings", own.fingers, ids["fing"] ?? 0)
        let missing = own.texts.filter { !texts.contains($0) }
        compare("words", own.words, own.words - missing.count)
        compare("dynamics", own.dynamics, ids["dynam"] ?? 0)
        compare("hairpins", own.hairpins, ids["hairpin"] ?? 0)
        compare("slurs", own.slurs, ids["slur"] ?? 0)
        compare("pedal", own.pedals, ids["pedal"] ?? 0)
        compare("octave lines", own.octaves, ids["octave"] ?? 0)
        compare("endings", own.endings, ids["ending"] ?? 0)
        compare("ornaments", own.trills, (ids["trill"] ?? 0) + (ids["mordent"] ?? 0) + (ids["turn"] ?? 0))
        compare("fermatas", own.fermatas, ids["fermata"] ?? 0)
        if placed != Array(score.lines.indices) { lost.append("lines \(placed.count) of \(score.lines.count)") }
        let doc = CGPDFDocument(CGDataProvider(data: pdf as CFData)!)
        if doc?.numberOfPages != score.sides.count { lost.append("PDF pages") }
        pageCount += score.pages.count
        for page in score.pages.indices.dropLast() where page % 2 == 0 { turns += 1; if score.rests[page] >= 1 { resting += 1 } }
        let low = score.pages.flatMap { $0 }.map { $0.y + score.lines[$0.line].bottom }.max() ?? 0
        if low > paper.page.height - 9 { lost.append("off the page \(Int(low))") }
        let wide = score.lines.map(\.right).max() ?? 0
        if wide > paper.page.width - 2 * PrintedScore.side + 8 { lost.append("beside the page \(Int(wide))") }
        if lost.isEmpty { whole += 1 }
        for line in score.lines { touching += line.touching.count; wordCount += line.groups.filter { ["dir", "dynam", "tempo", "reh"].contains($0.kind) && !$0.words.isEmpty }.count }
        print(lost.isEmpty ? "ok  " : "LOST", name, "\(own.bars) bars, \(score.pages.count) pages, \(Int(times.last! * 1000)) ms", lost.joined(separator: "; "), missing.isEmpty ? "" : "\(missing.prefix(4))")
    } catch { print("FAIL", name, error); failed += 1 }
}

/// A small piece with all that is easily lost: two pedals and a hairpin in one direction, words at a hairpin, an ending that nothing ends, a repeated bar, a fingering, a chord label.
func small(_ bars: Int) -> String {
    func note(_ step: String, _ octave: Int, _ more: String = "", _ staff: Int = 1) -> String { "<note><pitch><step>\(step)</step><octave>\(octave)</octave></pitch><duration>4</duration><voice>\(staff == 1 ? 1 : 5)</voice><type>whole</type><staff>\(staff)</staff>\(more)</note>" }
    let words = "<direction placement=\"below\"><direction-type><words font-size=\"30\">poco a poco</words></direction-type><direction-type><wedge type=\"crescendo\"/></direction-type><direction-type><pedal type=\"start\"/></direction-type><staff>1</staff></direction>"
    let ends = "<direction><direction-type><wedge type=\"stop\"/></direction-type><direction-type><pedal type=\"stop\"/></direction-type><staff>1</staff></direction>"
    let begin = "<attributes><divisions>1</divisions><key><fifths>0</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time><staves>2</staves><clef number=\"1\"><sign>G</sign><line>2</line></clef><clef number=\"2\"><sign>F</sign><line>4</line></clef></attributes>"
    let again = "<attributes><measure-style><measure-repeat type=\"start\">1</measure-repeat></measure-style></attributes>", ending = "<barline location=\"left\"><ending number=\"1\" type=\"start\"/></barline>"
    let label = "<harmony><numeral><numeral-root>1</numeral-root></numeral><kind>major</kind></harmony>", held = "<notations><technical><fingering>3</fingering></technical></notations><notations><fermata/></notations>"
    // A slur from a rest to a note, and one from a note to a rest.
    let slurred = "<note><rest/><duration>2</duration><voice>1</voice><type>half</type><staff>1</staff><notations><slur type=\"start\" number=\"1\"/></notations></note><note><pitch><step>G</step><octave>4</octave></pitch><duration>1</duration><voice>1</voice><type>quarter</type><staff>1</staff></note><note><pitch><step>A</step><octave>4</octave></pitch><duration>1</duration><voice>1</voice><type>quarter</type><staff>1</staff><notations><slur type=\"stop\" number=\"1\"/></notations></note>"
    let rest = "<note><rest measure=\"yes\"/><duration>4</duration><voice>5</voice><staff>2</staff></note>", back = "<backup><duration>4</duration></backup>"
    let all = (0..<bars).map { bar -> String in
        var parts = ["<measure number=\"\(bar + 1)\">"]
        if bar == 0 { parts += [begin, words] }
        if bar == 1 { parts.append(again) }
        if bar == 2 { parts.append(ending) }
        parts += [label, bar == 3 ? slurred : note("E", 5, bar == 0 ? held : "")]
        if bar == 0 { parts.append(ends) }
        return (parts + [back, bar % 9 == 4 ? rest : note("C", 3, "", 2), "</measure>"]).joined()
    }
    return "<score-partwise version=\"4.0\"><work><work-title>Small</work-title></work><part-list><score-part id=\"P1\"><part-name>Piano</part-name></score-part></part-list><part id=\"P1\">" + all.joined() + "</part></score-partwise>"
}

@MainActor func own(_ folder: URL) throws {
    let names = PrintedScore.names("Prelude in E minor, Op. 28 No. 4")
    check(names.name == "Prelude in E minor" && names.number == "Op. 28 No. 4" && names.below.isEmpty, "the number stands apart from the name")
    check(PrintedScore.names("Op. 70 No. 1, 50 Pieces for Beginners").name == "50 Pieces for Beginners" && PrintedScore.names("Op. 1").name == "Op. 1", "a number before the name, or alone")

    let file = Data(small(40).utf8), score = try PrintedScore(file, title: "", composer: ""), ids = drawn(score), words = score.lines.flatMap(\.groups).map(\.words)
    check(score.title == "Small" && score.lines.reduce(0) { $0 + $1.bars.count } == 40 && score.missing.isEmpty, "40 bars, no note missing")
    check(ids["pedal"] == 2 && ids["hairpin"] == 1 && ids["fing"] == 1 && ids["fermata"] == 1 && ids["ending"] == 1 && ids["slur"] == 1 && words.contains("poco a poco"), "pedal, hairpin, fingering, fermata, ending and words: \(ids.filter { ["pedal", "hairpin", "fing", "fermata", "ending"].contains($0.key) })")
    check(score.lines.flatMap(\.touching).isEmpty, "no words touch anything")

    let long = String(repeating: "poco a poco ", count: 12), wordy = try PrintedScore(Data(small(12).replacingOccurrences(of: ">poco a poco<", with: ">\(long) rit. _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _<").utf8), title: "", composer: "")
    check(plain(wordy.lines.flatMap(\.groups).map(\.words).joined()).contains(plain(long) + "rit") && wordy.lines.allSatisfy { $0.right < 190 }, "long words stay on the page")

    for size in [PrintedScore.sizes.lowerBound, PrintedScore.sizes.upperBound] {
        for paper in PrintedScore.Paper.allCases {
            let own = try PrintedScore(file, title: "T", composer: "C", paper: paper, size: size), pages = own.pages.flatMap { $0 }
            check(pages.map(\.line) == Array(own.lines.indices) && pages.allSatisfy { $0.y + own.lines[$0.line].bottom <= paper.page.height - 9 && $0.y + own.lines[$0.line].top >= 0 } && own.lines.allSatisfy { $0.right <= paper.page.width - PrintedScore.side - 5 }, "\(paper.rawValue), staff \(size) mm: \(own.pages.count) pages, all on the paper")
        }
    }
    for bars in [1, 12, 40, 90, 150, 260] {
        let own = try PrintedScore(Data(small(bars).utf8), title: "T", composer: "C", paper: .booklet), sides = own.sides
        check(sides.flatMap { $0 }.compactMap { $0 }.sorted() == Array(own.pages.indices) && sides.allSatisfy { $0.count == 2 } && (sides.count == 1 || sides.count % 2 == 0), "booklet of \(own.pages.count) pages: \(sides.map { $0.map { $0.map { "\($0 + 1)" } ?? "-" }.joined(separator: " ") })")
    }

    let marked = small(3).replacingOccurrences(of: "<direction-type><words font-size=\"30\">poco a poco</words></direction-type>", with: "<direction-type><words>Lento (</words></direction-type><direction-type><metronome><beat-unit>quarter</beat-unit><per-minute>50</per-minute></metronome></direction-type><direction-type><words>)</words></direction-type>")
    let tempo = try PrintedScore(Data(marked.utf8), title: "", composer: "").lines.flatMap(\.groups).first { $0.kind == "tempo" }?.words ?? ""
    check(tempo.hasPrefix("Lento") && tempo.hasSuffix(")") && tempo.contains("50"), "the brackets stay around the metronome mark: \(tempo)")

    // The user's own fingerings: one more, another one, one taken away.
    let places = try Printable(file).notes.map(\.place)
    let more = try PrintedScore(file, title: "", composer: "", fingers: [places[2]: "5", places[4]: "1"]), other = try PrintedScore(file, title: "", composer: "", fingers: [places[0]: "2"]), none = try PrintedScore(file, title: "", composer: "", fingers: [places[0]: ""])
    func fingers(_ score: PrintedScore) -> [String] { score.lines.flatMap(\.groups).filter { $0.kind == "fing" }.map(\.words) }
    check(fingers(more) == ["3", "5", "1"] && fingers(other) == ["2"] && fingers(none).isEmpty, "own fingerings \(fingers(more)) \(fingers(other)) \(fingers(none))")
    let head = more.pages[0].first!, box = more.box(of: places[2], on: 0)!
    check(more.note(at: CGPoint(x: box.midX + 1, y: box.midY), on: 0)?.place == places[2] && more.note(at: CGPoint(x: 2, y: head.y - 10), on: 0) == nil, "a tap finds its note")

    // A piece keeps its file, takes over changes, and leaves nothing behind.
    let pieces = Pieces(folder)
    var piece = Work(id: "a", sheet: try Sheet(file: file), source: .file)
    pieces.save(piece)
    check(pieces.original("a").map { String(decoding: $0, as: UTF8.self).contains("score-partwise") } ?? false, "without a file the sheet is written out")
    pieces.keep(file, "musicxml", of: "a")
    check(pieces.original("a") == file, "the file comes back as it was")
    piece.sheet.bars[5].voices[0].events[0].pitches[0].step += 1
    pieces.save(piece)
    let changed = try PrintedScore(pieces.original("a")!, title: "", composer: ""), text = String(decoding: pieces.original("a")!, as: UTF8.self)
    check(text.contains("<step>F</step>") && drawn(changed)["fing"] == 1 && drawn(changed)["ending"] == 1 && changed.lines.flatMap(\.groups).contains { $0.words == "poco a poco" } && changed.lines.reduce(0) { $0 + $1.bars.count } == 40, "a changed note is printed, with the words, fingerings and endings of the file")
    piece.sheet.bars.remove(at: 1)
    pieces.save(piece)
    let shorter = try PrintedScore(pieces.original("a")!, title: "", composer: "")
    check(drawn(shorter)["fing"] == 1 && shorter.lines.reduce(0) { $0 + $1.bars.count } == 39, "so is a bar taken out")
    pieces.keep(Data("{}".utf8), "fingers", of: "a")
    pieces.delete("a")
    pieces.flush()
    check(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty, "nothing is left of a deleted piece")
    for bad in ["", "no score", "<score-partwise/>", "!!!COM: Bach\n**kern\n4c\n*-\n"] { check((try? PrintedScore(Data(bad.utf8), title: "", composer: "")) == nil, "refused: \(bad.prefix(12))") }
}

let arguments = CommandLine.arguments
PrintFonts.folder = CommandLine.file(1)
if !FileManager.default.fileExists(atPath: PrintFonts.file(.regular).path) { stop("the app's fonts are not in \(arguments[1])") }
if arguments.count == 3 {
    MainActor.assumeIsolated { do { try own(URL(fileURLWithPath: arguments[2])) } catch { check(false, "\(error)") } }
    print(failed == 0 ? "all right" : "\(failed) wrong")
    exit(failed == 0 ? 0 : 1)
}
for file in arguments.dropFirst(3) { autoreleasepool { measure(URL(fileURLWithPath: file)) } }
if files > 0 {
    times.sort()
    print("SUM \(files) files, \(whole) without a loss, \(pageCount) pages; median \(Int(times[times.count / 2] * 1000)) ms, 90 % \(Int(times[times.count * 9 / 10] * 1000)) ms, longest \(Int(times.last! * 1000)) ms; turns with a rest of a quarter or more: \(resting) of \(turns); words and dynamics that touch something: \(touching) of \(wordCount)")
    for (what, own) in sums.sorted(by: { $0.key < $1.key }) { print("SUM \(what): \(own.page) of \(own.file)") }
}
