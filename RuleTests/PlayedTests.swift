import Foundation
import Testing

/// What the app plays, the questions, the pieces and the user's keys: it sounds from where it is set to, in time and as loud as set, and no key stays down when it is broken off.
@MainActor struct PlayedTests {
    let cables = Cables(), player: Speaker

    /// The piano is paired and on.
    init() {
        begin()
        cables.book.pair(Cables.pianoID, "CA701 MIDI")
        player = Speaker(cables.start())
        cables.on(Cables.piano)
        cables.clear()
    }

    private typealias Key = Speaker.Key
    private struct Sent: Equatable { let at: Double, message: [UInt8] }
    /// What the piano gets, and when it sounds there.
    private var sent: [Sent] { cables.sent.map { Sent(at: Speaker.round($0.at), message: $0.message) } }
    private func down(_ key: Int, _ at: Double, _ force: Int = 49, by: Sheet.Instrument = .piano) -> Key { Key(key: key, down: true, at: at, force: force, by: by) }
    private func up(_ key: Int, _ at: Double, by: Sheet.Instrument = .piano) -> Key { Key(key: key, down: false, at: at, by: by) }
    /// Everything sounds from the piano.
    private func fromThePiano() {
        player.output = .keyboard
        cables.clear()
    }
    /// The iPad plays the user's keys, too, as the first page has it where everything is to sound from there.
    private func fromTheIPad() {
        player.output = .iPad
        player.playKeys(true)
        cables.clear()
    }

    // MARK: The user's keys on the iPad

    /// The iPad plays keys and pedals once and as hard as they are struck, and the piano itself is silent.
    @Test func keysOnTheIPad() async {
        player.playKeys(true)
        #expect(sent.map(\.message) == [[0xB0, 122, 0]])
        await cables.play([0x90, 60, 93], [0xB0, 64, 127])
        Clock.now = 1000.5
        await cables.play([0x90, 60, 0])
        #expect(player.keys == [down(60, 1000, 93), up(60, 1000.5)] && player.pedals == [64: 127])
    }

    /// While the microphone listens the iPad is still and the piano has its own sound; afterwards it is as before.
    @Test(arguments: [true, false]) func whileItRecordsTheIPadIsStill(_ playsKeys: Bool) async {
        if playsKeys { player.playKeys(true) }
        cables.clear()
        player.rest(true)
        #expect(!player.isOn && sent.map(\.message) == (playsKeys ? [[0xB0, 122, 127]] : []))
        cables.clear()
        player.rest(false)
        #expect(player.isOn == playsKeys && sent.map(\.message) == (playsKeys ? [[0xB0, 122, 0]] : []))
    }

    /// Back to the piano's own sound: the iPad is still, also what is held at that moment.
    @Test func keysOnThePianoAgain() async {
        player.playKeys(true)
        await cables.play([0x90, 60, 93], [0xB0, 64, 127])
        cables.clear()
        player.playKeys(false)
        #expect(sent.map(\.message) == [[0xB0, 122, 127]])
        #expect(player.held.isEmpty && player.pedals.isEmpty && !player.isOn)
        await cables.play([0x90, 64, 93])
        #expect(player.keys == [down(60, 1000, 93)])
    }

    /// While the microphone listens the piano sounds by itself; afterwards the iPad plays the keys again, and only if it did before.
    @Test func theIPadRestsWhileTheMicrophoneListens() async {
        player.playKeys(true)
        cables.clear()
        player.rest(true)
        await cables.play([0x90, 60, 93])
        #expect(sent.map(\.message) == [[0xB0, 122, 127]] && player.keys.isEmpty)
        cables.clear()
        player.rest(false)
        await cables.play([0x90, 64, 93])
        #expect(sent.map(\.message) == [[0xB0, 122, 0]] && player.keys == [down(64, 1000, 93)])
        player.playKeys(false)
        cables.clear()
        player.rest(false)
        #expect(sent.isEmpty)
    }

    @Test func afterTheMicrophoneThePianoStillSoundsByItself() async {
        player.rest(true)
        player.rest(false)
        await cables.play([0x90, 60, 93])
        #expect(sent.isEmpty && player.keys.isEmpty)
    }

    /// In the middle of a training the clicks go on, and a key that is held does not sound for ever.
    @Test func keysOnThePianoAgainWhileItClicks() async {
        player.playKeys(true)
        player.startClicks(Settings())
        await cables.play([0x90, 60, 93], [0xB0, 64, 127])
        player.playKeys(false)
        player.click(at: 1000.5, strong: true)
        #expect(player.held.isEmpty && player.pedals.isEmpty && player.ticks.count == 1)
    }

    /// What the app plays then ends with it.
    @Test func keysOnThePianoAgainWhileTheAppPlays() async throws {
        fromTheIPad()
        player.plays(to: 1000.2)
        try player.play([[60], [64]], duration: 0.5, spacing: 0)
        await player.wait { player.held == [60] }
        Clock.now = 1000.2
        player.playKeys(false)
        await player.ends()
        #expect(player.keys.filter(\.down).map(\.key) == [60] && player.held.isEmpty)
    }

    /// Said twice, it holds on.
    @Test func keysOnTheIPadTwice() async {
        player.playKeys(true)
        player.playKeys(true)
        await cables.play([0x90, 60, 93])
        #expect(player.keys.count == 1 && sent.count == 1)
    }

    /// During a call the iPad cannot sound: the piano keeps its own sound until it can.
    @Test func keysDuringACall() async {
        player.isBusy = true
        player.playKeys(true)
        #expect(sent.isEmpty)
        player.isBusy = false
        player.playKeys(true)
        await cables.play([0x90, 60, 93])
        #expect(player.held == [60] && sent.map(\.message) == [[0xB0, 122, 0]])
    }

    /// Headphones go in or out, or the sound of the iPad begins again as a whole: the keys sound on, and the piano stays silent.
    @Test func keysWithHeadphones() async {
        player.playKeys(true)
        player.isStopped()
        player.goOn()
        await cables.play([0x90, 60, 93])
        #expect(player.held == [60])
    }
    @Test func keysAfterAllBeganAnew() async {
        player.playKeys(true)
        player.isLost()
        player.beginAnew()
        await cables.play([0x90, 60, 93])
        #expect(player.held == [60] && sent.last?.message == [0xB0, 122, 0])
    }

    // MARK: Questions

    /// How long a question takes: from the piano as long as its notes are held; from the iPad also until the headphones have played it and the last note has faded out.
    @Test(arguments: [(1, 0, 0.5, 0.1, 0.62), (3, 1.5, 2, 1.6, 2.12)]) func howLongAQuestionTakes(_ count: Int, _ last: Double, _ end: Double, _ lastOnTheIPad: Double, _ endOnTheIPad: Double) {
        player.late = 0.1
        func times() -> [Double] {
            let own = player.times(count, duration: 0.5, spacing: 0.25)
            return [own.lastStart, own.end].map(Speaker.round)
        }
        #expect(times() == [lastOnTheIPad, endOnTheIPad])
        fromThePiano()
        #expect(times() == [last, end])
        cables.off(Cables.piano)
        #expect(times() == [lastOnTheIPad, endOnTheIPad])
    }

    /// From the piano: the notes of a moment together, one moment after the other, each let go in time.
    @Test func aQuestionFromThePiano() throws {
        fromThePiano()
        try player.play([[60], [64, 67]], duration: 0.5, spacing: 0.25)
        #expect(sent == [.init(at: 1000, message: [0x90, 60, 49]), .init(at: 1000.5, message: [0x80, 60, 64]), .init(at: 1000.75, message: [0x90, 64, 49]), .init(at: 1000.75, message: [0x90, 67, 49]),
                         .init(at: 1001.25, message: [0x80, 64, 64]), .init(at: 1001.25, message: [0x80, 67, 64])])
        #expect(player.recordings.isEmpty && !player.isOn)
    }

    /// The next one, a stop, or the end: what still sounds is let go, what has not come yet does not come. After its end nothing is sent any more.
    @Test func theNextQuestionFromThePiano() throws {
        fromThePiano()
        try player.play([[60], [64]], duration: 0.5, spacing: 0)
        cables.clear()
        Clock.now = 1000.2
        try player.play([[72]], duration: 0.5, spacing: 0)
        #expect(cables.dropped == [111])
        #expect(Set(sent.prefix(2).map(\.message)) == [[0x80, 60, 64], [0x80, 64, 64]] && sent.dropFirst(2) == [.init(at: 1000.2, message: [0x90, 72, 49]), .init(at: 1000.7, message: [0x80, 72, 64])])
    }
    @Test func aQuestionFromThePianoIsStopped() throws {
        fromThePiano()
        try player.play([[60], [64]], duration: 0.5, spacing: 0)
        cables.clear()
        Clock.now = 1000.99
        player.stop()
        #expect(cables.dropped == [111] && Set(sent.map(\.message)) == [[0x80, 60, 64], [0x80, 64, 64]])
        cables.clear()
        player.stop()
        #expect(cables.dropped.isEmpty && sent.isEmpty)
    }
    @Test func aQuestionFromThePianoIsOver() throws {
        fromThePiano()
        try player.play([[60], [64]], duration: 0.5, spacing: 0)
        cables.clear()
        Clock.now = 1001.01
        player.stop()
        #expect(cables.dropped.isEmpty && sent.isEmpty)
    }

    /// Everything on the iPad: a question sounds from the same piano as the keys.
    @Test func aQuestionWithTheKeysOnTheIPad() async throws {
        fromTheIPad()
        try player.play([[60], [64, 67]], duration: 0.5, spacing: 0.25)
        await player.ends()
        #expect(player.keys == [down(60, 1000), up(60, 1000.5), down(64, 1000.75), down(67, 1000.75), up(64, 1001.25), up(67, 1001.25)])
        #expect(sent.isEmpty && player.recordings.isEmpty)
    }

    /// The next one breaks it off: what sounds is let go, and the rest does not come.
    @Test func theNextQuestionWithTheKeysOnTheIPad() async throws {
        fromTheIPad()
        player.plays(to: 1000.2)
        try player.play([[60], [64]], duration: 0.5, spacing: 0)
        await player.wait { player.held == [60] }
        Clock.now = 1000.2
        try player.play([[72]], duration: 0.5, spacing: 0)
        await player.ends()
        #expect(player.keys == [down(60, 1000), up(60, 1000.2), down(72, 1000.2), up(72, 1000.7)])
    }

    /// The iPad was silent through a call: the next question sounds again.
    @Test func aQuestionAfterACall() async throws {
        fromTheIPad()
        player.isStopped()
        try player.play([[60]], duration: 0.5, spacing: 0)
        await player.ends()
        #expect(player.keys == [down(60, 1000), up(60, 1000.5)])
    }

    /// Questions on the iPad, keys on the piano: they come from the recordings, also where everything is to sound from a piano that is off. The next one does not wait for the end of the one before.
    @Test(arguments: [Output.separate, .keyboard]) func aQuestionFromTheRecordings(_ output: Output) throws {
        player.output = output
        if output == .keyboard { cables.off(Cables.piano) }
        cables.clear()
        try player.play([[60], [64]], duration: 0.5, spacing: 0)
        Clock.now = 1000.2
        try player.play([[72]], duration: 0.5, spacing: 0)
        #expect(player.recordings.map(\.at) == [1000, 1000.2] && sent.isEmpty && player.keys.isEmpty)
        player.stop()
        #expect(!player.asks && !player.isOn)
    }

    /// Stopped in the middle of a training, a question is still and the clicks go on.
    @Test func aQuestionFromTheRecordingsIsStopped() throws {
        player.startClicks(Settings())
        try player.play([[60]], duration: 0.5, spacing: 0)
        #expect(player.asks)
        player.stop()
        #expect(!player.asks && player.isOn)
    }

    // MARK: The recordings

    private func recorded(_ moments: [[Int]], _ duration: Double, _ spacing: Double = 0) throws -> [Float] {
        player.stop()
        try player.play(moments, duration: duration, spacing: spacing)
        return try #require(player.recordings.last).sound
    }
    private func top(_ sound: some Sequence<Float>) -> Float { sound.reduce(0) { max($0, abs($1)) } }

    /// Each key has its own pitch, also those between two recordings.
    @Test(arguments: [40, 60, 61, 62, 83]) func eachKeyHasItsPitch(_ key: Int) throws {
        let sound = try recorded([[key]], 1)
        /// How much there is of the pitch of a key.
        func share(_ key: Int) -> Double {
            let step = 2 * Double.pi * 440 * pow(2, Double(key - 69) / 12) / 44100
            let sums = sound.prefix(44100).enumerated().reduce(into: (0.0, 0.0)) { $0.0 += Double($1.element) * cos(step * Double($1.offset)); $0.1 += Double($1.element) * sin(step * Double($1.offset)) }
            return hypot(sums.0, sums.1)
        }
        #expect(share(key) > 3 * share(key - 1) && share(key) > 3 * share(key + 1))
    }

    /// One moment after the other, with silence between.
    @Test func recordedInTime() throws {
        let sound = try recorded([[60], [72]], 0.5, 0.5)
        #expect(sound.count == 67032)   // 1 s, then 0.5 s and 20 ms in which it fades out, 44100 a second
        #expect(top(sound[..<2205]) > 0.01 && top(sound[23000..<44100]) == 0 && top(sound[44100..<46305]) > 0.01)
    }

    /// A note is as loud as it is held, and then fades out in the time that is set, which is kept.
    @Test func aNoteFadesOut() throws {
        player.fading = 500
        let short = try recorded([[60]], 0.5), long = try recorded([[60]], 1)
        #expect(short.count == 44100 && zip(short.prefix(22050), long).allSatisfy { abs($0 - $1) < 0.0001 })
        #expect(top(short.suffix(2205)) < 0.15 * top(short[22050..<24255]) && top(short.suffix(2205)) > 0)
        #expect(Speaker(player.midi).fading == 500)
    }

    /// Struck half as hard, a note has a quarter of the loudness. How hard is kept.
    @Test func asLoudAsSet() throws {
        player.velocity = 80
        let loud = top(try recorded([[60]], 0.3))
        player.velocity = 40
        #expect(abs(top(try recorded([[60]], 0.3)) / loud - 0.25) < 0.001)
        #expect(Speaker(player.midi).velocity == 40)
    }

    /// Many notes at the hardest are no louder than the iPad can play.
    @Test func aChordIsNotTooLoud() throws {
        player.velocity = 127
        let loudest = top(try recorded([[36, 43, 48, 52, 55, 60, 64, 67, 72, 76]], 0.3))
        #expect(loudest > 0.9 && loudest < 0.951)
    }

    /// A note that is held for longer than it was recorded ends in silence.
    @Test func longerThanTheRecording() throws {
        let sound = try recorded([[108]], 12)
        #expect(top(sound[..<4410]) > 0.01 && top(sound.suffix(4410)) == 0)
    }

    // MARK: Pieces

    /// On the iPad each note comes in time and with its own force, or with the one that is set; the start that is given back is when the first one is heard.
    @Test(arguments: [0, 0.1]) func aPieceOnTheIPad(_ late: Double) async throws {
        player.late = late
        let start = Speaker.round(try player.perform([.init(key: 60, on: 0, off: 1), .init(key: 64, on: 1, off: 2, velocity: 90)]))
        await player.ends()
        #expect(start == Speaker.round(1000.15 + late))
        #expect(player.keys == [down(60, start), up(60, Speaker.round(start + 1)), down(64, Speaker.round(start + 1), 90), up(64, Speaker.round(start + 2))])
        #expect(sent.isEmpty)
    }

    /// On the piano, too.
    @Test func aPieceOnThePiano() throws {
        fromThePiano()
        player.late = 0.1
        let start = try player.perform([.init(key: 60, on: 0, off: 1), .init(key: 64, on: 1, off: 2, velocity: 90)])
        #expect(Speaker.round(start) == 1000.15)
        #expect(sent == [.init(at: 1000.15, message: [0x90, 60, 49]), .init(at: 1001.15, message: [0x80, 60, 64]), .init(at: 1001.15, message: [0x90, 64, 90]), .init(at: 1002.15, message: [0x80, 64, 64])])
        #expect(player.keys.isEmpty && !player.isOn)
    }

    /// At a time that is given it is heard at that time, from the iPad as from the piano; one that has passed is now.
    @Test(arguments: [(1005, 1005), (999, 1000.02)]) func atATime(_ time: Double, _ heard: Double) async throws {
        player.late = 0.1
        let onTheIPad = try player.perform([.init(key: 60, on: 0, off: 1)], at: time)
        await player.ends()
        let first = try #require(player.keys.first)
        #expect(first.at == Speaker.round(onTheIPad) && first.at == (heard == 1005 ? 1005 : 1000.12))
        fromThePiano()
        let onThePiano = try player.perform([.init(key: 60, on: 0, off: 1)], at: time)
        #expect(Speaker.round(onThePiano) == heard && sent.first?.at == heard)
    }

    /// The first piece after the start of the app: the piano is loaded and the sound begins, and what is heard still comes when it is said to.
    @Test func theFirstPieceIsInTime() async throws {
        player.isSlow = true
        let start = try player.perform([.init(key: 60, on: 0, off: 1)])
        await player.ends()
        #expect(player.keys.map(\.at) == [Speaker.round(start), Speaker.round(start + 1)])
    }

    /// The same key again: it goes up a moment before, and is never held for less than 30 ms; the last strike stays down as long as it should.
    @Test func theSameKeyAgain() async throws {
        let notes: [Sheet.Sounding] = [.init(key: 60, on: 0, off: 1), .init(key: 60, on: 1, off: 1.05), .init(key: 60, on: 1.05, off: 1.1), .init(key: 60, on: 1.1, off: 2)]
        try player.perform(notes, at: 1005)
        await player.ends()
        #expect(player.keys == [down(60, 1005), up(60, 1005.96), down(60, 1006), up(60, 1006.03), down(60, 1006.05), up(60, 1006.08), down(60, 1006.1), up(60, 1007)])
        fromThePiano()
        try player.perform(notes, at: 1005)
        #expect(sent.map(\.at) == [1005, 1005.96, 1006, 1006.03, 1006.05, 1006.08, 1006.1, 1007] && sent.map { $0.message[0] } == [0x90, 0x80, 0x90, 0x80, 0x90, 0x80, 0x90, 0x80])
    }

    /// Whatever force is asked for, a note is struck.
    @Test(arguments: [(-3, 1), (0, 1), (1, 1), (127, 127), (300, 127)]) func force(_ asked: Int, _ struck: Int) async throws {
        try player.perform([.init(key: 60, on: 0, off: 1, velocity: asked)])
        await player.ends()
        player.velocity = asked
        try player.perform([.init(key: 64, on: 0, off: 1)])
        await player.ends()
        #expect(player.keys.filter(\.down).map(\.force) == [struck, struck])
    }

    /// Another piece ends the one before: what sounds is let go, and its rest does not come.
    @Test func anotherPieceOnTheIPad() async throws {
        player.plays(to: 1005.2)
        try player.perform([.init(key: 60, on: 0, off: 2), .init(key: 64, on: 1, off: 2)], at: 1005)
        await player.wait { player.held == [60] }
        Clock.now = 1005.2
        try player.perform([.init(key: 72, on: 0, off: 1)], at: 1006)
        await player.ends()
        #expect(player.keys == [down(60, 1005), up(60, 1005.2), down(72, 1006), up(72, 1007)])
    }
    @Test func anotherPieceOnThePiano() throws {
        fromThePiano()
        try player.perform([.init(key: 60, on: 0, off: 2)], at: 1005)
        cables.clear()
        Clock.now = 1005.2
        try player.perform([.init(key: 72, on: 0, off: 1)], at: 1006)
        #expect(cables.dropped == [111] && sent == [.init(at: 1005.2, message: [0x80, 60, 64]), .init(at: 1006, message: [0x90, 72, 49]), .init(at: 1007, message: [0x80, 72, 64])])
    }

    /// Without a note nothing is played, and what sounded ends.
    @Test func aPieceWithoutNotes() throws {
        fromThePiano()
        try player.perform([.init(key: 60, on: 0, off: 2)], at: 1005)
        cables.clear()
        #expect(try player.perform([]) == 0)
        #expect(cables.dropped == [111] && sent.map(\.message) == [[0x80, 60, 64]])
    }

    /// One that follows lets the one before go on to its end; a stop ends both, and no key of either stays down.
    @Test func whatFollowsOnTheIPad() async throws {
        player.plays(to: 1007.5)
        try player.perform([.init(key: 60, on: 0, off: 10), .init(key: 62, on: 9, off: 10)], at: 1005)
        await player.wait { player.held == [60] }
        try player.perform([.init(key: 64, on: 0, off: 0.5), .init(key: 65, on: 1, off: 5)], at: 1006, follows: true)
        await player.wait { player.held == [60, 65] }
        #expect(player.keys == [down(60, 1005), down(64, 1006), up(64, 1006.5), down(65, 1007)])
        Clock.now = 1007.5
        player.stop()
        await player.wait { player.held.isEmpty }
        await player.ends()
        #expect(player.held.isEmpty && player.keys.filter(\.down).map(\.key) == [60, 64, 65] && !player.isOn)
    }
    @Test func whatFollowsOnThePiano() throws {
        fromThePiano()
        try player.perform([.init(key: 60, on: 0, off: 10)], at: 1005)
        cables.clear()
        try player.perform([.init(key: 64, on: 0, off: 5)], at: 1006, follows: true)
        #expect(cables.dropped.isEmpty && sent == [.init(at: 1006, message: [0x90, 64, 49]), .init(at: 1011, message: [0x80, 64, 64])])
        cables.clear()
        Clock.now = 1007
        player.stop()
        #expect(cables.dropped == [111] && Set(sent.map(\.message)) == [[0x80, 60, 64], [0x80, 64, 64]])
    }

    /// The one before sounds for longer than what follows it: a stop ends it also then.
    @Test func whatIsFollowedSoundsLonger() throws {
        fromThePiano()
        try player.perform([.init(key: 60, on: 0, off: 10)], at: 1005)
        try player.perform([.init(key: 64, on: 0, off: 1)], at: 1006, follows: true)
        cables.clear()
        Clock.now = 1008
        player.stop()
        #expect(cables.dropped == [111] && sent.map(\.message).contains([0x80, 60, 64]))
    }

    /// Stopped, the iPad is still; but the clicks of a training and the keys sound on.
    @Test(arguments: [(false, false), (true, false), (false, true)]) func stopped(_ playsKeys: Bool, _ clicks: Bool) async throws {
        player.playKeys(playsKeys)
        if clicks { player.startClicks(Settings()) }
        player.plays(to: 1005.2)
        try player.perform([.init(key: 60, on: 0, off: 2), .init(key: 64, on: 1, off: 2)], at: 1005)
        await player.wait { player.held == [60] }
        Clock.now = 1005.2
        player.stop()
        await player.ends()
        #expect(player.keys.filter(\.down).map(\.key) == [60] && player.isOn == (playsKeys || clicks))
        player.click(at: 1006, strong: true)
        #expect(player.ticks.count == (clicks ? 1 : 0))
        await cables.play([0x90, 72, 80])
        #expect(player.held.contains(72) == playsKeys)
    }

    /// A click sounds while there are clicks and is silent otherwise: on 31 December 2026 one that nobody had begun ended the program.
    @Test(arguments: [(Before.nothing, 0), (.stopped, 0), (.listened, 0), (.soundAnew, 0), (.begun, 1), (.listening, 1)], [(true, false), (false, false), (false, true)])
    func aClickSoundsWhileThereAreClicks(_ before: (state: Before, sounds: Int), _ kind: (strong: Bool, between: Bool)) {
        switch before.state {
        case .nothing: break
        case .stopped: player.startClicks(Settings()); player.stopClicks()
        case .listened: player.startListening(); player.stopListening()
        case .soundAnew: player.beginAnew()
        case .begun: player.startClicks(Settings())
        case .listening: player.startListening()
        }
        let count = player.ticks.count
        player.click(at: 1006, strong: kind.strong, between: kind.between)
        #expect(player.ticks.count == count + before.sounds)
        player.stopListening()
    }
    enum Before { case nothing, stopped, listened, soundAnew, begun, listening }

    // MARK: Singers

    /// The piano sings where it has a voice to spare: on a channel of its own, and a key of the player's that has the same pitch is not cut short by it.
    @Test func thePianoSings() async throws {
        cables.kawai = .init()
        fromThePiano()
        player.startClicks(Settings(), with: .singer)
        await cables.answer()
        cables.clear()
        try player.perform([.init(key: 60, on: 0, off: 1), .init(key: 60, on: 0.5, off: 1.5, by: .singer)], at: 1005)
        #expect(sent == [.init(at: 1005, message: [0x90, 60, 49]), .init(at: 1006, message: [0x80, 60, 64]), .init(at: 1005.5, message: [0x91, 60, 49]), .init(at: 1006.5, message: [0x81, 60, 64])])
        #expect(player.keys.isEmpty)
        cables.clear()
        try player.perform([.init(key: 72, on: 0, off: 1, by: .singer)], at: 1007, follows: true)
        cables.clear()
        player.stop()
        #expect(cables.dropped == [111] && Set(sent.map(\.message)) == [[0x80, 60, 64], [0x81, 60, 64], [0x81, 72, 64]])
    }

    /// Where the piano has none, the iPad sings, together with the piano also through headphones that play late.
    @Test func theIPadSingsToThePiano() async throws {
        fromThePiano()
        player.late = 0.2
        try player.perform([.init(key: 60, on: 0, off: 1), .init(key: 72, on: 0, off: 1, by: .singer)], at: 1005)
        await player.ends()
        #expect(player.keys == [down(72, 1005, by: .singer), up(72, 1006, by: .singer)])
        #expect(sent == [.init(at: 1005, message: [0x90, 60, 49]), .init(at: 1006, message: [0x80, 60, 64])])
    }

    /// The first song: the singer of the iPad has to be loaded, and still comes with the piano.
    @Test func theFirstSongIsInTime() async throws {
        fromThePiano()
        player.isSlow = true
        let start = try player.perform([.init(key: 60, on: 0, off: 1), .init(key: 72, on: 0, off: 1, by: .singer)])
        await player.ends()
        #expect(sent.map(\.at) == [Speaker.round(start), Speaker.round(start + 1)] && player.keys.map(\.at) == sent.map(\.at))
    }

    /// During a call the iPad cannot sing: that is told, and the piano plays its part.
    @Test func aSongDuringACall() {
        fromThePiano()
        player.isBusy = true
        #expect(throws: (any Error).self) { try player.perform([.init(key: 60, on: 0, off: 1), .init(key: 72, on: 0, off: 1, by: .singer)], at: 1005) }
        #expect(sent == [.init(at: 1005, message: [0x90, 60, 49]), .init(at: 1006, message: [0x80, 60, 64])])
    }

    /// Without the piano's keys the iPad plays both, each from its own voice, and both end together with a stop.
    @Test func theIPadPlaysAndSings() async throws {
        player.plays(to: 1005.2)
        try player.perform([.init(key: 60, on: 0, off: 1), .init(key: 60, on: 0.1, off: 1.1, by: .singer)], at: 1005)
        await player.wait { player.held.count == 2 }
        #expect(player.keys == [down(60, 1005), down(60, 1005.1, by: .singer)])
        Clock.now = 1005.2
        player.stop()
        await player.wait { player.held.isEmpty }
        #expect(player.held.isEmpty)
        await player.ends()
    }

    /// A song alone.
    @Test func theIPadSingsAlone() async throws {
        try player.perform([.init(key: 72, on: 0, off: 1, by: .singer)], at: 1005)
        await player.ends()
        #expect(player.keys == [down(72, 1005, by: .singer), up(72, 1006, by: .singer)])
    }

    // MARK: The band

    /// What the piano gets, each message with its time.
    private var times: [[UInt8]: Double] { Dictionary(sent.map { ($0.message, $0.at) }) { first, _ in first } }

    /// A Kawai has all of it: the drums among its drum sounds, on the channel of its metronome, and the bass as its second sound. The iPad is still.
    @Test func theBandOfThePiano() async throws {
        cables.kawai = .init()
        player.clicksOnKeyboard = true
        fromThePiano()
        player.startClicks(Settings(), with: .bass)
        await cables.answer()
        #expect(cables.kawai?.voice == [0x5F, 0x01, 0x20], "Wood Bass")
        cables.clear()
        try player.perform([.init(key: 60, on: 0, off: 1), .init(key: 36, on: 0.5, off: 0.75, by: .drums), .init(key: 40, on: 0.25, off: 1.5, by: .bass)], at: 1005)
        #expect(times == [[0x90, 60, 49]: 1005, [0x80, 60, 64]: 1006, [0x99, 36, 49]: 1005.5, [0x89, 36, 64]: 1005.75, [0x91, 40, 49]: 1005.25, [0x81, 40, 64]: 1006.5])
        #expect(player.keys.isEmpty)
    }

    /// The piano has one second sound at a time: where a violin plays with it, a cello beside that one has the violin's.
    @Test(arguments: [(Sheet.Instrument.violin, [UInt8](arrayLiteral: 0x79, 0x00, 0x28)), (.cello, [0x79, 0x00, 0x2A]), (.flute, [0x79, 0x00, 0x49])]) func twoPlayersShareThePianosSecondSound(_ first: Sheet.Instrument, _ sound: [UInt8]) async throws {
        cables.kawai = .init()
        fromThePiano()
        player.startClicks(Settings(), with: first)
        await cables.answer()
        #expect(cables.kawai?.voice == sound)
        cables.clear()
        try player.perform([.init(key: 76, on: 0, off: 1, by: first), .init(key: 48, on: 0, off: 1, by: .singer)], at: 1005)
        #expect(times == [[0x91, 76, 49]: 1005, [0x81, 76, 64]: 1006, [0x91, 48, 49]: 1005, [0x81, 48, 64]: 1006] && player.keys.isEmpty)
    }

    /// Where the iPad clicks it also plays the drums, and a piano without a second sound plays the bass with its own.
    @Test func theBandBesideAPianoWithoutSounds() async throws {
        player.clicksOnKeyboard = false
        fromThePiano()
        try player.perform([.init(key: 36, on: 0, off: 0.5, by: .drums), .init(key: 40, on: 0, off: 1, by: .bass), .init(key: 76, on: 0, off: 1, by: .violin)], at: 1005)
        await player.ends()
        #expect(times == [[0x90, 40, 49]: 1005, [0x80, 40, 64]: 1006])
        #expect(Set(player.keys.map { "\($0.by) \($0.key) \($0.down) \($0.at)" }) == ["drums 36 true 1005.0", "drums 36 false 1005.5", "violin 76 true 1005.0", "violin 76 false 1006.0"])
    }

    /// Each has its own sound on the iPad, and is heard on its beat though some of them sound later after the stroke.
    @Test(arguments: Sheet.Instrument.allCases) func eachOfTheBandIsHeardOnItsBeat(_ one: Sheet.Instrument) async throws {
        player.late = 0.2
        try player.perform([.init(key: 60, on: 0, off: 1, by: one)], at: 1005)
        await player.ends()
        #expect(player.keys == [down(60, 1005, by: one), up(60, 1006, by: one)])
    }

    /// Without the file of the band the piano plays the bass, and the singer what the strings and the flute have.
    @Test(arguments: [(Sheet.Instrument.bass, Sheet.Instrument.piano), (.violin, .singer), (.cello, .singer), (.flute, .singer), (.drums, .drums)]) func anIPadWithoutTheBand(_ one: Sheet.Instrument, _ other: Sheet.Instrument) async throws {
        player.withBand = false
        try player.perform([.init(key: 60, on: 0, off: 1, by: one)], at: 1005)
        await player.ends()
        #expect(player.keys == [down(60, 1005, by: other), up(60, 1006, by: other)])
    }

    /// Two of them on the same key do not cut each other short; the same one lets go of it a moment before it strikes again.
    @Test(arguments: [(Sheet.Instrument.cello, 1006.0), (.violin, 1005.46)]) func theSameKeyOfTwoPlayers(_ second: Sheet.Instrument, _ end: Double) async throws {
        try player.perform([.init(key: 60, on: 0, off: 1, by: .violin), .init(key: 60, on: 0.5, off: 1.5, by: second)], at: 1005)
        await player.ends()
        #expect(player.keys.first { !$0.down } == up(60, end, by: .violin))
    }

    /// How long before its time a note has to go out that nobody can foresee: 0.07 s, and from the iPad as much as the headphones and the slowest sound need.
    @Test(arguments: [([Sheet.Instrument.piano], 0.27), ([.drums, .bass], 0.275), ([.violin, .cello], 0.345), ([.piano, .singer], 0.34)] as [(Set<Sheet.Instrument>, Double)]) func howEarlyThePartnersNoteGoesOut(_ all: Set<Sheet.Instrument>, _ seconds: Double) {
        player.late = 0.2
        #expect(Speaker.round(player.ahead(for: all)) == seconds)
    }
    @Test func thePianosOwnNotesNeedNoHeadStart() {
        player.late = 0.2
        fromThePiano()
        #expect(Speaker.round(player.ahead(for: [.piano])) == 0.07)
    }
}
