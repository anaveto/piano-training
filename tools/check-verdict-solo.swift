// The player's own verdict in Improvisation, and messages between its exercises, with a clock and a keyboard of their own: nothing is said before
// the verdict, the exercise counts by the app's, what is marked is what was wrong, the next one is counted off after it.
//   tools/session/build.sh OUT tools/check-verdict-solo.swift; SWIFT_DETERMINISTIC_HASHING=1 HOMEDIR=(an empty folder) OUT
// `OUT off` prints what happens without it, from the same dice each time: for a comparison with the version before, where this file is built
// with `#if false` in place of `#if true`.
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)

enum Check {
    nonisolated(unsafe) static var failed = 0
    /// The waits that are not over yet, and until when each lasts.
    nonisolated(unsafe) static var waits: [Int: Double] = [:]
    nonisolated(unsafe) static var number = 0
    nonisolated(unsafe) static var dice = UInt64(7)
    static func roll(_ count: Int) -> Int { dice = dice &* 6364136223846793005 &+ 1442695040888963407; return Int((dice >> 33) % UInt64(max(1, count))) }
}
func expect(_ name: String, _ ok: Bool) { if !ok { Check.failed += 1 }; print(ok ? "ok  " : "BAD ", name) }

// The app's own chance comes from the same dice.
extension Int {
    static func random(in range: Range<Int>) -> Int { range.lowerBound + Check.roll(range.count) }
    static func random(in range: ClosedRange<Int>) -> Int { range.lowerBound + Check.roll(range.count) }
}
extension Double { static func random(in range: Range<Double>) -> Double { range.lowerBound + (range.upperBound - range.lowerBound) * Double(Check.roll(1 << 20)) / Double(1 << 20) } }
extension Bool { static func random() -> Bool { Check.roll(2) == 0 } }
extension Collection { func randomElement() -> Element? { isEmpty ? nil : self[index(startIndex, offsetBy: Check.roll(count))] } }
extension Sequence { func shuffled() -> [Element] { map { ($0, Check.roll(1 << 30)) }.sorted { $0.1 < $1.1 }.map(\.0) } }

// The clock of the check in place of the one of the Mac.
Clock.wait = { seconds in
    let due = Clock.now + seconds
    try Task.checkCancellation()
    Check.number += 1
    let number = Check.number
    Check.waits[number] = due
    defer { Check.waits[number] = nil }
    while Clock.now < due {
        await Task.yield()
        try Task.checkCancellation()
    }
}

typealias Strike = SoloExercise.Hit
func near(_ classes: Set<Int>, _ middle: Int = 72) -> Int { (48...96).filter { classes.contains($0 % 12) }.min { (abs($0 - middle), $0) < (abs($1 - middle), $1) }! }

/// Played by the rules of the way, as in check-solo.swift.
func exact(_ own: SoloExercise) -> [Strike] {
    func each(_ step: Double, _ key: (SoloExercise.Moment, Double) -> Int) -> [Strike] { own.moments.flatMap { m in stride(from: m.from, to: m.to, by: step).map { Strike(key: key(m, $0), beat: $0, end: $0 + 0.9 * step) } } }
    let copy = own.round > 0 ? stride(from: 0, to: own.copied, by: own.round).flatMap { start in own.line.map { Strike(key: $0.key, beat: start + $0.on, end: start + $0.off) } } : []
    let free: [Strike]
    switch own.way {
    case .few, .tones: free = each(0.5) { near($0.tones, 60 + Int($1 * 2) % 24) }
    case .altered: free = each(0.5) { near($0.altered.isEmpty ? $0.scale : $0.altered, 60 + Int($1 * 2) % 24) }
    case .scale: free = each(0.5) { near($0.scale, 60 + Int($1 * 2) % 24) }
    case .guide: free = own.moments.flatMap { m in [Strike(key: near(m.guide), beat: m.from, end: m.from + 0.9), Strike(key: near(m.scale, 76), beat: m.from + 1, end: m.to - 0.1)] }
    case .fours: free = stride(from: 0.0, to: own.beats, by: 1).filter(own.isUsers).map { Strike(key: near(own.moments[own.moment(at: $0)].scale), beat: $0, end: $0 + 0.9) }
    case .motif:
        free = (0..<own.bars).flatMap { bar -> [Strike] in
            var out: [Strike] = []
            for (index, beat) in own.motif!.beats.enumerated() {
                let at = Double(4 * bar) + beat, scale = own.moments[own.moment(at: at)].scale
                guard let last = out.last else { out.append(Strike(key: near(scale, 74), beat: at, end: at + 0.4)); continue }
                let way = own.motif!.steps[index] - own.motif!.steps[index - 1]
                out.append(Strike(key: way > 0 ? (last.key + 1...100).first { scale.contains($0 % 12) }! : way < 0 ? (40..<last.key).last { scale.contains($0 % 12) }! : last.key, beat: at, end: at + 0.4))
            }
            return out
        }
    }
    return copy + free.filter { $0.beat >= own.copied }
}

/// How an exercise is played: by the rules, with so many keys that do not fit, too little to say anything, not at all.
enum Play { case exact, wrong(Int), little, nothing }
/// The hits, and the chords over which a key was changed.
func played(_ own: SoloExercise, _ way: Play) -> (hits: [Strike], wrong: Set<Int>) {
    var hits = exact(own), wrong: Set<Int> = []
    let count = own.progression.chords.count
    switch way {
    case .exact: break
    case .nothing: hits = []
    case .little: hits = Array(hits.prefix(1))
    case .wrong(let many):
        // In the middle of a chord, so that it belongs to no other one, and no half step from the next note.
        let open = hits.indices.filter { index in
            let own = own.moments[own.moment(at: hits[index].beat)]
            return hits[index].beat - own.from >= 1 && own.to - hits[index].beat >= 1
        }
        for index in Set((0..<many).map { open[$0 * open.count / many] }).sorted() {
            let next = index + 1 < hits.count ? hits[index + 1].key : 0
            guard let key = (55...90).filter({ !own.fits($0, at: hits[index].beat) && abs($0 - next) != 1 }).min(by: { abs($0 - hits[index].key) < abs($1 - hits[index].key) }) else { continue }
            hits[index] = Strike(key: key, beat: hits[index].beat, end: hits[index].end)
            wrong.insert(own.moment(at: hits[index].beat) % count)
        }
    }
    return (hits, wrong)
}

/// A page with Improvisation on it: the clock, the hands, and what `WorkPage` does with the engine.
@MainActor final class Page {
    let trainer: Soloist, player: Player, statistics: Statistics
    var settings: Settings
    /// How the exercise is played that is counted off next.
    var way = Play.exact
    /// Of the last one: when its first bar began, the seconds before something sounded, the keys, the chords with a wrong one.
    private(set) var begin = 0.0, waited = 0.0
    private(set) var last: (hits: [Strike], wrong: Set<Int>) = ([], [])
    /// How many were counted off, and how many of them were begun.
    private(set) var counts = 0, begun = 0
    private var queue: [(time: Double, key: Int, down: Bool)] = []
    private var isRunning = true
    /// Looked at after every moment.
    var watch: () -> Void = {}

    init(_ settings: Settings) {
        let (reader, player, statistics, _) = session(.solo, settings)
        (self.settings, self.player, self.statistics) = (settings, player, statistics)
        trainer = Soloist(player, statistics, reader.course)
        trainer.enter()
    }

    func start() { trainer.start(settings, waiting: false) }
    func leave() { trainer.verdict.drop(); trainer.stop(); queue = [] }
    /// Every key goes up in a pause.
    func pause() {
        for key in Set(queue.filter { !$0.down }.map(\.key)) { trainer.key(key, false, at: Clock.now) }
        trainer.toggle()
        queue = []
    }
    /// It is played, or counted off after the last one.
    var goes: Bool { trainer.phase == .playing || trainer.phase == .said && !trainer.verdict.isOpen }

    /// The seconds that belong before the one at hand: as many beats as fill the time that is set, none before what the app plays; between two, `set`, there are two seconds to read.
    func wait(after set: Int? = nil) -> Double {
        let isHeard = trainer.from < 0 && trainer.from == trainer.exercise!.first, own = set ?? settings.countdown
        let count = isHeard ? 0 : Double(own == 0 ? 4 : (own * trainer.tempo + 59) / 60) * 60 / Double(trainer.tempo)
        return count + max(0.1, set.map { isHeard ? Double(max(2, $0)) : 2 - count } ?? settings.countWait)
    }

    /// Until everything whose time has come has run, and what runs waits for its next moment.
    private func rest() async {
        for _ in 0..<20_000 {
            for _ in 0..<8 { await Task.yield() }
            if !Check.waits.values.contains(where: { $0 <= Clock.now }), !Check.waits.isEmpty || trainer.phase == .stopped || trainer.phase == .ready || trainer.verdict.isOpen || trainer.asksDone { return }
        }
        // Nothing more would come of it.
        let own = trainer.exercise
        expect("the engine stands still at \(trainer.phase), beat \(trainer.beat), from \(trainer.from), \(trainer.isFree ? "free tempo" : "with the beat"), \(own.map { "\($0.way) \($0.first) to \($0.opens) to \($0.beats)" } ?? ""), at \(Clock.now), waits \(Check.waits.values.sorted()); \(Log.lines.suffix(6).joined(separator: " | "))", false)
        exit(1)
    }

    private func settle() async {
        await rest()
        let runs = !Notices.shared.holds
        if runs != isRunning {
            isRunning = runs
            if trainer.verdict.isOpen { runs ? trainer.verdict.resume() : trainer.verdict.hold() } else if runs { start() } else if trainer.phase == .playing || trainer.phase == .said { trainer.toggle() }
            await rest()
        }
        if player.performed.count > counts {
            counts = player.performed.count
            waited = player.performed.last!.at! - Clock.now
        }
        if counts > begun, trainer.phase == .playing, let own = trainer.exercise {
            begun = counts
            func seconds(_ beat: Double) -> Double { (own.isSwung ? SoloExercise.swung(beat, settings.solo.swing) : beat) * 60 / Double(trainer.tempo) }
            begin = player.performed.last!.at! - seconds(trainer.from)
            last = played(own, way)
            queue = last.hits.filter { $0.beat > trainer.from - 0.25 }.flatMap { [(begin + seconds($0.beat), $0.key, true), (begin + seconds($0.end!), $0.key, false)] }.sorted { ($0.0, $0.2 ? 1 : 0) < ($1.0, $1.2 ? 1 : 0) }
        }
        watch()
    }

    func go(_ seconds: Double = 3000, until stop: () -> Bool = { false }) async {
        let end = Clock.now + seconds
        await settle()
        while Clock.now < end, !stop() {
            Clock.now = max(Clock.now, min(end, Check.waits.values.min() ?? .infinity, queue.first?.time ?? .infinity))
            while let next = queue.first, next.time <= Clock.now {
                queue.removeFirst()
                if next.down, trainer.verdict.isOpen { trainer.verdict.key(next.key) } else { trainer.key(next.key, next.down, at: next.time, velocity: 60) }
            }
            await settle()
        }
    }
    /// The next exercise is counted off.
    func next() async { let own = begun; await go { begun > own || trainer.phase == .stopped } }
}

/// `tempo`: 0 for the one that is set at first.
@MainActor func setting(_ way: SoloWay?, isAutomatic: Bool, tempo: Int, line: Bool = true, asks: Bool) -> Settings {
    var settings = Settings()
    (settings.autoSolo, settings.solo.keys, settings.solo.order) = (isAutomatic, [MusicKey(rawValue: 7), MusicKey(rawValue: 22), MusicKey(rawValue: 5)], .fourths)
    if let way { (settings.solo.chosen, settings.solo.ways, settings.solo.progressions) = (true, [way], way == .altered ? ["ii7-V7-Imaj7*2"] : ["I-V-vi-IV", "ii7-V7-Imaj7*2"]) }
    if tempo > 0 { (settings.solo.tempo, settings.solo.first, settings.solo.most) = (tempo, tempo, tempo) }
    if !line { (settings.solo.matches, settings.solo.listens) = (0, false) }
    if asks { settings.verdictIn = ["solo"] }
    // Each comes once; what stays until it is right has a part of its own.
    settings.once = true
    return settings
}

let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!)
func files(_ folder: URL) -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() }
/// What the app has written into the folders that are new, once nothing more is added: it writes beside the work. Without the time of day.
@MainActor func kept(since folders: Set<String>) async -> [String] {
    func all() -> [String] {
        files(home).filter { !folders.contains($0) }.flatMap { folder in
            ((FileManager.default.enumerator(at: home.appending(path: folder), includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? []).filter { !$0.hasDirectoryPath }.sorted { $0.path < $1.path }
                .map { $0.lastPathComponent + ": " + ((try? String(contentsOf: $0, encoding: .utf8)) ?? "?").replacing(#/"at":[0-9.]+/#, with: "at") }
        }
    }
    var last = all(), same = 0
    while same < 5 {
        try? await Task.sleep(for: .milliseconds(200))
        let next = all()
        (last, same) = (next, next == last ? same + 1 : 0)
    }
    return last
}

/// Without the verdict, from the same dice: the log, what stands on the page and what is kept.
@MainActor func off() async {
    Log.on = true
    // The rules by themselves.
    for (progression, _) in Progression.ladder(.both) {
        for way in SoloWay.allCases where way.suits(progression) {
            for plan in [nil, SoloExercise.Plan()] {
                let own = SoloExercise(progression, way, in: progression.keys.min { $0.rawValue < $1.rawValue }!, turn: 1, plan: plan)
                for many in [0, 1, 5, 20] {
                    let hits = played(own, many == 0 ? .exact : .wrong(many)).hits + (0..<many).map { _ in Strike(key: 50 + Check.roll(40), beat: Double(Check.roll(Int(4 * own.beats))) / 4) }
                    let result = own.judged(hits.sorted { $0.beat < $1.beat })
                    print("rules \(progression.id) \(way) \(many): \(result.right) of \(result.count), \(result.fits.reduce(0, +)), \(result.text)")
                }
            }
        }
    }
    for (isAutomatic, isCheckUp) in [(false, false), (true, false), (true, true)] {
        UserDefaults.standard.register(defaults: ["checkUp": isCheckUp])
        for way in SoloWay.allCases.map(Optional.some) + [nil] where isAutomatic || way != nil {
            for tempo in [20, 300, 0] {
                (Clock.now, Check.dice, Log.lines) = (1000, UInt64(tempo + 1), [])
                let folders = Set(files(home))
                let page = Page(setting(way, isAutomatic: isAutomatic, tempo: tempo, asks: false)), name = "\(isCheckUp ? "check-up" : isAutomatic ? "automatic" : "chosen") \(way?.rawValue ?? "all") \(tempo)"
                page.start()
                for way in [Play.exact, .wrong(3), .wrong(30), .nothing, .little, .exact] {
                    page.way = way
                    await page.next()
                    guard page.goes else { break }
                    await page.go { page.trainer.phase == .playing }
                    await page.go { page.trainer.phase != .playing }
                    print("\(name): \(page.trainer.exercise.map { "\($0.progression.id) \($0.way) \($0.key.name)" } ?? "none") at \(page.trainer.tempo), \(page.trainer.points) of \(page.trainer.count), \(page.trainer.report ?? "")")
                }
                if isCheckUp { page.trainer.skip(); await page.go(3) }
                page.leave()
                print(Log.lines.map { "\(name) | \($0)" }.joined(separator: "\n"))
                print("\(name) | \(page.player.performed.count) performed, \(page.player.clicks.count) clicks, \(page.player.stops) stops")
                for line in await kept(since: folders) { print("\(name) kept \(line)") }
            }
        }
    }
}

#if true
/// Exercises one after the other, with the verdict right and wrong.
@MainActor func verdicts(_ way: SoloWay?, isAutomatic: Bool, isCheckUp: Bool, tempo: Int, line: Bool = true) async {
    UserDefaults.standard.register(defaults: ["checkUp": isCheckUp])
    var settings = setting(way, isAutomatic: isAutomatic, tempo: tempo, line: line, asks: true)
    // A check-up has a limit of its own.
    settings.placeShare = 95
    let page = Page(settings), trainer = page.trainer, own = trainer.verdict
    let name = "\(isCheckUp ? "check-up" : isAutomatic ? "automatic" : "chosen"), \(way?.name ?? "all")\(line ? "" : " without a line") at \(tempo)"
    var odd: [String] = [], told: [String] = [], asked = 0, met: Set<SoloWay> = [], key: MusicKey?
    var before = (report: trainer.report, count: trainer.count, tempo: trainer.tempo, lines: 0)
    func remember() { before = (trainer.report, trainer.count, trainer.tempo, Log.lines.count) }
    func same(_ when: String) {
        if trainer.report != before.report { odd.append("\(when): the report") }
        if trainer.count != before.count { odd.append("\(when): the share") }
        if trainer.tempo != before.tempo { odd.append("\(when): the tempo") }
        if !trainer.faults.isEmpty { odd.append("\(when): a colour") }
        if let line = Log.lines.dropFirst(before.lines).first(where: { $0.contains("report ") || $0.contains("tempo of") || $0.contains("check-up ") }) { odd.append("\(when): \(line)") }
    }
    (Log.on, Log.lines) = (true, [])
    page.start()
    for (turn, play) in [Play.exact, .wrong(3), .wrong(40), .nothing, .wrong(2), .little, .wrong(40), .exact].enumerated() {
        page.way = play
        await page.next()
        guard trainer.phase != .stopped, let exercise = trainer.exercise else { told.append("over"); break }
        met.insert(exercise.way)
        let wanted = page.wait(after: turn == 0 ? nil : exercise.key.sharps == key?.sharps ? settings.gapSame : settings.gap)
        if abs(page.waited - wanted) > 0.01 { odd.append("\(page.waited) s before it, not \(wanted)") }
        key = exercise.key
        remember()
        page.watch = { if trainer.phase == .playing, own.isOpen { odd.append("asked while it is played") }; if trainer.phase == .playing { same("while it is played") } }
        await page.go { trainer.phase == .playing }
        await page.go { trainer.phase != .playing }
        page.watch = {}
        if case .nothing = play { if own.isOpen { odd.append("nothing played, and asked") }; told.append("nothing: \(trainer.report ?? "")"); continue }
        if case .little = play { if own.isOpen { odd.append("too little played, and asked") }; told.append("little: \(trainer.report ?? "")"); continue }
        guard own.stage == .asked, trainer.phase == .said else { odd.append("not asked: \(trainer.phase)"); break }
        asked += 1
        let begun = page.begun, points = trainer.points, isPlacing = isAutomatic && trainer.course.isPlacing
        await page.go(60)
        if own.stage != .asked || page.begun != begun || trainer.phase != .said { odd.append("goes on without a verdict") }
        same("while it asks")
        trainer.skip()
        if own.stage != .asked || page.begun != begun { odd.append("passed while it asks") }
        // Right and wrong verdicts in turns; the keys that did not fit are marked by the piano or by a tap, all but one of them.
        let result = exercise.judged(page.last.hits), saysCorrect = page.last.wrong.isEmpty || turn == 4
        var marked: Set<Int> = []
        if saysCorrect { own.act(.right) } else {
            own.act(.left)
            if own.stage != .marking { odd.append("Incorrect does not ask where") }
            marked = Set(page.last.wrong.sorted().dropLast(page.last.wrong.count > 1 ? 1 : 0))
            var last: Int?
            for chord in marked.sorted() {
                let key = page.last.hits.first { exercise.moment(at: $0.beat) % exercise.progression.chords.count == chord && !exercise.fits($0.key, at: $0.beat) }!.key
                // The same key once more would move its mark on.
                if turn % 2 == 0 || key == last {
                    own.mark(exercise.place(of: chord)); own.mark(exercise.place(of: chord))
                    if own.marks.contains(exercise.place(of: chord)) { odd.append("a second tap leaves the mark") }
                    own.mark(exercise.place(of: chord))
                } else {
                    var steps = 0
                    repeat { own.key(key); steps += 1 } while steps < 20 && !own.marks.contains(exercise.place(of: chord))
                    if steps == 20 { odd.append("the key \(key) does not find its chord") }
                    last = key
                }
            }
            if Set(own.marks.map(\.note!)) != marked { odd.append("marked \(own.marks.map(\.note!).sorted()), not \(marked.sorted())") }
            same("while it is marked")
            own.act(.confirm)
        }
        guard own.stage == .told, let judged = own.judged else { odd.append("no verdict of the app"); break }
        let share = (trainer.points - points) / Double(max(1, trainer.count - before.count)), red = Set(trainer.faults.filter { $0.value == .wrong }.keys), listed = Set(judged.mistakes.map(\.note!))
        let lines = Log.lines.dropFirst(before.lines), counted = lines.filter { $0.contains("report ") }.count
        if trainer.count <= before.count || counted != 1 { odd.append("counted \(counted) times") }
        if isAutomatic, lines.filter({ $0.contains(isPlacing ? "check-up " : "tempo of") }).isEmpty { odd.append("the course did not hear of it") }
        if judged.isCorrect != (100 * share >= (isPlacing ? 95 : 80) - 1e-6) { odd.append("\(share) is \(judged.isCorrect)") }
        if case .exact = play, exercise.way != .motif, !judged.isCorrect || judged.hasMore { odd.append("all fits, and the app says \(own.said ?? ""), \(trainer.faults)") }
        if (share > 0.9999) != trainer.faults.isEmpty { odd.append("\(share), and the chords \(trainer.faults)") }
        if !page.last.wrong.isSubset(of: red) { odd.append("wrong over \(page.last.wrong.sorted()), shown \(red.sorted()) in \(exercise.way)") }
        if [.few, .tones, .scale, .fours].contains(exercise.way), red != page.last.wrong { odd.append("wrong over \(page.last.wrong.sorted()), and red \(red.sorted()) in \(exercise.way)") }
        if listed != (red.isEmpty ? Set(trainer.faults.keys) : red) { odd.append("the mistakes are not what is red") }
        if !judged.isCorrect, listed.isEmpty { odd.append("incorrect without a mistake") }
        if !saysCorrect, !judged.isCorrect, own.said?.contains("Found \(marked.count) of \(listed.count).") != true { odd.append("\(own.said ?? "") with \(marked.count) of \(listed.count)") }
        if result.fits.count != page.last.hits.count { odd.append("\(result.fits.count) of \(page.last.hits.count) keys judged") }
        told.append("\(own.said ?? "") \(Int((100 * share).rounded()))%")
        let now = trainer.count
        await page.go(1)
        if page.begun != begun { odd.append("goes on while it is told") }
        own.act(.confirm)
        if trainer.count != now { odd.append("counted twice") }
        await page.go(0)
        if trainer.phase == .said, trainer.report?.hasPrefix("You: ") != true { odd.append("the two verdicts do not stay: \(trainer.report ?? "")") }
        if trainer.phase == .said, !trainer.faults.isEmpty { odd.append("the colours stay") }
    }
    page.leave()
    expect("\(name): \(asked) asked\(way == nil ? ", \(met.count) ways" : "")\(odd.isEmpty ? "" : "; " + Array(Set(odd)).sorted().prefix(6).joined(separator: "; ")) [\(told.joined(separator: " | "))]", odd.isEmpty && (asked >= 5 || told.last == "over" && asked > 0))
}

/// The page is left, or a setting changes, before the verdict and after it.
@MainActor func leaving() async {
    for isAutomatic in [false, true] {
        UserDefaults.standard.register(defaults: ["checkUp": false])
        let page = Page(setting(.tones, isAutomatic: isAutomatic, tempo: 300, asks: true)), trainer = page.trainer, name = isAutomatic ? "automatic" : "chosen"
        func reports() -> Int { Log.lines.filter { $0.contains("report ") }.count }
        func now() -> String { trainer.exercise.map { "\($0.progression.id) \($0.way) \($0.key)" } ?? "" }
        (Log.on, Log.lines) = (true, [])
        page.start()
        await page.go { trainer.verdict.isOpen }
        let first = now()
        page.leave()
        expect("\(name), left before the verdict: it counts, once", reports() == 1 && trainer.count > 0 && trainer.phase == .stopped && !trainer.verdict.isOpen)
        page.start(); await page.next()
        expect("\(name), opened again: the next one, and not that one once more", page.goes && (now() != first) && reports() == 1)
        await page.go { trainer.verdict.isOpen }
        trainer.verdict.act(.right)
        page.leave(); page.start(); await page.next()
        expect("\(name), left after the verdict: it counted once, the next one comes", reports() == 2 && page.goes)
        await page.go { trainer.verdict.isOpen }
        // As the page does where a setting changes.
        trainer.verdict.drop(); page.start(); await page.next()
        expect("\(name), a setting changes before the verdict: it counts, the next one comes", reports() == 3 && page.goes)
        await page.go(2)
        let playing = now(), count = trainer.count
        page.leave(); page.start(); await page.next()
        expect("\(name), left in the middle: it does not count, and begins anew", reports() == 3 && trainer.count == count && now() == playing)
        page.leave()
    }
    // In Automatic practice.
    for asks in [true, false] {
        let page = Page(setting(.tones, isAutomatic: true, tempo: 300, asks: asks)), trainer = page.trainer
        var questions: [Int] = []
        trainer.isOver = { questions.append(trainer.count); return questions.count == 2 }
        page.start()
        for _ in 0..<2 {
            await page.go { trainer.verdict.isOpen || trainer.phase != .playing && page.begun > 0 && !asks }
            if asks { trainer.verdict.act(.right); if questions.count == 2 { break }; trainer.verdict.act(.confirm) }
            let count = questions.count
            await page.go { trainer.phase == .playing || trainer.phase == .stopped || questions.count > count }
            if !asks { await page.go { trainer.phase == .playing || trainer.phase == .stopped } }
        }
        await page.go(30)
        expect("automatic practice, \(asks ? "with" : "without") the verdict: asked whether it is over after each one that counted, \(questions), and then it stops", questions.count == 2 && questions[0] > 0 && questions[1] > questions[0] && trainer.phase == .stopped && page.begun == 2)
    }
    // Where both say correct it goes on by itself: by the clock of the Mac.
    let page = Page(setting(.tones, isAutomatic: false, tempo: 300, asks: true)), trainer = page.trainer
    page.start()
    await page.go { trainer.verdict.isOpen }
    let begun = page.begun, from = Date.now
    trainer.verdict.act(.right)
    while trainer.verdict.isOpen, Date.now.timeIntervalSince(from) < 10 { try? await Task.sleep(for: .milliseconds(20)) }
    let after = Date.now.timeIntervalSince(from)
    await page.next()
    expect("both say correct: it goes on by itself after \((10 * after).rounded() / 10) s", after > 1.9 && after < 4 && page.begun == begun + 1)
    page.leave()
}

/// A pause anywhere: it goes on with the bar in which it came, counted off, and what was played before that bar counts once, as without a pause.
@MainActor func pausing() async {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    var odd: [String] = [], count = 0, whole = ""
    for (way, line) in [(SoloWay.tones, true), (.scale, false), (.guide, true), (.fours, false)] {
        for pauses in [[], [0.3], [5.2], [2, 9.7, 10.1], [7.9, 14, 14.6, 23.3]] {
            Check.dice = 7
            let page = Page(setting(way, isAutomatic: false, tempo: 120, line: line, asks: false)), trainer = page.trainer
            page.start()
            await page.go(0)
            for at in pauses {
                let exercise = trainer.exercise!
                guard exercise.first + at < exercise.beats - 1 else { continue }
                await page.go { trainer.beat >= exercise.first + at }
                // The beats that are counted before the player's part are counted anew.
                let isCounted = trainer.beat < 0 && trainer.beat >= -Double(exercise.count), bar = isCounted ? 0 : 4 * (trainer.beat / 4).rounded(.down), begun = page.begun
                page.pause()
                await page.go(5)
                if trainer.from != bar || trainer.phase != .ready || page.begun != begun { odd.append("\(way), paused at \(at): goes on at \(trainer.from), \(trainer.phase)") }
                page.start()
                await page.go(0)
                if trainer.exercise?.key != exercise.key || abs(page.waited - page.wait()) > 0.01 { odd.append("\(way), after the pause at \(at): \(page.waited) s before it, not \(page.wait())") }
                count += 1
            }
            await page.go { trainer.phase != .playing }
            let own = "\(trainer.points.rounded()) of \(trainer.count), \(trainer.report ?? "")"
            if pauses.isEmpty { whole = own } else if own != whole { odd.append("\(way), \(pauses): \(own), without a pause \(whole)") }
            page.leave()
        }
    }
    expect("\(count) pauses: each goes on with its bar, counted off, and the result is that without a pause\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
}

/// What is to be copied or answered stays until it is right once: the round in free tempo asks for no verdict and waits for "Done", each round with the beat asks, and only the
/// first one counts.
@MainActor func rounds() async {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    for (way, line) in [(SoloWay.tones, true), (.fours, false)] {
        for isAutomatic in [false, true] {
            var settings = setting(way, isAutomatic: isAutomatic, tempo: 120, line: line, asks: true); settings.once = false
            let page = Page(settings), trainer = page.trainer, own = trainer.verdict
            var odd: [String] = [], told: [String] = [], count = 0
            func now() -> String { trainer.exercise.map { "\($0.progression.id) \($0.way) \($0.key)" } ?? "" }
            page.way = .wrong(40)
            page.start()
            await page.next()
            let first = now()
            for (round, play) in [Play.wrong(40), .wrong(40), .exact].enumerated() {
                if round > 0 {
                    await page.next()
                    if !trainer.isFree || now() != first { odd.append("before round \(round): \(now()), \(trainer.isFree ? "free" : "with the beat")") }
                    page.watch = { if own.isOpen { odd.append("asked in free tempo") } }
                    await page.go { trainer.asksDone }
                    await page.go(60)
                    page.watch = {}
                    if !trainer.asksDone || trainer.count != count { odd.append("free tempo: \(trainer.phase), \(trainer.count) counted") }
                    page.way = play
                    trainer.done()
                    await page.next()
                }
                if trainer.isFree || now() != first { odd.append("round \(round): \(now()), \(trainer.isFree ? "free" : "with the beat")") }
                await page.go { trainer.phase != .playing }
                guard own.stage == .asked else { odd.append("round \(round) is not asked: \(trainer.phase)"); break }
                own.act(.right)
                told.append(trainer.report ?? "")
                if round == 0 { count = trainer.count } else if trainer.count != count { odd.append("round \(round) counts") }
                own.act(.confirm)
            }
            await page.next()
            if trainer.isFree || now() == first { odd.append("right, and it stays") }
            page.leave()
            expect("\(isAutomatic ? "automatic" : "chosen"), \(way.name): asked with the beat and never in free tempo, the first counts\(odd.isEmpty ? "" : ": \(odd)") [\(told.joined(separator: " | "))]", odd.isEmpty && count > 0 && told.count == 3)
        }
    }
}

/// "I can't play this".
@MainActor func passing() async {
    UserDefaults.standard.register(defaults: ["checkUp": true])
    let page = Page(setting(nil, isAutomatic: true, tempo: 0, asks: true)), trainer = page.trainer
    page.start()
    await page.go(3)
    let first = trainer.exercise.map { "\($0.progression.id) \($0.way) \($0.key)" }, begun = page.begun
    trainer.skip()
    await page.go(0)
    expect("check-up, passed: at once the next one, without a verdict", page.goes && page.begun == begun + 1 && trainer.exercise.map { "\($0.progression.id) \($0.way) \($0.key)" } != first && trainer.count == 0)
    page.leave()
    UserDefaults.standard.register(defaults: ["checkUp": false])
}

/// A message that is due while an exercise is played.
@MainActor func messages() async {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    let notices = Notices.shared
    for asks in [false, true] {
        for holds in [false, true] {
            for tempo in [20, 300] {
                var settings = setting(.tones, isAutomatic: true, tempo: tempo, asks: asks); settings.noticeHolds = holds
                let page = Page(settings), trainer = page.trainer
                var odd: [String] = []
                notices.dismiss(); _ = notices.gap(breakAfter: 0)
                (notices.settings, notices.breakAfter, notices.isAtWork) = (settings, 0, true)
                page.start()
                await page.go(5)
                for id in ["one", "two"] { notices.add(.init(id: id, text: id)) }
                for id in ["one", "two"] {
                    await page.go { trainer.phase == .playing }
                    let begun = page.counts
                    await page.go { if notices.open != nil, trainer.phase == .playing { odd.append("in the middle") }; return trainer.phase != .playing }
                    if asks { trainer.verdict.act(.right); if notices.open != nil { odd.append("beside the verdict") }; trainer.verdict.act(.confirm) }
                    await page.go { notices.open != nil }
                    if notices.open?.id != id { odd.append("\(notices.open?.id ?? "none"), not \(id)") }
                    if holds {
                        await page.go(60)
                        if page.counts != begun || trainer.phase != .ready || trainer.verdict.isOpen { odd.append("does not wait: \(trainer.phase)") }
                        _ = notices.act(.confirm)
                        await page.go(0)
                        if notices.open != nil { odd.append("the next one at the same place") }
                    } else { notices.dismiss() }
                    if page.counts != begun + 1 || !page.goes { odd.append("counted off \(page.counts - begun) times, \(trainer.phase)") }
                    if trainer.exercise != nil, page.waited < page.wait(after: holds ? nil : min(settings.gapSame, settings.gap)) - 0.01 { odd.append("\(page.waited) s before it") }
                }
                page.leave(); notices.dismiss(); _ = notices.gap(breakAfter: 0)
                expect("\(holds ? "pop-ups" : "notices") \(asks ? "after the verdict" : "without the verdict") at \(tempo): one before each count-off, which comes whole and once\(odd.isEmpty ? "" : ": \(Set(odd).sorted())")", odd.isEmpty)
            }
        }
    }
}

/// Whatever is played: what takes something from the share is shown, and nothing else.
@MainActor func rules() {
    var odd: [String] = [], count = 0
    for (progression, _) in Progression.ladder(.both) {
        for way in SoloWay.allCases where way.suits(progression) {
            for plan in [nil, SoloExercise.Plan()] {
                for turn in 0..<3 {
                    let own = SoloExercise(progression, way, in: progression.keys.min { $0.rawValue < $1.rawValue }!, turn: turn, plan: plan)
                    for many in 0..<6 {
                        var hits = played(own, .exact).hits
                        for _ in 0..<many { switch Check.roll(3) {
                        case 0: hits.append(Strike(key: 50 + Check.roll(40), beat: Double(Check.roll(Int(4 * own.beats))) / 4))
                        case 1: hits.remove(at: Check.roll(hits.count))
                        default: let index = Check.roll(hits.count); hits[index] = Strike(key: hits[index].key, beat: hits[index].beat + 0.5, end: hits[index].end)
                        } }
                        hits = hits.filter { $0.beat < own.beats }.sorted { $0.beat < $1.beat }
                        let result = own.judged(hits)
                        count += 1
                        if (result.share > 0.9999) != (result.wrong.isEmpty && result.half.isEmpty) { odd.append("\(progression.id) \(way) \(plan == nil ? "" : "line") \(many): \(result.share), \(result.wrong.count) wrong, \(result.half.count) half") }
                        if result.fits.count != hits.filter({ own.isUsers(max(0, $0.beat)) }).count { odd.append("\(progression.id) \(way): \(result.fits.count) of \(hits.count) judged") }
                    }
                }
            }
        }
    }
    expect("\(count) ways to play: less than all right wherever a chord is marked, and only there\(odd.isEmpty ? "" : ": \(odd.count), \(odd.prefix(8))")", odd.isEmpty)
}
#endif

settle()
let part = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ""
if part == "off" { await off(); exit(0) }
#if true
if part.isEmpty || part == "rules" { rules() }
if part.isEmpty || part == "pages" { await leaving(); await pausing(); await passing(); await messages() }
if part.isEmpty || part == "rounds" { await rounds() }
if part.isEmpty || part == "verdicts" {
    for way in SoloWay.allCases {
        for tempo in [20, 300] {
            await verdicts(way, isAutomatic: false, isCheckUp: false, tempo: tempo)
            await verdicts(way, isAutomatic: true, isCheckUp: false, tempo: tempo)
        }
        await verdicts(way, isAutomatic: false, isCheckUp: false, tempo: 80, line: false)
        await verdicts(way, isAutomatic: true, isCheckUp: true, tempo: 80)
    }
    for tempo in [0, 20, 300] { await verdicts(nil, isAutomatic: true, isCheckUp: true, tempo: tempo) }
}
#endif
print(Check.failed == 0 ? "all right" : "\(Check.failed) BAD")
exit(Check.failed == 0 ? 0 : 1)
