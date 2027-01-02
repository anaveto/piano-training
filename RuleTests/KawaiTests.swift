import Testing

/// A piano that clicks itself: the metronome sounds from the piano once the app has signed in there, and from the iPad where the piano does not answer or has taken its sounds back.
@MainActor struct KawaiTests {
    let piano = Piano(), app: Kawai
    init() {
        begin()
        app = Kawai { [piano] in piano.take($0) }
    }

    /// A Kawai's side of the talk (github.com/int11/opengrand, REMOTE_PROTOCOL.md). What it says waits in `says` until a test lets the app hear it.
    @MainActor final class Piano {
        var says: [[UInt8]] = []
        private(set) var got: [[UInt8]] = []
        /// The sound that the player has chosen, and that of the channel for a voice; on some pianos both are one.
        var player: [UInt8] = [0x5F, 0x70, 0x00], hasOneSound = false
        private(set) var voice: [UInt8] = []
        private var knowsTheApp = false
        static let signIn: [UInt8] = [0x40, 0x7F, 0x7E, 0x08, 0x02, 0x01, 0x01], signOut: [UInt8] = [0x40, 0x7F, 0x7E, 0x08, 0x02, 0x01, 0x00]
        static let welcome: [UInt8] = [0x40, 0x7F, 0x7E, 0x04, 0x1E, 0x02, 0x00, 0x40], farewell: [UInt8] = [0x40, 0x7F, 0x7E, 0x04, 0x1E, 0x01, 0x00]

        func take(_ message: [UInt8]) {
            got.append(message)
            switch (message[2], Array(message[5...].prefix(3))) {
            case (0x7E, [0x01, 0x01]): knowsTheApp = true; says.append(Self.welcome)
            case (0x7E, [0x01, 0x00]): knowsTheApp = false
            case (0x02, [0x55, 0x00, 0x00]) where knowsTheApp: says.append([0x40, 0x7F, 0x10, 0x04, 0x1E, 0x55, 0x00, 0x00] + player)
            case (0x10, [0x55, 0x00, 0x31]) where knowsTheApp && !hasOneSound: voice = Array(message[8...])
            case (0x10, _) where knowsTheApp: player = Array(message[8...])
            case (0x07, _): break
            default: Issue.record("a message that this piano does not know: \(message)")
            }
        }
    }

    /// The app hears all that the piano has to say.
    private func hear() { while !piano.says.isEmpty { app.receive(piano.says.removeFirst()) } }
    /// Who gives the next click, once it is known.
    private func theNextClickIsThePianos() async -> Bool { await withCheckedContinuation { known in app.whenKnown { known.resume(returning: $0) } } }
    /// Between two exercises the app signs out and at once in again.
    private func outAndInAgain() { app.end(); app.begin() }

    /// The app has signed in, and the piano has answered.
    @Test func aPianoThatAnswersClicks() async {
        app.begin()
        #expect(piano.got == [Piano.signIn])
        hear()
        #expect(await theNextClickIsThePianos())
    }

    /// After a sign-out and a new sign-in the clicks moved to the iPad: the piano's word on the sign-out came late, and was taken for its end. The piano goes on clicking, whenever that word comes.
    @Test(arguments: [0, 1]) func aLateWordOnTheSignOutLeavesTheClicksWithThePiano(_ answersBefore: Int) async {
        app.begin(); hear()
        outAndInAgain()
        piano.says.insert(Piano.farewell, at: answersBefore)
        hear()
        #expect(await theNextClickIsThePianos())
    }

    /// The same each time: exercise after exercise.
    @Test func soItIsAfterEachExercise() async {
        app.begin(); hear()
        for exercise in 1...5 {
            outAndInAgain()
            piano.says.append(Piano.farewell)
            hear()
            #expect(await theNextClickIsThePianos(), "exercise \(exercise)")
        }
    }

    /// Where the piano's own screen takes the sounds back, the iPad clicks from then on, and the app does not fight for them.
    @Test(arguments: [[0x01, 0x00], [0x00, 0x00]] as [[UInt8]]) func theIPadClicksWhereThePianoTakesItsSoundsBack(_ word: [UInt8]) async {
        app.begin(); hear()
        app.receive([0x40, 0x7F, 0x7E, 0x04, 0x1E] + word)
        #expect(await theNextClickIsThePianos() == false)
        #expect(piano.got == [Piano.signIn])
    }

    /// For the next exercise the piano is asked again, and clicks.
    @Test func afterThatThePianoIsAskedAgain() async {
        app.begin(); hear()
        app.receive(Piano.farewell)
        outAndInAgain()
        hear()
        #expect(await theNextClickIsThePianos())
    }

    /// A piano of another make does not answer: the click that waits is given by the iPad, and nothing but the question was sent.
    @Test func theIPadClicksWhereNoAnswerComes() async {
        app.begin()
        #expect(await theNextClickIsThePianos() == false)
        #expect(piano.got == [Piano.signIn])
    }

    /// An answer that comes after the first clicks gives the next ones to the piano.
    @Test func aLateAnswerGivesTheClicksToThePiano() async {
        app.begin()
        #expect(await theNextClickIsThePianos() == false)
        hear()
        #expect(await theNextClickIsThePianos())
    }

    /// Without a link the iPad clicks, and with a new one the piano is asked again.
    @Test func aNewLinkAsksAgain() async {
        app.begin(); hear()
        app.relink(false)
        #expect(await theNextClickIsThePianos() == false)
        app.relink(true); hear()
        #expect(await theNextClickIsThePianos())
    }

    /// Another instrument takes the piano's place, one that does not answer: it is asked once, and not before each exercise again, which would hold every first click back.
    @Test func whatDoesNotAnswerIsAskedOnceAlsoAfterAPianoThatDid() async {
        app.begin(); hear()
        app.end()
        app.relink(true)
        piano.says = []
        app.begin()
        #expect(await theNextClickIsThePianos() == false)
        let asked = piano.got.count
        outAndInAgain()
        #expect(await theNextClickIsThePianos() == false)
        #expect(piano.got.count == asked)
    }

    /// The sign-out belonged to the link before: what the new one says of its end is its own, and the app does not fight for its sounds.
    @Test func aSignOutIsForgottenWithItsLink() async {
        app.begin(); hear()
        app.end()
        app.relink(true)
        app.begin(); hear()
        let asked = piano.got.count
        app.receive(Piano.farewell)
        #expect(await theNextClickIsThePianos() == false)
        #expect(piano.got.count == asked)
    }

    /// After the music the app signs out, and the piano's screen has the piano again.
    @Test func afterTheMusicItSignsOut() {
        app.begin(); hear()
        app.end()
        #expect(piano.got.last == Piano.signOut)
    }

    /// The singer has a sound of the piano beside that of the player, who keeps the one that was chosen.
    @Test func theSingerLeavesThePlayersSound() {
        app.begin(voice: Kawai.voice); hear()
        #expect(app.sings && piano.voice == Kawai.voice && piano.player == [0x5F, 0x70, 0x00])
    }

    /// Where the voice would take the place of the player's sound, that one is put back and nobody sings on the piano.
    @Test func aVoiceThatChangesThePlayersSoundIsTakenBack() {
        piano.hasOneSound = true
        app.begin(voice: Kawai.voice); hear()
        #expect(!app.sings && piano.player == [0x5F, 0x70, 0x00])
    }

    /// After the singer a violin plays with the piano: until its sound stands there nobody takes the singer's for it.
    @Test func anotherSecondSoundTakesThePlaceOfTheFirst() {
        app.begin(voice: Kawai.voice); hear()
        app.begin(voice: Kawai.violin)
        #expect(!app.sings(Kawai.violin) && !app.sings(Kawai.voice))
        hear()
        #expect(app.sings(Kawai.violin) && !app.sings(Kawai.voice) && piano.voice == Kawai.violin && piano.player == [0x5F, 0x70, 0x00])
    }
}
