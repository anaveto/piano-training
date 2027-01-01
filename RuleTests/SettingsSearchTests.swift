import Foundation
import os
import Testing

/// Each setting is found by its words and leads to its row.
@MainActor @Suite(.serialized) struct SettingsSearchTests {
    init() { begin() }

    /// The search takes seconds to get ready in a build of the tests: once for the settings of the first start, once for others.
    private static var ready: [Bool: Desk] = [:]
    /// `isOther`: the metronome and its ticks between beats are off, and the chords are chosen by hand.
    private func desk(isOther: Bool = false) async -> Desk {
        let menu = OpenMenu { if isOther { ($0.metronome, $0.divides, $0.autoChords) = (false, false, false) } }
        if let ready = Self.ready[isOther] {
            (ready.path, ready.sought) = ([], nil)
            return ready
        }
        let desk = Desk(menu.pages, at: nil)
        await desk.renew()
        Self.ready[isOther] = desk
        return desk
    }

    // MARK: What is found

    /// A name, a part of one, another word and a mistyped one, and a setting by what a player calls it: among the first rows.
    @Test(arguments: [("Beat volume", "Beat volume"), ("staccato", "Staccato: held for at most"), ("beep", "iPad beat sound"), ("time signature", "Listen time signature"), ("metronme", "Metronome"),
                      ("Show them after", "Show them after"), ("Cm7♭5", "Cm7♭5"), ("bigger notes", "Size of the music"), ("quavers", "Eighths")])
    func isFound(_ text: String, _ name: String) async throws {
        let found = try #require(await desk().found(text))
        #expect(found.prefix(12).contains { $0.words.name.hasPrefix(name) }, "\(found.prefix(12).map(\.id))")
    }
    @Test func nothingIsFound() async { #expect(await desk().found("xylophone")?.map(\.id) == []) }

    /// Until it is ready the page waits, and does not say that there is nothing.
    @Test func nothingIsSaidBeforeItIsReady() { #expect(Desk(OpenMenu().pages, at: nil).found("staccato") == nil) }

    /// A setting with an explanation has words that a player types for it, in PianoTraining/Meaning.words, and they find it. Here each fiftieth of them, all in tools/check-search.swift.
    @Test func everySettingHasWords() async {
        let all = await desk().nodes.map(\.findable).filter { $0.place.last != "Order" }
        let silent = Set(all.filter { $0.about != nil && Meaning.searches[$0.name] == nil }.map(\.name)).sorted()
        #expect(silent.isEmpty, "a line for each in PianoTraining/Meaning.words: \(silent)")
        let finder = Finder(all), there = Set(all.map(\.name))
        let known = Meaning.searches.filter { there.contains($0.key) }.sorted { $0.key < $1.key }.flatMap { one in one.value.flatMap(\.words).map { (one.key, $0) } }
        let lost = stride(from: 0, to: known.count, by: 50).map { known[$0] }.filter { name, words in !finder.find(words).prefix(10).contains { $0.name == name } }
        #expect(known.count > 6000 && lost.count < 3, "not found: \(lost)")
    }

    /// The entries of the lists are gathered for a search alone: a page that opens does not wait for tens of thousands.
    @Test func theListsAreGatheredForTheSearch() async {
        let pages = OpenMenu().pages
        #expect(!pages.nodes.contains { $0.words.name == "Cm7♭5" })
        #expect(pages.all.contains { $0.words.name == "Cm7♭5" })
        #expect(!pages.nodes.contains { $0.words.name == "Cm7♭5" })
    }

    // MARK: Where it leads

    /// Every row, page and entry there is: its page can be opened, and what lights up there is on it.
    @Test(arguments: [false, true]) func everythingLeadsToItsPlace(_ isOther: Bool) async {
        let desk = await desk(isOther: isOther), pages = OpenMenu { $0 = Store.shared.settings }.pages
        let keys = Dictionary(grouping: desk.nodes, by: \.place).mapValues { Set($0.map(\.key)) }
        var opens: [[String]: Bool] = [:]
        let lost = desk.nodes.filter { node in
            desk.go(to: node)
            let page = desk.path.last ?? []
            let isPage = opens[page] ?? (page.isEmpty || pages.page(at: page, under: []) != nil)
            opens[page] = isPage
            return !isPage || desk.sought.map { $0.place != page || keys[page]?.contains($0.name) != true } ?? (node.open == nil)
        }
        #expect(lost.map(\.id) == [])
    }

    private func go(_ id: String, isOther: Bool = false) async throws -> Desk {
        let desk = await desk(isOther: isOther)
        desk.go(to: try #require(desk.byID[id], "\(id) is no setting"))
        return desk
    }

    /// The way back goes up through each page above it.
    @Test(arguments: [("Staccato: held for at most", ["Strictness"]), ("Repeats as printed", ["Learn a piece"]), ("Minor third", ["Transposing at sight", "Music and distances"])])
    func aRow(_ name: String, _ pages: [String]) async throws {
        let desk = await desk()
        let node = try #require(desk.nodes.first { $0.words.name == name && $0.place == pages })
        desk.go(to: node)
        #expect(desk.path == pages.indices.map { Array(pages[...$0]) })
        #expect(desk.sought == Desk.Sought(place: pages, name: name))
        // Lit on its own page alone.
        #expect(desk.sought(on: pages) == name && desk.sought(on: []) == nil && desk.sought(on: ["Rhythm"]) == nil)
    }
    /// A row of the first page needs no way.
    @Test func aRowOfTheFirstPage() async throws {
        let desk = try await go("Animations")
        #expect(desk.path.isEmpty && desk.sought == Desk.Sought(place: [], name: "Animations"))
    }
    /// A page opens itself, and nothing on it is lit.
    @Test func aPage() async throws {
        let desk = try await go("Rhythm › Order")
        #expect(desk.path == [["Rhythm"], ["Rhythm", "Order"]] && desk.sought == nil)
    }
    /// A name that stands twice on a page: the search tells the section and lights the right one.
    @Test func aNameThatStandsTwice() async throws {
        let desk = try await go("Home screen and daily targets › Daily targets › Rhythm")
        #expect(desk.path == [["Home screen and daily targets"]] && desk.sought?.name == "Daily targetsRhythm")
    }

    /// Behind a switch that is off it leads to the switch, and says so.
    @Test func behindASwitch() async throws {
        let desk = try await go("Count-off and metronome › Ticks between beats below", isOther: true)
        #expect(desk.byID["Count-off and metronome › Ticks between beats below"]?.needs?.told == "with “Ticks between slow beats” on")
        #expect(desk.path == [["Count-off and metronome"]] && desk.sought?.name == "Ticks between slow beats")
    }
    /// Once that is on, it leads to the row.
    @Test func behindASwitchThatIsOn() async throws {
        #expect(try await go("Count-off and metronome › Ticks between beats below").sought?.name == "Ticks between beats below")
    }
    /// Turned on since the last search, it is named no longer, and the page that shows what was found is told.
    @Test func aSwitchThatWasTurnedOn() async {
        let desk = Desk(OpenMenu { $0.divides = false }.pages, at: nil), name = "Ticks between beats below"
        func needs() -> String? { desk.found(name)?.first { $0.words.name == name }?.needs?.told }
        await desk.renew()
        #expect(needs() == "with “Ticks between slow beats” on")
        let told = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking { _ = needs() } onChange: { told.withLock { $0 = true } }
        Store.shared.settings.divides = true
        await desk.renew()
        #expect(told.withLock { $0 } && needs() == nil)
    }
    /// The switch itself stands in a section with a name.
    @Test func behindASwitchOfASection() async throws {
        let desk = try await go("Chord notation › Without “Automatic” › Most frequent chords", isOther: true)
        #expect(desk.path == [["Chord notation"]] && desk.sought?.name == "Without “Automatic”Chords from")
    }

    /// The metronome is switched on another page than the bars without it: there it leads.
    @Test(arguments: ["Sight reading", "Learn a piece"]) func behindASwitchOfAnotherPage(_ page: String) async throws {
        let desk = try await go(page + " › Bars without the metronome", isOther: true)
        #expect(desk.path == [["Count-off and metronome"]] && desk.sought == Desk.Sought(place: ["Count-off and metronome"], name: "Metronome"))
    }

    // MARK: The pages

    /// From a training it opens at the page of that one, and leads up to the whole menu.
    @Test(arguments: Subject.there.map(\.title) + ["Repertoire"]) func opensAtItsTraining(_ title: String) {
        let pages = OpenMenu().pages
        #expect(Desk(pages, at: title).path == [[title]])
        #expect(pages.page(at: [title], under: []) != nil)
    }
    @Test func opensAtItsTop() {
        let menu = OpenMenu()
        #expect(Desk(menu.pages, at: nil).path.isEmpty)
        #expect(menu.names("").prefix(1) == ["Automatic practice"])
        #expect(Set(menu.names("")).isSuperset(of: ["Home screen and daily targets", "Sound and keyboard", "Breaks and messages", "Your own verdict first"] + Subject.there.map(\.title)))
    }
    /// A page behind a choice of just before is there; one that is no longer, and one that there never was, are not.
    @Test func thePagesOfNow() {
        let pages = OpenMenu().pages
        #expect(pages.page(at: ["Sight reading", "Keys"], under: []) == nil)
        Store.shared.settings.autoKeys = false
        #expect(pages.page(at: ["Sight reading", "Keys"], under: []) != nil)
        #expect(pages.page(at: ["Sight reading", "Key"], under: []) == nil && pages.page(at: ["Keys"], under: []) == nil && pages.page(at: [], under: []) == nil)
    }

    /// What was changed holds in every training as soon as it rests.
    @Test func aChangeHoldsInAllTrainings() {
        let menu = OpenMenu { ($0.autoFrequent, $0.practiceBack) = (5, 40) }
        defer { Courses.shared.adopt(Settings()) }
        Desk(menu.pages, at: nil).adopt(nil)
        #expect(Courses.shared.chords.path.count == 5)
        #expect(Returning.shared.share == 40)
    }

    /// An order may have two of one name: the search leads to the first.
    @Test func ofTwoTheFirst() {
        let nodes = [Leaf("C", also: ["one"]), Leaf("D"), Leaf("C", also: ["two"])].once
        #expect(nodes.map(\.words.name) == ["C", "D"] && nodes[0].also == ["one"])
    }
}
