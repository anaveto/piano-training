import CoreText
import Foundation
import Testing

/// The circle of fifths, blank: what is asked on it, what stands there before and after the answer, and what counts. The keys and their places are written out here from the circle itself.
@MainActor struct FifthsTests {
    let statistics = Statistics(scratch.appending(path: UUID().uuidString)), folder = scratch.appending(path: UUID().uuidString), player = Player()
    init() { begin() }

    /// A place, where it is, its major key and its minor one with their tonics, C as 0, and its signs.
    struct Place: CustomTestStringConvertible, Sendable {
        let number: Int, stands: String, major: String, minor: String, tonics: [Int], short: [String]
        var testDescription: String { "\(major), \(stands)" }
    }
    nonisolated static let places = [
        Place(number: 0, stands: "at the top", major: "C major", minor: "A minor", tonics: [0, 9], short: ["C", "Am"]),
        Place(number: 1, stands: "1 step clockwise", major: "G major", minor: "E minor", tonics: [7, 4], short: ["G", "Em"]),
        Place(number: 2, stands: "2 steps clockwise", major: "D major", minor: "B minor", tonics: [2, 11], short: ["D", "Bm"]),
        Place(number: 3, stands: "3 steps clockwise", major: "A major", minor: "F♯ minor", tonics: [9, 6], short: ["A", "F♯m"]),
        Place(number: 4, stands: "4 steps clockwise", major: "E major", minor: "C♯ minor", tonics: [4, 1], short: ["E", "C♯m"]),
        Place(number: 5, stands: "5 steps clockwise", major: "B major or C♭ major", minor: "G♯ minor or A♭ minor", tonics: [11, 8], short: ["B or C♭", "G♯m or A♭m"]),
        Place(number: 6, stands: "at the bottom", major: "F♯ major or G♭ major", minor: "D♯ minor or E♭ minor", tonics: [6, 3], short: ["F♯ or G♭", "D♯m or E♭m"]),
        Place(number: 7, stands: "5 steps counterclockwise", major: "D♭ major or C♯ major", minor: "B♭ minor or A♯ minor", tonics: [1, 10], short: ["D♭ or C♯", "B♭m or A♯m"]),
        Place(number: 8, stands: "4 steps counterclockwise", major: "A♭ major", minor: "F minor", tonics: [8, 5], short: ["A♭", "Fm"]),
        Place(number: 9, stands: "3 steps counterclockwise", major: "E♭ major", minor: "C minor", tonics: [3, 0], short: ["E♭", "Cm"]),
        Place(number: 10, stands: "2 steps counterclockwise", major: "B♭ major", minor: "G minor", tonics: [10, 7], short: ["B♭", "Gm"]),
        Place(number: 11, stands: "1 step counterclockwise", major: "F major", minor: "D minor", tonics: [5, 2], short: ["F", "Dm"])]

    /// A training that asks this alone, in this key where one is named.
    private func trainer(_ item: String, in key: Int? = nil, _ more: String = "") throws -> (own: Asker, settings: Settings) {
        let keys = key.map { #","keys":[\#($0)]"# } ?? "", settings = try Settings(saved: Data(#"{"autoTheory":false,"theory":{"isTheory":true,"kinds":["circle"],"chosen":["\#(item)"],"spacing":2.5\#(more)\#(keys)}}"#.utf8))
        return (Asker(player, statistics, Course(.theory, settings, folder)), settings)
    }
    private func asked(_ item: String, in key: Int? = nil, _ more: String = "") async throws -> Asker {
        let (own, settings) = try trainer(item, in: key, more)
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(own.question?.item == item)
        return own
    }
    /// What the circle on the page shows.
    private func page(_ own: Asker) -> String { own.question?.fifths?.words(own.done, own.isAnswerShown) ?? "no circle" }
    private func strike(_ own: Asker, _ key: Int) async {
        own.key(key, true)
        await go(0.3)
        own.key(key, false)
        await go(0.1)
    }

    // MARK: A circled place

    /// The circle is blank but for the ring, the tonic is right in any octave, and then the name stands there.
    @Test(arguments: places) func itsMajorKey(_ place: Place) async throws {
        let own = try await asked("circle:major:\(place.number)")
        #expect(own.question?.asks == "A place is circled: play the tonic of its major key")
        #expect(page(own) == "Circled: major key, \(place.stands). No names")
        await strike(own, 72 + place.tonics[0])
        #expect(own.phase == .shown && (own.score.right, own.score.answers) == (1, 1))
        #expect(own.question?.says == place.major && page(own) == "major key, \(place.stands): \(place.short[0])")
        own.stop()
    }
    @Test(arguments: places) func itsMinorKey(_ place: Place) async throws {
        let own = try await asked("circle:minor:\(place.number)")
        #expect(own.question?.asks == "A place is circled: play the tonic of its minor key")
        #expect(page(own) == "Circled: minor key, \(place.stands). No names")
        await strike(own, 36 + place.tonics[1])
        #expect(own.phase == .shown && (own.score.right, own.score.answers) == (1, 1))
        #expect(own.question?.says == place.minor && page(own) == "minor key, \(place.stands): \(place.short[1])")
        own.stop()
    }
    /// Both are circled; the major one is played first, and gets its name while the ring stays at the other one.
    @Test(arguments: places) func bothKeys(_ place: Place) async throws {
        let own = try await asked("circle:both:\(place.number)")
        #expect(own.question?.asks == "A place is circled: play its major and its minor tonic")
        #expect(page(own) == "Circled: major key, \(place.stands) and minor key, \(place.stands). No names")
        await strike(own, 60 + place.tonics[0])
        #expect(own.phase == .answering && page(own) == "Circled: minor key, \(place.stands). major key, \(place.stands): \(place.short[0])")
        await strike(own, 60 + place.tonics[1])
        #expect((own.score.right, own.score.answers) == (1, 1) && own.question?.says == "\(place.major), \(place.minor)")
        #expect(page(own) == "major key, \(place.stands): \(place.short[0]). minor key, \(place.stands): \(place.short[1])")
        own.stop()
    }
    /// The minor key first is not what is asked for.
    @Test func theMinorKeyFirstIsWrong() async throws {
        let own = try await asked("circle:both:9")
        await strike(own, 60)
        #expect(own.incorrect && (own.score.right, own.score.answers) == (0, 1))
        own.stop()
    }

    nonisolated static let minors: [(Int, String, String, Int)] = [(11, "E major", "C♯ minor", 1), (4, "E♭ major", "C minor", 0), (7, "C major", "A minor", 9), (13, "F♯ major", "D♯ minor", 3), (1, "G♭ major", "E♭ minor", 3), (0, "C♭ major", "A♭ minor", 8), (14, "C♯ major", "A♯ minor", 10)]
    /// One key is named, the other one of its place is played.
    @Test(arguments: minors) func theRelativeMinor(_ key: Int, _ major: String, _ minor: String, _ tonic: Int) async throws {
        let place = try #require(Self.places.first { $0.major.contains(major) })
        let own = try await asked("circle:inner:\(place.number)", in: key)
        #expect(own.question?.asks == "\(major): play the tonic of its relative minor")
        #expect(page(own) == "Circled: minor key, \(place.stands). major key, \(place.stands): \(major.split(separator: " ")[0])")
        await strike(own, 60 + tonic)
        #expect((own.score.right, own.score.answers) == (1, 1) && own.question?.says == minor)
        #expect(page(own) == "major key, \(place.stands): \(place.short[0]). minor key, \(place.stands): \(place.short[1])")
        own.stop()
    }
    nonisolated static let majors: [(Int, String, String, Int)] = [(26, "C♯ minor", "E major", 4), (19, "C minor", "E♭ major", 3), (22, "A minor", "C major", 0), (28, "D♯ minor", "F♯ major", 6), (15, "A♭ minor", "C♭ major", 11), (29, "A♯ minor", "C♯ major", 1)]
    @Test(arguments: majors) func theRelativeMajor(_ key: Int, _ minor: String, _ major: String, _ tonic: Int) async throws {
        let place = try #require(Self.places.first { $0.minor.contains(minor) })
        let own = try await asked("circle:outer:\(place.number)", in: key)
        #expect(own.question?.asks == "\(minor): play the tonic of its relative major")
        #expect(page(own) == "Circled: major key, \(place.stands). minor key, \(place.stands): \(minor.split(separator: " ")[0])m")
        await strike(own, 60 + tonic)
        #expect((own.score.right, own.score.answers) == (1, 1) && own.question?.says == major)
        own.stop()
    }

    // MARK: What follows from it

    nonisolated static let rules: [(String, Int, String, String, [Int], String)] = [("number", 4, "3 flats: play the tonic of the major key", "No names", [3], "E♭ major"),
        ("number", 24, "2 sharps: play the tonic of the minor key", "No names", [11], "B minor"),
        ("number", 7, "No sharps or flats: play the tonic of the major key", "No names", [0], "C major"),
        ("number", 0, "7 flats: play the tonic of the major key", "No names", [11], "C♭ major"),
        ("last", 10, "A major adds one sharp to D major: play it", "major key, 2 steps clockwise: D. major key, 3 steps clockwise: A", [8], "G♯"),
        ("last", 6, "F major adds one flat to C major: play it", "major key, at the top: C. major key, 1 step counterclockwise: F", [10], "B♭"),
        ("last", 29, "A♯ minor adds one sharp to D♯ minor: play it", "minor key, at the bottom: D♯m. minor key, 5 steps counterclockwise: A♯m", [0], "B♯"),
        ("up", 4, "Play the tonic a fifth above E♭ major", "Circled: major key, 2 steps counterclockwise. major key, 3 steps counterclockwise: E♭", [10], "B♭ major"),
        ("up", 25, "Play the tonic a fifth above F♯ minor", "Circled: minor key, 4 steps clockwise. minor key, 3 steps clockwise: F♯m", [1], "C♯ minor"),
        ("down", 7, "Play the tonic a fifth below C major", "Circled: major key, 1 step counterclockwise. major key, at the top: C", [5], "F major"),
        ("near", 7, "Play each circled tonic: the keys near C major", "Circled: major key, 1 step counterclockwise. major key, at the top: C", [5, 7, 9, 2, 4], "F major, G major, A minor, D minor, E minor"),
        ("near", 22, "Play each circled tonic: the keys near A minor", "Circled: minor key, 1 step counterclockwise. minor key, at the top: Am", [2, 4, 0, 5, 7], "D minor, E minor, C major, F major, G major"),
        ("parallel", 10, "A major becomes minor: play its relative major", "major key, 3 steps clockwise: A", [0], "A minor, as C major: no sharps or flats"),
        ("parallel", 7, "C major becomes minor: play its relative major", "major key, at the top: C", [3], "C minor, as E♭ major: 3 flats"),
        ("round", 7, "Play all major tonics from C, clockwise", "Circled: major key, at the top. major key, at the top: C", [0, 7, 2, 9, 4, 11, 6, 1, 8, 3, 10, 5], "C G D A E B F♯ D♭ A♭ E♭ B♭ F"),
        ("back", 7, "Play all major tonics from C, counterclockwise", "Circled: major key, at the top. major key, at the top: C", [0, 5, 10, 3, 8, 1, 6, 11, 4, 9, 2, 7], "C F B♭ E♭ A♭ D♭ F♯ B E A D G"),
        ("round", 22, "Play all minor tonics from A, clockwise", "Circled: minor key, at the top. minor key, at the top: Am", [9, 4, 11, 6, 1, 8, 3, 10, 5, 0, 7, 2], "A E B F♯ C♯ G♯ D♯ B♭ F C G D")]
    /// Asked in words, answered on the keys; before the answer the circle names only what the words name.
    @Test(arguments: rules) func theRules(_ ask: String, _ key: Int, _ asks: String, _ before: String, _ tonics: [Int], _ says: String) async throws {
        let own = try await asked("circle:\(ask)", in: key)
        #expect(own.question?.asks == asks)
        #expect(page(own) == before)
        for tonic in tonics { await strike(own, 60 + tonic) }
        #expect(own.phase == .shown && (own.score.right, own.score.answers) == (1, 1))
        #expect(own.question?.says == says)
        own.stop()
    }

    nonisolated static let tapped: [(String, Int, String, String, String)] = [("count", 11, "How many sharps or flats has E major?", "4♯", "E major: 4 sharps"), ("count", 19, "How many sharps or flats has C minor?", "3♭", "C minor: 3 flats"),
                      ("count", 22, "How many sharps or flats has A minor?", "0", "A minor: no sharps or flats"), ("count", 14, "How many sharps or flats has C♯ major?", "7♯", "C♯ major: 7 sharps"),
                      ("other", 13, "What is the other name of F♯ major?", "G♭", "F♯ major and G♭ major: the same keys of the piano"), ("other", 0, "What is the other name of C♭ major?", "B", "C♭ major and B major: the same keys of the piano"),
                      ("other", 17, "What is the other name of B♭ minor?", "A♯", "B♭ minor and A♯ minor: the same keys of the piano")]
    /// A number and a second name are no keys: five answers stand there, one is right, and each has a key that stands for it.
    @Test(arguments: tapped) func theTappedOnes(_ ask: String, _ key: Int, _ asks: String, _ right: String, _ says: String) async throws {
        let own = try await asked("circle:\(ask)", in: key), question = try #require(own.question)
        #expect(question.asks == asks && page(own) == "No names")
        #expect(Set(question.choices).count == 5)
        let place = try #require(question.choices.firstIndex(of: right))
        own.choose((place + 1) % 5)
        await counted()
        #expect(own.incorrect && (own.score.right, own.score.answers) == (0, 1))
        own.stop()
        let other = try await asked("circle:\(ask)", in: key)
        other.choose(try #require(other.question?.choices.firstIndex(of: right)))
        await counted()
        #expect((other.score.right, other.score.answers) == (1, 1) && other.question?.says == says)
        other.stop()
    }

    nonisolated static let looked: [(Int, String, Int, Int)] = [(3, "A♭ major", 8, 8), (26, "C♯ minor", 4, 1), (7, "C major", 0, 0), (13, "F♯ major", 6, 6), (15, "A♭ minor", 5, 8)]
    /// The place of a named key is tapped. A key of the piano, also that of its tonic, does nothing there.
    @Test(arguments: looked) func thePlaceOfAKey(_ key: Int, _ name: String, _ place: Int, _ tonic: Int) async throws {
        let own = try await asked("circle:find", in: key)
        #expect(own.question?.asks == "Where does \(name) stand?" && page(own) == "No names")
        await strike(own, 60 + tonic)
        await strike(own, 61 + tonic)
        #expect(own.phase == .answering && !own.incorrect && own.score.answers == 0)
        own.choose(place)
        await counted()
        #expect(own.phase == .shown && (own.score.right, own.score.answers) == (1, 1))
        #expect(own.question?.says == "\(name), \(Self.places[place].stands)")
        own.stop()
        let other = try await asked("circle:find", in: key)
        other.choose((place + 6) % 12)
        #expect(other.incorrect && page(other).contains("key, \(Self.places[place].stands): "))
        other.choose(place)
        await counted()
        #expect(other.phase == .shown && other.score.right == 0)
        other.stop()
    }

    // MARK: How it goes

    /// In every question and key: what stands on the circle before the answer stands in the words, too, and the words do not name what is asked for.
    @Test(arguments: Fifths.items) func nothingTellsTheAnswer(_ item: String) throws {
        for key in Quiz(.theory).keys(for: item, all: true) {
            let question = try #require(Question.theory(item, in: key, tempo: 90), "\(item) in \(key.name)"), circle = try #require(question.fifths), asks = try #require(question.asks)
            let named = Fifths.Field.all.filter { !circle.names($0, 0, false).isEmpty }
            // "B♭m" by both its words, which need not stand side by side: "Play all minor tonics from B♭".
            let words = asks.split { !$0.isLetter && !"♯♭".contains($0) }
            #expect(named.allSatisfy { circle.names($0, 0, false).allSatisfy { $0.replacingOccurrences(of: "m", with: " minor").split(separator: " ").allSatisfy(words.contains) } }, "\(asks): \(circle.words(0, false))")
            // The whole circle begins with the key that is named.
            if ![.round, .back, .count, .find, .other].contains(circle.ask) { #expect(circle.asked.allSatisfy { field in field.keys.allSatisfy { !asks.contains($0.full) } }, "\(asks)") }
            #expect(circle.words(0, false).hasSuffix("No names") || named.count <= 2)
        }
    }

    /// Wrong at first: that counts, the name stands there, and the right key ends it without counting.
    @Test func wrongAtFirst() async throws {
        let own = try await asked("circle:major:9")
        await strike(own, 65)
        #expect(own.incorrect && (own.score.right, own.score.answers) == (0, 1))
        #expect(page(own) == "major key, 3 steps counterclockwise: E♭")
        await strike(own, 63)
        #expect(own.phase == .shown && (own.score.right, own.score.answers) == (0, 1))
        own.stop()
    }

    /// "I don't know" shows it, as a miss.
    @Test func notKnown() async throws {
        let own = try await asked("circle:minor:3")
        own.pass()
        #expect(own.phase == .shown && page(own) == "minor key, 3 steps clockwise: F♯m" && (own.score.right, own.score.answers) == (0, 1))
        own.stop()
    }

    /// Stopped half-way round the circle: it comes once more from its beginning, and what follows counts.
    @Test func brokenOff() async throws {
        let (own, settings) = try trainer("circle:round", in: 7)
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        for tonic in [0, 7, 2] { await strike(own, 60 + tonic) }
        #expect(page(own).hasPrefix("Circled: major key, 3 steps clockwise. ") && page(own).hasSuffix("2 steps clockwise: D"))
        own.stop()
        own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(own.question?.item == "circle:round" && own.question?.key.rawValue == 7 && page(own) == "Circled: major key, at the top. major key, at the top: C")
        for tonic in [0, 7, 2, 9, 4, 11, 6, 1, 8, 3, 10, 5] { await strike(own, 60 + tonic) }
        #expect((own.score.right, own.score.answers) == (1, 1))
        own.stop()
    }

    /// Stopped before the answer, with every place to choose from: the same place comes again.
    @Test func theSamePlaceAfterAStop() async throws {
        let (own, settings) = try trainer((0..<12).map { "circle:major:\($0)" }.joined(separator: #"",""#))
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        let before = page(own)
        own.stop()
        own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(before.hasPrefix("Circled: major key, ") && page(own) == before)
        own.stop()
    }

    /// "In the right octave" is for notes: a key has none.
    @Test func inAnyOctaveWhateverIsSet() async throws {
        let own = try await asked("circle:major:3", in: nil, #","exact":true"#)
        await strike(own, 33)
        #expect(own.phase == .shown && own.score.right == 1)
        own.stop()
    }

    /// With 25 keys every question is asked, in every key.
    @Test(arguments: [25, 32, 37, 49, 61, 76, 88]) func onEveryKeyboard(_ keys: Int) {
        let room = Room(keys: keys)
        for item in Fifths.items { for key in Quiz(.theory).keys(for: item, all: true) { #expect(Question.theory(item, in: key, tempo: 90)?.fits(room) == true, "\(item) in \(key.name)") } }
    }

    /// Without a keyboard only what is tapped comes.
    @Test func withoutAKeyboard() async throws {
        let settings = try Settings(saved: Data(#"{"autoTheory":false,"theory":{"isTheory":true,"kinds":["circle"],"spacing":0.5}}"#.utf8)), own = Asker(player, statistics, Course(.theory, settings, folder))
        own.isTapped = true
        #expect(own.hasTapped(settings))
        own.enter(); own.start(settings)
        var met: Set<String> = []
        for _ in 0..<6 {
            await go(20) { own.takesAnswer }
            met.insert(own.question?.item ?? "nothing")
            own.skip()
        }
        #expect(met == ["circle:count", "circle:find", "circle:other"])
        own.stop()
    }

    // MARK: The page around the circle

    /// Whole in the narrowest window, 352 points of 400, with the largest text, which there is 48 points high and made smaller by four tenths at most.
    @Test(arguments: Fifths.items) func whatIsAskedStandsOnTwoLines(_ item: String) throws {
        let font = try #require(CTFontCreateUIFontForLanguage(.emphasizedSystem, 0.6 * 48, nil))
        for key in Fifths.keys(item) {
            let asks = try #require(Question.theory(item, in: key, tempo: 90)?.asks), setter = CTFramesetterCreateWithAttributedString(NSAttributedString(string: asks, attributes: [.init(kCTFontAttributeName as String): font]))
            let lines = CTFrameGetLines(CTFramesetterCreateFrame(setter, CFRange(), CGPath(rect: CGRect(x: 0, y: 0, width: 352, height: 1000), transform: nil), nil))
            #expect(CFArrayGetCount(lines) <= 2, "\(asks)")
        }
    }

    /// What is answered by a tap says why no key on the piano does it, and names the keyboard only where there is one.
    @Test(arguments: [("circle:major:3", "Play the note", "Play the note"), ("circle:both:3", "Play the 2 notes: 0 of 2", "Play the 2 notes: 0 of 2"),
                      ("circle:find", "Tap its place: no key shows where it stands", "Tap its place: no key shows where it stands"),
                      ("circle:count", "No key is a number: tap it, or play its letter", "No key is a number: tap it"),
                      ("circle:other", "Both are one key: tap the name, or play its letter", "Both are one key: tap the name")])
    func howItIsAnswered(_ item: String, _ prompt: String, _ without: String) async throws {
        let (own, settings) = try trainer(item), page = AskedPage(trainer: own, settings: settings)
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(page.title == own.question?.asks && page.prompt == prompt && page.choice == nil)
        own.isTapped = true
        #expect(page.prompt == without)
        own.stop()
    }

    /// The names stand on the circle, so that no line is kept free for them below it, and its chips stand in two columns.
    @Test func itsNamesStandOnTheCircle() async throws {
        let (own, settings) = try trainer("circle:near"), page = AskedPage(trainer: own, settings: settings)
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(!page.hasNames(isTight: false) && !page.hasNames(isTight: true))
        #expect(Quiz.columns(.circle) == 2)
        own.stop()
    }

    /// What was found stays on the circle with its colour; after a mistake and after "I don't know" none of it counts as found.
    @Test func onlyWhatWasFoundHasItsColour() async throws {
        let (own, settings) = try trainer("circle:round", in: 7), page = AskedPage(trainer: own, settings: settings)
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(page.found == 0)
        for tonic in [0, 7, 2] { await strike(own, 60 + tonic) }
        #expect(page.found == 3)
        await strike(own, 61)
        #expect(own.incorrect && page.found == 0)
        own.stop()
        own.start(settings)
        await go(20) { own.takesAnswer }
        await strike(own, 60)
        #expect(page.found == 1)
        own.pass()
        #expect(page.found == 0)
        own.stop()
    }

    // MARK: The order

    /// All 12 places in each of the five ways, and eleven rules; C first, then one step on both sides; the signatures of C, G and F before all of it.
    @Test func fewSignsFirst() throws {
        let theory = Quiz.theory, own = theory.filter { $0.hasPrefix("circle") }
        #expect(own.count == 71 && Set(own).count == 71)
        for way in ["major", "minor", "both", "inner", "outer"] { #expect(Set(own.filter { $0.hasPrefix("circle:\(way):") }) == Set((0..<12).map { "circle:\(way):\($0)" })) }
        #expect(own.prefix(4) == ["circle:major:0", "circle:major:1", "circle:major:11", "circle:minor:0"])
        #expect(own.filter { $0.hasPrefix("circle:major") } == [0, 1, 11, 2, 10, 3, 9, 4, 8, 5, 7, 6].map { "circle:major:\($0)" })
        func place(_ item: String) throws -> Int { try #require(theory.firstIndex(of: item), "\(item)") }
        for tonic in ["tonic7", "tonic6", "tonic8"] { #expect(try place("signature:\(tonic)") < place("circle:major:0")) }
        for number in 0..<12 { for way in ["minor", "both", "inner", "outer"] { #expect(try place("circle:major:\(number)") < place("circle:\(way):\(number)")) } }
        #expect(try place("circle:major:6") < place("circle:round") && place("circle:major:11") < place("circle:up"))
        // The others keep their order.
        #expect(theory.filter { !$0.hasPrefix("circle") } == Fifths.among(theory.filter { !$0.hasPrefix("circle") }).filter { !$0.hasPrefix("circle") })
    }

    /// By itself: what is known opens the next ones, up to the whole circle.
    @Test func byItself() async throws {
        let settings = try Settings(saved: Data(#"{"autoTheory":true,"theory":{"isTheory":true,"kinds":["circle"],"limited":true,"spacing":0.5}}"#.utf8)), course = Course(.theory, settings, folder), own = Asker(player, statistics, course)
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(own.question?.item == "circle:major:0" && own.question?.asks == "A place is circled: play the tonic of its major key" && !own.isAnswerShown)
        var met: Set<String> = []
        for _ in 0..<900 where met.count < 71 {
            await go(30) { own.takesAnswer }
            met.insert(own.question?.item ?? "nothing")
            await own.answer(statistics)
        }
        #expect(met == Set(Fifths.items))
        #expect(own.score.right == own.score.answers)
        own.stop()
    }

    /// In Automatic practice it comes beside other kinds that are still weak: it supplements them. The state is that of an iPad on which seven kinds were begun and none is learned.
    @Test func besideWeakOnes() throws {
        let settings = Settings(), before = ["name", "above", "staff", "scale", "place", "signature", "numeral"], yesterday = Date.days(since: 2026) - 1
        let days = Dictionary(uniqueKeysWithValues: before.map { ($0, yesterday) })
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: ["version": 3, "items": [String: Any](), "asked": 90, "times": [Double](), "seen": [String](), "isPlaced": true, "trained": days, "began": days]).write(to: folder.appending(path: "theory.json"))
        let course = Course(.theory, settings, folder)
        #expect(before.allSatisfy { course.isAtWork($0) && course.strength($0) < Course.weak })
        #expect(course.areas(new: settings.practiceNew).filter(\.isNew).map(\.area.part) == ["circle"])
    }

    /// Who had all kinds of Theory has the circle, too, after an update; who had chosen some keeps them.
    @Test func afterAnUpdate() throws {
        let before = Set(Quiz.Kind.theory).subtracting([.circle]), names = { (kinds: Set<Quiz.Kind>) in kinds.map { "\"\($0.rawValue)\"" }.joined(separator: ",") }
        func read(_ kinds: Set<Quiz.Kind>) throws -> Set<Quiz.Kind> { try Settings(saved: Data(#"{"theory":{"isTheory":true,"kinds":[\#(names(kinds))],"met":[\#(names(before))]}}"#.utf8)).theory.kinds }
        #expect(try read(before) == Set(Quiz.Kind.theory))
        #expect(try read([.name, .signature]) == [.name, .signature])
        // The eleven of the first version, as they are kept on an iPad since then: nobody chose them.
        let first: Set<Quiz.Kind> = [.signature, .above, .place, .numeral, .scale, .cadence, .tones, .figures, .tune, .far, .clef]
        #expect(try read(first) == Set(Quiz.Kind.theory))
        #expect(try read(first.subtracting([.clef])) == first.subtracting([.clef]))
        // Chosen by hand after the update they stay.
        var chosen = Settings()
        chosen.theory.kinds = first
        #expect(try Settings(saved: JSONEncoder().encode(chosen)).theory.kinds == first)
    }
}
