import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// How much the main thread did before it answered again, as the app itself asks it (`Watch.beat`). Counted are its instructions: the same work took the processor 272 ms or 425 on a full Mac, and 7 % more of them at most.
@MainActor final class Standstill {
    /// Of what the main thread did until now: thousand million instructions, and seconds on a processor.
    private struct Work {
        var count = 0.0, time = 0.0
        private typealias Counts = @convention(c) (Int32, UnsafeMutableRawPointer, Int) -> Int32
        /// A call of the Mac's own system: instructions and cycles of the thread that asks.
        private static let counts = unsafeBitCast(dlsym(dlopen(nil, RTLD_NOW), "thread_selfcounts"), to: Counts.self)
        static var now: Work {
            var all: [UInt64] = [0, 0]
            guard counts(1, &all, 16) == 0 else { fatalError("no instructions are counted here") }
            return Work(count: Double(all[0]) / 1e9, time: Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e9)
        }
    }
    private final class Asked: @unchecked Sendable {
        let lock = NSLock()
        var last = Work.now, sent: Double?, longest = (count: 0.0, time: 0.0, clock: 0.0), isOver = false, busy = ProcessInfo.processInfo.systemUptime
        func ask() {
            guard lock.withLock({ if sent != nil || isOver { return false }; sent = ProcessInfo.processInfo.systemUptime; return true }) else { return }
            DispatchQueue.main.async { [self] in
                lock.withLock {
                    guard let asked = sent else { return }
                    let work = Work.now, one = (count: work.count - last.count, time: work.time - last.time, clock: ProcessInfo.processInfo.systemUptime - asked)
                    (last, sent) = (work, nil)
                    if one.count > longest.count { longest = one }
                    // Less than three pictures of the screen: what goes on at rest, a beat or a cursor.
                    if one.time > 0.05 { busy = ProcessInfo.processInfo.systemUptime }
                }
            }
        }
    }
    private let asked = Asked(), timer = DispatchSource.makeTimerSource(queue: .global(qos: .userInteractive))

    init() {
        timer.schedule(deadline: .now(), repeating: 0.01)
        timer.setEventHandler { [asked] in asked.ask() }
        timer.resume()
    }
    /// When something kept the main thread last.
    var busy: Double { asked.lock.withLock { asked.busy } }
    /// The longest one: how many thousand million instructions, how long on a processor, and how long by the clock.
    func end() -> (count: Double, time: Double, clock: Double) {
        timer.cancel()
        return asked.lock.withLock { asked.isOver = true; return asked.longest }
    }
}

/// Nothing that a finger does keeps the app from answering for longer than its own log lets pass: every page, the settings and their pages, their search, the first exercise of each training.
@MainActor @Suite(.serialized, .shown) struct StillTests {
    /// Thousand million instructions. The iPad's log writes down what takes 0.4 s there, and on 2 January 2027 had none of the pages that open, of which the longest takes 8.4 here.
    static let most = 10.0

    init() { Drawn.step("silent") }

    /// It is watched until nothing has kept the app for `calm` seconds, and nothing is asked of the page meanwhile: what a test reads of it takes time, too.
    private func still(_ what: String, _ app: Visit, calm seconds: Double = 1, _ act: () async throws -> Void) async throws {
        let watch = Standstill()
        try await act()
        var busy = watch.busy, since = Patience.now
        try await Patience.wait(60) {
            if watch.busy != busy { (busy, since) = (watch.busy, Patience.now) }
            return Patience.now - since >= seconds
        }
        let one = watch.end()
        print("STILL \(Int(1000 * one.count)) M instructions, \(Int(1000 * one.time)) ms, by the clock \(Int(1000 * one.clock)) ms: \(what)"); fflush(stdout)
        #expect(one.count < Self.most, "\(what): \(one.count) thousand million instructions before the app answered, \(one.time) s")
        try await app.drawn.settle()
    }
    private func tap(_ name: String, _ app: Visit, begins: Bool = false, calm seconds: Double = 1, as what: String? = nil) async throws {
        try await app.wait(5, "\(name) cannot be tapped") { app.isReached(app.one(name, .button, begins: begins)) }
        let frame = try #require(app.one(name, .button, begins: begins)).frame
        try await still(what ?? name, app, calm: seconds) { try await app.hand.fingerTap(at: CGPoint(x: frame.midX, y: frame.midY)) }
    }

    /// The first switch of the page that is open, and the same one back: what stands on the page is reckoned anew with each. On "Areas" that took 2 to 3 seconds on the iPad (2 January 2027).
    private func turnSwitch(_ app: Visit, on page: String) async throws {
        let inside = app.drawn.window.bounds.insetBy(dx: 0, dy: 60)
        let places = app.drawn.views(UISwitch.self).map { $0.convert($0.bounds, to: app.drawn.window) }.filter(inside.contains)
        guard let place = places.min(by: { $0.minY < $1.minY }) else { return }
        for turn in ["a switch", "the switch back"] {
            try await still("\(page): \(turn)", app, calm: 0.5) { try await app.hand.fingerTap(at: CGPoint(x: place.midX, y: place.midY)) }
        }
    }

    private func back(_ app: Visit, as what: String) async throws {
        let frame = try #require(app.wayBack).frame
        try await still(what, app) { try await app.hand.fingerTap(at: CGPoint(x: frame.midX, y: frame.midY)) }
    }

    /// Each training: its page, its settings, its first exercise, the settings over it.
    @Test(arguments: Category.allCases.flatMap(\.places)) func training(_ place: Place) async throws {
        let app = try await Visit(kept: true, reads: false)
        guard !Store.shared.settings.hidden.contains(place.id) else { return try await app.close() }
        try await app.scroll(to: place.title, .button)
        try await tap(place.title, app, as: "\(place.title) opens")
        guard app.one("Settings", .button) != nil else { return try await app.close() }
        try await tap("Settings", app, as: "\(place.title): the settings open")
        try await tap("Done", app, as: "\(place.title): the settings close")
        for name in ["Start", "Begin"] where app.one(name, .button).map({ app.isReached($0) }) == true { try await tap(name, app, calm: 3, as: "\(place.title): \(name)") }
        if app.one("Settings", .button).map({ app.isReached($0) }) == true {
            try await tap("Settings", app, as: "\(place.title), at work: the settings open")
            try await tap("Done", app, calm: 2, as: "\(place.title), at work: the settings close")
        }
        try await app.close()
    }

    /// The pieces that stand in Learn a piece: each opens, its settings, and the way back from it. On the iPad it was the way back that took 1.6 s (30 December).
    @Test func pieces() async throws {
        let app = try await Visit(kept: true, reads: false)
        for work in Pieces.shared.listed {
            try await tap("Learn a piece", app, as: "Learn a piece opens")
            try await app.scroll(to: work.sheet.title, .button, begins: true)
            try await tap(work.sheet.title, app, begins: true, as: "a piece opens")
            try await tap("Settings", app, as: "a piece: the settings open")
            try await tap("Done", app, as: "a piece: the settings close")
            try await back(app, as: "back to Learn a piece")
            try await back(app, as: "back from Learn a piece")
        }
        for name in ["Repertoire", "Statistics"] where app.one(name, .button) != nil {
            try await app.scroll(to: name, .button)
            try await tap(name, app, calm: 2, as: "\(name) opens, longer")
            try await app.back()
        }
        try await app.close()
    }

    /// A hundred days of a hundred exercises each: the history opens, is drawn up, searched and left.
    @Test func history() async throws {
        let folder = emptyFolder(), before = HistoryReader.home
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        HistoryReader.home = folder; defer { HistoryReader.home = before }
        for day in 0..<100 {
            let lines = (0..<100).map { #"{"kind":"reading","at":\#($0),"exercise":"gone\#($0):1-2","key":8,"tempo":72,"share":0.\#($0 % 10),"notes":[[0,67,0,2,0,1,60],[960,69,0,0,0,1,60]],"ends":[960,1440],"metre":[3,4,0],"title":"Waltz \#($0)","wrong":[]}"# }
            try Data(lines.joined(separator: "\n").utf8).write(to: folder.appending(path: Statistics.name(Calendar.current.date(byAdding: .day, value: -day, to: .practice)!) + ".jsonl"))
        }
        let app = try await Visit(kept: true, reads: false)
        try await tap("History", app, calm: 3, as: "the history opens")
        for turn in 1...5 { try await still("the history is drawn up, \(turn)", app) { _ = app.drawn.goOn() } }
        let field = try #require(app.drawn.views(UISearchTextField.self).last), frame = field.convert(field.bounds, to: app.drawn.window)
        try await still("the field of its search", app, calm: 2) { try await app.hand.fingerTap(at: CGPoint(x: frame.midX, y: frame.midY)) }
        for text in ["w", "waltz", "waltz 9"] {
            field.selectAll(nil)
            try await still("\(text) is searched for in the history", app) { try await app.type(text) }
        }
        try await app.close()
    }

    /// Its first exercise and those after it, 0.6 s on the iPad (31 December).
    @Test func automaticPractice() async throws {
        let app = try await Visit(kept: true, reads: false)
        try await tap("Automatic practice", app, calm: 3, as: "Automatic practice opens")
        try await tap("Begin now", app, calm: 3, as: "Automatic practice: the first training")
        try await tap("Begin", app, calm: 3, as: "Automatic practice: the first turn")
        // Fingering has a passage in place of a question. Which of the two stands there is known once the next one has come.
        for turn in 2...4 {
            var next = ""
            try await app.wait(10, "nothing to go on with") {
                next = ["Skip", "Another passage"].first { app.isReached(app.one($0, .button)) } ?? ""
                return !next.isEmpty
            }
            try await tap(next, app, calm: 3, as: "Automatic practice: turn \(turn)")
        }
        try await app.close()
    }

    /// Another keyboard is chosen, and the first one again: 0.7 s on the iPad (1 January 2027).
    @Test func anotherKeyboard() async throws {
        let app = try await Visit(kept: true, reads: false), large = try #require(Drawn.midi.connected)
        Drawn.step("add S"); defer { Drawn.step("remove S") }
        try await app.wait(20, "no small keyboard") { Drawn.midi.new.contains { $0.name == "SMK25Mini" && $0.online } }
        let small = try #require(Drawn.midi.new.first { $0.name == "SMK25Mini" })
        try await still("a small keyboard is chosen", app, calm: 3) { Drawn.midi.select(small) }
        #expect(Drawn.midi.connected?.name == "SMK25Mini")
        try await still("the first keyboard is chosen again", app, calm: 3) { Drawn.midi.select(large) }
        #expect(Drawn.midi.connected?.name == large.name)
        try await app.close()
    }

    @Test func settings() async throws {
        let app = try await Visit(kept: true, reads: false)
        try await tap("Settings", app, as: "the settings open")
        let field = try #require(app.drawn.views(UISearchTextField.self).last), frame = field.convert(field.bounds, to: app.drawn.window)
        try await still("the field of the search", app, calm: 2) { try await app.hand.fingerTap(at: CGPoint(x: frame.midX, y: frame.midY)) }
        for text in ["m", "metro", "metronome", "Cm7"] {
            field.selectAll(nil)
            try await still("\(text) is searched for", app) { try await app.type(text) }
        }
        app.drawn.window.rootViewController?.dismiss(animated: false)
        try await app.drawn.settle()
        try await tap("Settings", app, as: "the settings open once more")
        func pages(_ place: [String]) -> [[String]] {
            let all = SettingsPages(midi: Drawn.midi, player: Drawn.player, statistics: Drawn.statistics).nodes.filter { $0.open != nil && $0.needs == nil && $0.place == place }.map(\.route)
            return all.filter { route in all.filter { $0 == route }.count == 1 }
        }
        for page in pages([]) {
            try await app.scroll(to: page.last!, .button)
            try await tap(page.last!, app, as: "Settings › " + page.joined(separator: " › "))
            try await turnSwitch(app, on: page.last!)
            for inner in pages(page) {
                try await app.scroll(to: inner.last!, .button)
                try await tap(inner.last!, app, as: "Settings › " + inner.joined(separator: " › "))
                try await turnSwitch(app, on: inner.last!)
                try await app.back()
            }
            try await app.back()
        }
        try await app.close()
    }
}
