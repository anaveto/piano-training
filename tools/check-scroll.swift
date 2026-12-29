import AppKit
import SwiftUI
// The way from line to line: the page of sight reading plays in a window far outside every screen and is filmed. From the pictures alone:
// no line lies over another, all of them move by the same step, what is new comes over the lower edge, and it takes as long as it is set to.
// By the clock of the music: each line leaves as its last bar is over, with the first beat of a count-off, and at no other time.
// Run by tools/check-scroll.sh with an iPad's width and height and what is played; with a folder too, ten pictures a second are kept there.

@MainActor @Observable final class Midi {
    var connected: String? = "Mac"
    @ObservationIgnored var pedal = 66
    @ObservationIgnored var onKey: ((Int, Bool, Double, Int) -> Void)?
    @ObservationIgnored var onSustain: ((Bool, Double) -> Void)?
    @ObservationIgnored var pedalActions: [(id: ObjectIdentifier, action: () -> Void)] = []
}
struct MetronomeButton: View { var body: some View { EmptyView() } }
struct SettingsButton: View { @Binding var shows: Bool; var body: some View { EmptyView() } }
struct SettingsMenu: View { let subject: Subject, practice: Practice?; var body: some View { EmptyView() } }
extension Settings {
    func color(_ mark: Mark) -> Color {
        let parts = switch mark { case .right: rightColor; case .off: offColor; case .wrong: wrongColor }
        return Color(red: parts[0], green: parts[1], blue: parts[2])
    }
}

/// Some columns of a picture: how much darker than the paper each point is, and whether it is red.
struct Frame { let at: Double, dark: [UInt8], red: [Bool] }
let columns = 40

/// The program's own window, sixty times a second, from a thread of its own. The function is no longer in the SDK, but still in the system.
final class Film: @unchecked Sendable {
    typealias Shot = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    private let shot = unsafeBitCast(dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImage")!, to: Shot.self), lock = NSLock()
    private var frames: [Frame] = [], isOver = false
    private let folder = CommandLine.arguments.count > 4 ? URL(filePath: CommandLine.arguments[4]) : nil

    func run(_ window: UInt32, height: Int) {
        Thread.detachNewThread { [self] in
            while true {
                let at = CACurrentMediaTime()
                // Alone, without its frame, a pixel to a point. While it opens it is smaller.
                // From a full Mac it comes shifted to the side at times, with white beside it and squares that are newer than the rest: no picture of the page.
                if let image = shot(.null, 8, window, 1 | 16)?.takeRetainedValue(), image.height == height, let data = image.dataProvider?.data, let from = CFDataGetBytePtr(data),
                   from[height / 2 * image.bytesPerRow + 4 * (image.width - 3)] < 250 {
                    precondition(image.bitsPerPixel == 32 && image.bitmapInfo.contains(.byteOrder32Little))
                    var dark = [UInt8](repeating: 0, count: height * columns), red = [Bool](repeating: false, count: height * columns)
                    for y in 0..<height { for x in 0..<columns {
                        let place = from + y * image.bytesPerRow + 4 * (image.width / 8 + x * image.width * 3 / 4 / columns)
                        (dark[y * columns + x], red[y * columns + x]) = (243 - min(243, place[1]), Int(place[2]) > Int(place[1]) + 22)
                    } }
                    lock.lock(); frames.append(Frame(at: at, dark: dark, red: red)); let isKept = frames.count % 3 == 1; lock.unlock()
                    if let folder, isKept {
                        DispatchQueue.global().async { try? NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.6])!.write(to: folder.appending(path: String(format: "%010.0f.jpg", at * 1000))) }
                    }
                }
                lock.lock(); let isOver = isOver; lock.unlock()
                if isOver { return }
                Thread.sleep(forTimeInterval: max(0, at + 1 / 60 - CACurrentMediaTime()))
            }
        }
    }
    func end() -> [Frame] { lock.lock(); defer { lock.unlock() }; isOver = true; return frames }
}

/// The heights of the lines that go nearly all the way across, to a part of a point: those of the staves.
func lines(_ frame: Frame, _ page: Range<Int>) -> [Double] {
    let dark = page.map { y -> Double in
        let own = frame.dark[y * columns..<(y + 1) * columns]
        guard own.count(where: { $0 > 5 }) >= columns * 9 / 10, frame.red[y * columns..<(y + 1) * columns].count(where: { $0 }) <= columns / 2 else { return 0 }
        return Double(own.sorted()[columns / 10])
    }
    var found: [Double] = [], y = 0
    while y < dark.count {
        guard dark[y] > 5 else { y += 1; continue }
        let end = y + 1 < dark.count && dark[y + 1] > 5 ? y + 2 : y + 1, weight = dark[y..<end].reduce(0, +)
        if weight > 60 { found.append(Double(page.lowerBound) + (y..<end).reduce(0) { $0 + dark[$1] * Double($1) } / weight) }
        y = end
    }
    return found
}

/// The last picture before it, the first and the last on the way, and the first after it.
struct Move { let before: Double, from: Double; var to: Double, after: Double? }

/// Three pictures at sixty a second.
let near = 0.05

/// `isKnown`: at least two turns, or as many as `least`, were seen in all their pictures. `ends`: when the lines are over that another one follows.
@MainActor func judge(_ frames: [Frame], _ page: Range<Int>, seconds: Double, ends: [Double], least: Int = 2) -> (turns: [Move], faults: [String], isKnown: Bool) {
    let all = frames.map { lines($0, page) }
    // The gap between two lines of a staff that most pictures have.
    let gaps = all.filter { $0.count > 4 }.map { Int((($0[4] - $0[0]) * 5).rounded()) }
    guard let most = Dictionary(grouping: gaps, by: { $0 }).max(by: { $0.value.count < $1.value.count })?.key else { return ([], ["no staff in \(frames.count) pictures"], true) }
    let space = Double(most) / 20, foot = Double(page.upperBound) - 4 * space
    var turns: [Move] = [], over: [Double] = [], apart = 0, new = 0, last: (at: Double, staves: [Double])?
    for (frame, own) in zip(frames, all) {
        var staves: [Double] = [], index = 0, loose = 0
        while index < own.count {
            if index + 4 < own.count, (1...4).allSatisfy({ abs(own[index + $0] - own[index] - Double($0) * space) < 0.8 }) { staves.append(own[index]); index += 5; continue }
            // A staff may be cut at the edges of the page.
            if own[index] > Double(page.lowerBound) + 5 * space, own[index] < foot - space { loose += 1 }
            index += 1
        }
        // One or two alone are signs of the pedal.
        guard loose < 3 else { over.append(frame.at); last = nil; continue }
        defer { last = (frame.at, staves) }
        // The page opens with all that stands on it.
        guard let last, !last.staves.isEmpty, frame.at - last.at < 0.2 else { continue }
        // The way that most staves went, the shortest of these.
        func gone(_ way: Double) -> [Double] { last.staves.filter { old in !staves.contains { abs($0 - old - way) < 1.3 } } }
        let ways = staves.flatMap { new in last.staves.map { new - $0 } }.filter { $0 < 0.5 }
        // Pictures further apart than these find the turns, but do not tell which staff went where.
        let isNear = frame.at - last.at <= near
        guard let way = ways.min(by: { (gone($0).count, -$0) < (gone($1).count, -$1) }) else { apart += isNear ? 1 : 0; continue }
        if isNear, gone(way).contains(where: { $0 + way > Double(page.lowerBound) + 2 && $0 + way < foot - 2 }) { apart += 1 }
        if isNear, staves.contains(where: { own in !last.staves.contains { abs(own - $0 - way) < 1.3 } && own - way < foot - 2 && own > Double(page.lowerBound) + 2 }) { new += 1 }
        if way > -0.4 {
            if let turn = turns.last, turn.after == nil { turns[turns.count - 1].after = frame.at }
        } else if let turn = turns.last, turn.after == nil || last.at - turn.to < 0.3 {
            // Also after a standstill on the way.
            (turns[turns.count - 1].to, turns[turns.count - 1].after) = (frame.at, nil)
        } else { turns.append(Move(before: last.at, from: frame.at, to: frame.at, after: nil)) }
    }
    // The film may end on the way of one, also at a picture that was taken twice.
    if let turn = turns.last, turn.after == nil || frames.last!.at - turn.to < 0.3 { turns.removeLast() }
    var faults: [String] = []
    if !over.isEmpty { faults.append("lines over each other in \(over.count) pictures, \(over.prefix(4).map { "\(Int($0 * 1000))" }.joined(separator: " "))") }
    if apart > 0 { faults.append("not all by the same step in \(apart)") }
    if new > 0 { faults.append("something new on the page in \(new)") }
    // It took less than from the last picture before it to the first after it, and more than from the first to the last on the way.
    // Where this Mac was too busy to take the pictures, the time is not known.
    func isSeen(_ from: Double, _ to: Double) -> Bool { from > frames[0].at && to < frames.last!.at && !zip(frames, frames.dropFirst()).contains { $1.at > from && $0.at < to && $1.at - $0.at > near } }
    let measured = turns.filter { isSeen($0.before - 0.2, $0.after! + 0.2) }
    let odd = measured.filter { $0.after! - $0.before < seconds - 0.05 || $0.to - $0.from > seconds + 0.05 }
    if !odd.isEmpty { faults.append("\(odd.count) not as long as set") }
    // The first picture on the way comes some pictures after the end: the page starts slowly.
    let missed = ends.filter { end in isSeen(end - 0.2, end + seconds + 0.3) && !turns.contains { $0.before > end - 0.05 && $0.from < end + 0.12 } }
    if !missed.isEmpty { faults.append("\(missed.count) lines did not leave as they were over") }
    let early = measured.filter { turn in !ends.contains { turn.before > $0 - 0.05 && turn.from < $0 + 0.12 } }
    if !early.isEmpty { faults.append("\(early.count) turns at another time, \(early.map { turn in ends.last { $0 < turn.from }.map { "\(Int((turn.from - $0) * 1000)) ms" } ?? "before any" }.joined(separator: ", ")) after the end") }
    let late = zip(frames, frames.dropFirst()).count { $1.at - $0.at > near }
    if turns.count < least, late == 0 { faults.append("fewer turns than \(least)") }
    return (turns, faults, measured.count >= least)
}

let (width, height, kind) = (Int(CommandLine.arguments[1])!, Int(CommandLine.arguments[2])!, CommandLine.arguments[3])
let app = NSApplication.shared; app.setActivationPolicy(.prohibited)
MainActor.assumeIsolated {
    let home = URL.temporaryDirectory.appending(path: UUID().uuidString)
    setenv("HOMEDIR", home.path, 1); settle()
    UserDefaults.standard.register(defaults: ["checkUp": false])
    // A piece scrolls more slowly here, as a setting that was changed.
    let seconds = kind == "piece" ? 0.4 : 0.2, isSlow = kind == "slow", subject = Subject(rawValue: kind) ?? .keys, isOne = isSlow || subject != .keys, isPiece = kind == "piece" || kind == "free"
    var own = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(Settings())) as! [String: Any]
    own.merge(["waitForPedal": false, "autoKeys": false, "tempo": isSlow ? 60 : 300, "gap": kind == "joined" ? 0 : 8, "gapSame": kind == "joined" ? 0 : 4, "scroll": seconds]) { $1 }
    let settings = try! JSONDecoder().decode(Settings.self, from: JSONSerialization.data(withJSONObject: own))
    var part: SightReader.Part?
    if isPiece {
        let high = Array(repeating: "C4:4 E4:4 G4:4 C5:4 | D4:8 E4:8 F4:4 A4:2 | G4:4 F4:8 E4:8 D4:2 | E4:4 G4:4 B4:4 D5:4", count: 8), low = Array(repeating: "C3:2 G3:2 | F3:1 | G2:2 G3:2 | E3:1", count: 8)
        let work = Work(id: Pieces.newID(), sheet: sheet([(0, high.joined(separator: " | ")), (1, low.joined(separator: " | "))], title: "Long"), source: .hand); Pieces.shared.save(work)
        part = .init(id: work.id, bars: 0..<32, tempo: 300, isFree: kind == "free")
    }
    let statistics = Statistics(home.appending(path: "statistics")), course = Course(part == nil ? subject : .passages, settings, home.appending(path: "course"))
    // Without the bar at the top, which an iPad draws itself.
    let size = CGSize(width: width, height: height - 74)
    let view = SightReadingView(Player(), statistics, course, settings, waiting: false, part: part), reader = view.reader
    let page = view.frame(width: size.width, height: size.height)
        .environment(Midi()).environment(statistics).environment(\.scenePhase, .active).environment(\.colorScheme, .light)
    let window = NSWindow(contentRect: NSRect(origin: CGPoint(x: -30000, y: -30000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
    window.animationBehavior = .none; window.ignoresMouseEvents = true; window.contentView = NSHostingView(rootView: page); window.orderBack(nil)
    precondition(NSScreen.screens.allSatisfy { !$0.frame.intersects(window.frame) })
    var ends: [Double] = []
    // What has no beat is played, four notes a second; there a line is over with its last one.
    Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in MainActor.assumeIsolated {
        guard reader.phase == .playing, let row = reader.rows.first(where: { $0.id == reader.current }), case let own = row.passage, let tick = own.waiting else { return }
        let notes = own.piece.notes, now = Clock.now
        for key in Set(notes.indices.filter { own.isPlayed($0) && notes[$0].start == tick && notes[$0].key > 0 && notes[$0].end > tick }.map { notes[$0].key + own.shift }) { reader.key(key, true, now); reader.key(key, false, now + 0.01) }
        if let next = own.waiting, next >= Int(row.line.end) { ends.append(now) }
    } }
    let film = Film()
    film.run(UInt32(window.windowNumber), height: Int(size.height))
    @MainActor func judged() {
        // Between the line that names the task and the one with the count, which has a space of 8 above it.
        // The last one on the page has none after it yet.
        // A round without a beat is over a beat after its last note.
        ends += Set(reader.rows.dropLast().filter(\.passage.isFree).map(\.passage.end)).filter { $0 < .infinity }
        ends += reader.rows.dropLast().filter { $0.passage.isScheduled && !$0.passage.isFree }.map { $0.passage.start + $0.passage.sounds(Int($0.line.end)) * $0.passage.tick }
        let frames = film.end(), (turns, faults, isKnown) = judge(frames, (part == nil ? 40 : 0)..<Int(size.height) - 80, seconds: seconds, ends: ends, least: isOne ? 1 : 2)
        let name = ["counted": "reading, counted off", "joined": "reading without a count", "piece": "a piece", "free": "a piece in free tempo", "slow": "reading at 60, counted off"][kind] ?? "\(kind), counted off"
        let times = turns.map { "\(Int((($0.to - $0.from + $0.after! - $0.before) * 500).rounded()))" }.joined(separator: ", ")
        let begun = turns.map { turn in ends.filter { $0 < turn.from }.max().map { "\(Int(((turn.before + turn.from) / 2 - $0) * 1000))" } ?? "?" }.joined(separator: ", ")
        let end = !faults.isEmpty ? ": " + faults.joined(separator: ", ") : isKnown ? "" : ": not known, this Mac was too busy to film it"
        print(!faults.isEmpty ? "BAD " : isKnown ? "ok  " : "??  ", "\(width) x \(height), \(name): \(turns.count) turns in \(times) ms, begun \(begun) ms after the end of the line, \(frames.count) pictures\(end)")
        try? FileManager.default.removeItem(at: home)
        exit(faults.isEmpty && isKnown ? 0 : 1)
    }
    func after(_ seconds: Double, _ run: @escaping @MainActor () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated(run) } }
    // At 60, where the other trainings begin, only until the first line is over and most of what is counted off after it. What a graded round decides comes later than its end.
    guard isOne else { return after(18) { judged() } }
    Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { timer in MainActor.assumeIsolated {
        guard reader.current > 0 else { return }
        timer.invalidate(); after(3.5) { judged() }
    } }
}
app.run()
