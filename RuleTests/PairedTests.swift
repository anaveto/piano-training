import Foundation
import Testing

/// Several keyboards: how many keys each has, which one is in use, and what is set for each alone.
@MainActor struct PairedTests {
    init() { begin() }

    /// The number stands in most names; in those of Kawai's pianos it is that of the model.
    @Test(arguments: [("SMK25Mini", 25), ("Keystation 49", 49), ("LPK25", 25), ("microKEY2-37", 37), ("KeyLab mkII 61", 61), ("MPK mini 3", 25), ("Launchkey Mini", 25), ("Hammer 88 Pro", 88), ("CT-X 76", 76),
                      ("CA701 MIDI", 88), ("CA49", 88), ("CN37", 88), ("CN25 MIDI", 88), ("P-125", 88), ("FP-30", 88), ("Bluetooth MIDI", 88)])
    func keysOfAName(_ name: String, _ keys: Int) { #expect(Paired.keys(of: name) == keys) }

    private func book() -> Keyboards {
        let file = FileManager.default.temporaryDirectory.appending(path: "keyboards-\(UUID().uuidString).json"), all = Keyboards(file)
        all.begin(Settings())
        return all
    }

    /// Each has its own sound and its own trainings; they come with it, and go with it.
    @Test func eachHasItsOwn() {
        let all = book()
        var settings = Settings()
        all.adopt = { settings.adopt($0, most: $1) }
        func leave(_ trainings: Set<String>) { settings.practiceWithout = trainings; all.keep(settings) }
        all.pair("P", "CA701 MIDI")
        all.output = .keyboard
        leave(["solo"])
        all.pair("S", "SMK25Mini")
        // A small one has no sound of its own, and begins with the trainings of the other one.
        #expect(all.book.current?.keys == 25 && all.output == .iPad && settings.practiceWithout == ["solo"])
        let small = Set(Subject.allCases.map(\.rawValue)).subtracting(["notes", "byEar", "chords", "harmony", "theory"])
        leave(small)
        for _ in 0..<2 {
            all.use("P")
            #expect(all.output == .keyboard && settings.practiceWithout == ["solo"])
            all.use("S")
            #expect(all.output == .iPad && settings.practiceWithout == small)
        }
        // A new piano begins as the piano, a new small one as the small one.
        all.pair("N", "Hammer 88")
        #expect(settings.practiceWithout == ["solo"])
        all.pair("M", "LPK25")
        #expect(settings.practiceWithout == small && all.output == .iPad)
    }

    /// What is written comes back at the next start.
    @Test func itIsKept() {
        let file = FileManager.default.temporaryDirectory.appending(path: "keyboards-\(UUID().uuidString).json"), first = Keyboards(file)
        first.begin(Settings())
        first.pair("P", "CA701 MIDI")
        first.pair("S", "SMK25Mini")
        first.set(keys: 32)
        first.hide("X", "LPK25")
        #expect(Keyboards(file).book == first.book && first.book[first.book.used]?.keys == 32 && first.book.hidden == ["X": "LPK25"])
    }

    /// Until version 36.8 a new one that was not wanted was kept without its name, and still stood on the first page. It is hidden now, and has its name as soon as it is seen again; everything else is as it was.
    @Test func whatWasNotWantedBefore() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "keyboards-\(UUID().uuidString).json")
        try Data(#"{"refused":["X"],"all":[{"turn":4,"output":"Everything on the keyboard","id":"P","name":"CA701 MIDI","withoutAreas":[],"keys":88,"without":["solo"]}],"used":"P"}"#.utf8).write(to: file)
        let all = Keyboards(file)
        all.begin(Settings())
        #expect(all.book.shown.map(\.name) == ["CA701 MIDI"] && all.book.used == "P" && all.output == .keyboard && all.book.hidden == ["X": ""])
        all.name("X", "LPK25")
        #expect(Keyboards(file).book.hidden == ["X": "LPK25"])
    }

    /// Nothing waits for the keys of a hidden one; what is set for it stays, and comes back with it. Forgotten, it is no longer hidden.
    @Test func aHiddenOneIsLeftOut() {
        let all = book()
        var most = 0
        all.adopt = { most = $1 }
        all.pair("P", "CA701 MIDI")
        all.output = .keyboard
        all.pair("S", "SMK25Mini")
        #expect(most == 88)
        all.hide("P", "CA701 MIDI")
        #expect(most == 25 && all.book.used == "S")
        all.show("P")
        #expect(most == 88 && all.book.used == "S" && all.book["P"]?.output == .keyboard)
        all.hide("S", "SMK25Mini")
        #expect(all.book.used == "P" && all.output == .keyboard)
        all.forget("S")
        #expect(all.book.hidden.isEmpty && all.book.all.map(\.id) == ["P"])
    }

    /// Before, one was chosen, and the sound and the trainings were set for that one.
    @Test func fromTheVersionBefore() {
        for (name, value) in ["keyboardID": "P", "keyboardName": "CA701 MIDI", "output": Output.keyboard.rawValue] { UserDefaults.standard.set(value, forKey: name) }
        var settings = Settings()
        settings.practiceWithout = ["solo"]
        let file = FileManager.default.temporaryDirectory.appending(path: "keyboards-\(UUID().uuidString).json"), all = Keyboards(file)
        all.begin(settings)
        #expect(all.book.all.map(\.name) == ["CA701 MIDI"] && all.output == .keyboard && all.book.current?.without == ["solo"] && all.book.current?.keys == 88)
        // Forgotten, it stays so at the next start.
        all.forget("P")
        let next = Keyboards(file)
        next.begin(settings)
        #expect(next.book.all.isEmpty)
    }

    /// The one that was used last goes first while it is waited for; then the one that is there, of several the one that was used later. One that is new never takes over by itself.
    @Test func whichOneIsUsed() {
        var book = KeyboardBook()
        for id in ["A", "B", "C"] { book.pair(Paired(id: id, name: id)) }
        #expect(book.next(there: ["A", "B"], waits: true) == nil)
        #expect(book.next(there: ["A", "B"], waits: false) == "B")
        #expect(book.next(there: ["A", "B", "C"], waits: false) == nil)
        #expect(book.next(there: ["new"], waits: false) == nil && book.next(there: [], waits: false) == nil)
        book.use("A")
        #expect(book.next(there: ["B", "C"], waits: false) == "C")
        book.forget("A")
        #expect(book.used == "C" && book.all.count == 2)
    }

    /// Two paired keyboards, S used last. `on`: what is there from which second on, in the order of time. What is in use at the end, and since when.
    private func used(_ on: [(Double, Set<String>)], until end: Double, from start: Double = 0, chosen: Bool = false) -> (String, Double)? {
        var book = KeyboardBook(), takeover = Takeover(at: start), there: Set<String> = [], taken: (String, Double)?
        for id in ["P", "S"] { book.pair(Paired(id: id, name: id)) }
        if chosen { _ = takeover.next(book, there: on[0].1, at: start); takeover.choose() }
        for tenth in Int(start * 10)...Int(end * 10) {
            let now = Double(tenth) / 10
            there = on.last { $0.0 <= now }?.1 ?? []
            if let next = takeover.next(book, there: there, at: now) { book.use(next) }
            if let used = book.used, there.contains(used) { if taken?.0 != used { taken = (used, now) } } else { taken = nil }
        }
        return taken
    }

    /// The user, 31 December 2026: "it should automatically connect to a keyboard when it comes online if it's not already connected to a keyboard". The small one was off, the piano came on 25 seconds after the start.
    @Test func theOneThatComesOnIsTaken() {
        let taken = used([(0, []), (25, ["P"])], until: 40)
        #expect(taken?.0 == "P" && taken!.1 <= 28.2)
        // Hours later, too; and one that was there when the app began.
        #expect(used([(0, []), (900, ["P"])], until: 904)?.0 == "P" && used([(0, ["P"])], until: 4)?.0 == "P")
    }

    /// "if two come online at the same time, it connects to the one that was previously used": also where that one takes two seconds longer.
    @Test(arguments: [[(0, []), (25, ["P", "S"])], [(0, []), (25, ["P"]), (27, ["P", "S"])], [(0, []), (25, ["S"]), (27, ["P", "S"])], [(0, ["P", "S"])], [(0, ["P"]), (2, ["P", "S"])]] as [[(Double, Set<String>)]])
    func ofTwoThePreviousOne(_ on: [(Double, Set<String>)]) { #expect(used(on, until: 60)?.0 == "S") }

    /// One that is connected is never left. Where it goes, the other one that is on takes over after three seconds, and stays when the first comes back.
    @Test func theConnectedOneStays() {
        #expect(used([(0, ["S"]), (10, ["P", "S"])], until: 3600)?.0 == "S")
        #expect(used([(0, ["P", "S"]), (10, ["P"])], until: 12)?.0 == nil && used([(0, ["P", "S"]), (10, ["P"]), (11, ["P", "S"])], until: 60)?.0 == "S")
        #expect(used([(0, ["P", "S"]), (10, ["P"]), (20, ["P", "S"])], until: 60)?.0 == "P")
    }

    /// The user taps the one that is off: the other one, on all the time, is not taken. Switched on after that, it is.
    @Test func theChosenOneIsWaitedForUntilAnotherComes() {
        #expect(used([(0, ["P"])], until: 600, chosen: true) == nil)
        #expect(used([(0, ["P"]), (30, []), (40, ["P"])], until: 50, chosen: true)?.0 == "P")
        #expect(used([(0, ["P"]), (30, ["P", "S"])], until: 50, chosen: true)?.0 == "S")
    }

    /// On a cable the SMK25Mini shows two ports beside its Bluetooth (31 December 2026, 11:57): all three are the one that is paired, and nothing is new.
    @Test func onItsCableItIsNoNewOne() {
        var book = KeyboardBook()
        book.pair(Paired(id: "P", name: "CA701 MIDI"))
        book.pair(Paired(id: "S", name: "SMK25Mini"))
        let ports = [("Privat", 12), ("Master", 11)].map { MIDISource(ref: UInt32($0.1), number: Int32($0.1), name: "SINCO SMK25Mini-\($0.0)", device: 5, deviceName: "SINCO SMK25Mini") }
        let bluetooth = MIDISource(ref: 3, number: 3, name: "SMK25Mini", device: 4, deviceName: "SMK25Mini", uuid: "S")
        #expect(book.there([bluetooth] + ports).map(\.id) == ["S", "S"] && book.there([bluetooth] + ports).map(\.name) == ["SMK25Mini", "SMK25Mini"])
        // With Bluetooth off it is played through the cable, whichever port sends its keys.
        #expect(book.there(ports).map(\.id) == ["S"] && book.there(ports)[0].ports == [12, 11])
        // Never paired, it is offered once, with the number of keys that its name tells.
        book.forget("S")
        #expect(book.there(ports).map(\.name) == ["SINCO SMK25Mini"] && Paired(id: "", name: "SINCO SMK25Mini").keys == 25)
        // Paired so, it is known again, in whatever order the ports come.
        book.pair(Paired(id: book.there(ports)[0].id, name: "SINCO SMK25Mini"))
        #expect(Set([ports, ports.reversed()].flatMap { book.there($0).map(\.id) }) == ["midi:11"])
    }

    /// Two of one model, each on its own cable, are two keyboards.
    @Test func twoOfAModelAreTwo() {
        var book = KeyboardBook()
        book.pair(Paired(id: "midi:1", name: "Keystation 49"))
        #expect(book.there([MIDISource(ref: 1, number: 1, name: "Keystation 49", device: 1), MIDISource(ref: 2, number: 2, name: "Keystation 49", device: 2)]).map(\.id) == ["midi:1", "midi:2"])
        // The one that is paired, in another socket.
        #expect(book.there([MIDISource(ref: 2, number: 2, name: "Keystation 49", device: 2)]).map(\.id) == ["midi:1"])
    }

    @Test(arguments: [("SMK25Mini", "SINCO SMK25Mini", true), ("CA701 MIDI", "CA701", true), ("Keystation 49", "Keystation 49 MK3", true), ("Keystation 49", "Keystation 61", false), ("CA701 MIDI", "SMK25Mini", false),
                      ("USB MIDI 2", "CA701 MIDI 2", false), ("Bluetooth MIDI", "USB MIDI", false), ("Keyboard", "USB Keyboard", false)])
    func theSameModel(_ one: String, _ other: String, _ isSame: Bool) { #expect(Paired.isSame(one, other) == isSame && Paired.isSame(other, one) == isSame) }

    /// Paired once more another way, a keyboard keeps what was set for it.
    @Test func anotherWayKeepsItsSettings() {
        let all = book()
        all.pair("P", "CA701 MIDI")
        all.pair("midi:11", "SINCO SMK25Mini", keys: 37)
        all.output = .separate
        all.pair("S", "SMK25Mini")
        #expect(all.book.current?.keys == 37 && all.output == .separate)
    }

    /// A key that comes through two ports is struck once and let go once; one that is struck again through the same port is struck again.
    @Test func aKeyThroughTwoPortsIsOne() {
        var arrivals = Arrivals()
        let sent: [(UInt8, UInt8, UInt)] = [(60, 80, 1), (60, 80, 2), (64, 70, 2), (60, 0, 1), (60, 0, 2), (64, 70, 1), (64, 0, 2), (64, 0, 1), (60, 50, 2), (60, 0, 2)]
        let heard = sent.filter { arrivals.takes([0x90, $0.0, $0.1], from: $0.2) }.map { [$0.0, $0.1] }
        #expect(heard == [[60, 80], [64, 70], [60, 0], [64, 0], [60, 50], [60, 0]])
        #expect([[0x90, 60, 80], [0x90, 60, 80], [0x80, 60, 0], [0xB0, 64, 127]].filter { arrivals.takes($0, from: 1) }.count == 4)
    }

    /// The first keys of the SMK25Mini by Bluetooth on 31 December 2026, 11:56:24: when each came, in seconds, all with the stamp of the first. They count when they are played.
    @Test func aClockThatStands() {
        var arrivals = Arrivals()
        for came in [24.839, 25.132, 25.176, 25.478, 25.530, 25.929, 26.282, 28.082, 35.032, 41.200] { #expect(abs(arrivals.time(24.825, now: came) - came) < 0.05) }
        // Sixteen seconds on it stands at another moment.
        for came in [49.434, 51.032, 61.606] { #expect(arrivals.time(41.208, now: came) == came) }
        // A stamp of it that comes a tenth later tells no time either.
        #expect(arrivals.time(61.7, now: 61.8) == 61.8)
    }

    /// The CA701's stamps tell when a key moved, also where it comes late: up to 72 ms, and up to 23 ms after another one with the same stamp.
    @Test func aClockThatGoes() {
        var arrivals = Arrivals()
        for (stamp, came) in [(10.0, 10.006), (10.0, 10.023), (10.5, 10.572), (10.6, 10.604), (12.0, 12.0)] { #expect(arrivals.time(stamp, now: came) == stamp) }
        // Without a stamp, or with one that is still to come, it is now.
        #expect(arrivals.time(nil, now: 13) == 13 && arrivals.time(15, now: 14) == 14)
    }

    /// Two keys let go together, the second of them handed over a quarter of a second later: a clock that has gone until then has not stopped, and this key and the next ones count when they were played.
    @Test func aClockThatGoesIsHeardLate() {
        var arrivals = Arrivals()
        for (stamp, came) in [(10.0, 10.001), (10.5, 10.502), (11.0, 11.001), (12.0, 12.001), (12.0, 12.24), (12.05, 12.24), (13.0, 13.07)] { #expect(arrivals.time(stamp, now: came) == stamp) }
        #expect(!arrivals.clockStands)
    }

    /// The iPad stood still for a second while four keys were played: each counts when it was struck. A clock that goes no more from then on tells nothing: its keys count as they come.
    @Test func theIPadStoodStillWhileKeysWerePlayed() {
        var arrivals = Arrivals()
        for (stamp, came) in [(10.0, 10.001), (10.5, 10.502), (11.0, 11.001), (11.5, 12.467), (11.5, 12.467), (12.0, 12.467), (12.45, 12.467)] { #expect(arrivals.time(stamp, now: came) == stamp) }
        #expect(arrivals.time(12.45, now: 13.2) == 13.2 && arrivals.time(12.45, now: 60) == 60)
    }

    /// A keyboard of which nothing is known yet: what comes late counts as it comes.
    @Test func theFirstKeysThatComeLateCountNow() {
        var arrivals = Arrivals()
        #expect(arrivals.time(10, now: 10.4) == 10.4 && arrivals.time(11, now: 11.01) == 11 && arrivals.time(12, now: 12.01) == 12 && arrivals.time(13, now: 13.3) == 13.3)
    }

    /// Stamps that all come late do not tell that a clock goes: one that jumps now and then and stands in between is found.
    @Test func aClockThatJumpsStands() {
        var arrivals = Arrivals()
        for (stamp, came) in [(10.0, 10.2), (11.0, 11.2), (12.0, 12.2)] { #expect(arrivals.time(stamp, now: came) == stamp) }
        #expect(arrivals.time(12, now: 12.3) == 12.3 && arrivals.clockStands)
    }

    /// What a busy iPad hands over at once: a release without a time of its own, two notes that were struck together 149 ms ago, and one struck after them. Each counts when it was played.
    @Test func keysThatComeTogetherKeepTheirOwnTimes() {
        var arrivals = Arrivals()
        let came = arrivals.moments([(nil, [[0x90, 77, 0]]), (9.851, [[0x90, 58, 80]]), (9.851, [[0x90, 77, 80]]), (9.95, []), (9.97, [[0x90, 60, 80]])], now: 10)
        #expect(came.map(\.time) == [10, 9.851, 9.97])
        #expect(came.map { $0.messages.map { $0[1] } } == [[77], [58, 77], [60]])
    }

    /// The sign before the start and in a pause, in the user's words; where the pedal does something else at the second press, or none is there, it says so.
    @Test(arguments: [
        ([66], nil, true, false, false, "Press the play button in the top right (or the middle pedal) to start. Press it again to pause."),
        ([66, 1060], nil, true, false, false, "Press the play button in the top right (or the middle pedal or the key C4) to start. Press it again to pause."),
        ([66], nil, false, false, false, "Press the play button in the top right to start. Press it again to pause."),
        ([64], nil, true, true, false, "Press the play button in the top right (or the right pedal) to start. Press the button again to pause."),
        ([66, 64], nil, true, true, false, "Press the play button in the top right (or the middle pedal or the right pedal) to start. Press the button again (or the middle pedal) to pause."),
        ([66], nil, true, false, true, "Press the play button in the top right (or the middle pedal) to start. Press the button again to pause, the middle pedal plays the same once more."),
        ([66], "“Start”", true, false, false, "Press “Start” (or the middle pedal) to start. The pause button in the top right (or the middle pedal) pauses."),
    ] as [([Int], String?, Bool, Bool, Bool, String)])
    func theSign(_ own: [Int], _ button: String?, _ hasKeyboard: Bool, _ sparesRight: Bool, _ hearsAgain: Bool, _ words: String) {
        #expect(Act.sign(own, button: button, hasKeyboard: hasKeyboard, sparesRight: sparesRight, hearsAgain: hearsAgain) == words)
    }
}
