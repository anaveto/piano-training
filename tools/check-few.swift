// Checks the exercises that are made from a few bars: what is taken of a piece or a reading, where they stand and come, whose minutes they count for;
// and the bars that are found in the picture of a page.
//   tools/session/build.sh OUT tools/check-few.swift
//   check-few FOLDER [LIST [PICTURES]]     FOLDER: empty; LIST: lines of NAME, picture and what the reader wrote of it, with tabs between; PICTURES/NAME.png shows the
//   bars found.     (Bravura.otf stands beside the program)
import Foundation
import ImageIO
import UniformTypeIdentifiers

var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}

func picture(_ path: String) -> CGImage? { CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) } }
func scaled(_ image: CGImage, _ scale: Double) -> CGImage {
    let context = CGContext(data: nil, width: Int(Double(image.width) * scale), height: Int(Double(image.height) * scale), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: context.width, height: context.height))
    return context.makeImage()!
}
func draw(_ found: PictureBars, on image: CGImage, to path: String) {
    let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    for bar in 0..<found.count {
        let box = found.box(bar), own = CGRect(x: box.minX, y: Double(image.height) - box.maxY, width: box.width, height: box.height).insetBy(dx: 2, dy: 2)
        context.setFillColor(bar % 2 == 0 ? CGColor(red: 1, green: 0.5, blue: 0, alpha: 0.2) : CGColor(red: 0, green: 0.5, blue: 1, alpha: 0.2))
        context.fill(own)
    }
    let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(out, scaled(context.makeImage()!, min(1, 1400 / Double(image.width))), nil)
    CGImageDestinationFinalize(out)
}

/// What a round of the ladder comes to: in free tempo it was played to its end.
func turn(_ climb: Climb, _ isClean: Bool) -> Climb.Turn { if case .free = climb.round { .free } else { isClean ? .clean : .mistake } }

@MainActor func exercises(_ folder: URL) throws {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    var sheet = Sheet()
    sheet.title = "Sonatina"
    sheet.bars = (0..<12).map { number in
        var bar = Sheet.Bar()
        bar.voices = (0...1).map { staff in Sheet.Voice(staff: staff, events: (0..<4).map { Sheet.Event(pitches: [Sheet.Pitch(key: 60 - 12 * staff + (number + $0) % 12, sharps: 0)], length: .init(type: 4), spot: CGPoint(x: 100 * number + 20 * $0 + 10, y: 50 + 100 * staff)) }) }
        return bar
    }
    (sheet.bars[0].time, sheet.bars[0].sharps, sheet.bars[4].sharps, sheet.bars[0].clefs) = (Sheet.Time(beats: 4, unit: 4), 1, -2, [.treble, .bass])
    Pieces.shared = Pieces(folder.appending(path: "pieces"))
    var piece = Work(id: "piece", sheet: sheet, source: .hand)
    piece.excerpts = [Excerpt(id: "piece/1", bars: 0..<4)]
    Pieces.shared.save(piece)

    // Every choice of bars, from one to all.
    var isRight = true
    for first in sheet.bars.indices {
        for end in first + 1...sheet.bars.count {
            let own = piece.exercise(first..<end)
            isRight = isRight && own.isExercise == true && own.sheet.bars.map(\.notes) == sheet.bars[first..<end].map(\.notes) && own.excerpts.map(\.bars) == [0..<end - first] && own.sheet.sharps(at: 0) == (first < 4 ? 1 : -2) && own.sheet.clef(1, at: 0).sign == "F"
        }
    }
    check(isRight, "any bars of a piece become an exercise with their key and their clefs")
    let own = piece.exercise(5..<8), id = own.excerpts[0].id
    check(own.title == "Bars 6 to 8 of Sonatina", "its name: \(own.title)")

    // What the app corrected goes along, or goes.
    isRight = true
    for bar in sheet.bars.indices {
        for (first, end) in [(bar, bar + 1), (0, bar + 1), (bar, 12), (max(0, bar - 1), min(12, bar + 2))] {
            var fixes = ScanFixes()
            fixes.items = sheet.bars.indices.map { ScanFixes.Item(change: ScanRepair.Change(id: $0, kind: .clef, bars: $0...$0, staff: 0, text: "", notes: []), isMade: false, isDoubt: true, id: $0) }
            let few = sheet.few(first..<end, fixes)
            if few.sheet.bars.map(\.notes) != sheet.bars[first..<end].map(\.notes) || few.fixes.items.map(\.id) != Array(first..<end) || few.fixes.items.map(\.change.bars.lowerBound) != Array(0..<end - first) {
                isRight = false
                print("     bars \(first + 1) to \(end): \(few.fixes.items.map { "\($0.id) at \($0.change.bars)" })")
            }
        }
    }
    check(isRight, "each correction stays with its bar")

    // Only the notes of the chosen bars are taken of a reading; a bar that was read twice is not.
    let picture = PictureBars(lines: [.init(frame: CGRect(x: 0, y: 0, width: 1200, height: 200), bars: (0..<12).map { CGFloat(100 * $0)...CGFloat(100 * $0 + 100) }, space: 10)])
    isRight = true
    for first in 0..<12 { for end in first + 1...12 { isRight = isRight && picture.read(first..<end, of: sheet, from: .zero, scale: 1) == first..<end } }
    check(isRight, "the bars that were chosen in the picture are taken of the reading")
    var twice = sheet
    twice.bars.append(sheet.bars[2])
    check(picture.read(0..<12, of: twice, from: .zero, scale: 1) == 0..<12, "a bar that was read twice is left out")

    // Where they stand and come.
    Pieces.shared.save(own)
    Pieces.shared.flush()
    check(Pieces(folder.appending(path: "pieces")).all == Pieces.shared.all, "it is read back as it was saved")
    check(Pieces.shared.listed.map(\.id) == ["piece"] && Pieces.shared.exercises.map(\.id) == [own.id], "Pieces does not show it, Technique does")
    var settings = Settings(), day = 100
    let course = Course(.passages, settings, folder.appending(path: "course")), statistics = Statistics(folder.appending(path: "statistics"))
    course.today = { day }
    Speeds.shared = Speeds(isKept: false); Speeds.shared.today = { day }
    course.steer(0.8...0.9)
    func turns(_ focus: String?) -> Set<String> {
        course.focus(on: focus)
        var out: Set<String> = []
        for _ in 0..<12 {
            if case .climb(let exercise, var climb)? = course.nextTurn(settings.push) {
                out.insert(exercise.group)
                while !climb.isOver { _ = climb.count(turn(climb, false), settings.push) }
                _ = Speeds.shared.keep(climb, of: exercise.id, clean: nil)
                course.climbed(exercise, climb)
            }
            day += 1
        }
        course.focus(on: nil)
        return out
    }
    check(course.parts.sorted() == ["piece/1", id].sorted() && course.own == ["piece/1"], "both are practised; Pieces by itself takes only its own")
    check(turns(nil) == ["piece/1"] && turns(id) == [id], "a session of Pieces leaves it out, Start in Technique takes nothing else")
    check(Area(subject: .passages, part: id).home == .technique && Area(subject: .passages, part: "piece/1").home == .passages, "it counts for Technique")

    // Automatic practice: with Technique, not with Pieces.
    for (off, wanted) in [([], ["piece/1", id]), (["technique"], ["piece/1"]), (["passages"], [id]), (["passages", "technique"], [])] as [(Set<String>, [String])] {
        settings.practiceWithout = off
        course.adopt(settings)
        let parts = course.parts.filter { !Area(subject: .passages, part: $0).isOff(settings) }
        check(Set(parts) == Set(wanted) && Set(course.areas(new: 9).map(\.area.part)).isSubset(of: wanted), "without \(off.isEmpty ? "nothing" : off.sorted().joined(separator: " and ")): \(parts)")
    }
    settings.practiceWithout = ["passages"]
    // No block that an earlier run left open.
    UserDefaults.standard.removeObject(forKey: "openBlock")
    var now = Date.now
    let practice = Practice([.passages: course], statistics, settings)
    practice.now = { now }
    practice.start()
    check(practice.block?.part == id && practice.block?.title == "\(Subject.technique.title): Bars 6 to 8 of Sonatina", "its card: \(practice.block?.title ?? "none")")
    practice.begin(started: true)
    for _ in 0..<30 { practice.practise(); now += 2 }
    practice.rest()
    check(statistics.today(.technique, now: now) > 50 && statistics.today(.passages, now: now) == 0, "its minutes: Technique \(Int(statistics.today(.technique, now: now))) s, Pieces \(Int(statistics.today(.passages, now: now))) s")
    practice.leaveOut()
    check(practice.without.isEmpty && course.isTrained(id), "not today: these bars, not all of Technique \(practice.without.map(\.rawValue))")
    practice.end()
    UserDefaults.standard.removeObject(forKey: "notToday")

    // Bars that are added belong to it.
    var longer = own.sheet
    longer.insertBar(after: 2)
    var changed = own
    changed.take(longer)
    check(changed.excerpts.map(\.bars) == [0..<4], "a bar that is added is practised, too")
}
MainActor.assumeIsolated { carryOut { try exercises(URL(fileURLWithPath: CommandLine.arguments[1])) } }

guard CommandLine.arguments.count > 2 else {
    print(failed == 0 ? "all right" : "\(failed) bad")
    exit(failed == 0 ? 0 : 1)
}
let lines = given(try String(contentsOfFile: CommandLine.arguments[2], encoding: .utf8)).split(separator: "\n").map { $0.components(separatedBy: "\t") }, wide = Double(ProcessInfo.processInfo.environment["WIDE"] ?? "2000")!
var (pagesRead, bars, alone, times) = (0, 0, 0, [Double]())
for line in lines {
    guard let image = picture(line[1]) else { check(false, "no picture \(line[0])"); continue }
    let scale = min(1, wide / Double(image.width)), start = clock(), heights = (ProcessInfo.processInfo.environment["PAGES"] ?? "").split(separator: " ").compactMap { Double($0) }
    let sheets = heights.indices.map { CGRect(x: 0, y: heights[..<$0].reduce(0, +), width: Double(image.width), height: heights[$0]) }
    let found = PictureBars(scale < 1 ? scaled(image, scale) : image, pages: sheets.map { $0.applying(CGAffineTransform(scaleX: scale, y: scale)) }).scaled(by: 1 / scale)
    times.append(Double(clock() - start) / Double(CLOCKS_PER_SEC))
    if ProcessInfo.processInfo.environment["LINES"] != nil, let ink = ScanInk(scale < 1 ? scaled(image, scale) : image) { print("       space \(ink.space), staves \(ink.staves.map { "\(Int($0.left)) to \(Int($0.right)) at \(Int($0.middle))" })") }
    if CommandLine.arguments.count > 3 { draw(found, on: image, to: CommandLine.arguments[3] + "/" + line[0] + ".png") }
    // A page that lies as it should is not turned, nor is one line of it that goes to the reader.
    if let folder = ProcessInfo.processInfo.environment["CUTS"] { for own in [image, picture("\(folder)/\(line[0]).png")].compactMap({ $0 }) where ScanTurn.needed(own).turns != 0 { check(false, "\(line[0]): \(own.width) x \(own.height) would be turned") } }
    // Several pages in one go: PAGES gives how high each is; those without music are named.
    if !sheets.isEmpty { print("       pages without bars: \(found.empty(of: sheets))") }
    // Any place in a bar is that bar, and each bar lies on the picture.
    let page = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    for bar in 0..<found.count {
        let box = found.box(bar)
        for (x, y) in [(0.5, 0.5), (0.03, 0.02), (0.97, 0.98), (0.03, 0.98)] where found.bar(at: CGPoint(x: box.minX + x * box.width, y: box.minY + y * box.height)) != bar { check(false, "\(line[0]): a tap in bar \(bar + 1) at \(x), \(y) is bar \((found.bar(at: CGPoint(x: box.minX + x * box.width, y: box.minY + y * box.height)) ?? -2) + 1)") }
        if !page.contains(found.cut(bar..<bar + 1, in: page.size)) || found.cut(bar..<bar + 1, in: page.size).isEmpty { check(false, "\(line[0]): bar \(bar + 1) is cut off the page") }
    }
    guard line.count > 2, let file = FileManager.default.contents(atPath: line[2]), let sheet = try? Sheet(file: file) else { print("    \(line[0]): \(found.lines.map(\.bars.count))"); continue }
    // Each bar that was read is one of the bars found, and no two are the same.
    var own: [Int: Int] = [:], astray = 0
    for bar in sheet.bars.indices {
        let spots = sheet.bars[bar].voices.flatMap { $0.events.compactMap(\.spot) }.filter { $0.y > 0 }, places = Dictionary(grouping: spots.compactMap(found.bar)) { $0 }
        guard let best = places.max(by: { $0.value.count < $1.value.count }), 2 * best.value.count > spots.count else { if !spots.isEmpty { astray += 1 }; continue }
        own[best.key, default: 0] += 1
    }
    // One line cut out of the page, the third or LINE: written for the reader, or, when its reading is there, held against that of the whole page.
    if let folder = ProcessInfo.processInfo.environment["CUTS"], !found.lines.isEmpty {
        let third = min(Int(ProcessInfo.processInfo.environment["LINE"] ?? "3")! - 1, found.lines.count - 1), first = found.lines[..<third].reduce(0) { $0 + $1.bars.count }, chosen = first..<first + found.lines[third].bars.count
        let cut = found.cut(chosen, in: page.size), scale = min(1, 2600 / cut.width), begin = found.head(for: chosen, in: page.size), head = ((begin?.height ?? 0) * scale).rounded()
        if let file = FileManager.default.contents(atPath: "\(folder)/\(line[0]).musicxml"), var part = try? Sheet(file: file) {
            part.repairRhythm()
            var whole = sheet
            whole.repairRhythm()
            let read = found.read(chosen, of: part, from: cut.origin, scale: scale, below: head), before = found.read(chosen, of: whole, from: .zero, scale: 1)
            func keys(_ sheet: Sheet, _ bar: Int) -> [Int] { sheet.bars[bar].voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } }.sorted() }
            if let read, let before {
                let alike = read.count == before.count ? zip(read, before).count { keys(part, $0) == keys(whole, $1) } : 0
                print("       cut \(line[0]): \(read.count) of \(part.bars.count) bars, \(before.count) on the page, \(alike) with the same keys; metre \(part.time(at: read.lowerBound).beats)/\(part.time(at: read.lowerBound).unit), on the page \(whole.time(at: before.lowerBound).beats)/\(whole.time(at: before.lowerBound).unit); do not fit \(read.count { part.excess($0) != 0 || part.bars[$0].isRepaired }), on the page \(before.count { whole.excess($0) != 0 || whole.bars[$0].isRepaired }); signature \(part.sharps(at: read.lowerBound)), \(whole.sharps(at: before.lowerBound))")
            } else { print("       cut \(line[0]): nothing read, \(part.bars.count) bars") }
        } else {
            let size = CGSize(width: (cut.width * scale).rounded(), height: (cut.height * scale).rounded() + head)
            let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(origin: .zero, size: size))
            for (part, top) in [(begin, 0), (cut, head)] { if let part, let own = image.cropping(to: part) { context.draw(own, in: CGRect(x: 0, y: size.height - top - part.height * scale, width: part.width * scale, height: part.height * scale)) } }
            let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(folder)/\(line[0]).png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(out, context.makeImage()!, nil)
            CGImageDestinationFinalize(out)
        }
    }
    let same = own.values.count { $0 == 1 }
    (pagesRead, bars, alone) = (pagesRead + 1, bars + sheet.bars.count, alone + same)
    print("    \(line[0]): \(sheet.bars.count) bars read, \(found.count) found \(found.lines.map(\.bars.count)), \(same) the same, \(own.values.count { $0 > 1 }) hold more than one, \(found.count - own.count) with nothing read, \(astray) astray, \(String(format: "%.2f s", times.last!))")
}
if pagesRead > 0 { check(alone * 10 > bars * 9, "\(pagesRead) pages: \(alone) of \(bars) bars found as they were read; \(String(format: "%.2f", times.sorted()[times.count / 2])) s a page, at most \(String(format: "%.2f", times.max()!))") }
print(failed == 0 ? "all right" : "\(failed) bad")
exit(failed == 0 ? 0 : 1)
