import SwiftUI
import Testing
@testable import PianoTraining

/// Every page that opens from the first one, with its settings, upright and across, from its top to its end: nothing that can be tapped covers another or hangs over the edge.
@MainActor @Suite(.serialized, .shown) struct PagesTests {
    nonisolated static let places = Category.allCases.flatMap(\.places)

    @Test(arguments: [Drawn.upright, Drawn.across]) func home(_ size: CGSize) async throws {
        try await look(HomeView(courses: .shared), size, "Automatic practice")
    }

    @Test(arguments: places, [Drawn.upright, Drawn.across]) func page(_ place: Place, _ size: CGSize) async throws {
        let places = try #require(Category.allCases.first { $0.places.contains(place) }).places
        // Behind the first page, so that its bar has the way back.
        try await look(NavigationStack(path: .constant([place])) { Color.paper.navigationDestination(for: Place.self) { CategoryPage(places: places, courses: .shared, place: $0) } }, size, "Settings")
    }

    @Test(arguments: [nil] + places, [Drawn.upright, Drawn.across]) func settings(_ place: Place?, _ size: CGSize) async throws {
        try await look(Color.paper.sheet(isPresented: .constant(true)) { SettingsMenu(subject: place?.subject, page: place == .repertoire ? "Repertoire" : place == .freePlay ? "Sound and keyboard" : place == .site(.factory) ? "Pedals" : nil) }, size, "Done")
    }

    /// Beside another app and with large text: no word is cut or broken.
    nonisolated static let tight: [(CGSize, DynamicTypeSize)] = [(CGSize(width: 400, height: 1180), .large), (CGSize(width: 400, height: 1180), .accessibility5), (CGSize(width: 585, height: 820), .xxxLarge), (CGSize(width: 585, height: 820), .accessibility5), (Drawn.upright, .accessibility3), (Drawn.across, .accessibility5)]

    @Test(arguments: [nil] + places, tight) func wholeWords(_ place: Place?, _ room: (CGSize, DynamicTypeSize)) async throws {
        let pages: [AnyView] = place.map { place in
            let places = Category.allCases.first { $0.places.contains(place) }!.places
            return [AnyView(NavigationStack(path: .constant([place])) { Color.paper.navigationDestination(for: Place.self) { CategoryPage(places: places, courses: .shared, place: $0) } }),
                    AnyView(Color.paper.sheet(isPresented: .constant(true)) { SettingsMenu(subject: place.subject, page: place == .repertoire ? "Repertoire" : nil) })]
        } ?? [AnyView(HomeView(courses: .shared)), AnyView(Color.paper.sheet(isPresented: .constant(true)) { SettingsMenu(subject: nil, page: nil) })]
        for page in pages {
            let drawn = Drawn(page, room.0); defer { drawn.close() }
            drawn.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(room.1)
            if room.0.width < 600 { drawn.window.traitOverrides.horizontalSizeClass = .compact }
            var isPictured = false
            let cut = try await drawn.cutWords { screen in
                let faults = drawn.faults
                if !isPictured, !faults.isEmpty, let own = drawn.picture.pngData() { Attachment.record([UInt8](own), named: "over \(place?.title ?? "Home") \(Int(room.0.width)) \(room.1).png"); isPictured = true }
                #expect(faults.isEmpty, "screen \(screen)")
            }
            #expect(cut.isEmpty, "\(cut.sorted())")
        }
    }

    /// After months of practice the numbers are long and many patterns have mistakes: what is learned and the table of mistakes stay whole, beside another app and with larger text, too.
    @Test(arguments: [820.0, 744, 585, 400, 375], [DynamicTypeSize.large, .xxLarge, .accessibility5]) func longNumbers(_ width: Double, _ type: DynamicTypeSize) async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString), days = folder.appending(path: "statistics")
        try FileManager.default.createDirectory(at: days, withIntermediateDirectories: true)
        let chords = Course(.chords, Settings(), folder.appending(path: "new")).path, patterns = Course(.technique, Settings(), folder.appending(path: "new")).path
        var items: [String: Course.Item] = [:]
        for chord in chords.prefix(1111) { items[chord] = Course.Item(); items[chord]!.stage = .known; items[chord]!.due = 99_999 }
        let known = try JSONSerialization.jsonObject(with: JSONEncoder().encode(items))
        try JSONSerialization.data(withJSONObject: ["version": 3, "asked": 9999, "times": [], "seen": [], "isPlaced": true, "items": known] as [String: Any]).write(to: folder.appending(path: "chords.json"))
        let answers = (0..<30).map { ("keys \($0)", Tally(points: 1357.5 + Double($0), count: 2196)) } + patterns.enumerated().filter { $0.offset % 7 == 0 }.map { ("technique \($0.element)", Tally(points: 106.5, count: 1233)) }
        try JSONEncoder().encode(Dictionary(answers) { first, _ in first }).write(to: days.appending(path: Statistics.name(Statistics.last(1)[0]) + ".json"))
        let course = Course(.chords, Settings(), folder), statistics = Statistics(days)
        #expect(course.standing.count > 30 && statistics.allTime(.technique).count > 8, "\(course.standing), \(statistics.allTime(.technique).count) patterns")
        let drawn = Drawn(PaperList {
            Section { CourseView(course: course) }
            ForEach([Subject.keys, .technique], id: \.self) { subject in Section { ErrorsView(subject: subject, rows: 12, color: .red, showsProgress: .constant(false), showsAll: .constant(true)) } }
        }.font(.title3).environment(statistics), CGSize(width: width, height: 1180)); defer { drawn.close() }
        drawn.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(type)
        if width < 600 { drawn.window.traitOverrides.horizontalSizeClass = .compact }
        let cut = try await drawn.cutWords { _ in }
        #expect(cut.isEmpty, "\(cut.sorted())")
    }

    /// A name of one long word, a sentence and the sets of keys, each with something to tap beside it.
    private func rows(_ width: Double, _ type: DynamicTypeSize) -> Drawn {
        let drawn = Drawn(PaperList {
            Beside { Text("Improvisation") } content: { Button("Choose chords") {} }
            Beside { Text("These pieces were read from the page. Take away what is not in the book.") } content: { Button("Done") {}.buttonStyle(.main) }
            KeyPicker("Notes asked", "Which of the 12 notes come, in every octave of the range.", keys: .constant([]))
        }.font(.title3).buttonStyle(.borderless), CGSize(width: width, height: 1180))
        drawn.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(type)
        if width < 600 { drawn.window.traitOverrides.horizontalSizeClass = .compact }
        return drawn
    }
    /// Neither the words nor the button break or leave the window: where there is no room for both it stands below them.
    @Test(arguments: [375.0, 585, 820], [DynamicTypeSize.xSmall, .large, .xxxLarge, .accessibility5]) func wordsBesideAButton(_ width: Double, _ type: DynamicTypeSize) async throws {
        let drawn = rows(width, type); defer { drawn.close() }
        let cut = try await drawn.cutWords { screen in #expect(drawn.faults.isEmpty, "screen \(screen)") }
        #expect(cut.isEmpty, "\(cut.sorted())")
    }
    /// With room for both the button stands at the end of the row.
    @Test func aButtonBesideItsWords() async throws {
        let drawn = rows(820, .large); defer { drawn.close() }
        try await drawn.settle()
        let found = drawn.controls.filter { ["Choose chords", "Done", "Notes asked, None"].contains($0.name) }
        #expect(found.count == 3 && found.allSatisfy { $0.frame.maxX > 740 }, "\(found)")
    }

    /// The look for cut words sees them: a guard that finds nothing anywhere would tell nothing.
    @Test func cutWordsAreSeen() async throws {
        let drawn = Drawn(VStack {
            Text("Whole")
            Text("12:13 to 14:15").lineLimit(1).frame(width: 60)
            Text("Improvisation").frame(width: 50)
            Text("Small").lineLimit(1).minimumScaleFactor(0.3).frame(width: 30)
            Button("Scales and exercises") {}.lineLimit(1).frame(width: 90)
        }, Drawn.upright)
        try await drawn.settle()
        let cut = drawn.seen, whole = Set(cut.filter { !$0.contains("|") })
        // The narrow one breaks at each of its lines.
        #expect(whole == Set(["12:13 to 14:15", "Scales and exercises"]) && cut.contains { $0.contains("|") }, "\(cut)")
        drawn.forget()
        drawn.close()
    }

    /// `known`: a button that shows that it is the page.
    private func look(_ page: some View, _ size: CGSize, _ known: String) async throws {
        let drawn = Drawn(page, size); defer { drawn.close() }
        try await drawn.through { screen in
            if screen == 1 { #expect(drawn.controls.contains { $0.name == known }) }
            #expect(drawn.faults.isEmpty, "screen \(screen)")
        }
    }
}
