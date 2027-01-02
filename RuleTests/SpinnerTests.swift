import Foundation
import SwiftUI
import Testing

/// "tempo selection should be a discrete horizontal spinner everywhere with +10 -10 buttons to either side and anything else like this where you increment or decrement something over a large range of numbers
/// should also be a discrete horizontal spinner with +10 -10 buttons to either side so it's quick and easy to change the values" (1 January 2027)
@MainActor struct SpinnerTests {
    init() { begin() }

    /// Ten up, ten down, to the end at most, and nothing more from there. One that lies outside comes back in.
    @Test(arguments: [(60, 50, 70), (25, 20, 35), (295, 285, 300), (20, nil, 30), (300, 290, nil), (400, 290, nil), (10, nil, 30)] as [(Int, Int?, Int?)]) func theButtons(_ now: Int, _ less: Int?, _ more: Int?) {
        let stops = Stops(20...300)
        #expect(stops.jumped(now, -1) == less && stops.jumped(now, 1) == more)
    }
    /// "there should be +/-20 and 40 buttons as well": to the end at most, as well.
    @Test(arguments: [(100, 2, 120), (100, 4, 140), (100, -2, 80), (100, -4, 60), (50, -4, 20), (280, 4, 300), (20, -2, nil), (300, 4, nil), (400, -4, 260)] as [(Int, Int, Int?)]) func theFurtherButtons(_ now: Int, _ way: Int, _ then: Int?) {
        #expect(Stops(20...300).jumped(now, way) == then)
    }
    /// Another number than a tempo has those that can be pressed twice: of 0 to 100 all, of 4 to 60 up to 20, of 1 to 30 only 10.
    @Test(arguments: [(0...100, 1, [1, 2, 4]), (4...60, 1, [1, 2]), (1...30, 1, [1]), (0...3000, 50, [1, 2, 4]), (1...Int.max, 1, [1, 2, 4])]) func whichButtons(_ range: ClosedRange<Int>, _ step: Int, _ ways: [Int]) {
        #expect(Stops(range, step: step).ways == ways)
    }
    /// The wheel stops on each tempo, from the first to the last.
    @Test func eachTempo() { #expect(Stops(20...300).all == Array(20...300)) }
    /// What went by fives or tens goes by ones now. Milliseconds in fifties go by tens and a hundred, the notes of scales by one beat of sixteenths and ten.
    @Test(arguments: [(0...100, 5, 1, 10), (40...200, 10, 1, 10), (0...3000, 50, 10, 100), (300...5000, 100, 20, 200), (240...1200, 20, 4, 40)]) func howFarItGoes(_ range: ClosedRange<Int>, _ step: Int, _ one: Int, _ ten: Int) {
        let stops = Stops(range, step: step)
        #expect(stops.all.first == range.lowerBound && stops.all.last == range.upperBound && stops.jump == ten)
        #expect(zip(stops.all, stops.all.dropFirst()).allSatisfy { $1 - $0 == one })
    }
    /// From an end that lies between two steps, and where nothing is left to choose.
    @Test func oddEnds() {
        #expect(Stops(250...300, step: 20).all == [250] + stride(from: 252, through: 300, by: 4))
        #expect(Stops(20...20).all == [20] && Stops(20...20).jumped(20, 1) == nil && Stops(20...20).jumped(20, -1) == nil)
    }
    /// "Notes in a row" has no last number: the wheel has enough of them, and a larger one that was typed stays what it is.
    @Test func withoutAnEnd() {
        let stops = Stops(1...Int.max)
        #expect(stops.all.prefix(3) == [1, 2, 3] && (1000...5000).contains(stops.all.count))
        #expect(stops.jumped(1, 1) == 11 && stops.jumped(9000, 1) == 9010 && stops.place(of: 9000) == stops.all.count - 1)
    }
    /// A number that was typed between two stops: the wheel stands at the nearest, outside at the end.
    @Test(arguments: [(0, 0), (123, 120), (126, 130), (3000, 3000), (9999, 3000), (-5, 0)]) func whereItStands(_ value: Int, _ at: Int) {
        let stops = Stops(0...3000, step: 50)
        #expect(stops.all[stops.place(of: value)] == at)
    }
    /// One stop by VoiceOver: not past the ends, and not where it is grey.
    @Test(arguments: [(60, 1, true, 61), (60, -1, true, 59), (300, 1, true, nil), (20, -1, true, nil), (60, 1, false, nil)] as [(Int, Int, Bool, Int?)]) func oneStop(_ stands: Int, _ way: Int, _ isOn: Bool, _ next: Int?) {
        let stops = Stops(20...300)
        #expect(stops.beside(stops.place(of: stands), way, isOn: isOn).map { stops.all[$0] } == next)
    }
    /// On the buttons stands by how much the number on the page changes, on the wheel the number, or the name of a key.
    @Test func whatIsWritten() {
        let tempo = Spinner("Tempo", .constant(60), 20...300) { "\($0) quarter notes a minute" }, key = Spinner("Keys", .constant(60), 36...84) { "\(keyNames[$0 % 12])\($0 / 12 - 1)" }
        let late = Spinner("Late", .constant(300), 0...2000, step: 50) { $0 == 0 ? "never" : "\($0) ms" }
        #expect([-4, -2, -1, 1, 2, 4].map(tempo.by) == ["−40", "−20", "−10", "+10", "+20", "+40"] && tempo.label(61) == "61" && tempo.text(61) == "61 quarter notes a minute")
        #expect(key.label(60) == "C4" && key.by(1) == "+10" && late.by(1) == "+100" && late.by(-4) == "−400" && late.label(310) == "310")
        let levels = Spinner("Harder", .constant(5), 0...60) { "\(Double($0) / 10)" }
        #expect(levels.by(1) == "+1" && levels.by(-2) == "−2" && levels.label(15) == "1.5")
    }
    /// A tempo that the app may choose: before 20 one stop for that, and ten more from there is 20.
    @Test func asItGoes() throws {
        var tempo = 0
        let row = try #require(OpenMenu().start(SetTempo(tempo: Binding { tempo } set: { tempo = $0 })).first?.row as? Number), stops = try #require(row.stops)
        #expect(row.says == "as it goes" && stops.all.prefix(3) == [10, 20, 21] && stops.all.last == 240)
        row.value = try #require(stops.jumped(row.value, 1))
        #expect(tempo == 20 && row.says == "20 quarter notes a minute")
        row.value = try #require(stops.jumped(25, -1))
        #expect(tempo == 0 && row.says == "as it goes" && stops.jumped(row.value, -1) == nil)
    }

    // MARK: Where it stands

    /// Six half steps up or down, ten tries or 24 notes of one hand keep their plus and minus.
    @Test(arguments: [(20...300, 1, true), (0...100, 5, true), (40...200, 10, true), (1...30, 1, true), (50...75, 1, true), (50...1000, 50, true), (1...Int.max, 1, true), (-6...6, 1, false), (1...10, 1, false), (1...24, 1, false), (0...16, 1, false), (8...64, 8, false), (0...100, 25, false)])
    func largeAndSmall(_ range: ClosedRange<Int>, _ step: Int, _ spins: Bool) {
        #expect(Number("Number", nil, usual: nil, .constant(5), range, step: step) { "\($0)" }.spins == spins)
        #expect(Limit("Limit", nil, usual: nil, on: .constant(true), .constant(5), range, step: step) { "\($0)" }.spins == spins)
        #expect((BareNumber("Number", nil, .constant(5), range, step: step) { "\($0)" }.spinner != nil) == spins)
    }

    /// Every row in which a tempo or another number of beats, notes or ticks a minute is set has it, with its six buttons, on every page of the settings, also where its ends move with another setting.
    @Test func everyTempo() throws {
        var seen: Set<String> = [], wrong: [String] = []
        for change in SettingsRowsTests.trainings + SettingsRowsTests.shared {
            let menu = OpenMenu()
            for own in change.before { try menu.set(own.name, own.said, change.page) }
            for line in menu.lines(change.page) where line.says.contains("a minute") {
                seen.insert(line.name)
                let ways = line.row is Tempo ? [1, 2, 4] : (line.row as? Number)?.stops?.ways ?? (line.row as? Limit).flatMap { $0.spins ? $0.spinner.stops.ways : nil }
                // By how much a tempo changes is none itself: of 50 at the most, two presses of 40 do not fit.
                if ways != (line.name.hasSuffix("tempo change") || line.name.hasSuffix(" by") ? [1, 2] : [1, 2, 4]) { wrong.append("\(change.page): \(line.name) \(ways ?? [])") }
            }
        }
        #expect(seen.isSuperset(of: ["Tempo", "Slowest tempo", "Goal tempo for rhythms"]), "\(seen.sorted())")
        #expect(wrong.isEmpty, "\(wrong)")
    }
    /// A goal that the player set low leaves few tempos below it; it is a tempo all the same.
    @Test func aTempoWithFewStops() throws {
        let row = try #require(OpenMenu { ($0.rhythm.most, $0.push.firstTempo) = (30, 30) }.line("Slowest tempo", "Rhythm").row as? Limit)
        #expect(row.range == 20...30 && row.spins && row.spinner.stops.ways == [1, 2, 4])
    }
    /// The dynamic signs, whose ends are their neighbours, look alike, however near these are.
    @Test func allEightSignsAlike() { #expect(OpenMenu { $0.levels = [10, 20, 30, 90, 100, 110, 120, 127] }.lines("Loudness signs").compactMap { ($0.row as? Number)?.spins } == Array(repeating: true, count: 8)) }

    /// Seconds go by tenths, and by whole ones with the buttons; one second in all keeps its plus and minus.
    @Test func seconds() {
        var value = 1.5
        let own = Binding { value } set: { value = $0 }, row = Seconds("Wait", nil, usual: nil, own, least: 0)
        #expect(row.spins && !Seconds("Animations", nil, usual: nil, own, least: 0, most: 1).spins)
        let stops = Stops(row.tenths)
        row.inTenths.wrappedValue = stops.jumped(row.inTenths.wrappedValue, 1)!
        #expect(value == 2.5)
        row.inTenths.wrappedValue = stops.all[stops.beside(stops.place(of: 25), 1, isOn: true)!]
        #expect(value == 2.6)
        row.inTenths.wrappedValue = stops.jumped(95, 1)!
        #expect(value == 10)
    }

    /// Chords: each up to a hundred, then each tenth; ten more or fewer with the buttons, and all stays all.
    @Test func chords() {
        var count = Settings.allChords
        let all = Settings().frequent.count, row = ChordCount(.frequent, settings: Settings(), count: Binding { count } set: { count = $0 }), own = row.spinner
        #expect(own.stops.all.prefix(100) == ArraySlice(1...100) && own.stops.all[100] == 110 && own.stops.all.last == all && own.value == all)
        #expect(own.stops.jumped(all, 1) == nil)
        own.value = own.stops.jumped(all, -1)!
        #expect(count == all - 10)
        own.value = own.stops.jumped(count, 1)!
        #expect(count == Settings.allChords)
        own.value = 1
        #expect(count == 1 && own.stops.jumped(1, 1) == 11 && own.stops.jumped(1, -1) == nil)
    }
}
