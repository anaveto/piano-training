import Foundation
import Testing

/// The clicks of the metronome come in time, are told apart, and are as loud and of the sound that is set: from the iPad, or from a piano that plays them itself.
@MainActor struct ClicksTests {
    let cables = Cables(), player: Speaker

    /// The piano is paired, but off.
    init() {
        begin()
        cables.book.pair(Cables.pianoID, "CA701 MIDI")
        player = Speaker(cables.start())
    }

    /// The piano is switched on, and everything is to sound from it.
    private func pianoIsOn(answers: Bool = true) {
        cables.kawai = answers ? .init() : nil
        cables.on(Cables.piano)
        player.output = .keyboard
        cables.clear()
    }

    /// The first of a bar, another beat, and one between two beats: half a second apart, from half a second on.
    private func threeClicks() {
        let now = Clock.now
        player.click(at: now + 0.5, strong: true)
        player.click(at: now + 1, strong: false)
        player.click(at: now + 1.5, strong: false, between: true)
    }

    private struct Drum: Equatable { let at: Double, drum: UInt8, force: UInt8 }
    /// The clicks that the piano gets, on its channel for drums.
    private var drums: [Drum] { cables.sent.filter { $0.message[0] == 0x99 }.map { Drum(at: Speaker.round($0.at), drum: $0.message[1], force: $0.message[2]) } }
    private var places: [Double] { player.ticks.map(\.at) }
    private var sounds: [String] { player.ticks.map(\.sound) }
    private var loudness: [Double] { player.ticks.map(\.loudness) }
    private func drum(_ name: String) -> PianoDrumSound { PianoDrumSound.all.first { $0.name == name }! }
    /// The app is started again.
    private func again() -> Speaker { Speaker(player.midi) }

    // MARK: Listening to it

    /// The first bar at 60 in four quarters: the beats and what is between them have sounds of their own, and the first of the bar stands out.
    @Test func aBar() async {
        player.startListening()
        await go(4)
        #expect(places == [1000.25, 1000.75, 1001.25, 1001.75, 1002.25, 1002.75, 1003.25, 1003.75])
        #expect(sounds == ["KDM3Beat", "KDM3Sub", "KDM3Beat", "KDM3Sub", "KDM3Beat", "KDM3Sub", "KDM3Beat", "KDM3Sub"])
        #expect(loudness == [0.35, 0.126, 0.21, 0.126, 0.21, 0.126, 0.21, 0.126])
    }

    /// The second bar follows in time, and its first beat stands out again.
    @Test func theNextBar() async {
        player.startListening()
        await go(8)
        #expect(player.ticks.dropFirst(8).prefix(3) == [.init(at: 1004.25, sound: "KDM3Beat", loudness: 0.35), .init(at: 1004.75, sound: "KDM3Sub", loudness: 0.126), .init(at: 1005.25, sound: "KDM3Beat", loudness: 0.21)])
    }

    /// Six eighths are two beats of three eighths each, not six beats.
    @Test func sixEighths() async throws {
        player.listenMetre = try #require(.named("6/8"))
        player.startListening()
        await go(3)
        #expect(places == [1000.25, 1000.75, 1001.25, 1001.75, 1002.25, 1002.75])
        #expect(sounds == ["KDM3Beat", "KDM3Sub", "KDM3Sub", "KDM3Beat", "KDM3Sub", "KDM3Sub"])
        #expect(loudness == [0.35, 0.126, 0.126, 0.21, 0.126, 0.126])
    }

    /// A bar that is over in less than 30 ms: its first beat is heard in every second one alone, and the clicks go on in time.
    @Test func aBarShorterThanAClick() async throws {
        player.listenTempo = 500
        player.listenMetre = try #require(.named("3/64"))
        player.startListening()
        await go(2)
        let gaps = zip(places, places.dropFirst()).map { $1 - $0 }
        // A 64th is 7.5 ms long, the bar 22.5.
        #expect(gaps.count > 30 && gaps.allSatisfy { abs($0 - 0.045) < 0.001 }, "\(gaps.prefix(8))")
    }

    /// Slow beats are divided, below 60 a minute too, and the more the slower they are; where the clicks would run into each other they stand alone.
    @Test(arguments: [(10, 7), (30, 3), (45, 1), (59, 1), (60, 1), (120, 1), (300, 1), (301, 0), (500, 0)]) func betweenTheBeats(_ tempo: Int, _ between: Int) async {
        player.listenTempo = tempo
        player.startListening()
        let beat = 60 / Double(tempo)
        await go(beat + 0.25)
        let first = player.ticks.filter { $0.at < 1000.249 + beat }
        #expect(first.map(\.sound) == ["KDM3Beat"] + Array(repeating: "KDM3Sub", count: between))
        #expect(player.ticks.contains { abs($0.at - 1000.25 - beat) < 0.001 && $0.sound == "KDM3Beat" })
    }

    /// Where the settings have no ticks between beats, none are heard.
    @Test func withoutTicksBetween() async {
        player.startListening(subdivision: .init(divides: false))
        await go(4)
        #expect(places == [1000.25, 1001.25, 1002.25, 1003.25] && Set(sounds) == ["KDM3Beat"])
    }

    /// How much softer the other beats and those between are is set, too.
    @Test func asMuchSofterAsIsSet() async {
        player.startListening(weak: 0.5, between: 0.4)
        await go(1.2)
        #expect(loudness == [0.35, 0.07, 0.175])
    }

    /// Another tempo or time signature begins a new bar at once, and nothing of the old one comes any more.
    @Test func anotherTempo() async {
        player.startListening()
        await go(1)
        player.listenTempo = 120
        await go(0.6)
        #expect(player.ticks.dropFirst(2) == [.init(at: 1001.25, sound: "KDM3Beat", loudness: 0.35), .init(at: 1001.5, sound: "KDM3Sub", loudness: 0.126)])
    }
    @Test func anotherTimeSignature() async throws {
        player.startListening()
        await go(1)
        player.listenMetre = try #require(.named("3/8"))
        await go(1)
        #expect(player.ticks.dropFirst(2) == [.init(at: 1001.25, sound: "KDM3Beat", loudness: 0.35), .init(at: 1001.75, sound: "KDM3Sub", loudness: 0.126)])
    }

    /// Chosen while nothing sounds, they begin nothing.
    @Test func chosenInSilence() async throws {
        player.listenTempo = 90
        player.listenMetre = try #require(.named("3/4"))
        await go(5)
        #expect(player.ticks.isEmpty && !player.isListening && !player.isOn)
    }

    /// The button starts it and stops it.
    @Test func theButton() async {
        player.toggleListening(weak: 0.5, between: 0.4, subdivision: .init(divides: false))
        #expect(player.isListening)
        await go(1.2)
        #expect(loudness == [0.35, 0.175])
        player.toggleListening()
        #expect(!player.isListening)
    }

    /// Stopped, it is still at once: a click that was handed over already does not come, whether the iPad plays the keys meanwhile or not.
    @Test(arguments: [false, true]) func stopped(_ playsKeys: Bool) async {
        player.playKeys(playsKeys)
        player.startListening()
        await go(0.2)
        player.stopListening()
        await go(5)
        #expect(player.ticks.isEmpty && !player.isListening)
        #expect(player.isOn == playsKeys)
    }

    /// It goes on while a question is stopped, and while the user's keys go back from the iPad to the piano, as another output has it.
    @Test func itGoesOn() async throws {
        player.playKeys(true)
        player.startListening()
        await go(0.2)
        player.playKeys(false)
        await go(0.5)
        #expect(places == [1000.25, 1000.75])
        try player.play([[60]], duration: 0.5, spacing: 0)
        player.stop()
        await go(0.5)
        #expect(places == [1000.25, 1000.75, 1001.25])
        player.stopListening()
        #expect(!player.isOn)
    }

    /// Stopped and begun again right away, there is one row of clicks, not two.
    @Test func begunAgain() async {
        player.startListening()
        await go(0.1)
        player.stopListening()
        player.startListening()
        await go(0.5)
        #expect(places == [1000.35])
    }

    /// A second start changes nothing.
    @Test func startedTwice() async {
        player.startListening()
        await go(0.1)
        player.startListening()
        await go(0.9)
        #expect(places == [1000.25, 1000.75])
    }

    /// While someone calls it cannot sound: the button stands where it was, the piano has its screen back, and afterwards it works.
    @Test func duringACall() async {
        pianoIsOn()
        player.isBusy = true
        player.startListening()
        #expect(!player.isListening && cables.own == [KawaiTests.Piano.signIn, KawaiTests.Piano.signOut])
        player.isBusy = false
        player.output = .separate
        player.startListening()
        await go(0.2)
        #expect(player.isListening && places == [1000.25])
    }

    /// Headphones that play late, as those by Bluetooth do, get each click so much earlier: none is handed over when its time has passed.
    @Test(arguments: [0.01, 0.08, 0.2]) func throughHeadphones(_ late: Double) async {
        player.late = late
        player.startListening()
        await go(1.5)
        #expect(places == [1000.25, 1000.75, 1001.25].map { Speaker.round($0 + late) } && player.tooLate.isEmpty)
    }

    // MARK: How loud

    /// The beats and what is between them each have a volume of their own, which holds from the next click on.
    @Test(arguments: [(100, 100, 0.126, 0.21), (50, 100, 0.126, 0.0525), (100, 20, 0.005, 0.21), (5, 5, 0.0003, 0.0005)]) func volumes(_ beat: Int, _ subdivision: Int, _ between: Double, _ next: Double) async {
        player.startListening()
        await go(0.2)
        (player.beatLevel, player.subdivisionLevel) = (beat, subdivision)
        await go(1)
        #expect(loudness == [0.35, between, next])
    }

    /// They are kept, and never leave 5 to 100 %.
    @Test(arguments: [(-1, 5), (4, 5), (5, 5), (73, 73), (100, 100), (101, 100), (1000, 100)]) func volumesWithinBounds(_ asked: Int, _ stands: Int) {
        (player.beatLevel, player.subdivisionLevel) = (50, 60)
        player.beatLevel = asked
        #expect((player.beatLevel, player.subdivisionLevel) == (stands, 60) && again().beatLevel == stands)
        player.subdivisionLevel = asked
        #expect((player.beatLevel, player.subdivisionLevel) == (stands, stands))
        let next = again()
        #expect((next.beatLevel, next.subdivisionLevel) == (stands, stands))
    }

    /// So are the tempo to listen to, from 1 to 500, and the time signature.
    @Test(arguments: [(-5, 1), (0, 1), (1, 1), (123, 123), (500, 500), (501, 500)]) func tempoWithinBounds(_ asked: Int, _ stands: Int) throws {
        player.listenTempo = asked
        #expect(player.listenTempo == stands && again().listenTempo == stands)
        player.listenMetre = try #require(.named("6/8"))
        let next = again()
        #expect(next.listenTempo == stands && next.listenMetre.name == "6/8")
    }

    /// Before anything is chosen.
    @Test func firstValues() {
        #expect((player.beatLevel, player.subdivisionLevel, player.listenTempo, player.listenMetre.name) == (100, 100, 60, "4/4"))
        #expect((player.keyboardBeatSound.name, player.keyboardSubdivisionSound.name, player.ipadBeatSound.name, player.ipadSubdivisionSound.name) == ("Low Wood Block", "Hi Wood Block", "Korg KDM-3", "Korg KDM-3"))
        #expect(!player.sameSound.isOn && player.hiddenKeyboard.away.isEmpty && player.hiddenIPad.away.isEmpty && player.clicksOnKeyboard && player.output == .separate)
        #expect((player.velocity, player.fading) == (49, 20))
    }

    // MARK: While a training goes on

    /// The clicks come when the training wants them, as much softer as its settings say.
    @Test func aTraining() {
        var settings = Settings()
        (settings.weakBeat, settings.betweenBeat) = (50, 40)
        player.startClicks(settings)
        threeClicks()
        #expect(player.ticks == [.init(at: 1000.5, sound: "KDM3Beat", loudness: 0.35), .init(at: 1001, sound: "KDM3Beat", loudness: 0.175), .init(at: 1001.5, sound: "KDM3Sub", loudness: 0.07)])
    }

    /// The next one has settings of its own.
    @Test func theNextTraining() {
        player.startClicks(Settings())
        player.stopClicks()
        var settings = Settings()
        (settings.weakBeat, settings.betweenBeat) = (100, 50)
        player.startClicks(settings)
        threeClicks()
        #expect(loudness == [0.35, 0.35, 0.175])
    }

    /// It ends the listening: there is one metronome.
    @Test func aTrainingEndsTheListening() async {
        player.startListening()
        await go(0.2)
        player.startClicks(Settings())
        await go(5)
        #expect(!player.isListening && places == [1000.25])
    }

    /// Listened to in between, its own clicks go on afterwards.
    @Test func listenedToInBetween() async {
        player.startClicks(Settings())
        player.startListening()
        player.stopListening()
        await go(1)
        threeClicks()
        #expect(places == [1001.5, 1002, 1002.5])
    }

    /// It ends, and what was handed over does not come any more.
    @Test(arguments: [false, true]) func aTrainingEnds(_ playsKeys: Bool) {
        player.playKeys(playsKeys)
        player.startClicks(Settings())
        threeClicks()
        player.stopClicks()
        #expect(player.ticks.isEmpty && player.isOn == playsKeys)
    }

    /// The end of a training ends the listening, too.
    @Test func theEndOfATrainingEndsTheListening() async {
        player.startClicks(Settings())
        player.startListening()
        player.stopClicks()
        await go(5)
        #expect(!player.isListening && player.ticks.isEmpty)
    }

    /// It begins during a call: once that is over the clicks are there.
    @Test func afterACall() {
        player.isBusy = true
        player.startClicks(Settings())
        threeClicks()
        #expect(player.ticks.isEmpty)
        player.isBusy = false
        player.goOn()
        threeClicks()
        #expect(places == [1000.5, 1001, 1001.5])
    }

    /// Headphones go in or out: the clicks go on, those of a training as well as those that are listened to.
    @Test func headphonesDuringATraining() {
        player.startClicks(Settings())
        player.isStopped()
        player.goOn()
        threeClicks()
        #expect(places == [1000.5, 1001, 1001.5])
    }
    @Test func headphonesWhileListening() async {
        player.startListening()
        player.isStopped()
        player.goOn()
        await go(1.5)
        #expect(places == [1000.25, 1000.75, 1001.25])
    }
    /// Where nothing sounds they start nothing.
    @Test func headphonesInSilence() {
        player.startClicks(Settings())
        player.stopClicks()
        player.goOn()
        #expect(!player.isOn)
    }

    /// The sound of the iPad ends and begins again as a whole: the clicks go on as loud as they were.
    @Test func allAnewDuringATraining() {
        player.beatLevel = 50
        player.startClicks(Settings())
        player.isLost()
        player.beginAnew()
        threeClicks()
        #expect(loudness == [0.0875, 0.0525, 0.126])
    }
    @Test func allAnewWhileListening() async {
        player.beatLevel = 50
        player.startListening()
        player.isLost()
        player.beginAnew()
        await go(1.2)
        #expect(loudness == [0.0875, 0.126, 0.0525])
    }
    @Test func allAnewInSilence() {
        player.isLost()
        player.beginAnew()
        #expect(!player.isOn)
    }

    // MARK: Which sound

    /// Chosen while it ticks, in a training or while one listens, the next click has it.
    @Test(arguments: [false, true]) func anotherSoundOfTheIPad(_ isListening: Bool) {
        if isListening { player.startListening() } else { player.startClicks(Settings()) }
        player.ipadBeatSound = .pianoMarvel
        threeClicks()
        #expect(sounds == ["MarvelBeat", "MarvelBeat", "KDM3Sub"])
        player.ipadSubdivisionSound = .beep
        threeClicks()
        #expect(sounds.suffix(3) == ["MarvelBeat", "MarvelBeat", "BeepSub"])
    }

    /// One sound for both, each at its own volume; without it the pair is there again.
    @Test(arguments: [false, true]) func oneSoundOfTheIPadForBoth(_ isListening: Bool) {
        if isListening { player.startListening() } else { player.startClicks(Settings()) }
        player.subdivisionLevel = 50
        player.sameSound = SameSound(isOn: true, keyboard: .defaultBeat, ipad: .woodblock)
        threeClicks()
        #expect(sounds == ["WoodBeat", "WoodBeat", "WoodBeat"] && loudness == [0.35, 0.21, 0.0315])
        player.sameSound.isOn = false
        threeClicks()
        #expect(sounds.suffix(3) == ["KDM3Beat", "KDM3Beat", "KDM3Sub"])
    }

    /// What is chosen is there at the next start.
    @Test func soundsAreKept() {
        (player.keyboardBeatSound, player.keyboardSubdivisionSound) = (drum("Claves"), drum("Maracas"))
        (player.ipadBeatSound, player.ipadSubdivisionSound) = (.pianoMarvel, .beep)
        player.sameSound = SameSound(isOn: true, keyboard: drum("Cowbell"), ipad: .woodblock)
        let next = again()
        #expect((next.keyboardBeatSound.name, next.keyboardSubdivisionSound.name, next.ipadBeatSound, next.ipadSubdivisionSound) == ("Claves", "Maracas", .pianoMarvel, .beep))
        #expect(next.sameSound == SameSound(isOn: true, keyboard: drum("Cowbell"), ipad: .woodblock))
    }
    /// Each by itself, whatever is chosen after it.
    @Test func eachSoundIsKept() {
        player.keyboardBeatSound = drum("Claves")
        #expect(again().keyboardBeatSound.name == "Claves")
        player.keyboardSubdivisionSound = drum("Maracas")
        #expect(again().keyboardSubdivisionSound.name == "Maracas")
        player.ipadBeatSound = .pianoMarvel
        #expect(again().ipadBeatSound == .pianoMarvel)
        player.ipadSubdivisionSound = .beep
        #expect(again().ipadSubdivisionSound == .beep)
    }

    // MARK: Hidden sounds

    /// A hidden sound leaves the lists at once and for good, and what played it goes on to the next one; the others stay.
    @Test func hidden() {
        (player.keyboardBeatSound, player.sameSound.keyboard) = (drum("Mute Triangle"), drum("Mute Triangle"))
        player.hide(drum("Mute Triangle"), true)
        #expect((player.keyboardBeatSound.name, player.keyboardSubdivisionSound.name, player.sameSound.keyboard.name) == ("Open Triangle", "Hi Wood Block", "Open Triangle"))
        player.ipadSubdivisionSound = .beep
        player.hide(.kdm3, true)
        #expect((player.ipadBeatSound, player.ipadSubdivisionSound, player.sameSound.ipad) == (.pianoMarvel, .beep, .pianoMarvel))
        let next = again()
        #expect(next.hiddenKeyboard.away.map(\.name) == ["Mute Triangle"] && next.hiddenIPad.away == [.kdm3])
        #expect(next.keyboardBeatSound.name == "Open Triangle" && next.ipadBeatSound == .pianoMarvel)
    }

    /// Among the hidden ones it is only heard: afterwards what was chosen before is there again.
    @Test func hiddenOnesAreHeard() {
        (player.keyboardBeatSound, player.ipadBeatSound) = (drum("Claves"), .woodblock)
        player.hide(drum("Mute Triangle"), true)
        player.hide(.beep, true)
        player.showsHidden = true
        (player.keyboardBeatSound, player.ipadBeatSound) = (drum("Mute Triangle"), .beep)
        #expect(player.keyboardBeatSound.name == "Mute Triangle" && player.ipadBeatSound == .beep)
        player.showsHidden = false
        #expect(player.keyboardBeatSound.name == "Claves" && player.ipadBeatSound == .woodblock)
    }

    /// The arrows go through what stands in the list and step over what is hidden, or through the hidden ones alone; at the end they begin anew.
    @Test func theArrowsStepOverWhatIsHidden() {
        let list = MetronomeSound.list
        var hidden = HiddenSounds<MetronomeSound>()
        #expect(hidden.next(after: list[0]) == list[1] && hidden.next(after: list[0], by: -1) == list.last && hidden.next(after: list.last!) == list[0])
        for sound in [list[1], list[3]] { hidden.hide(sound) }
        #expect(hidden.next(after: list[0]) == list[2] && hidden.next(after: list[2], by: -1) == list[0] && hidden.next(after: list[2]) == list[4])
        #expect(hidden.next(after: list[0], among: true) == list[1] && hidden.next(after: list[1], among: true) == list[3] && hidden.next(after: list[3], among: true) == list[1] && hidden.next(after: list[1], by: -1, among: true) == list[3])
        hidden.show(list[3])
        #expect(hidden.next(after: list[1], among: true) == list[1], "the only hidden one stays")
    }
    /// One sound is always left.
    @Test func theLastOneIsNotHidden() {
        var hidden = HiddenSounds<MetronomeSound>()
        for sound in MetronomeSound.list { hidden.hide(sound) }
        #expect(hidden.shown == [MetronomeSound.list.last!] && !hidden.canHide(MetronomeSound.list.last!))
        #expect(hidden.next(after: MetronomeSound.list.last!) == MetronomeSound.list.last!)
    }

    /// Brought back there, it stays the chosen one.
    @Test func broughtBack() {
        player.hide(drum("Mute Triangle"), true)
        player.hide(.beep, true)
        player.showsHidden = true
        (player.keyboardBeatSound, player.ipadBeatSound) = (drum("Mute Triangle"), .beep)
        player.hide(drum("Mute Triangle"), false)
        player.hide(.beep, false)
        player.showsHidden = false
        #expect(player.keyboardBeatSound.name == "Mute Triangle" && player.ipadBeatSound == .beep)
        #expect(player.hiddenKeyboard.away.isEmpty && player.hiddenIPad.away.isEmpty)
    }

    /// Hidden while one goes through the hidden ones, a sound is heard on until that is done; then the next one is there.
    @Test func hiddenAmongTheHidden() {
        player.showsHidden = true
        player.hide(drum("Low Wood Block"), true)
        player.hide(.kdm3, true)
        #expect(player.keyboardBeatSound.name == "Low Wood Block" && player.ipadBeatSound == .kdm3)
        player.showsHidden = false
        #expect(player.keyboardBeatSound.name == "Mute Cuica" && player.ipadBeatSound == .pianoMarvel)
    }

    /// The app ends while a hidden one is listened to: at the next start a shown one is chosen.
    @Test func endedAmongTheHidden() {
        player.hide(drum("Mute Triangle"), true)
        player.hide(.kdm3, true)
        player.showsHidden = true
        (player.keyboardBeatSound, player.ipadBeatSound) = (drum("Mute Triangle"), .kdm3)
        let next = again()
        #expect(next.keyboardBeatSound.name == "Open Triangle" && next.ipadBeatSound == .pianoMarvel)
    }

    /// The first values of the sound: all are in the lists again, and the pairs are those of the start.
    @Test func allSoundsAgain() {
        player.hide(drum("Mute Triangle"), true)
        player.hide(.beep, true)
        (player.keyboardBeatSound, player.keyboardSubdivisionSound, player.ipadBeatSound, player.ipadSubdivisionSound) = (drum("Claves"), drum("Maracas"), .woodblock, .pianoMarvel)
        player.sameSound = SameSound(isOn: true, keyboard: drum("Cowbell"), ipad: .woodblock)
        player.showsHidden = true
        player.resetSounds()
        #expect(player.hiddenKeyboard.away.isEmpty && player.hiddenIPad.away.isEmpty && !player.showsHidden)
        #expect((player.keyboardBeatSound.name, player.keyboardSubdivisionSound.name, player.ipadBeatSound, player.ipadSubdivisionSound) == ("Low Wood Block", "Hi Wood Block", .kdm3, .kdm3))
        #expect(player.sameSound == SameSound(isOn: false, keyboard: drum("Low Wood Block"), ipad: .kdm3))
    }

    // MARK: From the piano

    /// A piano that has answered plays the clicks itself, each kind with its own sound and force; the iPad is still.
    @Test func thePianoClicks() async {
        pianoIsOn()
        player.startClicks(Settings())
        await cables.answer()
        threeClicks()
        #expect(drums == [.init(at: 1000.5, drum: 77, force: 75), .init(at: 1001, drum: 77, force: 58), .init(at: 1001.5, drum: 76, force: 45)])
        #expect(cables.sent.filter { $0.message[0] == 0x89 }.map { Speaker.round($0.at) } == [1000.54, 1001.04, 1001.54])
        #expect(player.ticks.isEmpty)
    }

    /// The volumes hold there, too.
    @Test(arguments: [(50, 100, [38, 29, 45]), (100, 20, [75, 58, 9]), (5, 5, [4, 3, 2])] as [(Int, Int, [UInt8])]) func volumesOfThePiano(_ beat: Int, _ subdivision: Int, _ force: [UInt8]) async {
        pianoIsOn()
        player.startClicks(Settings())
        await cables.answer()
        (player.beatLevel, player.subdivisionLevel) = (beat, subdivision)
        threeClicks()
        #expect(drums.map(\.force) == force)
    }

    /// Listening, the arrows go from sound to sound, and the next click has it.
    @Test func arrowsWhileListening() async {
        pianoIsOn()
        player.startListening()
        await cables.answer()
        await go(1)
        #expect(drums == [.init(at: 1000.25, drum: 77, force: 75), .init(at: 1000.75, drum: 76, force: 45)])
        (player.keyboardBeatSound, player.keyboardSubdivisionSound) = (player.keyboardBeatSound.next, drum("Maracas"))
        await go(1)
        #expect(drums.dropFirst(2).map(\.drum) == [78, 70] && player.isListening && player.ticks.isEmpty)
        player.stopListening()
        #expect(cables.own.last == KawaiTests.Piano.signOut)
    }

    /// One sound for both.
    @Test func oneSoundOfThePianoForBoth() async {
        pianoIsOn()
        player.sameSound = SameSound(isOn: true, keyboard: drum("Mute Cuica"), ipad: .kdm3)
        player.startClicks(Settings())
        await cables.answer()
        threeClicks()
        #expect(drums.map(\.drum) == [78, 78, 78] && drums.map(\.force) == [75, 58, 45])
    }

    /// Clicks that are wanted before the answer wait for it, and come at their time.
    @Test func beforeTheAnswer() {
        pianoIsOn()
        player.startClicks(Settings())
        threeClicks()
        #expect(drums.isEmpty && player.ticks.isEmpty)
        Clock.now = 1000.1
        player.midi.kawai.receive(KawaiTests.Piano.welcome)
        #expect(drums.map(\.at) == [1000.5, 1001, 1001.5] && player.ticks.isEmpty)
    }

    /// One whose time has passed meanwhile sounds at once.
    @Test func tooLate() {
        pianoIsOn()
        player.startClicks(Settings())
        player.click(at: 1000.05, strong: true)
        Clock.now = 1000.1
        player.midi.kawai.receive(KawaiTests.Piano.welcome)
        #expect(drums == [.init(at: 1000.1, drum: 77, force: 75)])
    }

    /// A keyboard that does not answer gets no click: the iPad plays them, also those that waited.
    @Test func noAnswer() async {
        pianoIsOn(answers: false)
        player.startClicks(Settings())
        threeClicks()
        await withCheckedContinuation { known in player.midi.kawai.whenKnown { _ in known.resume() } }
        #expect(places == [1000.5, 1001, 1001.5] && sounds == ["KDM3Beat", "KDM3Beat", "KDM3Sub"])
        #expect(drums.isEmpty)
    }

    /// Without the piano's clicks the piano has its screen back and gets none; with them they are there again. The switch is kept.
    @Test func withoutTheClicksOfThePiano() async {
        pianoIsOn()
        player.startClicks(Settings())
        await cables.answer()
        player.clicksOnKeyboard = false
        #expect(cables.own.last == KawaiTests.Piano.signOut && !again().clicksOnKeyboard)
        threeClicks()
        #expect(drums.isEmpty && places == [1000.5, 1001, 1001.5])
        player.clicksOnKeyboard = true
        await cables.answer()
        threeClicks()
        #expect(drums.map(\.drum) == [77, 77, 76] && player.ticks.count == 3)
        #expect(again().clicksOnKeyboard)
    }

    /// Where not everything is to sound from the piano, it is not asked and the iPad clicks.
    @Test(arguments: [Output.separate, .iPad]) func fromTheIPad(_ output: Output) {
        pianoIsOn()
        player.output = output
        player.startClicks(Settings())
        threeClicks()
        #expect(cables.own.isEmpty && drums.isEmpty && places == [1000.5, 1001, 1001.5])
    }

    /// Chosen in the middle of it, the clicks go over to the piano and back.
    @Test func overToThePianoAndBack() async {
        pianoIsOn()
        player.output = .separate
        player.startClicks(Settings())
        player.output = .keyboard
        await cables.answer()
        threeClicks()
        #expect(drums.count == 3 && player.ticks.isEmpty)
        player.output = .separate
        #expect(cables.own.last == KawaiTests.Piano.signOut)
        threeClicks()
        #expect(drums.count == 3 && player.ticks.count == 3)
    }

    /// Chosen while nothing sounds, the piano is left alone.
    @Test func chosenWhileNothingSounds() {
        pianoIsOn()
        player.output = .separate
        player.output = .keyboard
        (player.clicksOnKeyboard, player.beatLevel) = (false, 50)
        player.clicksOnKeyboard = true
        #expect(cables.own.isEmpty && cables.sent.isEmpty)
    }

    /// The piano goes off in the middle of it: the iPad clicks. As soon as it is on again, the piano does.
    @Test func thePianoGoesAndComesBack() async {
        pianoIsOn()
        player.startClicks(Settings())
        await cables.answer()
        cables.off(Cables.piano)
        threeClicks()
        #expect(drums.isEmpty && places == [1000.5, 1001, 1001.5])
        cables.on(Cables.piano)
        await cables.answer()
        threeClicks()
        #expect(drums.count == 3 && player.ticks.count == 3)
    }

    /// A singer comes with the piano also where the iPad clicks.
    @Test func aSingerWithoutThePianosClicks() async {
        pianoIsOn()
        player.clicksOnKeyboard = false
        player.startClicks(Settings(), with: .singer)
        await cables.answer()
        #expect(player.midi.kawai.sings)
        threeClicks()
        #expect(drums.isEmpty && places == [1000.5, 1001, 1001.5])
    }

    /// The song is over: who listens to the iPad's clicks afterwards leaves the piano its screen.
    @Test func afterASong() async {
        pianoIsOn()
        player.clicksOnKeyboard = false
        player.startClicks(Settings(), with: .singer)
        await cables.answer()
        player.stopClicks()
        cables.clear()
        player.startListening()
        #expect(cables.own.isEmpty)
    }

    /// The training ends: what the piano was sent ahead does not come, and it has its screen back.
    @Test func aTrainingAtThePianoEnds() async {
        pianoIsOn()
        player.startClicks(Settings())
        await cables.answer()
        threeClicks()
        cables.clear()
        player.stopClicks()
        #expect(cables.dropped == [111] && cables.own == [KawaiTests.Piano.signOut] && cables.sent.isEmpty)
    }

    /// Where the iPad clicks, the piano goes on with what the app plays on it.
    @Test func aPieceGoesOn() async throws {
        pianoIsOn()
        player.clicksOnKeyboard = false
        player.startClicks(Settings())
        try player.perform([.init(key: 60, on: 0, off: 5)])
        cables.clear()
        player.stopClicks()
        #expect(cables.dropped.isEmpty && cables.sent.isEmpty)
    }

    /// Where the piano clicks, its clicks and the notes cannot be told apart any more: the notes end, and no key stays down.
    @Test func aPieceEndsWithTheClicks() async throws {
        pianoIsOn()
        player.startClicks(Settings())
        await cables.answer()
        try player.perform([.init(key: 60, on: 0, off: 5)])
        cables.clear()
        player.stopClicks()
        #expect(cables.dropped == [111] && cables.sent.map(\.message) == [[0x80, 60, 64]])
    }
}
