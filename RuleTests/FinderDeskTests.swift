import Foundation
import Testing

/// The way to a score on the web: which page opens, which words are looked for, and what becomes of the file that is loaded there.
@MainActor struct FinderDeskTests {
    init() {
        begin()
        Scores.none()
        let names = (1...25).map { ["id": "field-\($0)", "c": 1, "t": "Nocturne \($0)", "scores": [["imslp", "Nocturne \($0) (Field, John)"]]] as [String: Any] }
        Repertoire.shared = Repertoire(scratch.appending(path: UUID().uuidString), made(composers: [["name": "Chopin", "given": "Frédéric"], ["name": "Field", "given": "John"], ["name": "Mendelssohn", "given": "Felix"]], works: [
            ["id": "chopin-op9-2", "c": 0, "t": "Nocturne in E-flat major", "n": "Op. 9 No. 2", "scores": [["imslp", "Nocturnes, Op.9 (Chopin, Frédéric)"]]],
            ["id": "chopin-op9-1", "c": 0, "t": "Nocturne in B-flat minor", "n": "Op. 9 No. 1", "scores": [["imslp", "Nocturnes, Op.9 (Chopin, Frédéric)"]]]
        ] + names))
    }

    @MainActor private final class Web { var opened: [URL] = [] }
    private let web = Web()
    private func desk(_ place: ScorePlace, page: String? = nil, museScore: String? = nil, title: String = "Nocturne in E-flat major, Op. 9 No. 2") -> FinderDesk {
        let desk = FinderDesk(ScorePiece(id: "chopin-op9-2", title: title, composer: "Frédéric Chopin", page: page, museScore: museScore), at: place) { [web] in web.opened.append($0) }
        desk.appear()
        return desk
    }
    private let all = "Chopin Nocturne in E-flat major Op. 9 No. 2"

    // MARK: Place and words

    @Test(arguments: [("Nocturnes, Op.9 (Chopin, Frédéric)", "https://imslp.org/wiki/Nocturnes,_Op.9_(Chopin,_Fr%C3%A9d%C3%A9ric)"), ("", "https://imslp.org/wiki/")])
    func theAddressOfAPageAtIMSLP(_ page: String, _ address: String) { #expect(FinderDesk.address(page).absoluteString == address) }

    /// A page that is known opens at once; the words stand there for a search.
    @Test func aKnownPageOpensAtOnce() {
        #expect(desk(.imslp, page: "Nocturnes").address?.absoluteString == "https://imslp.org/wiki/Nocturnes")
        let other = desk(.museScore, museScore: "https://musescore.com/user/1/scores/2")
        #expect(web.opened.map(\.absoluteString) == ["https://imslp.org/wiki/Nocturnes", "https://musescore.com/user/1/scores/2"])
        #expect(other.text == all && other.asked.isEmpty)
    }

    /// Nobody found one that fits: the words are looked for.
    @Test(arguments: ["", nil]) func withoutAVersionAtMuseScoreItIsSearched(_ version: String?) {
        let desk = desk(.museScore, museScore: version)
        #expect(desk.asked == all && web.opened == [ScorePlace.museScore.search(all)].compactMap { $0 } && desk.address == web.opened.first)
    }

    /// The page appears again when another one over it goes.
    @Test func thePageStaysAsItWasLeft() {
        let desk = desk(.mutopia)
        desk.search("Chopin waltz")
        desk.appear()
        #expect(desk.text == "Chopin waltz" && web.opened.count == 2)
    }

    @Test func anotherPlaceLooksForTheSameWords() {
        let desk = desk(.mutopia)
        desk.search("Chopin waltz")
        desk.seen("no matches were found", at: web.opened.last)
        desk.place = .musopen
        desk.begin()
        #expect(web.opened.last == ScorePlace.musopen.search("Chopin waltz") && desk.asked == "Chopin waltz" && desk.vain.isEmpty)
    }

    @Test func theWebOpensNothingWithoutWords() {
        let desk = desk(.mutopia)
        desk.text = ""
        desk.place = .web
        desk.begin()
        #expect(desk.address == nil && web.opened.count == 1)
    }

    @Test func wordsAreTakenWithoutTheirSpaces() {
        let desk = desk(.mutopia)
        desk.search("  Chopin waltz ")
        #expect(desk.text == "Chopin waltz" && web.opened.last == ScorePlace.mutopia.search("Chopin waltz"))
        desk.search("   ")
        #expect(web.opened.count == 2 && desk.asked == "Chopin waltz")
    }

    // MARK: Nothing was found

    /// Fewer words each time, and what found nothing is said.
    @Test func fewerWordsAreLookedForWhereNothingWasFound() {
        let desk = desk(.museScore)
        #expect(desk.failed == nil)
        desk.seen("No results for your words", at: web.opened.last)
        #expect(desk.vain == [all] && desk.asked == "Chopin Nocturne" && desk.text == "Chopin Nocturne" && web.opened.last == ScorePlace.museScore.search("Chopin Nocturne"))
        #expect(desk.failed == "Nothing was found for “\(all)”. These words are looked for now: “Chopin Nocturne”.")
        desk.seen("No results for your words", at: web.opened.last)
        desk.seen("No results for your words", at: web.opened.last)
        #expect(desk.failed == "Nothing was found for “\(all)”, “Chopin Nocturne”, “Nocturne”. Write other words, or choose another place.")
        #expect(web.opened.count == 3 && desk.text == "Nocturne")
        desk.seen("No results for your words", at: web.opened.last)
        #expect(web.opened.count == 3 && desk.vain.count == 3)
    }

    @Test func aPageWithScoresChangesNothing() {
        let desk = desk(.museScore)
        desk.seen("26 scores", at: web.opened.last)
        #expect(desk.vain.isEmpty && web.opened.count == 1)
    }

    /// The user searched on the page itself: the app does not take over.
    @Test(arguments: ["https://musescore.com/sheetmusic?text=waltz", nil]) func aSearchOfTheUsersIsLeftAlone(_ address: String?) {
        let desk = desk(.museScore)
        desk.seen("No results for waltz", at: address.flatMap(URL.init))
        #expect(desk.vain.isEmpty && web.opened.count == 1 && desk.text == all)
    }

    /// A site may write the spaces of its address as "+".
    @Test func theWordsAreFoundInTheAddressOfThePage() {
        let desk = desk(.mutopia)
        desk.seen("no matches were found", at: URL(string: "https://www.mutopiaproject.org/cgibin/make-table.cgi?searchingfor=" + all.replacingOccurrences(of: " ", with: "+")))
        #expect(desk.vain == [all])
    }

    // MARK: IMSLP

    /// Its own page first, and each page once: that of the nocturnes op. 9 is the page of two pieces.
    @Test func thePagesAtIMSLPAreListedByName() async {
        let desk = desk(.imslp)
        await Scores.until { !desk.known.isEmpty }
        #expect(desk.known.first?.page == "Nocturnes, Op.9 (Chopin, Frédéric)" && desk.known.first?.title == "Nocturne in E-flat major, Op. 9 No. 2")
        #expect(Set(desk.known.map(\.page)).count == desk.known.count)
        #expect(desk.address == nil && web.opened.isEmpty)
    }

    /// Of very many no more than can be looked through.
    @Test func twentyPagesAtIMSLPAreEnough() async {
        let desk = FinderDesk(ScorePiece(title: "Nocturne", composer: "John Field"), at: .imslp) { _ in }
        desk.appear()
        await Scores.until { !desk.known.isEmpty }
        #expect(desk.known.count == 20 && desk.known.allSatisfy { $0.composer == "John Field" })
    }

    // MARK: Internet Archive

    /// The title as the piece has it is looked for with all that is known of it; what the user writes, as it stands.
    @Test func theArchiveIsAskedForThePiece() async {
        let desk = FinderDesk(ScorePiece(title: "Nocturne in E-flat major, Op. 9 No. 2", composer: "Frédéric Chopin"), at: .archive) { [web] in web.opened.append($0) }, asked = Questions()
        desk.archive.library = Archived(scans: [("a", "Nocturnes", "Chopin")]).library { asked.add($0) }
        desk.appear()
        await Scores.until { desk.archive.count != nil }
        #expect(asked.all.first?.contains("creator:(chopin)") == true && web.opened.isEmpty && desk.address == nil)
        desk.search("evening waltz")
        await Scores.until { desk.archive.count != nil }
        #expect(asked.all.contains { $0.contains("(evening OR evenings)") && !$0.contains("creator:(") })
    }

    @Test func aFileOfTheArchiveOpensItsPages() async throws {
        let desk = desk(.mutopia), entry = InternetArchive.Entry(id: "a", title: "Nocturnes", composer: "Chopin", year: "1880", pages: 3)
        desk.archive.library = Archived(data: Scores.pages(3)).library()
        desk.load(.init(name: "nocturnes.pdf", size: nil), of: entry)
        await Scores.until { desk.pages != nil || desk.problem != nil }
        #expect(desk.pages?.count == 3 && desk.pages?.name == "nocturnes.pdf" && desk.pages?.place == "Internet Archive" && desk.pages?.piece == "chopin-op9-2")
        desk.pages = nil
        desk.archive.library = Archived(data: Data("gone".utf8)).library()
        desk.load(.init(name: "nocturnes.pdf", size: nil), of: entry)
        await Scores.until { desk.problem != nil }
        #expect(desk.problem == "the pages cannot be opened" && desk.pages == nil)
    }

    // MARK: The file

    /// The pages open; nothing of the download is left.
    @Test func pagesThatAreLoadedOpen() throws {
        let desk = desk(.imslp, page: "Nocturnes"), file = try Scores.file(Scores.pages(2), "IMSLP1.pdf")
        #expect(desk.take(file) == nil && desk.pages?.count == 2 && desk.pages?.place == "IMSLP" && desk.pages?.name == "IMSLP1.pdf")
        #expect(!FileManager.default.fileExists(atPath: file.deletingLastPathComponent().path))
    }

    @Test func notesThatAreLoadedAreAPiece() throws {
        let desk = desk(.museScore), work = try #require(desk.take(Scores.file(Scores.notes(2), "nocturne.musicxml")))
        #expect(work.sheet.title == "Nocturne in E-flat major, Op. 9 No. 2" && Pieces.shared[work.id] != nil && desk.pages == nil && desk.problem == nil)
        #expect(Originals.shared.of(desk.piece).map(\.place) == ["MuseScore"])
    }

    /// Kinds that the app cannot read: which one to choose.
    @Test(arguments: [("a.mscz", "This is a file for the program MuseScore. Choose MusicXML to play and practise, or PDF to print."), ("a.mid", "This is a file for listening. Choose MusicXML to play and practise, or PDF to print."), ("a.MP3", "This is a file for listening. Choose MusicXML to play and practise, or PDF to print.")])
    func aFileOfAnotherKindSaysWhichOneToChoose(_ name: String, _ text: String) throws {
        let desk = desk(.museScore)
        #expect(try desk.take(Scores.file(Data("something".utf8), name)) == nil && desk.problem == text)
    }

    @Test func aFileThatIsNoScoreIsSaid() throws {
        let desk = desk(.web)
        #expect(try desk.take(Scores.file(Data("something".utf8), "a.pdf")) == nil)
        #expect(desk.problem != nil && desk.problem?.contains("listening") == false && Originals.shared.all.isEmpty)
    }

    /// A score is taken by the app; a page, and a score within a page, are shown.
    @Test(arguments: [("application/pdf", "a", true, true, true), ("application/vnd.recordare.musicxml+xml", "a", true, true, true), ("application/octet-stream", "a.MXL", true, true, true), ("", "a.mscz", true, true, true), ("application/zip", "a.zip", true, false, true),
                      ("text/html", "index.html", true, true, false), ("application/pdf", "a.pdf", false, true, false), ("image/png", "a.png", true, true, false)])
    func whatIsLoadedIsTakenOrShown(_ type: String, _ name: String, _ isMain: Bool, _ canShow: Bool, _ isTaken: Bool) { #expect(FinderDesk.takes(type, name, isMain: isMain, canShow: canShow) == isTaken) }

    /// When a file or another page takes the place of one, nothing went wrong.
    @Test func onlyAPageThatIsNotReachedIsAFault() {
        #expect(FinderDesk.isFault(URLError(.notConnectedToInternet) as NSError))
        #expect(!FinderDesk.isFault(URLError(.cancelled) as NSError))
        #expect(!FinderDesk.isFault(NSError(domain: "WebKitErrorDomain", code: 102)))
    }
}

/// What the Internet Archive has of a piece, and how a file comes from it.
@MainActor struct ArchiveSearchTests {
    init() {
        begin()
        Scores.none()
        Repertoire.shared = Repertoire(scratch.appending(path: UUID().uuidString), made(composers: [["name": "Chopin", "given": "Frédéric"], ["name": "Mendelssohn", "given": "Felix"], ["name": "Bach", "given": "Johann Sebastian"]], works: []))
    }

    private let search = ArchiveSearch(), words = ScoreWords(title: "Nocturnes, Op. 27", composer: "Frédéric Chopin")
    private var found: [InternetArchive.Entry] { if case .found(let all) = search.state { all } else { [] } }
    private func entry(_ id: String = "a") -> InternetArchive.Entry { .init(id: id, title: "Nocturnes", composer: "Chopin", year: "1880", pages: 12) }

    /// Its file is named after another composer: it stands last, with a word on it, and does not count.
    @Test func aScanOfAnotherComposerGoesLast() async {
        search.library = Archived(scans: [("a", "Nocturnes, Op. 27", "Chopin"), ("b", "Nocturnes, Op. 27", "Chopin")], files: ["a": ["Mendelssohn songs.pdf"], "b": ["Chopin nocturnes.pdf"]]).library()
        search.look(words)
        await Scores.until { found.allSatisfy { $0.files != nil } && !found.isEmpty }
        #expect(found.map(\.id) == ["b", "a"] && found.map(\.other) == [nil, "Mendelssohn songs.pdf"] && search.count == 1)
    }

    /// Short names of composers are also words.
    @Test func aShortNameSaysNothing() async {
        search.library = Archived(scans: [("a", "Nocturnes", "Chopin")], files: ["a": ["Bach.pdf"]]).library()
        search.look(words)
        await Scores.until { found.first?.files != nil }
        #expect(found.first?.other == nil && search.count == 1)
    }

    /// Whose piece it is nobody knows: no name is wrong.
    @Test func withoutAComposerNoScanIsOfAnother() async {
        search.library = Archived(scans: [("a", "Nocturnes", "Chopin")], files: ["a": ["Mendelssohn songs.pdf"]]).library()
        search.look(ScoreWords(title: "Nocturnes", composer: ""))
        await Scores.until { found.first?.files != nil }
        #expect(found.first?.other == nil)
    }

    /// The names of the first eight are looked at, one entry without an answer does not hold up the others.
    @Test func theFirstEightAreLookedAt() async {
        let scans = (0..<10).map { ("scan\($0)", "Nocturnes", "Chopin") }
        search.library = Archived(scans: scans, files: Dictionary(uniqueKeysWithValues: scans.map { ($0.0, ["Chopin.pdf"]) })).library { if $0.path.contains("scan3") { throw URLError(.timedOut) } }
        search.look(words)
        await Scores.until { found.count { $0.files != nil } == 7 }
        await Scores.until { found.first { $0.id == "scan7" }?.files != nil }
        #expect(found.filter { $0.files != nil }.map(\.id) == ["scan0", "scan1", "scan2", "scan4", "scan5", "scan6", "scan7"] && found.count == 10)
    }

    /// Other words were written before the first answer came.
    @Test func anAnswerToEarlierWordsIsNotShown() async {
        let gate = Questions()
        search.library = Archived(scans: [("old", "Nocturnes", "Chopin")]).library { gate.add($0); await gate.opened() }
        search.look(words)
        await Scores.until { !gate.all.isEmpty }
        search.library = Archived(scans: [("new", "Waltzes", "Chopin")]).library()
        search.look(ScoreWords(title: "Waltzes", composer: "Chopin"))
        await Scores.until { search.count != nil }
        gate.isOpen = true
        await go(0)
        await Scores.until { found.first?.files != nil }
        #expect(found.map(\.id) == ["new"])
    }

    /// Other words were written while a file of the earlier ones was on its way: it does not open any more, and nothing is said of it.
    @Test(arguments: [false, true], [false, true]) func aFileOfEarlierWordsDoesNotOpen(_ isChosen: Bool, _ fails: Bool) async {
        let gate = Questions()
        search.library = Archived(files: ["a": ["one.pdf"]], data: Data("pages".utf8)).library {
            gate.add($0)
            await gate.opened()
            if fails { throw URLError(.timedOut) }
        }
        var came = 0
        if isChosen { search.load(.init(name: "one.pdf", size: nil), of: entry()) { _ in came += 1 } } else { search.open(entry()) { _ in came += 1 } }
        await Scores.until { !gate.all.isEmpty }
        search.library = Archived(scans: [("new", "Waltzes", "Chopin")]).library()
        search.look(ScoreWords(title: "Waltzes", composer: "Chopin"))
        await Scores.until { search.count != nil }
        gate.isOpen = true
        await go(0)
        await Scores.until { found.first?.files != nil }
        #expect(came == 0 && search.opened == nil && search.files.isEmpty && found.map(\.id) == ["new"])
    }

    @Test func itSaysWhenTheArchiveDoesNotAnswer() async {
        search.library = Archived().library { _ in throw URLError(.timedOut) }
        search.look(words)
        await Scores.until { if case .failed = search.state { true } else { false } }
        guard case .failed(let why) = search.state else { Issue.record("\(search.state)"); return }
        #expect(why.hasPrefix("The Internet Archive did not answer: ") && search.count == nil)
    }

    /// The only file comes at once; of several the user chooses, without the one that holds the letters alone.
    @Test func theOnlyFileComesAtOnce() async {
        search.library = Archived(files: ["a": ["one.pdf", "one_text.pdf", "cover.jpg"], "b": ["one.pdf", "two.pdf"], "c": []]).library()
        var came: [String] = []
        search.open(entry("a")) { came.append($0.name) }
        #expect(search.loading == "a")
        await Scores.until { search.loading == nil }
        #expect(came == ["one.pdf"] && search.opened?.id == "a")
        search.open(entry("b")) { came.append($0.name) }
        await Scores.until { search.opened?.id == "b" }
        #expect(came.count == 1 && search.files.map(\.name) == ["one.pdf", "two.pdf"])
        search.open(entry("c")) { came.append($0.name) }
        await Scores.until { search.opened?.id == "c" }
        #expect(came.count == 1 && search.files.isEmpty && search.loading == nil)
    }

    /// The files that are known already are not asked for again.
    @Test func knownFilesNeedNoAnswer() async {
        search.library = Archived().library { _ in throw URLError(.timedOut) }
        var own = entry(), came: [String] = []
        own.files = [.init(name: "one.pdf", size: nil)]
        search.open(own) { came.append($0.name) }
        await Scores.until { search.loading == nil }
        #expect(came == ["one.pdf"])
        search.open(entry("b")) { came.append($0.name) }
        await Scores.until { search.loading == nil }
        guard case .failed = search.state else { Issue.record("\(search.state)"); return }
        #expect(came.count == 1)
    }

    @Test func aFileIsLoaded() async throws {
        let asked = Questions()
        search.library = Archived(data: Data("pages".utf8)).library { asked.add($0) }
        var came: Result<Data, any Error>?
        search.load(.init(name: "one.pdf", size: nil), of: entry()) { came = $0 }
        #expect(search.loading == "a")
        await Scores.until { came != nil }
        #expect(try came?.get() == Data("pages".utf8) && search.loading == nil && asked.all == ["https://archive.org/download/a/one.pdf"])
        search.library = Archived().library { _ in throw URLError(.timedOut) }
        came = nil
        search.load(.init(name: "one.pdf", size: nil), of: entry()) { came = $0 }
        await Scores.until { came != nil }
        #expect(throws: URLError.self) { try came?.get() }
        #expect(search.loading == nil)
    }

    /// Another search begins with an empty page.
    @Test func anotherSearchForgetsWhatWasOpen() async {
        search.library = Archived(scans: [("a", "Nocturnes", "Chopin")], files: ["a": ["one.pdf", "two.pdf"]]).library()
        search.open(entry()) { _ in }
        await Scores.until { search.opened != nil }
        search.look(words)
        #expect(search.opened == nil && search.files.isEmpty && search.loading == nil && search.count == nil)
        await Scores.until { search.count != nil }
    }
}

/// What was asked, and an answer that is held back until it may come.
final class Questions: @unchecked Sendable {
    private let lock = NSLock()
    private var own: [String] = [], opens = false
    var all: [String] { lock.withLock { own } }
    func add(_ url: URL) { lock.withLock { own.append(url.absoluteString.removingPercentEncoding ?? "") } }
    var isOpen: Bool { get { lock.withLock { opens } } set { lock.withLock { opens = newValue } } }
    func opened() async { while !isOpen { await Task.yield() } }
}
