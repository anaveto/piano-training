import Foundation
import SwiftUI
import Testing

/// What the rows of the settings are made of: a number that is typed, steps, the tempo's wheel, the pickers of keys and chords, the order of a training.
@MainActor struct RowPartsTests {
    init() { begin() }

    /// What a row changes.
    @MainActor private final class Box<Value> {
        var value: Value
        init(_ value: Value) { self.value = value }
        var binding: Binding<Value> { Binding { self.value } set: { self.value = $0 } }
    }

    // MARK: A number that is typed

    private func tempo(_ box: Box<Int>) -> TypedNumber { TypedNumber("Tempo", box.binding, 20...300) { "\($0) beats a minute" } }

    /// Left empty, or out of range, the old one stays.
    @Test(arguments: [("90", 90), (" 90 ", 90), ("20", 20), ("300", 300), ("", 60), ("19", 60), ("301", 60), ("fast", 60), ("-90", 60)]) func typed(_ text: String, _ value: Int) {
        let box = Box(60)
        tempo(box).leave(text)
        #expect(box.value == value)
    }
    /// The page says so while it is typed; an empty field is no mistake.
    @Test(arguments: [("", "From 20 to 300"), ("90", "From 20 to 300"), ("9", "Only from 20 to 300"), ("fast", "Only from 20 to 300")]) func whatCanBeTyped(_ text: String, _ told: String) {
        #expect(tempo(Box(60)).told(text) == told)
        #expect(tempo(Box(60)).isOut(text) == told.hasPrefix("Only"))
    }
    /// With parts, a comma as on a German keyboard, and the minus sign that iPadOS writes.
    @Test(arguments: [("1.5", 1.5), ("1,5", 1.5), ("0,34", 0.3), ("−2", -2), ("-2", -2), ("5", 1)]) func partsOfANumber(_ text: String, _ value: Double) {
        let box = Box(1.0)
        TypedNumber("Wait", "1.0 s", box.binding, -3...4).leave(text)
        #expect(abs(box.value - value) < 0.001)
    }

    @Test(arguments: [(nil, "How long.", "How long."), ("5 s", "How long.", "How long. Usual: 5 s."), ("5 s", nil, "Usual: 5 s."), (nil, nil, nil)] as [(String?, String?, String?)]) func theUsualValueInTheExplanation(_ usual: String?, _ about: String?, _ said: String?) {
        #expect(Words("Wait", about).usual(usual).about == said)
    }

    /// Ten steps of a tenth are one second, and no 0.9999.
    @Test func tenthsOfASecond() {
        let box = Box(0.0), row = Seconds("Wait", nil, usual: nil, box.binding, least: 0)
        for _ in 0..<10 { row.stepped.wrappedValue += 0.1 }
        #expect(box.value == 1)
        #expect(row.typed.text == "1.0 s")
    }

    /// 0 is no level.
    @Test func aLevelOfOnesOwn() {
        let box = Box<Double?>(nil), row = OwnLevel("Level", nil, box.binding, shown: nil)
        #expect(row.typed.text == "not set" && row.own.wrappedValue == 0)
        row.typed.leave("3.5")
        #expect(box.value == 3.5 && OwnLevel("Level", nil, box.binding, shown: "3 to 6").typed.text == "3 to 6", "a guess is no single number")
        row.own.wrappedValue = 0
        #expect(box.value == nil)
    }

    /// In halves; at the upper end nothing is left out.
    @Test func levels() {
        let low = Box(10), high = Box(20), row = Levels(.levels, .reading, low.binding, high.binding)
        #expect(row.says == "from 0.5 to 1.5")
        row.typed("from", low.binding).leave("2")
        row.typed("to", high.binding).leave("12")
        #expect((low.value, high.value) == (24, 100))
        #expect(row.says == "from 2.0 to 12.0")
    }

    /// The more chords, the larger the step; all stays all when a later version knows more.
    @Test(arguments: [(1, 1, 2), (5, 4, 6), (19, 18, 20), (20, 19, 25), (25, 20, 30), (100, 95, 120), (120, 100, 140), (400, 380, 500), (500, 400, 600)]) func stepsOfTheChords(_ from: Int, _ less: Int, _ more: Int) {
        let box = Box(from), row = ChordCount(.frequent, settings: Settings(), count: box.binding)
        row.more()
        #expect(box.value == more)
        box.value = from
        row.less()
        #expect(box.value == less)
    }
    @Test func allChords() {
        let all = Settings().frequent.count, box = Box(all - 1), row = ChordCount(.frequent, settings: Settings(), count: box.binding)
        row.more()
        #expect(box.value == Settings.allChords)
        row.more()
        #expect(box.value == Settings.allChords)
        row.less()
        #expect(box.value == all - 100)
    }
    @Test func howMuchTheChordsAre() {
        let all = Settings().frequent.count, box = Box(Settings.allChords), row = ChordCount(.frequent, settings: Settings(), count: box.binding)
        #expect(row.typed.text == "\(all), all: 100% of all written ones")
        row.typed.leave("5")
        #expect(box.value == 5 && row.typed.text.hasPrefix("5: ") && row.typed.text.hasSuffix(" of all written ones"))
        row.typed.leave("\(all)")
        #expect(box.value == Settings.allChords)
    }

    // MARK: Colours

    /// As the colour well hands it over, also from the wide colours of the iPad: each part from 0 to 1.
    @Test func aColour() {
        let box = Box([0.5, 0.73, 0.56]), row = Tint("Color of right notes", nil, box.binding)
        row.color.wrappedValue = CGColor(srgbRed: 0.1, green: 0.3, blue: 0.9, alpha: 1)
        #expect(zip(box.value, [0.1, 0.3, 0.9]).allSatisfy { abs($0 - $1) < 0.001 } && box.value.count == 3)
        #expect(row.color.wrappedValue.components?.prefix(3).map { ($0 * 10).rounded() / 10 } == [0.1, 0.3, 0.9])
        row.color.wrappedValue = CGColor(colorSpace: CGColorSpace(name: CGColorSpace.displayP3)!, components: [0, 1, 0, 1])!
        #expect(box.value.allSatisfy { (0...1).contains($0) } && box.value[1] == 1)
        row.color.wrappedValue = CGColor(gray: 0.5, alpha: 1)
        #expect(box.value.count == 3)
    }
    @Test(arguments: [(.right, [0.1, 0.2, 0.3]), (.off, [0.4, 0.5, 0.6]), (.wrong, [0.7, 0.8, 0.9])] as [(Mark, [Double])]) func theColourOfANote(_ mark: Mark, _ parts: [Double]) {
        var own = Settings()
        (own.rightColor, own.offColor, own.wrongColor) = ([0.1, 0.2, 0.3], [0.4, 0.5, 0.6], [0.7, 0.8, 0.9])
        #expect(own.color(mark) == Color(red: parts[0], green: parts[1], blue: parts[2]))
    }
    /// The next start has it, and the first one comes back with what all trainings share.
    @Test func theColourOfRightNotesIsKept() throws {
        let menu = OpenMenu()
        Tint("Color of right notes", nil, Stored().projectedValue.rightColor).color.wrappedValue = CGColor(srgbRed: 0.1, green: 0.3, blue: 0.9, alpha: 1)
        #expect(Settings.load().changes(since: Settings()) == ["rightColor"])
        try menu.reset("Default values of what all trainings share", "")
        #expect(Settings.load().rightColor == Settings().rightColor)
    }

    // MARK: The tempo

    @Test(arguments: [(20...300, [30, 60, 90, 120, 160, 200]), (20...100, [30, 60, 90]), (60...90, [60, 90]), (10...20, [])] as [(ClosedRange<Int>, [Int])]) func temposToTap(_ range: ClosedRange<Int>, _ offered: [Int]) {
        #expect(Tempo("Tempo", nil, usual: nil, .constant(60), range) { "\($0)" }.offered() == offered)
    }
    /// A tempo outside of what is allowed now stands at the end.
    @Test(arguments: [(60, 60), (10, 20), (20, 20), (300, 300), (400, 300)]) func theWheelStands(_ value: Int, _ at: Int) { #expect(Tempo.place(value, on: 20...300) == at) }
    /// One step by VoiceOver: not past the ends, and not where it is grey.
    @Test(arguments: [(60, 1, true, 61), (60, -1, true, 59), (300, 1, true, nil), (20, -1, true, nil), (60, 1, false, nil)] as [(Int, Int, Bool, Int?)]) func oneStep(_ stands: Int, _ step: Int, _ isOn: Bool, _ next: Int?) {
        #expect(Tempo.next(stands, by: step, on: 20...300, isOn: isOn) == next)
    }

    // MARK: Notes and chords by hand

    @Test func theKeysOfAButton() {
        #expect(KeyPicker.sets.map(\.0) == ["All", "White", "Black", "None"])
        #expect(KeyPicker.sets.map { $0.1.sorted() } == [Array(0...11), [0, 2, 4, 5, 7, 9, 11], [1, 3, 6, 8, 10], []])
    }
    /// All of a group, and none where all of them are chosen; the other groups stay.
    @Test func aGroupOfChords() {
        let group = ChordType.groups[0].types, other = ChordType.groups[1].types
        var own = Settings()
        own.chords = Set(other + group.prefix(1))
        #expect(ChordPicker.title(group, own) == "All")
        ChordPicker.turn(group, &own)
        #expect(own.chords == Set(other + group) && ChordPicker.title(group, own) == "None")
        ChordPicker.turn(group, &own)
        #expect(own.chords == Set(other))
    }
    @Test func theMostFrequentChordsByTheirNames() {
        var own = Settings()
        own.frequentCount = 2
        #expect(ChordSettings.names(own) == "G   C")
        own.frequentCount = 150
        #expect(!ChordSettings.names(own).contains("more"))
        own.frequentCount = 153
        #expect(ChordSettings.names(own).hasSuffix("   and 3 more"))
    }
    @Test func howManyChordsAreChosen() {
        var own = Settings()
        (own.chords, own.roots) = ([.major, .minor], [0, 7])
        #expect(ChordSettings.count(own) == "2 of \(ChordType.allCases.count) kinds of chords on 2 of 12 roots")
    }
    /// Below stands what belongs to the questions that come: in Automatic those that the player looks at, by hand those that are asked.
    @Test(arguments: [(true, true, false, true), (true, false, true, false), (false, true, false, false), (false, false, true, true)]) func settingsOfSingleNotesOrOfTheOthers(_ isAutomatic: Bool, _ looksAtNotes: Bool, _ asksNotes: Bool, _ showsNotes: Bool) {
        var own = Settings()
        (own.autoNotes, own.asksNotes) = (isAutomatic, asksNotes)
        #expect(SoundSettings.showsNotes(own, looksAtNotes) == showsNotes)
    }
    /// What is asked by hand is kept with the rest.
    @Test func notesByHandAreKept() throws {
        let menu = OpenMenu { $0.keys = [0, 4, 7] }
        try menu.set("Automatic", "off", "Notes and chords by ear")
        try menu.set("Play the answer", "off", "Notes and chords by ear")
        Number("Notes in a row", nil, usual: nil, Stored().projectedValue.count, 1...Int.max) { "\($0)" }.set("3")
        #expect(Settings.load().changes(since: Settings()).sorted() == ["autoNotes", "count", "keys", "repeatCorrect"])
        #expect(Settings.load().keys == [0, 4, 7] && Settings.load().count == 3)
    }

    /// The music to transpose is chosen where it has a say.
    @Test(arguments: [(true, false, false), (true, true, true), (false, false, true)]) func musicToTranspose(_ isAutomatic: Bool, _ isChosen: Bool, _ isAsked: Bool) {
        var own = Settings()
        (own.autoTransposing, own.transposing.chosen) = (isAutomatic, isChosen)
        #expect(TransposingMaterial.isAsked(own) == isAsked)
    }
    /// By hand nothing comes without a distance; Automatic goes on.
    @Test func nothingToTranspose() {
        var own = Settings()
        own.transposing.far = []
        let course = Course(.transposing, own, scratch.appending(path: UUID().uuidString))
        #expect(!TransposingMaterial.isEmpty(own, course))
        own.autoTransposing = false
        #expect(TransposingMaterial.isEmpty(own, course))
        own.transposing.far = [2]
        #expect(!TransposingMaterial.isEmpty(own, course))
    }
    /// Each distance says what becomes of a C.
    @Test(arguments: [("Half step", "D♭ or B"), ("Whole step", "D or B♭"), ("Minor third", "E♭ or A"), ("Major third", "E or A♭"), ("Fourth", "F or G"), ("Tritone", "F♯ or G♭"), ("Fifth", "G or F"), ("Minor sixth", "A♭ or E"), ("Major sixth", "A or E♭")]) func distances(_ name: String, _ becomes: String) throws {
        #expect(try OpenMenu().line(name, "Transposing at sight › Music and distances").about.hasPrefix("C on the page becomes \(becomes)"))
    }

    // MARK: The order of a training

    private func order(_ own: Box<[String]>) -> OrderView {
        var settings = Settings()
        settings.chordOrder = own.value
        let course = Course(.chords, settings, scratch.appending(path: UUID().uuidString))
        course.begin()
        return OrderView(course: course, order: own.binding)
    }

    /// Put next, it comes before all that has not come in yet, after the two that are being learned.
    @Test func putNext() throws {
        let own = Box<[String]>([]), view = order(own), item = try #require(view.course.path.first { view.course.name($0) == "B♭7♯9" })
        view.put(item)
        #expect(own.value.prefix(3).map(view.course.name) == ["G", "C", "B♭7♯9"])
        #expect(own.value.count == view.course.path.count && Set(own.value) == Set(view.course.path))
    }
    @Test func draggedToAnotherPlace() {
        let own = Box<[String]>([]), view = order(own), before = view.course.path
        view.move(IndexSet(integer: 4), to: 2)
        #expect(own.value.prefix(5) == [before[0], before[1], before[4], before[2], before[3]])
        #expect(own.value.dropFirst(5) == before.dropFirst(5))
    }
    /// By the beginning of the name, with letters for the signs; nothing typed: all of them.
    @Test func foundInTheOrder() {
        let view = order(Box([]))
        func names(_ typed: String) -> [String] { view.found(typed).map(view.course.name) }
        #expect(view.found("") == view.course.path)
        #expect(names("bb7#9").contains("B♭7♯9") && names("B♭7♯9").contains("B♭7♯9") && names("Bb 7").contains("B♭7"))
        #expect(names("bb7").allSatisfy { $0.hasPrefix("B♭7") } && !names("bb7").isEmpty)
        #expect(names("7#9").isEmpty)
    }

    /// In a check-up nobody has to guess: there it is an answer.
    @Test(arguments: [(.rhythm, false, "Skip"), (.rhythm, true, "I can’t play this"), (.theory, false, "Skip"), (.theory, true, "I don’t know")] as [(Subject, Bool, String)]) func leavingWhatIsAsked(_ subject: Subject, _ isCheckUp: Bool, _ title: String) {
        #expect(LeaveButtons(course: Course(subject, Settings(), scratch.appending(path: UUID().uuidString)), isCheckUp: isCheckUp) { _ in }.middle == title)
    }

    // MARK: Sections

    /// A section whose rows are all hidden has no title either; what a start page alone has does not count in the menu.
    @Test func aSectionWithoutRows() {
        #expect(Block("Beat") { When(true, "Metronome") { ErrorCount() } }.isSeen(atStart: false))
        #expect(!Block("Beat") { When(false, "Metronome") { ErrorCount() } }.isSeen(atStart: true))
        #expect(!Block("Beat") { Only(false) { ErrorCount() } }.isSeen(atStart: true))
        #expect(!Block("Beat") { Each([Int](), id: \.self) { _ in ErrorCount() } }.isSeen(atStart: true))
        #expect(Block("Beat") { OnStart { Text("Listen") } }.isSeen(atStart: true) && !Block("Beat") { OnStart { Text("Listen") } }.isSeen(atStart: false))
        #expect(Block("Beat") { OnStart { Text("Listen") }; ErrorCount() }.isSeen(atStart: false))
        #expect(!Block("Beat") { When(true, "Metronome") { OnStart { Text("Listen") } }; Only(true) { OnStart { Text("Listen") } } }.isSeen(atStart: false))
    }
}
