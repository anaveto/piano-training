import AppKit
import SwiftUI
// The bars of the last seven days are drawn anew when minutes are added while another page stands before them: the picture is the same as
// that of a first page opened afterwards. Run by tools/check-week.sh. The window stands far outside
// every screen: without one the bars are always drawn anew.

final class Courses {}

/// What the week asks of the app's own Statistics, under the same names.
@MainActor @Observable final class Statistics {
    private(set) var times: [String: [String: Double]]
    init(_ times: [String: [String: Double]]) { self.times = times }
    static func name(_ day: Date) -> String { day.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()) }
    static func date(_ name: String) -> Date? { try? Date(name + "T00:00:00Z", strategy: .iso8601).addingTimeInterval(-Double(TimeZone.current.secondsFromGMT())) }
    static func last(_ count: Int, now: Date? = nil) -> [Date] {
        let today = Calendar.current.startOfDay(for: now ?? .now)
        return (0..<count).reversed().map { Calendar.current.date(byAdding: .day, value: -$0, to: today)! }
    }
    func seconds(_ subject: Subject, on day: Date) -> Double { times[Self.name(day)]?[subject.rawValue] ?? 0 }
    func target(_ subject: Subject) -> Double? { nil }
    func isReached(_ subject: Subject, on day: Date) -> Bool { false }
    func add(_ subject: String, _ seconds: Double) { times[Self.name(Self.last(1)[0]), default: [:]][subject, default: 0] += seconds }
}

@Observable final class Way { var path: [Int] = [] }

struct Home: View {
    @Environment(Statistics.self) private var statistics
    @Bindable var way: Way
    var body: some View {
        NavigationStack(path: $way.path) {
            // Laid out as the first page does it.
            GeometryReader { area in
                ScrollView {
                    VStack(spacing: 20) {
                        VStack { Text("Automatic practice") }
                        WeekView(wrong: .red, courses: Courses(), subjects: Subject.there.filter { $0 != .passages }, isOpen: .constant(true)).frame(maxHeight: 480)
                    }
                    .padding(24).frame(minHeight: area.size.height)
                }
            }
            .background(Color.paper)
                .navigationDestination(for: Int.self) { _ in Text("Practice, \(statistics.times.count)") }
        }
    }
}

@MainActor final class Page {
    let way = Way(), statistics: Statistics, window: NSWindow, view: NSView
    init(_ times: [String: [String: Double]]) {
        statistics = Statistics(times)
        window = NSWindow(contentRect: NSRect(x: -30000, y: -30000, width: 820, height: 1100), styleMask: .borderless, backing: .buffered, defer: false)
        let host = NSHostingView(rootView: Home(way: way).environment(statistics).environment(\.colorScheme, .light)); host.sizingOptions = []; host.frame = NSRect(x: 0, y: 0, width: 820, height: 1100)
        view = host; window.contentView = host; window.orderBack(nil)
    }
    func picture() -> NSBitmapImageRep {
        let map = view.bitmapImageRepForCachingDisplay(in: view.bounds)!; view.cacheDisplay(in: view.bounds, to: map); return map
    }
}

/// How many points of the two pictures differ, of a hundred thousand.
func difference(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Int {
    let count = a.bytesPerRow * a.pixelsHigh
    return (0..<count).reduce(0) { $0 + (abs(Int(a.bitmapData![$1]) - Int(b.bitmapData![$1])) > 24 ? 1 : 0) } * 100_000 / count
}

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.prohibited)
    Task { @MainActor in
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        let days = Statistics.last(3).map(Statistics.name)
        var failed = false
        for (name, today) in [("three trainings", ["keys": 420.0, "notes": 300, "chords": 95]), ("eight trainings", ["keys": 420, "notes": 300, "chords": 295, "theory": 340, "rhythm": 500, "technique": 610, "leads": 200, "harmony": 275])] {
            let before = [days[0]: ["keys": 733.0, "notes": 545, "chords": 585], days[1]: today.mapValues { $0 * 1.2 }]
            let page = Page(before), after = Page(before.merging([days[2]: today]) { $1 })
            await pause(1); let empty = page.picture()
            // A minute first, then the rest, each time with the other page in front.
            @MainActor func other(_ isShown: Bool) async { page.way.path = isShown ? [1] : []; await pause(1.5) }
            let first = today.keys.sorted()[0]
            await other(true); page.statistics.add(first, 60); await other(false); await other(true)
            for (subject, seconds) in today { for _ in 0..<4 { page.statistics.add(subject, (seconds - (subject == first ? 60 : 0)) / 4); await pause(0.05) } }
            await pause(0.7); await other(false)
            let off = difference(page.picture(), after.picture()), grown = difference(empty, after.picture())
            if CommandLine.arguments.count > 1 {
                for (part, map) in [("empty", empty), ("page", page.picture()), ("after", after.picture())] { try! map.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(CommandLine.arguments[1])/\(name)-\(part).png")) }
            }
            print(off < 5 && grown > 50 ? "ok  " : "BAD ", "\(name): \(off) of 100000 points differ from the page opened afterwards, \(grown) from the page before")
            if off >= 5 || grown <= 50 { failed = true }
        }
        exit(failed ? 1 : 0)
    }
    NSApplication.shared.run()
}
