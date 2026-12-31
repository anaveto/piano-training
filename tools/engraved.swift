// The notes of a PDF that a program for notes made (EngravedPage.swift), on this Mac: what it doubts, all bars, or files of it. No music is in here:
// the PDF is the user's own.
//   tools/session/build.sh OUT tools/engraved.swift
//   engraved doubts PDF FROM-TO [all]      bars that do not fill their metre and signs that found no place; all: every bar
//   engraved json PDF FROM-TO OUT.json     systems, bars, notes and words
//   engraved pieces PDF FROM-TO            what the app offers of these pages: each piece with its bars, notes and key
//   engraved same PDF FILE.musicxml [all]  against the file it was made from: bars and notes that are right; all: every bar that is not
//   engraved write PDF JOBS.json FOLDER    {"name", "title", "composer", "parts": [[page, system, first bar, last bar]], "minor", "sharps", "tempo", "parted", "joined"}
//                                          each as MusicXML, read back and compared; parted: two voices on each staff; joined: a bar
//                                          that the end of a line splits is one bar
import CoreGraphics
import Foundation
let args = [""] + CommandLine.arguments.dropFirst(2)
guard CommandLine.arguments.count > 1 else { stop("see the head of tools/engraved.swift") }
func stop(_ why: String) -> Never { FileHandle.standardError.write(Data("engraved: \(why)\n".utf8)); exit(2) }
func given(_ path: String) -> Data { do { return try Data(contentsOf: URL(fileURLWithPath: path)) } catch { stop("\(path) cannot be read: \(error.localizedDescription)") } }
/// The folder is made, too.
func keep(_ data: Data, _ path: String) {
    let place = URL(fileURLWithPath: path)
    do {
        try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: place)
    } catch { stop("\(path) cannot be written: \(error.localizedDescription)") }
}
guard let parts = ["doubts": 2, "json": 3, "pieces": 2, "same": 2, "write": 3][CommandLine.arguments[1]], args.count > parts else { stop("a command, a PDF and what goes with them; see the head of tools/engraved.swift") }
guard let doc = CGPDFDocument(URL(fileURLWithPath: args[1]) as CFURL) else { stop("no PDF: \(args[1])") }
guard doc.numberOfPages > 0, doc.isUnlocked else { stop("\(args[1]) has no page that can be read\(doc.isUnlocked ? "" : ": it asks for a password")") }
func page(_ number: Int) -> CGPDFPage { doc.page(at: number) ?? { stop("page \(number) of \(args[1]) cannot be read") }() }
/// FROM-TO, as far as the file goes.
func range() -> [Int] {
    let own = args[2].split(separator: "-").compactMap { Int($0) }
    guard let from = own.first, let to = own.last, 1...max(1, to) ~= from, from <= doc.numberOfPages else { stop("no pages \(args[2]) in a file of \(doc.numberOfPages)") }
    return [from, min(to, doc.numberOfPages)]
}
/// Pages one after the other, each in the metre of the one before.
func read(_ pages: [Int]) -> [EngravedPage] {
    pages.reduce(into: []) { out, n in out.append(EngravedPage(page(n), metre: out.last?.systems.last?.metre)) }
}

func doubts(_ pages: [Int], showsAll: Bool) {
    var time = Sheet.Time()
    var bad = 0, bars = 0, notes = 0
    let range = Array(pages[0]...pages.last!)
    for (n, page) in zip(range, read(range)) {
        for (i, system) in page.systems.enumerated() {
            if let own = system.time { time = own }
            for (b, bar) in system.bars.enumerated() {
                bars += 1
                let own = Double(EngravedPage.ticks(bar)) / 480
                notes += bar.voices.flatMap(\.events).map(\.pitches.count).reduce(0, +)
                var doubts = system.doubts.filter { $0.bar == b }.map(\.text)
                if let new = bar.time { time = new }
                // A line's first bar may be a pickup, its last one the rest of it.
                if b > 0 && b + 1 < system.bars.count ? EngravedPage.ticks(bar) != time.ticks : EngravedPage.ticks(bar) > time.ticks { doubts.append("length \(own) in \(time.beats)/\(time.unit)") }
                if showsAll { print("page \(n) system \(i) bar \(b) key \(system.sharps) time \(time.beats)/\(time.unit) length \(own) \(bar.opens == true ? "|:" : "")\(bar.closes != nil ? ":|" : "") \(bar.edge ?? "")", doubts)
                    for voice in bar.voices { print("   staff \(voice.staff):", voice.events.map { e in e.gap.map { "gap\($0)" } ?? "\(e.pitches.map { "\(["C","D","E","F","G","A","B"][$0.step % 7])\(["bb","b","","#","x"][$0.alter + 2])\($0.step / 7)\($0.finger.map { "(\($0))" } ?? "")\($0.isTied ? "~" : "")" }.joined(separator: "+").isEmpty ? "r" : e.pitches.map { "\(["C","D","E","F","G","A","B"][$0.step % 7])\(["bb","b","","#","x"][$0.alter + 2])\($0.step / 7)\($0.finger.map { "(\($0))" } ?? "")\($0.isTied ? "~" : "")" }.joined(separator: "+")):\(e.length.type)\(String(repeating: ".", count: e.length.dots))\(e.marks.isEmpty ? "" : "\(e.marks)")" }.joined(separator: " ")) }
                }
                if !doubts.isEmpty { bad += 1; if !showsAll { print("page \(n) system \(i) bar \(b): \(doubts)") } }
            }
        }
    }
    print("bars \(bars), notes \(notes), bars with doubts \(bad)")
}

func json(_ pages: [Int]) {
    var out: [[String: Any]] = []
    let range = Array(pages[0]...pages.last!)
    for (n, page) in zip(range, read(range)) {
        let systems = page.systems.map { system -> [String: Any] in
            ["sharps": system.sharps, "time": system.time.map { [$0.beats, $0.unit] } ?? [], "top": system.top, "bottom": system.bottom, "left": system.staves[0].left, "last": system.isLast,
             "bars": system.bars.enumerated().map { number, bar -> [String: Any] in
                var notes: [[Any]] = []
                for (v, voice) in bar.voices.enumerated() {
                    var now = 0
                    for event in voice.events {
                        let ticks = event.gap ?? (event.length.type == 0 ? 0 : Int(event.length.ticks))
                        for pitch in event.pitches { notes.append([now, pitch.key, ticks, voice.staff, v, pitch.finger ?? "", pitch.isTied, event.marks.sorted().joined(separator: " "), pitch.step, pitch.alter, event.isGrace]) }
                        if !event.isGrace { now += ticks }
                    }
                }
                return ["ticks": EngravedPage.ticks(bar), "notes": notes, "opens": bar.opens == true, "closes": bar.closes != nil, "edge": bar.edge ?? "", "from": system.edges[number].from, "to": system.edges[number].to, "sharps": bar.sharps ?? NSNull()]
             }, "doubts": system.doubts.map { "\($0.bar): \($0.text)" }]
        }
        out.append(["page": n, "systems": systems, "lines": page.lines.map { [$0.text, $0.font, $0.size, $0.left, $0.right, $0.y] as [Any] }])
    }
    guard JSONSerialization.isValidJSONObject(out), let data = try? JSONSerialization.data(withJSONObject: out) else { stop("pages \(args[2]) hold a number that JSON does not have") }
    keep(data, args[3])
}

/// All that the reader found, bar by bar, for the comparison with what the app reads from the file.
func told(_ sheet: Sheet) -> [String] {
    sheet.bars.enumerated().map { number, bar in
        let voices = bar.voices.map { voice -> String in
            var tick = 0.0
            return "\(voice.staff): " + voice.events.map { event in
                defer { tick += event.isGrace ? 0 : Double(event.gap ?? Int(event.length.ticks)) }
                return event.gap != nil ? "" : "\(Int(tick)) \(event.pitches.map { "\($0.step).\($0.alter)\($0.isTied ? "~" : "")\($0.finger.map { "f" + $0 } ?? "")" }.sorted().joined(separator: "+")) \(event.length.type).\(event.length.dots) \(event.marks.sorted()) \((event.slurs ?? []).count)"
            }.filter { !$0.isEmpty }.joined(separator: ", ")
        }.sorted()
        return "\(number) \(sheet.sharps(at: number)) \(voices)"
    }
}

/// A bar that the print splits where a line ends, as one bar; not where a repeat stands between its parts.
func joined(_ sheet: Sheet) -> Sheet {
    var out = sheet
    out.bars = []
    var time = Sheet.Time()
    for (number, bar) in sheet.bars.enumerated() {
        let length = EngravedPage.ticks(bar)
        time = bar.time ?? time
        guard number > 1, let last = out.bars.last, bar.time == nil, bar.opens != true, last.closes == nil, EngravedPage.ticks(last) < time.ticks, EngravedPage.ticks(last) + length == time.ticks else { out.bars.append(bar); continue }
        let begun = EngravedPage.ticks(last)
        var voices = last.voices
        for staff in 0...1 {
            for (place, voice) in bar.voices.filter({ $0.staff == staff }).enumerated() {
                let old = voices.indices.filter { voices[$0].staff == staff }
                let index = place < old.count ? old[place] : voices.count
                if index == voices.count { voices.append(Sheet.Voice(staff: staff)) }
                let filled = Int(voices[index].events.reduce(0) { $0 + ($1.isGrace ? 0 : $1.gap.map(Double.init) ?? ($1.length.type == 0 ? Double(begun) : $1.length.ticks)) })
                if filled < begun { var silence = Sheet.Event(); silence.gap = begun - filled; voices[index].events.append(silence) }
                voices[index].events += voice.events
            }
        }
        out.bars[out.bars.count - 1].voices = voices
        out.bars[out.bars.count - 1].clefs += bar.clefs.map { var clef = $0; clef.tick += begun; return clef }
        (out.bars[out.bars.count - 1].closes, out.bars[out.bars.count - 1].edge) = (bar.closes, bar.edge)
    }
    return out
}

/// Two voices on each staff, also where the print puts both on one stem or, in unison, on one note.
func parted(_ sheet: Sheet) -> Sheet {
    var out = sheet
    for number in sheet.bars.indices {
        let whole = sheet.ticks(of: number)
        out.bars[number].voices = (0...1).flatMap { staff -> [Sheet.Voice] in
            var lines = sheet.bars[number].voices.filter { $0.staff == staff }.map { voice in zip(voice.events, Sheet.starts(voice.events, bar: whole)).filter { $0.0.gap == nil }.map { (event: $0.0, start: $0.1) } }
            guard !lines.isEmpty, lines.count < 3 else { return sheet.bars[number].voices.filter { $0.staff == staff } }
            if lines.count == 1 { lines.append([]) }
            let own = lines
            for (one, other) in [(0, 1), (1, 0)] {
                for (event, start) in own[one] where !own[other].contains(where: { $0.start < start + Int(event.length.ticks) && start < $0.start + Int($0.event.length.ticks) }) {
                    guard event.pitches.count < 3, let place = lines[one].firstIndex(where: { $0.start == start }) else { continue }
                    let both = event.pitches.sorted { $0.key > $1.key }
                    var copy = event
                    copy.marks = []; copy.slurs = nil
                    if both.count == 2 { lines[one][place].event.pitches = [both[one]]; copy.pitches = [both[other]] }
                    lines[other].append((copy, start))
                }
            }
            let voices = lines.map { line -> Sheet.Voice? in
                var now = 0, events: [Sheet.Event] = []
                for (event, start) in line.sorted(by: { $0.start < $1.start }) {
                    if start < now { return nil }
                    if start > now { var silence = Sheet.Event(); silence.gap = start - now; events.append(silence) }
                    events.append(event)
                    now = start + (event.isGrace ? 0 : Int(event.length.type == 0 ? Double(whole) : event.length.ticks))
                }
                return Sheet.Voice(staff: staff, events: events)
            }
            // Voices that cannot be told apart stay as they are printed.
            return voices.contains { $0 == nil } ? sheet.bars[number].voices.filter { $0.staff == staff } : voices.compactMap { $0 }.filter { !$0.events.isEmpty }
        }
    }
    return out
}

func write() {
    var (files, bars, apart) = (0, 0, 0)
    var pages: [Int: EngravedPage] = [:]
    guard let jobs = try? JSONSerialization.jsonObject(with: given(args[2])) as? [[String: Any]] else { stop("\(args[2]) is no list of pieces") }
    for job in jobs {
        guard let name = job["name"] as? String, let parts = job["parts"] as? [[Int]], !parts.isEmpty else { stop("a piece without its name or its parts: \(job)") }
        var systems: [EngravedPage.System] = []
        for part in parts {
            guard part.count == 4, (1...doc.numberOfPages).contains(part[0]) else { stop("\(name): \(part) is no page, line, first and last bar of \(doc.numberOfPages) pages") }
            if pages[part[0]] == nil { pages[part[0]] = EngravedPage(page(part[0]), metre: systems.last?.metre) }
            let own = pages[part[0]]!.systems
            guard own.indices.contains(part[1]), own[part[1]].bars.indices.contains(part[2]), part[3] >= part[2] else { stop("\(name): page \(part[0]) has no bars \(part[2]) to \(part[3]) on a line \(part[1]); it has the lines \(own.map(\.bars.count))") }
            var system = own[part[1]]
            let range = part[2]...min(part[3], system.bars.count - 1)
            // A piece that begins within a line takes the key and metre that hold there.
            if part[2] > 0 { system.time = system.bars[..<part[2]].last { $0.time != nil }?.time ?? system.time; system.slursIn = []; system.comes = [] }
            (system.bars, system.edges, system.columns) = (Array(system.bars[range]), Array(system.edges[range]), Array(system.columns[range]))
            systems.append(system)
        }
        var sheet = EngravedPage.sheet(systems)
        (sheet.title, sheet.composer) = (job["title"] as? String ?? name, job["composer"] as? String ?? "")
        sheet.isMinor = job["minor"] as? Bool ?? false
        if let sharps = job["sharps"] as? Int { guard abs(sharps) < 8 else { stop("\(name): no key has \(sharps) signs") }; sheet.bars[0].sharps = sharps }
        if let tempo = job["tempo"] as? Int { sheet.tempo = tempo }
        if job["joined"] as? Bool == true { sheet = joined(sheet) }
        if job["parted"] as? Bool == true { sheet = parted(sheet) }
        let data: Data, again: Sheet
        do { data = try sheet.file(); again = try Sheet(file: data) } catch { stop("\(name) is no file of notes: \(error)") }
        keep(data, args[3] + "/" + name + ".musicxml")
        let (own, back) = (told(sheet), told(again))
        files += 1; bars += own.count
        if own.count != back.count { print(job["name"]!, "bars", own.count, back.count) }
        for (a, b) in zip(own, back) where a != b { apart += 1; if apart < 12 { print(job["name"]!, "\n  read   ", a, "\n  written", b) } }
    }
    print("\(files) files, \(bars) bars; read back apart: \(apart)")
}

/// What sounds in each bar: staff, beginning, key, length and tie; grace notes by themselves.
func sounds(_ sheet: Sheet) -> [Set<String>] {
    sheet.bars.map { bar in
        Set(bar.voices.flatMap { voice -> [String] in
            var tick = 0.0
            return voice.events.flatMap { event -> [String] in
                defer { tick += event.isGrace ? 0 : event.gap.map(Double.init) ?? event.length.ticks }
                return event.pitches.map { "\($0.isAcross ? 1 - voice.staff : voice.staff) \(Int(tick.rounded())) \($0.key) \(event.isGrace ? "grace" : "\(Int(event.length.ticks.rounded()))")\($0.isTied ? "~" : "")" }
            }
        })
    }
}

/// The whole file against the MusicXML that it was made from: what the app offers, and how much of it is right.
func same() {
    guard let file = try? Sheet(file: given(args[2])) else { stop("\(args[2]) is no score") }
    let source = sounds(file), pages = read(Array(1...doc.numberOfPages))
    let read = sounds(EngravedPage.sheet(pages.flatMap(\.systems))), offered = EngravedPiece.all(doc, Array(0..<doc.numberOfPages)).filter { $0.parts == 1 }
    let name = URL(fileURLWithPath: args[1]).lastPathComponent, all = source.map(\.count).reduce(0, +), hits = zip(source, read).map { $0.intersection($1).count }.reduce(0, +)
    let marked = offered.reduce(into: (first: 0, bars: Set<Int>())) { sum, one in sum.bars.formUnion(one.doubts.map { $0 + sum.first }); sum.first += one.sheet.bars.count }.bars
    let silent = offered.isEmpty ? 0 : zip(source, read).enumerated().count { $0.element.0 != $0.element.1 && !marked.contains($0.offset) }
    print("\(name)  offered \(offered.count) marked \(marked.count) wrong unmarked \(silent)  bars \(read.count) of \(source.count), right \(zip(source, read).count { $0 == $1 })  notes \(read.map(\.count).reduce(0, +)) of \(all), right \(hits)")
    guard args.count > 3 else { return }
    for (number, (a, b)) in zip(source, read).enumerated() where a != b { print("  bar \(number + 1)  only printed: \(a.subtracting(b).sorted())  only read: \(b.subtracting(a).sorted())") }
}

switch CommandLine.arguments[1] {
case "same": same()
case "doubts": doubts(range(), showsAll: args.count > 3)
case "pieces":
    let own = range(), began = Date(), all = EngravedPiece.all(doc, Array(own[0] - 1...own[1] - 1)).filter { $0.parts == 1 }
    for one in all { print(one.name, one.about + ", \(one.sheet.bars.flatMap(\.voices).flatMap(\.events).reduce(0) { $0 + $1.pitches.count }) notes, doubtful \(one.doubts)") }
    print(all.count, "pieces,", String(format: "%.1f s", Date().timeIntervalSince(began)))
case "json": json(range())
default: write()
}
