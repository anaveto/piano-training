import Foundation
import Testing

/// Every key and pedal that is struck arrives once, at the time when it was struck, and does what the settings say.
@MainActor struct StruckTests {
    let cables: Cables, midi: Midi, got = Got()

    /// What the page that stands open gets.
    @MainActor final class Got {
        var keys: [Key] = [], sustain: [Pedal] = [], acts: [[Act]] = [], moved = 0
        /// What it has no use for.
        var passes: Set<Act> = []
        struct Key: Equatable { let note: Int, down: Bool, time: Double, velocity: Int }
        struct Pedal: Equatable { let down: Bool, time: Double }
        /// Only which keys went down.
        var struck: [Int] { keys.filter(\.down).map(\.note) }
    }

    /// The piano is paired and on, and a page stands open.
    init() {
        begin()
        cables = Cables()
        cables.book.pair(Cables.pianoID, "CA701 MIDI")
        midi = cables.start()
        cables.on(Cables.piano)
        Room.moved = 0
        midi.onKey = { [got] in got.keys.append(.init(note: $0, down: $1, time: $2, velocity: $3)) }
        midi.onSustain = { [got] in got.sustain.append(.init(down: $0, time: $1)) }
        midi.onMoved = { [got] in got.moved += 1 }
        midi.pedalActions = [(ObjectIdentifier(got), { [got] in
            got.acts.append($0)
            return $0.contains { !got.passes.contains($0) }
        })]
    }

    private func down(_ note: UInt8, _ velocity: UInt8 = 80, channel: UInt8 = 0) -> [UInt8] { [0x90 | channel, note, velocity] }
    private func up(_ note: UInt8) -> [UInt8] { [0x90, note, 0] }
    private func pedal(_ number: UInt8, _ position: UInt8 = 127) -> [UInt8] { [0xB0, number, position] }

    private func message(holds: Bool) throws {
        Notices.shared.settings = try Settings(saved: Data("{\"noticeHolds\":\(holds)}".utf8))
        Notices.shared.gap()
        Notices.shared.add(.init(id: "test", text: "Something is due"))
        Notices.shared.gap()
        try #require(Notices.shared.open?.id == "test" && Notices.shared.holds == holds)
    }

    // MARK: Keys

    /// The key arrives once down and once up, with its force, at the time that the keyboard gives it.
    @Test func aKeyArrivesOnce() async {
        await cables.play(down(60, 93), stamp: 999.99)
        Clock.now = 1000.5
        await cables.play(up(60), stamp: 1000.49)
        #expect(got.keys == [.init(note: 60, down: true, time: 999.99, velocity: 93), .init(note: 60, down: false, time: 1000.49, velocity: 0)])
        #expect(midi.keysDown.isEmpty)
    }

    /// Some keyboards let a key go with a message of its own, which has a force, too.
    @Test func aKeyIsLetGoWithForce() async {
        await cables.play(down(60))
        #expect(midi.keysDown == [60])
        await cables.play([0x80, 60, 64])
        #expect(got.keys.map(\.down) == [true, false] && midi.keysDown.isEmpty)
    }

    @Test func aChordArrivesWhole() async {
        await cables.play(down(48), down(64, 70), down(67, 60), stamp: 999.98)
        #expect(got.keys == [.init(note: 48, down: true, time: 999.98, velocity: 80), .init(note: 64, down: true, time: 999.98, velocity: 70), .init(note: 67, down: true, time: 999.98, velocity: 60)])
    }

    /// The lowest and the highest key, the softest and the hardest stroke.
    @Test func theEndsOfTheKeyboard() async {
        await cables.play(down(21, 1), down(108, 127))
        #expect(got.keys.map { [$0.note, $0.velocity] } == [[21, 1], [108, 127]])
    }

    /// Struck again and again, each stroke counts, in its order.
    @Test func aRunKeepsItsOrder() async {
        for step in 0..<20 {
            Clock.now = 1000 + Double(step) * 0.06
            await cables.play(down(UInt8(60 + step % 3)), stamp: Clock.now)
            await cables.play(up(UInt8(60 + step % 3)), stamp: Clock.now + 0.03)
        }
        #expect(got.struck == (0..<20).map { 60 + $0 % 3 })
    }

    /// The small keyboard by Bluetooth on 31 December 2026: its clock stands, and each key counts when it comes. After another connection its stamps are looked at anew.
    @Test func aClockThatStands() async {
        for came in [24.839, 25.132, 25.478, 41.200] {
            Clock.now = came
            await cables.play(down(60), stamp: 24.825)
            await cables.play(up(60), stamp: 24.825)
        }
        #expect(got.keys.filter(\.down).dropFirst().map(\.time) == [25.132, 25.478, 41.200])
        cables.off(Cables.piano)
        cables.on(Cables.piano)
        Clock.now = 50
        await cables.play(down(62), stamp: 49.96)
        #expect(got.keys.last?.time == 49.96)
    }

    /// What a busy iPad hands over at once (1 January 2027): a key let go without a stamp, a chord that was struck 149 ms ago and a pedal pressed after it. Each counts when it was, and nothing waits for the next one.
    @Test func whatComesAtOnce() async {
        await cables.together((nil, [up(77)]), (999.851, [down(58)]), (999.851, [down(77)]), (999.9, []), (999.97, [pedal(64)]))
        #expect(got.keys.map { [Double($0.note), $0.down ? 1 : 0, $0.time] } == [[77, 0, 1000], [58, 1, 999.851], [77, 1, 999.851]])
        #expect(got.sustain == [.init(down: true, time: 999.97)] && midi.keysDown == [58, 77])
    }

    /// Without a stamp the moment counts in which it comes.
    @Test func withoutAStamp() async {
        Clock.now = 1007
        await cables.play(down(60))
        #expect(got.keys.map(\.time) == [1007])
    }

    /// A sign of life, pressure and the wheel are no keys, and a held E that is pressed harder is no pedal, though its number is that of one.
    @Test func whatIsNoKey() async {
        await cables.come([[0x10FE_0000], [0x20D0_4000, 0x20E0_0040], [0x20A0_407F]])
        await cables.come([])
        #expect(got.keys.isEmpty && got.acts.isEmpty && got.sustain.isEmpty)
    }

    /// Both ports of the small one on its cable send each key: it is struck once.
    @Test func throughTwoPortsItIsOne() async {
        midi.select(Keyboard(id: Cables.smallID, name: "SMK25Mini", online: false))
        cables.on(Cables.smallOnCable)
        for message in [down(60), up(60)] { for port in [31, 32] as [UInt32] { await cables.play(message, port: port) } }
        #expect(got.keys.map(\.down) == [true, false])
    }

    /// While the iPad plays the keys, its sound gets keys and pedals as they come, whatever channel the keyboard plays on.
    @Test func theIPadsSoundGetsThem() async {
        let sound = Sound()
        midi.listener.withLock { $0 = { sound.add([$0, $1, $2]) } }
        await cables.play(down(60, channel: 3), pedal(64, 90), [0x83, 60, 10])
        #expect(sound.all == [[0x90, 60, 80], [0xB0, 64, 90], [0x80, 60, 10]])
    }
    private final class Sound: @unchecked Sendable {
        private(set) var all: [[UInt8]] = []
        func add(_ message: [UInt8]) { all.append(message) }
    }

    /// A button of a small keyboard moves its keys by an octave: the first key tells.
    @Test func theKeysOfASmallOneAreMoved() async {
        defer { Room.moved = 0 }
        cables.settings.keyCount = 25
        await cables.play(down(40))
        #expect(Room.moved == -12)
    }

    /// What the app says by itself is in the way of nobody who plays.
    @Test func aKeyTakesAMessageAway() async throws {
        try message(holds: false)
        await cables.play(down(60))
        #expect(Notices.shared.open == nil && got.struck == [60])
    }

    // MARK: Pedals

    /// The right pedal of a digital piano sends every position: it goes down once and up once, at half way.
    @Test func aHalfPressedPedal() async {
        for (step, position) in ([10, 40, 63, 64, 90, 127, 100, 64, 63, 20, 0] as [UInt8]).enumerated() {
            Clock.now = 1000 + Double(step)
            await cables.play(pedal(64, position), stamp: Clock.now)
        }
        #expect(got.sustain == [.init(down: true, time: 1003), .init(down: false, time: 1008)])
    }

    /// Only the right one lets the notes ring on.
    @Test(arguments: [66, 67] as [UInt8]) func theOthersDoNotSustain(_ number: UInt8) async {
        await cables.play(pedal(number))
        #expect(got.sustain.isEmpty)
    }

    /// Of a pedal that is down as the keyboard goes no end comes: it is up. Pressed again after that it is down again.
    @Test func thePedalIsUpAsTheKeyboardGoes() async {
        await cables.play(pedal(64))
        Clock.now = 1002
        cables.off(Cables.piano)
        #expect(got.sustain.last == .init(down: false, time: 1002))
        cables.on(Cables.piano)
        #expect(got.sustain.count == 2)
        await cables.play(pedal(64))
        #expect(got.sustain.count == 3 && got.sustain.last?.down == true)
    }

    /// The keys E4 to G4 have the numbers of the pedals.
    @Test func keysWithTheNumbersOfPedals() async {
        await cables.play(down(64), down(65), down(66), down(67))
        #expect(got.sustain.isEmpty && got.acts.isEmpty && got.struck == [64, 65, 66, 67])
    }

    /// The volume, the wheel and what else a keyboard has are no pedals, and stand in no record as one.
    @Test(arguments: [1, 7, 11, 63, 68, 123] as [UInt8]) func whatIsNoPedal(_ number: UInt8) async {
        (Log.on, Log.lines) = (true, [])
        defer { (Log.on, Log.lines) = (false, []) }
        await cables.play(pedal(number))
        #expect(!Log.lines.contains { $0.contains("pedal") } && got.acts.isEmpty)
    }

    // MARK: What they do

    /// The middle pedal starts, pauses and takes what stands there; the left and the right one press the buttons of their side. On the page of Sight Reading Factory they are "Start", "Retry" and "Next", on that of Piano Marvel "Play", "Play again" and "Next".
    @Test(arguments: [(66, [Act.take, .confirm, .goOn, .done, .again, .pause, .start, .away, .factoryStart, .marvelPlay]), (67, [.no, .back, .earlier, .mine, .away, .factoryRetry, .marvelAgain]), (64, [.yes, .later, .confirm, .goOn, .accept, .factoryNext, .marvelNext])] as [(UInt8, [Act])])
    func atFirst(_ number: UInt8, _ acts: [Act]) async {
        await cables.play(pedal(number))
        #expect(got.acts == [acts] && midi.pressed == Int(number))
        // Coming up it does nothing, and pressed again it does the same.
        await cables.play(pedal(number, 0))
        #expect(got.acts == [acts])
        await cables.play(pedal(number))
        #expect(got.acts == [acts, acts])
    }

    /// Any act can have any pedal and any key, more than one of them, or none, whatever else these do: "everything should be fully rebindable like in a video game", "the same key should be bindable to multiple things" (the user, 1 January 2027).
    @Test(arguments: Act.allCases, [67, 66, 64, 1021, 1060, 1108]) func everyActByEveryPedalAndKey(_ act: Act, _ number: Int) async {
        var settings = Settings()
        settings[act: act] = [number]
        midi.acts = settings.acts
        let struck = number < 1000 ? pedal(UInt8(number)) : down(UInt8(number - 1000)), others = Act.allCases.filter { $0 != act && $0.usual.contains(number) }
        await cables.play(struck)
        #expect(got.acts.count == 1 && Set(got.acts[0]) == Set(others + [act]))
        // No other one does it now.
        #expect(settings.acts.filter { $0.key != number }.allSatisfy { !$0.value.contains(act) })
    }

    /// A pedal that is set for nothing does nothing, and is not the one that was pressed last.
    @Test func aPedalWithoutAnAct() async {
        midi.acts = [67: .left]
        await cables.play(pedal(67))
        await cables.play(pedal(66), pedal(65), pedal(64))
        #expect(got.acts == [.left] && midi.pressed == 67)
    }

    /// The page on top has them; when it is gone, the one below.
    @Test func thePageOnTopHasThem() async {
        let top = Got()
        midi.pedalActions.append((ObjectIdentifier(top), { top.acts.append($0); return true }))
        await cables.play(pedal(66), pedal(66, 0))
        #expect(top.acts == [.middle] && got.acts.isEmpty)
        midi.pedalActions.removeLast()
        await cables.play(pedal(66), pedal(66, 0))
        #expect(top.acts == [.middle] && got.acts == [.middle])
        midi.pedalActions = []
        await cables.play(pedal(66))
        #expect(got.acts == [.middle])
    }

    /// An act gets one more pedal or key and loses it again, down to none; all others keep theirs.
    @Test func anActIsGivenAnotherKey() {
        var settings = Settings()
        let others = Act.allCases.filter { $0 != .start }
        settings.turn(1021, for: .start)
        #expect(settings[act: .start] == [66, 1021] && settings.acts[1021] == [.start] && settings.acts[66] == .middle)
        settings.turn(66, for: .start)
        #expect(settings[act: .start] == [1021] && settings.acts[66] == [Act].middle.filter { $0 != .start })
        settings.turn(1021, for: .start)
        #expect(settings[act: .start] == [] && settings.acts[1021] == nil)
        #expect(others.allSatisfy { settings[act: $0] == $0.usual })
    }
    /// As it was at first it is no choice of the user's any more: a later version may begin with another one.
    @Test func backToTheFirstOnes() {
        var settings = Settings()
        for _ in 1...2 { settings.turn(67, for: .pause) }
        #expect(settings.bindings.isEmpty)
    }
    /// Two buttons that stand side by side with the same pedal: the line of the second one names the first one. Acts that never meet share a pedal without a word.
    @Test func whatGoesFirstIsNamed() throws {
        var settings = Settings()
        #expect(Act.allCases.allSatisfy { settings.rival(of: $0) == nil || $0 == .goOn || $0 == .confirm }, "at first")
        settings[act: .factoryNext] = [66, 1060]
        let rival = try #require(settings.rival(of: .factoryNext))
        #expect(rival.act == .factoryStart && rival.shared == [66] && settings.rival(of: .factoryStart) == nil)
        settings[act: .factoryStart] = []
        #expect(settings.rival(of: .factoryNext) == nil)
    }

    /// A message of the app stands above every page: the pedal takes it away first.
    @Test func aMessageComesFirst() async throws {
        // The next message of another test would have to wait for a place after this one.
        defer { Notices.shared.settings = Settings(); Notices.shared.gap() }
        try message(holds: true)
        await cables.play(pedal(66), pedal(66, 0))
        #expect(Notices.shared.open == nil && got.acts.isEmpty)
        await cables.play(pedal(66))
        #expect(got.acts == [.middle])
    }

    /// While keys are held the right pedal is a pedal of the music, and presses no button; the others do.
    @Test func theRightPedalUnderHeldKeys() async {
        await cables.play(down(60), pedal(64), pedal(64, 0))
        #expect(got.acts.isEmpty && got.sustain.count == 2)
        await cables.play(pedal(67))
        #expect(got.acts == [.left])
        await cables.play(up(60))
        await cables.play(pedal(64))
        #expect(got.acts == [.left, .right])
    }

    /// Chosen to start and to pause, it does so under held keys, too: a pause may come at any time. Its buttons stay unpressed.
    @Test func theRightPedalPausesUnderHeldKeys() async {
        midi.acts = [64: [.yes, .pause, .start]]
        await cables.play(down(60))
        await cables.play(pedal(64))
        #expect(got.acts == [[.pause, .start]])
    }

    /// The record of the sound begins where the music pauses or goes on, not at a button.
    @Test func theRecordBeginsAtThePause() async {
        await cables.play(pedal(66))
        #expect(got.moved == 1)
        await cables.play(pedal(67), pedal(64))
        #expect(got.moved == 1)
    }

    // MARK: Keys in place of pedals

    /// The key C4 starts: it is no note, neither as it goes down nor as it comes up. All other keys are.
    @Test func aKeyInPlaceOfAPedal() async {
        midi.acts = [1060: [.start]]
        await cables.play(down(60))
        #expect(got.acts == [[.start]] && midi.pressed == 1060)
        await cables.play(up(60))
        await cables.play(down(62), up(62))
        #expect(got.keys.map { [$0.note, $0.down ? 1 : 0] } == [[62, 1], [62, 0]])
        await cables.play(down(60))
        #expect(got.acts == [[.start], [.start]] && got.struck == [62])
    }

    /// Where the page has no use for it, as in the middle of a piece, it is a note like any other.
    @Test func whereThePageHasNoUseForItItIsANote() async {
        midi.acts = [1060: [.yes]]
        got.passes = [.yes]
        await cables.play(down(60), up(60))
        #expect(got.keys.map(\.down) == [true, false])
    }

    /// Held as the keyboard goes, it is no key that did something as the keyboard comes back.
    @Test func theKeyboardGoesWithTheKeyHeld() async {
        midi.acts = [1060: [.start]]
        await cables.play(down(60))
        cables.off(Cables.piano)
        cables.on(Cables.piano)
        got.passes = [.start]
        await cables.play(down(60), up(60))
        #expect(got.keys.map(\.down) == [true, false])
    }

    /// The end of a stroke may get lost by Bluetooth: struck again, the key is a note where nothing is done with it, and comes up as one.
    @Test func struckAgainBeforeItCameUp() async {
        midi.acts = [1060: [.start]]
        await cables.play(down(60))
        got.passes = [.start]
        await cables.play(down(60), up(60))
        #expect(got.keys.map { [$0.note, $0.down ? 1 : 0] } == [[60, 1], [60, 0]])
    }

    // MARK: Chosen by pressing it

    /// "Press it on the piano now": the next key or pedal is taken, once, and does nothing else.
    @Test(arguments: [([0x90, 60, 80], [0x90, 60, 0], 1060), ([0xB0, 67, 127], [0xB0, 67, 0], 67)] as [([UInt8], [UInt8], Int)])
    func itIsLearnt(_ press: [UInt8], _ release: [UInt8], _ number: Int) async {
        var learnt: [Int] = []
        midi.learn = { learnt.append($0) }
        await cables.play(press, release)
        #expect(learnt == [number] && got.keys.isEmpty && got.acts.isEmpty && got.moved == 0)
        #expect(midi.learn == nil)
        // The next time it does what it did before.
        await cables.play(press)
        #expect(learnt == [number] && (got.struck == [60] || got.acts == [.left]))
    }

    /// A pedal that is let go is not meant, nor one that a piano does not have.
    @Test func whatIsNotLearnt() async {
        var learnt: [Int] = []
        await cables.play(pedal(66))
        midi.learn = { learnt.append($0) }
        await cables.play(pedal(66, 0), pedal(65))
        #expect(learnt.isEmpty)
        await cables.play(pedal(64))
        #expect(learnt == [64])
    }
}
