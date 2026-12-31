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
        first.refuse("X")
        #expect(Keyboards(file).book == first.book && first.book[first.book.used]?.keys == 32)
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
