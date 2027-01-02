import SwiftUI
import Testing
@testable import PianoTraining

/// The minutes and the answers: on the first page with their targets, and on the page of all statistics.
@MainActor @Suite(.serialized, .shown) struct NumbersTests {
    init() { UserDefaults.standard.removeObject(forKey: "targets") }

    /// Seconds of each training by how many days ago, and answers of today by their item.
    private func practised(_ days: [Int: [Subject: Double]] = [:], _ answers: [String: Tally] = [:]) throws -> Statistics {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString), own = folder.appending(path: "statistics")
        func name(_ back: Int) -> String { Statistics.name(Statistics.last(back + 1)[0]) }
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        try JSONEncoder().encode(Dictionary(uniqueKeysWithValues: days.map { back, all in (name(back), Dictionary(uniqueKeysWithValues: all.map { ($0.rawValue, $1) })) })).write(to: folder.appending(path: "times.json"))
        try JSONEncoder().encode(answers).write(to: own.appending(path: name(0) + ".json"))
        return Statistics(own)
    }

    /// A picture for the page of the repository (docs/release.md).
    private func keep(_ app: Visit, _ name: String) { Attachment.record([UInt8](app.drawn.picture.pngData()!), named: name + ".png") }

    private func has(_ app: Visit, _ label: String) -> Bool { app.everything.contains { $0.label == label } }

    /// A target is set in the menu and stands beside the minutes of today; without one and without practice nothing stands there.
    @Test func targets() async throws {
        let app = try await Visit(#"{"homeOpen":["week"]}"#, statistics: practised())
        #expect(has(app, "Today Notes and chords by ear: 0 of 10 min") && has(app, "Today Sight reading: 0 of 10 min") && has(app, "7 days Chord notation: 0 min"))
        try await app.tap("Settings")
        try await app.tap("Home screen and daily targets")
        try await app.jump("10 minutes a day, Sight reading", up: false)
        try await app.see("no target, Sight reading")
        try await app.step("10 minutes a day, Chord notation", up: false, 5)
        try await app.tap("Done")
        try await app.wait(5, "the target is not taken") { has(app, "Today Chord notation: 0 of 5 min") }
        #expect(!app.everything.contains { $0.label!.hasPrefix("Today Sight reading") })
        #expect(UserDefaults.standard.dictionary(forKey: "targets") as? [String: Int] == ["keys": 0, "chords": 5])
        try await app.close()
    }

    /// The minutes of today, full ones, with the target that is reached, and of seven days and no more; the line of each category is as high as the others.
    @Test(arguments: [Drawn.upright, Drawn.across]) func aWeek(_ size: CGSize) async throws {
        UserDefaults.standard.set(["chords": 5], forKey: "targets")
        let all = Dictionary(uniqueKeysWithValues: Subject.there.map { ($0, 480.0) })
        let app = try await Visit(#"{"homeOpen":["week"]}"#, size, statistics: practised([0: [.notes: 430, .chords: 370, .technique: 480], 1: all, 6: [.technique: 1920], 7: [.technique: 6000]]))
        for label in ["Today Notes and chords by ear: 7 of 10 min", "Today Chord notation: 6 of 5 min, reached", "Today Scales and exercises: 8 min", "7 days Scales and exercises: 48 min", "7 days Notes and chords by ear: 15 min"] { #expect(has(app, label), "\(label)") }
        let names = Category.of(Subject.there).map(\.rawValue), lines = names.map { name in app.everything.filter { $0.label == name }.map(\.frame).max { $0.minY < $1.minY }?.height ?? 0 }
        #expect(lines.allSatisfy { $0 > 10 && abs($0 - lines[0]) < 0.6 }, "\(lines)")
        try await app.close()
        guard size == Drawn.across else { return }
        let closed = try await Visit("{}", size, statistics: practised([0: [.notes: 430, .chords: 370, .technique: 480], 1: all, 2: [.keys: 1500, .byEar: 600], 3: [.passages: 1200], 4: all, 6: [.technique: 1920]]))
        #expect(closed.one("Past 7 days: ", begins: true)?.value == "collapsed")
        keep(closed, "home")
        try await closed.close()
    }

    /// The smallest and the largest windows and text, and some between.
    nonisolated static let sizes: [(Double, DynamicTypeSize)] = [(375, .xSmall), (375, .accessibility5), (400, .large), (400, .xxxLarge), (400, .accessibility2), (585, .accessibility2), (820, .large), (820, .accessibility5), (1180, .large), (1180, .accessibility5)]

    /// The names of the trainings, their times and the seven days can be read whole and stand within the window, closed and open; so do the names on the pages of Skills and Statistics.
    @Test(arguments: sizes) func namesAreWhole(_ width: Double, _ type: DynamicTypeSize) async throws {
        UserDefaults.standard.set(["chords": 5], forKey: "targets")
        let all = Dictionary(uniqueKeysWithValues: Subject.there.map { ($0, 4000.0) }), size = CGSize(width: width, height: width == 1180 ? 820 : 1180)
        let statistics = try practised([0: [.notes: 430, .chords: 370, .technique: 4800], 1: all, 6: [.technique: 1920]], ["notes 60": Tally(points: 1, count: 4), "chords C": Tally(points: 3, count: 4)])
        func look(_ page: String, _ app: Visit, _ names: [String]) async throws {
            // Each picture is read while the next one is drawn: reading takes longer than drawing.
            var reads: [Task<String, any Error>] = [], wide: [String] = []
            try await app.drawn.through { screen in
                let picture = app.drawn.picture
                Attachment.record([UInt8](picture.pngData()!), named: "\(page) \(Int(width)) \(type) \(screen).png")
                reads.append(Task { try await picture.words() })
                wide += app.everything.filter { $0.traits.contains(.staticText) && ($0.frame.minX < -1 || $0.frame.maxX > width + 1) }.map(\.label!)
            }
            var read = ""
            // A long name may be parted with a hyphen.
            for own in reads { read += try await own.value.replacingOccurrences(of: "-", with: "") }
            let missing = names.flatMap { $0.components(separatedBy: CharacterSet.letters.inverted) }.filter { $0.count > 2 && !read.contains($0.lowercased()) }
            #expect(missing.isEmpty && !read.contains("…"), "\(page): not read \(Set(missing).sorted()), in \(read)")
            #expect(wide.isEmpty, "\(page): over the edge \(Set(wide).sorted())")
        }
        let names = Subject.there.map(\.title)
        for isOpen in [false, true] {
            let app = try await Visit(isOpen ? #"{"homeOpen":["week"]}"# : "{}", size, type: type, statistics: statistics)
            try await look(isOpen ? "open" : "closed", app, isOpen ? names + Category.of(Subject.there).map(\.rawValue) : ["Today"])
            try await app.close()
        }
        for (name, page) in [("skills", AnyView(SkillsPage(courses: .shared))), ("statistics", AnyView(StatisticsPage(wrong: .red, courses: .shared)))] {
            let app = try await Visit(on: NavigationStack { page }.environment(statistics).environment(\.dynamicTypeSize, type), size)
            try await look(name, app, name == "skills" ? [] : names)
            try await app.close()
        }
    }

    /// Minutes that come in while another page stands before the first one are in its bars on the way back: it looks as if it were opened afterwards.
    @Test(arguments: [[Subject.keys: 420.0, .notes: 300, .chords: 100], [.keys: 420, .notes: 300, .chords: 300, .theory: 340, .rhythm: 500, .technique: 620, .leads: 200, .harmony: 280]])
    func barsBehindAnotherPage(_ today: [Subject: Double]) async throws {
        let statistics = try practised([1: today.mapValues { $0 * 1.2 }, 2: [.keys: 733, .notes: 545, .chords: 585]]), open = #"{"homeOpen":["week"]}"#
        func add(_ subject: Subject, _ seconds: Double) {
            let now = Date.now
            for back in stride(from: seconds, through: 0, by: -20) { statistics.practise(subject, now: now - back) }
            statistics.rest(now: now)
        }
        /// Points that differ, of a hundred thousand.
        func off(_ one: UIImage, _ other: UIImage) -> Int {
            let all = [one, other].map { picture in
                let image = picture.cgImage!, (wide, high) = (image.width, image.height)
                var points = [UInt8](repeating: 0, count: wide * high)
                points.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!.draw(image, in: CGRect(x: 0, y: 0, width: wide, height: high)) }
                return points
            }
            return zip(all[0], all[1]).count { abs(Int($0) - Int($1)) > 12 } * 100_000 / all[0].count
        }
        let app = try await Visit(open, statistics: statistics), before = app.drawn.picture, first = try #require(today.keys.first)
        // A minute first, then the rest, each time with the other page in front.
        for own in [[first: 60], today.merging([first: today[first]! - 60]) { $1 }] {
            try await app.tap("Sight reading")
            try await app.gone("Automatic practice")
            for (subject, seconds) in own { add(subject, seconds) }
            try await app.back()
            try await app.see("Automatic practice")
        }
        try await app.drawn.settle()
        let after = app.drawn.picture
        try await app.close()
        let fresh = try await Visit(open, statistics: statistics), right = fresh.drawn.picture
        #expect(off(after, right) < 5 && off(before, right) > 20, "\(off(after, right)) of 100000 points differ from the page opened afterwards, \(off(before, right)) from the page before")
        for (name, picture) in [("before", before), ("after", after), ("right", right)] { Attachment.record([UInt8](picture.pngData()!), named: "\(today.count) \(name).png") }
        try await fresh.close()
    }

    /// All statistics: the sum of a week, a month, a year and of all time; a training leads to its answers, the most errors first.
    @Test func statistics() async throws {
        var days: [Int: [Subject: Double]] = [10: [.keys: 1200], 100: [.technique: 2400], 500: [.notes: 4800]]
        // Half an hour on each of the last seven days.
        for back in 0..<7 { days[back] = [.technique: 600, .notes: 300 + 60 * Double(back), .keys: 900 - 60 * Double(back)] }
        let app = try await Visit(#"{"homeOpen":["week"]}"#, statistics: practised(days, ["notes 60": Tally(points: 1, count: 4), "notes 62": Tally(points: 3, count: 4)]))
        try await app.scroll(to: "Statistics", .button)
        try await app.tap("Statistics")
        for (span, sum) in [("7 days", "3 h 30 min"), ("30 days", "3 h 50 min"), ("12 months", "4 h 30 min"), ("All time", "5 h 50 min")] {
            try await app.tap(span)
            #expect(app.one(span, [.button, .selected]) != nil)
            func inAll() -> String {
                guard let own = app.one("In all", begins: true)?.frame else { return "" }
                return app.all.filter { $0.frame.midY > own.minY && $0.frame.midY < own.maxY && $0.frame.height < 100 }.map { "\($0.label!) \($0.value ?? "")" }.joined(separator: " | ")
            }
            #expect(inAll().contains(sum), "\(span): \(inAll())")
            if span == "7 days" { keep(app, "statistics") }
        }
        try await app.scroll(to: "Notes and chords by ear: ", .button, begins: true)
        try await app.tap("Notes and chords by ear: ", begins: true)
        try await app.wait(5, "its page") { app.all.contains { $0.label!.lowercased() == "most errors, all time" } }
        #expect(app.all.compactMap(\.label).filter { $0.hasSuffix(" wrong") } == ["C: 3 of 4 wrong", "D: 1 of 4 wrong"])
        try await app.back()
        #expect(app.bar == "Statistics")
        try await app.close()
    }
}
