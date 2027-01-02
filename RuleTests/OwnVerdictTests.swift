import Foundation
import Testing

/// The player's own verdict: what the two verdicts say, what counts as found, what is counted of it, and when it goes on.
@MainActor struct OwnVerdictTests {
    init() { begin() }

    /// One that is asked for, and what it did since.
    @MainActor private final class Case {
        let verdict = OwnVerdict()
        var judged = 0, went = 0
        /// What counts of it, each time that it was counted: the app's verdict, or the player's.
        var counted: [(isMine: Bool, isCorrect: Bool, marks: Int)] = []
        init(_ isCorrect: Bool, _ mistakes: [OwnVerdict.Place] = [], hasMore: Bool = false, marks: Bool = true, goesOn: Bool = false, counts: Bool = true, near: Nearness = .beat, places: [Int: [OwnVerdict.Place]] = [:]) {
            var settings = Settings()
            settings.verdictNear = near
            verdict.ask(.solo, settings, .init(marks: marks, goesOn: goesOn, counts: counts, places: { places[$0] ?? [] }, judge: { [self] in
                judged += 1
                // Four beats of 480 ticks a bar.
                return .init(isCorrect: isCorrect, mistakes: mistakes, hasMore: hasMore, part: { ($0 / 480, $0 / 1920) }, count: { [self] in counted.append(($0 != nil, $0?.isCorrect ?? isCorrect, $0?.marks.count ?? 0)) })
            }, goOn: { [self] in went += 1 }))
        }
    }
    private func notes(_ count: Int) -> [OwnVerdict.Place] { (0..<count).map { .init(note: $0, tick: 480 * $0) } }

    // MARK: What it says

    @Test(arguments: [(true, 0, "You: correct. The app: correct."), (false, 1, "You: correct. The app: incorrect. 1 mistake."), (false, 3, "You: correct. The app: incorrect. 3 mistakes."), (false, 0, "You: correct. The app: incorrect.")])
    func whoSaysCorrectIsToldTheMistakes(_ isCorrect: Bool, _ mistakes: Int, _ said: String) {
        let own = Case(isCorrect, notes(mistakes))
        #expect(own.verdict.said == nil && own.judged == 0)
        own.verdict.act(.right)
        #expect(own.verdict.said == said && own.verdict.stage == .told && own.judged == 1)
    }

    @Test(arguments: [(false, 3, 2, "You: incorrect. The app: incorrect. Found 2 of 3."), (false, 3, 0, "You: incorrect. The app: incorrect."), (false, 0, 1, "You: incorrect. The app: incorrect."), (true, 0, 0, "You: incorrect. The app: correct."), (true, 0, 2, "You: incorrect. The app: correct.")])
    func whoSaysIncorrectIsToldWhatWasFound(_ isCorrect: Bool, _ mistakes: Int, _ marked: Int, _ said: String) {
        let own = Case(isCorrect, notes(mistakes))
        own.verdict.act(.left)
        #expect(own.verdict.stage == .marking && own.judged == 0, "the app's verdict comes after the marks")
        notes(marked).forEach(own.verdict.mark)
        own.verdict.act(.middle)
        #expect(own.verdict.said == said)
    }

    /// One note alone has no place to point at.
    @Test func withNothingToMarkItIsJudgedAtOnce() {
        let own = Case(false, notes(1), marks: false)
        own.verdict.act(.left)
        #expect(own.verdict.stage == .told && own.verdict.said == "You: incorrect. The app: incorrect.")
    }

    // MARK: What counts as found

    private static let wrong = OwnVerdict.Place(note: 5, tick: 2400, staff: 0)
    /// The wrong note is on the second beat of the second bar, in the upper staff.
    @Test(arguments: [
        ("the note itself", OwnVerdict.Place(note: 5, tick: 2400, staff: 0), [Nearness.note, .beat, .bar]), ("another note of its beat", .init(note: 6, tick: 2640, staff: 0), [.beat, .bar]),
        ("another beat of its bar", .init(note: 7, tick: 2880, staff: 0), [.bar]), ("the bar before", .init(note: 3, tick: 1440, staff: 0), []), ("its beat in the other staff", .init(note: 8, tick: 2400, staff: 1), []),
        ("a place on its beat without a note", .init(note: nil, tick: 2400, staff: 0), [.note, .beat, .bar]),
    ] as [(String, OwnVerdict.Place, [Nearness])]) func howNearAMarkHasToBe(_ name: String, _ mark: OwnVerdict.Place, _ found: [Nearness]) {
        for near in Nearness.allCases {
            let own = Case(false, [Self.wrong], near: near)
            own.verdict.act(.left)
            own.verdict.mark(mark)
            own.verdict.act(.right)
            #expect(own.verdict.said?.hasSuffix("Found \(found.contains(near) ? 1 : 0) of 1.") == true, "\(name), by \(near): \(own.verdict.said ?? "-")")
        }
    }

    /// The staff of a key too many is only guessed: a mark on its beat in the other one is right, too.
    @Test(arguments: [(2400, 1), (2880, 0)]) func aKeyTooManyIsFoundInEitherStaff(_ tick: Int, _ found: Int) {
        let own = Case(false, [.init(note: nil, tick: 2400, staff: 0)], near: .note)
        own.verdict.act(.left)
        own.verdict.mark(.init(note: 8, tick: tick, staff: 1))
        own.verdict.act(.right)
        #expect(own.verdict.said?.hasSuffix("Found \(found) of 1.") == true, "\(own.verdict.said ?? "-")")
    }

    // MARK: Marked by a key

    /// The key marks its first note; again, and the mark goes on to its next one; past the last it is gone.
    @Test func theSameKeyMovesItsMarkOn() {
        let (first, second, other) = (OwnVerdict.Place(note: 0), OwnVerdict.Place(note: 2, tick: 960), OwnVerdict.Place(note: 1, tick: 480)), own = Case(false, places: [60: [first, second], 62: [other]])
        own.verdict.act(.left)
        var marks: [Set<OwnVerdict.Place>] = []
        for key in [60, 60, 60, 60, 62] {
            #expect(own.verdict.key(key))
            marks.append(own.verdict.marks)
        }
        #expect(marks == [[first], [second], [], [first], [first, other]])
    }

    /// After another key it begins anew: the mark that stands stays, and the next free place is taken.
    @Test func afterAnotherKeyItsMarkStays() {
        let (first, second, other) = (OwnVerdict.Place(note: 0), OwnVerdict.Place(note: 2, tick: 960), OwnVerdict.Place(note: 1, tick: 480)), own = Case(false, places: [60: [first, second], 62: [other]])
        own.verdict.act(.left)
        for key in [60, 62, 60] { own.verdict.key(key) }
        #expect(own.verdict.marks == [first, second, other])
    }

    @Test func aKeyThatIsNowhereOnThePageMarksNothing() {
        let own = Case(false, places: [60: [.init(note: 0)]])
        #expect(own.verdict.key(60) && own.verdict.marks.isEmpty, "before the player says that it was wrong nothing is marked")
        own.verdict.act(.left)
        #expect(own.verdict.key(61) && own.verdict.marks.isEmpty)
    }

    @Test func thePedalThatSaidIncorrectTakesItBack() {
        let own = Case(false, notes(2))
        own.verdict.act(.left)
        own.verdict.mark(notes(1)[0])
        own.verdict.act(.left)
        #expect(own.verdict.stage == .asked && own.verdict.isCorrect == nil && own.verdict.marks.isEmpty && own.judged == 0)
        own.verdict.act(.middle)
        #expect(own.verdict.stage == .asked, "the middle pedal says neither")
    }

    /// Where nothing tells that the answer is whole, one more key belongs to it, and the verdict is asked for later.
    @Test(arguments: [true, false]) func aKeyGoesOnWithAnAnswerWithoutAnEnd(_ goesOn: Bool) {
        let own = Case(false, goesOn: goesOn)
        #expect(own.verdict.key(60) != goesOn && own.verdict.isOpen != goesOn)
        #expect(own.judged == 0 && own.went == 0)
    }

    // MARK: When it goes on

    /// Both say correct, and nothing more is to be read: after two seconds. Else the player says when.
    @Test(arguments: [(true, false, true), (true, true, false), (false, false, false)]) func itGoesOnByItselfWhereAllWasRight(_ isCorrect: Bool, _ hasMore: Bool, _ goesOn: Bool) async {
        let own = Case(isCorrect, notes(isCorrect ? 0 : 1), hasMore: hasMore)
        own.verdict.act(.right)
        await go(1.9)
        #expect(own.went == 0 && own.verdict.isOpen)
        await go(0.2)
        #expect((own.went == 1) == goesOn && own.verdict.isOpen != goesOn)
        await go(60)
        own.verdict.act(.middle)
        #expect(own.went == 1 && !own.verdict.isOpen, "once, whoever was first")
    }

    @Test func whoWasWrongAboutARightAnswerGoesOnByAPedal() async {
        let own = Case(true)
        own.verdict.act(.left)
        own.verdict.act(.right)
        await go(60)
        #expect(own.went == 0 && own.verdict.stage == .told)
        own.verdict.act(.right)
        #expect(own.went == 1)
    }

    // MARK: "Mine is right"

    /// The app is wrong, says the player with the left pedal: that verdict counts in place of the app's, with its marks, and it goes on. In the statistics the two then agree.
    @Test(arguments: [(true, 1), (false, 0)]) func wherePlayerAndAppDifferThePlayerMayBeRight(_ isCorrect: Bool, _ marks: Int) {
        let own = Case(isCorrect, notes(isCorrect ? 0 : 2))
        own.verdict.act(isCorrect ? .left : .right)
        if isCorrect { own.verdict.mark(notes(1)[0]); own.verdict.act(.middle) }
        #expect(own.verdict.stage == .told && own.verdict.differs && own.counted.isEmpty, "it waits for the player")
        #expect(OwnVerdict.tally(.solo).agreed == 0)
        own.verdict.act(.left)
        #expect(own.counted.map(\.isMine) == [true] && own.counted.map(\.isCorrect) == [!isCorrect] && own.counted.map(\.marks) == [marks] && own.went == 1)
        #expect(OwnVerdict.tally(.solo).asked == 1 && OwnVerdict.tally(.solo).agreed == 1)
    }

    /// Where the two verdicts are the same nobody has to be overruled.
    @Test func whereBothSayTheSameTheLeftPedalSaysNothing() {
        let own = Case(false, notes(1))
        own.verdict.act(.left)
        own.verdict.act(.middle)
        #expect(!own.verdict.differs && own.counted.map(\.isMine) == [false])
        own.verdict.act(.left)
        #expect(own.went == 0 && own.verdict.stage == .told && own.counted.count == 1)
    }

    /// The answer counts once, as the app says, however the page is left.
    @Test(arguments: ["on", "left", "skipped"]) func withoutAWordTheAppsVerdictCounts(_ how: String) {
        let own = Case(false, notes(1))
        if how == "skipped" { own.verdict.skip() } else {
            own.verdict.act(.right)
            if how == "on" { own.verdict.act(.middle) } else { own.verdict.drop() }
        }
        #expect(own.counted.map(\.isMine) == [false] && own.counted.map(\.isCorrect) == [false])
    }

    /// Under another page it waits, and goes on two seconds after that one is gone.
    @Test func underAnotherPageItWaits() async {
        let own = Case(true)
        own.verdict.act(.right)
        await go(1)
        own.verdict.hold()
        await go(60)
        #expect(own.went == 0)
        own.verdict.resume()
        await go(1.9)
        #expect(own.went == 0)
        await go(0.2)
        #expect(own.went == 1)
    }

    /// The question was left before the two seconds were over.
    @Test func whatWasLeftDoesNotGoOn() async {
        let own = Case(true)
        own.verdict.act(.right)
        own.verdict.drop()
        await go(60)
        #expect(own.went == 0 && !own.verdict.isOpen)
    }

    // MARK: A chord after a wrong one

    /// C major, then D minor, with the app's verdict after the player's: the first chord has a wrong note, and the second one is still taken for itself. `up`: when the first one is let go; `apart`: so long after each other the keys of
    /// the second one come down, from two seconds on.
    @Test(arguments: [("let go before", 1.5, 0), ("bound to it", 2.1, 0), ("rolled, let go at its second key", 2.3, 0.2), ("rolled, let go after its last key", 2.6, 0.2)] as [(String, Double, Double)])
    func aChordAfterAWrongOne(_ name: String, _ up: Double, _ apart: Double) {
        let own = taken([60, 64, 68], up: [60: up, 64: up, 68: up], [62, 65, 69], apart, of: ["D4", "F4", "A4"])
        #expect(own.moments.map(\.keys) == [[60, 64, 68], [62, 65, 69]] && own.moments.map(\.wrong) == [[68], []] && own.moments.map(\.isRight) == [false, true] && own.isWhole, "\(own.moments)")
    }
    /// C major, then F major: the C is in both and stays down.
    @Test(arguments: [(69, []), (70, [70])] as [(Int, Set<Int>)]) func aNoteThatBothChordsHaveIsHeld(_ third: Int, _ wrong: Set<Int>) {
        let own = taken([60, 64, 68], up: [64: 2.1, 68: 2.1], [65, third], 0, of: ["F4", "A4", "C5"])
        #expect(own.moments.map(\.keys) == [[60, 64, 68], [60, 65, third]] && own.moments.map(\.wrong) == [[68], wrong], "\(own.moments)")
    }
    /// The wrong key goes up and the right one comes: it is the same chord, with one mistake.
    @Test func aKeyThatIsPutRightIsNoChordOfItsOwn() {
        var own = TakenAnswer(chords(["F4", "A4", "C5"]), exact: false)
        for (key, isDown, time) in [(60, true, 0), (64, true, 0), (68, true, 0), (67, true, 1), (68, false, 1.1), (60, false, 1.5), (64, false, 1.5), (67, false, 1.5)] { own.key(key, isDown, time) }
        #expect(own.moments.count == 1 && own.moments[0].wrong == [68], "\(own.moments)")
    }
    private func chords(_ second: [String]) -> Question {
        var own = Question(item: "x2", kind: .progression, key: MusicKey(rawValue: 7))
        own.answer = [["C4", "E4", "G4"], second].map { $0.map { Written(step: pitch($0).step, alter: 0) } }
        return own
    }
    private func taken(_ first: [Int], up: [Int: Double], _ second: [Int], _ apart: Double, of chord: [String]) -> TakenAnswer {
        var own = TakenAnswer(chords(chord), exact: false), keys = first.map { (key: $0, isDown: true, time: 0.0) } + up.map { (key: $0, isDown: false, time: $1) }
        keys += second.enumerated().map { (key: $1, isDown: true, time: 2 + apart * Double($0)) } + (second + first.filter { up[$0] == nil }).map { (key: $0, isDown: false, time: 4) }
        for next in keys.sorted(by: { ($0.time, $0.key) < ($1.time, $1.key) }) { own.key(next.key, next.isDown, next.time) }
        return own
    }

    // MARK: What is counted

    @Test func howOftenThePlayerWasRightIsCounted() {
        for (app, own) in [(true, true), (false, true), (false, false)] { Case(app, notes(app ? 0 : 1), marks: false).verdict.act(own ? .right : .left) }
        #expect(OwnVerdict.tally(.solo).words == "Your verdict was right 2 of 3 times")
        #expect(OwnVerdict.tally(.keys).asked == 0, "each training has its own count")
        // The notes had stood there: that says nothing of the player's ear.
        Case(true, counts: false).verdict.act(.right)
        #expect(OwnVerdict.tally(.solo).asked == 3)
    }

    // MARK: Where it is asked for

    /// All of them, then one less: the others go on asking. With the last one back it is all again, also of a later version.
    @Test func oneIsSwitchedOffAfterAll() {
        var settings = Settings()
        settings.askVerdicts(true)
        settings.askVerdict(false, in: .solo)
        #expect(Subject.allCases.filter { $0.hasVerdict && !settings.asksVerdict($0) } == [.solo] && !settings.verdictEverywhere)
        settings.askVerdict(true, in: .solo)
        #expect(Subject.allCases.filter(\.hasVerdict).allSatisfy(settings.asksVerdict) && settings.verdictEverywhere)
    }
    @Test func oneAloneIsSwitchedOn() {
        var settings = Settings()
        settings.askVerdict(true, in: .solo)
        #expect(Subject.allCases.filter(settings.asksVerdict) == [.solo])
        settings.askVerdict(false, in: .solo)
        #expect(!Subject.allCases.contains(where: settings.asksVerdict))
    }
}
