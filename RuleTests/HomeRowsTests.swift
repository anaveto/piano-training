import Foundation
import SwiftUI
import Testing

/// The rows of the home screen, of Automatic practice and of the sound.
@MainActor struct HomeRowsTests {
    init() { begin() }

    nonisolated static let home = "Home screen and daily targets", practice = "Automatic practice", sound = "Sound and keyboard"
    private func without(_ subject: Subject?) -> Set<String> { Set(Subject.there.filter { $0 != subject }.map(\.rawValue)) }

    /// One training stays: the last one cannot be switched off, any other one can be switched on.
    @Test func theLastTrainingOnTheHomeScreen() throws {
        let menu = OpenMenu { $0.hidden = without(.rhythm) }
        #expect(try menu.line("Rhythm", Self.home, in: "On the home screen").isGrey)
        #expect(try !menu.line("Sight reading", Self.home, in: "On the home screen").isGrey)
        try menu.set("Sight reading", "on", Self.home, in: "On the home screen")
        #expect(try !menu.line("Rhythm", Self.home, in: "On the home screen").isGrey)
        #expect(Store.shared.settings.hidden == without(.rhythm).subtracting(["keys"]))
    }
    /// The two sites, free play and the lists of pieces are no trainings, and can always go.
    @Test(arguments: [("Sight Reading Factory", "factory"), ("Piano Marvel", "marvel"), ("Free play", "freePlay"), ("Repertoire", "repertoire")] + (Performances.isThere ? [("Great performances", "performances")] : [])) func whatIsNoTrainingOnTheHomeScreen(_ name: String, _ id: String) throws {
        let menu = OpenMenu { $0.hidden = without(nil) }
        try menu.set(name, "off", Self.home, in: "On the home screen")
        #expect(Store.shared.settings.hidden == without(nil).union([id]))
    }
    @Test func theLastTrainingOfAutomaticPractice() throws {
        let menu = OpenMenu { $0.practiceWithout = without(.rhythm) }
        #expect(try menu.line("Rhythm", Self.practice).isGrey)
        try menu.set("Sight reading", "on", Self.practice)
        #expect(Store.shared.settings.practiceWithout == without(.rhythm).subtracting(["keys"]))
        #expect(try !menu.line("Rhythm", Self.practice).isGrey)
    }

    @Test func dailyTargets() throws {
        let menu = OpenMenu()
        #expect(try menu.says("Rhythm", Self.home, in: "Daily targets") == "no target")
        #expect(try menu.says("Sight reading", Self.home, in: "Daily targets") == "10 minutes a day")
        try menu.set("Rhythm", "20", Self.home, in: "Daily targets")
        try menu.set("Sight reading", "0", Self.home, in: "Daily targets")
        #expect(menu.statistics.targets == ["rhythm": 20, "keys": 0])
        #expect(try menu.says("Sight reading", Self.home, in: "Daily targets") == "no target")
        #expect(menu.statistics.target(.keys) == nil && menu.statistics.target(.rhythm) == 1200)
        #expect(Store.shared.settings == Settings())
    }

    /// The first page says what Automatic practice leaves out, and its own one how many areas.
    @Test func whatIsLeftOutIsTold() throws {
        #expect(try OpenMenu().line(Self.practice, "").about == "With all \(Subject.there.count) trainings")
        #expect(try OpenMenu { $0.practiceWithout = ["solo", "rhythm"] }.line(Self.practice, "").about == "Without Rhythm · Improvisation")
        #expect(try OpenMenu().line("Areas", Self.practice).about == "Every area can be left out. It says how well each is learned.")
        #expect(try OpenMenu { $0.practiceWithoutAreas = ["rhythm.eighths", "rhythm.3:2"] }.line("Areas", Self.practice).about == "2 left out")
    }

    /// Chord symbols are played in three other trainings: that they are taken as known is told where one of these comes without Chord notation.
    @Test(arguments: [([], false), (["chords"], true), (["chords", "harmony", "leads"], true), (["chords", "harmony", "leads", "solo"], false), (["solo"], false)] as [(Set<String>, Bool)]) func withoutChordNotation(_ off: Set<String>, _ isTold: Bool) {
        #expect(OpenMenu { $0.practiceWithout = off }.texts(Self.practice).contains { $0.contains("the app assumes that you can read them") } == isTold)
    }

    /// Each area by itself, under its training, as long as that one comes.
    @Test func areas() throws {
        let menu = OpenMenu(), page = Self.practice + " › Areas"
        try menu.set("Eighths", "off", page, in: "Rhythm")
        #expect(Store.shared.settings.changes(since: Settings()) == ["practiceWithoutAreas"] && Store.shared.settings.practiceWithoutAreas == ["rhythm.eighths"])
        #expect(try menu.says("Eighths", page, in: "Rhythm") == "off")
        try menu.set("Eighths", "on", page, in: "Rhythm")
        #expect(Store.shared.settings.practiceWithoutAreas.isEmpty)
        #expect(!OpenMenu { $0.practiceWithout = ["rhythm"] }.lines(page).contains { $0.section == "Rhythm" })
    }

    // MARK: The sound

    /// The piano ticks where everything sounds from it; what the iPad plays fades out, also where the keyboard takes no notes.
    @Test(arguments: [(.separate, false, false, false, true), (.iPad, false, false, false, false), (.keyboard, false, false, true, false), (.keyboard, true, true, true, false), (.keyboard, true, false, true, true), (.iPad, true, false, false, false)] as [(Output, Bool, Bool, Bool, Bool)])
    func whatPlays(_ output: Output, _ isConnected: Bool, _ receives: Bool, _ ticks: Bool, _ fades: Bool) {
        let menu = OpenMenu()
        menu.player.output = output
        if isConnected { menu.connect("CN25", takesNotes: receives) }
        #expect(menu.shows("Metronome from the piano", Self.sound) == ticks)
        #expect(menu.shows("Each question note fades out in", Self.sound) == fades)
    }
    /// The player hears why the keyboard stays silent.
    @Test(arguments: [(.separate, true, false, false), (.keyboard, true, false, true), (.iPad, true, false, true), (.keyboard, true, true, false), (.keyboard, false, false, false)] as [(Output, Bool, Bool, Bool)])
    func aKeyboardThatTakesNoNotes(_ output: Output, _ isConnected: Bool, _ receives: Bool, _ isTold: Bool) {
        let menu = OpenMenu()
        menu.player.output = output
        if isConnected { menu.connect("CN25", takesNotes: receives) }
        #expect(menu.texts(Self.sound).filter { $0.contains("MIDI") } == (isTold ? ["CN25 takes no MIDI: the questions play on the iPad, and the keyboard keeps its own sound."] : []))
    }
    @Test func numberOfKeysOfTheOneInUse() throws {
        let menu = OpenMenu()
        #expect(!menu.shows("Number of keys", Self.sound))
        menu.pair("CN25")
        #expect(try menu.says("Number of keys", Self.sound) == "88 keys")
        try menu.set("Number of keys", "49", Self.sound)
        #expect(menu.cables.settings.keyCount == 49)
    }

    /// At first a part is all that the keyboard has. One end that is moved past the other takes it along.
    @Test func aPartOfItsKeys() throws {
        let menu = OpenMenu(), name = "Only a part of the keys", ends = "From the lowest to the highest key"
        #expect(!menu.shows(name, Self.sound))
        menu.pair("CN25")
        #expect(try menu.says(name, Self.sound) == "off" && !menu.shows(ends, Self.sound))
        try menu.set(name, "on", Self.sound)
        let keyboards = menu.midi.paired
        #expect(menu.shows(ends, Self.sound) && keyboards.part == 21...108 && menu.cables.settings.room.isWhole)
        keyboards.set(lowest: 60)
        #expect(keyboards.part == 60...108 && menu.cables.settings.room.name == "the keys from C4 to C8")
        keyboards.set(highest: 50)
        #expect(keyboards.part == 50...50)
        keyboards.set(lowest: 72)
        #expect(keyboards.part == 72...72)
        try menu.set(name, "off", Self.sound)
        #expect(!menu.shows(ends, Self.sound) && menu.cables.settings.room.isWhole)
    }
    /// A small keyboard has no more keys because of it.
    @Test func aPartOfAFewKeys() {
        let menu = OpenMenu()
        let keyboards = menu.midi.paired
        menu.pair("CN25")
        keyboards.set(keys: 25)
        keyboards.set(hasPart: true)
        #expect(keyboards.part == 48...72 && keyboards.mostOfPart == 72)
        keyboards.set(lowest: 96)
        #expect(keyboards.part == 96...96 && keyboards.mostOfPart == 108)
    }

    /// The words of sheet music, at both ends of each.
    @Test(arguments: [(4, "very, very soft"), (24, "very, very soft"), (25, "very soft"), (41, "very soft"), (42, "soft"), (56, "soft"), (57, "medium soft"), (72, "medium soft"), (73, "medium loud"), (88, "medium loud"), (89, "loud"), (104, "loud"), (105, "very loud"), (124, "very loud")])
    func loudnessOfTheApp(_ number: Int, _ words: String) throws {
        let menu = OpenMenu()
        try menu.set("Loudness of the app", "\(number)", Self.sound)
        #expect(menu.player.velocity == number)
        #expect(try menu.says("Loudness of the app", Self.sound) == "\(words) (\(number) of 127)")
    }

    // MARK: Next pieces

    @Test(arguments: [(0, "as it suits you"), (1, "1 step harder"), (3, "3 steps harder"), (-1, "1 step easier"), (-5, "5 steps easier")]) func easierOrHarderPieces(_ shift: Int, _ said: String) throws {
        defer { Wishes.shared.wish = NextPieces.Wish() }
        try OpenMenu().set("Easier or harder", "\(shift)", "Repertoire")
        #expect(Wishes.shared.wish.shift == shift)
        #expect(try OpenMenu().says("Easier or harder", "Repertoire") == said)
    }
}
