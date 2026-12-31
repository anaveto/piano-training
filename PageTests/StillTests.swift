import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// How long the main thread did not answer, as the app itself asks it (`Watch.beat`), but in the time that its processor worked: a busy Mac makes that no longer.
@MainActor final class Standstill {
    private final class Asked: @unchecked Sendable {
        let main = pthread_mach_thread_np(pthread_self()), lock = NSLock()
        var sent: (work: Double, clock: Double)?, longest = (work: 0.0, clock: 0.0), isOver = false
        /// Seconds that the main thread has worked.
        var work: Double {
            var info = thread_extended_info(), count = mach_msg_type_number_t(MemoryLayout<thread_extended_info>.size / MemoryLayout<natural_t>.size)
            _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { thread_info(main, thread_flavor_t(THREAD_EXTENDED_INFO), $0, &count) } }
            return Double(info.pth_user_time + info.pth_system_time) / 1e9
        }
        func ask() {
            guard lock.withLock({ if sent != nil || isOver { return false }; sent = (work, ProcessInfo.processInfo.systemUptime); return true }) else { return }
            DispatchQueue.main.async { [self] in
                lock.withLock {
                    guard let asked = sent else { return }
                    let one = (work: work - asked.work, clock: ProcessInfo.processInfo.systemUptime - asked.clock)
                    if one.work > longest.work { longest = one }
                    sent = nil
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
    /// The longest one: how long the main thread worked, and how long it took by the clock.
    func end() -> (work: Double, clock: Double) {
        timer.cancel()
        return asked.lock.withLock { asked.isOver = true; return asked.longest }
    }
}

/// Nothing that a finger does keeps the app from answering for longer than its own log lets pass: every page, the settings and their pages, their search, the first exercise of each training.
@MainActor @Suite(.serialized) struct StillTests {
    /// What the log of the app writes down is 0.4 s on the iPad.
    static let most = 0.4

    init() { Drawn.step("silent") }

    /// `then`: how long it is watched after the touch, with nothing asked of the page meanwhile: what a test reads of it takes time, too.
    private func still(_ what: String, _ app: Visit, then seconds: Double = 1.5, _ act: () async throws -> Void) async throws {
        let watch = Standstill()
        try await act()
        try await Task.sleep(for: .seconds(seconds))
        let one = watch.end()
        print("STILL \(Int(1000 * one.work)) ms, by the clock \(Int(1000 * one.clock)) ms: \(what)"); fflush(stdout)
        #expect(one.work < Self.most, "\(what): the app did not answer for \(one.work) s")
        try await app.drawn.settle()
    }
    private func tap(_ name: String, _ app: Visit, begins: Bool = false, then seconds: Double = 1.5, as what: String? = nil) async throws {
        try await app.wait(5, "\(name) cannot be tapped") { app.isReached(app.one(name, .button, begins: begins)) }
        let frame = try #require(app.one(name, .button, begins: begins)).frame
        try await still(what ?? name, app, then: seconds) { try await app.hand.fingerTap(at: CGPoint(x: frame.midX, y: frame.midY)) }
    }

    /// Each training: its page, its settings, its first exercise, the settings over it.
    @Test(arguments: Category.allCases.flatMap(\.places)) func training(_ place: Place) async throws {
        let app = try await Visit(kept: true)
        guard !Store.shared.settings.hidden.contains(place.id) else { return try await app.close() }
        try await app.scroll(to: place.title, .button)
        try await tap(place.title, app, as: "\(place.title) opens")
        guard app.one("Settings", .button) != nil else { return try await app.close() }
        try await tap("Settings", app, as: "\(place.title): the settings open")
        try await tap("Done", app, as: "\(place.title): the settings close")
        for name in ["Start", "Begin"] where app.one(name, .button).map(app.isReached) == true { try await tap(name, app, then: 6, as: "\(place.title): \(name)") }
        if app.one("Settings", .button).map(app.isReached) == true {
            try await tap("Settings", app, as: "\(place.title), at work: the settings open")
            try await tap("Done", app, then: 4, as: "\(place.title), at work: the settings close")
        }
        try await app.close()
    }

    /// The pieces that stand in Learn a piece: each opens, its settings, and it begins.
    @Test func pieces() async throws {
        let app = try await Visit(kept: true)
        for work in Pieces.shared.listed {
            try await app.tap("Learn a piece")
            try await app.scroll(to: work.sheet.title, .button, begins: true)
            try await tap(work.sheet.title, app, begins: true, as: "a piece opens")
            try await tap("Settings", app, as: "a piece: the settings open")
            try await tap("Done", app, as: "a piece: the settings close")
            try await app.back()
            try await app.back()
        }
        for name in ["Repertoire", "Statistics"] where app.one(name, .button) != nil {
            try await app.scroll(to: name, .button)
            try await tap(name, app, then: 4, as: "\(name) opens, longer")
            try await app.back()
        }
        try await app.close()
    }

    @Test func settings() async throws {
        let app = try await Visit(kept: true)
        try await tap("Settings", app, as: "the settings open")
        let field = try #require(app.drawn.views(UISearchTextField.self).last), frame = field.convert(field.bounds, to: app.drawn.window)
        try await still("the field of the search", app, then: 3) { try await app.hand.fingerTap(at: CGPoint(x: frame.midX, y: frame.midY)) }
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
            for inner in pages(page) {
                try await app.scroll(to: inner.last!, .button)
                try await tap(inner.last!, app, as: "Settings › " + inner.joined(separator: " › "))
                try await app.back()
            }
            try await app.back()
        }
        try await app.close()
    }
}
