import Foundation
import Testing

extension Settings {
    /// Another value than at the first start for every setting there is. A new one is here by itself, unless it is a choice by name or begins as an empty list.
    static func others() throws -> Settings {
        let choices = [
            "chordSource": "jazz", "cursor": "Evenly", "verdictNear": "The bar", "technique.order": "Random", "technique.page": "Only what comes next", "technique.dynamics": "Counts", "technique.fingers": "None", "technique.practice": "Off",
            "harmony.order": "Random", "harmony.shown": "Notes", "harmony.pattern": "Broken", "harmony.practice": "Off", "solo.order": "Random", "leads.order": "Random", "transposing.way": "Up", "transposing.hands": "Right alone",
            "transposing.chords": "shell", "rhythm.kind": "Echo", "rhythm.hands": "Both", "rhythm.pair": "Left", "rhythm.on": "Scales", "rhythm.practice": "Off", "playing.practice": "Off", "playing.numbers": "None",
            "byEar.first": "Never", "shifted.first": "Never", "solo.goal": "change", "spare.step": "tune", "spare.music": "Opera and musicals", "heard.first": "Never", "theory.first": "Never", "options.dynamics": "Counts", "options.melody": "Shown", "options.pedal": "Counts",
            "others.step": "free", "others.part": "upper",
        ]
        let metre: [String: Any] = ["groups": [5], "unit": 4]
        var lists: [String: Any] = [
            "keyRange": [48, 72], "levels": [10, 20, 30, 40, 50, 60, 70, 80], "rightColor": [0.1, 0.2, 0.3], "offColor": [0.2, 0.3, 0.4], "wrongColor": [0.3, 0.4, 0.5], "bindings": ["start": [1021], "pause": [Int]()], "typed": ["undo": [["key": "u", "held": 1 << 20] as [String: Any]], "redo": [Int]()],
            "rhythm.metres": [metre], "rhythm.own": [metre], "leads.swings": ["a tune": true], "reading.chosen": ["Jazz"], "harmony.chosenOwn": "a left hand", "options.into": -3, "playing.options.into": -3, "spare.options.into": -3, "reading.others": true, "spare.reading.others": true, "solo.always": "copy", "solo.songs": ["a tune"], "solo.songKeys": [2], "leads.accompaniment": "a left hand",
            "byEar.kinds": ["melody"], "shifted.kinds": ["phrase"], "heard.kinds": ["chord"], "theory.kinds": ["name"], "options.hands": 0, "playing.options.hands": 0, "technique.drill.hands": 0, "fingering.hands": 0, "solo.notes": 2,
            "readings": ["evenings": ["kinds": [String](), "metres": [String](), "marks": [String](), "byAmount": true] as [String: Any]], "playing.shade": ["shape": "Fading", "low": 2, "high": 5, "beats": 0] as [String: Any],
        ]
        for name in ["byEar", "heard", "shifted", "theory"] { lists.merge(["\(name).begins": ["whole": "One phrase"], "\(name).heardKeys": [3], "\(name).far": [2]] as [String: Any]) { $1 } }
        lists.merge(["others.partners": ["singer"], "others.keys": [2], "others.style": "Rock", "others.pieces": ["a piece"], "others.tunes": ["a tune"], "harmony.rhythms": ["country"], "leads.rhythms": ["country"],
                     "fingering.reach": [5, 6], "fingering.tooWide": [9, 9]] as [String: Any]) { $1 }
        for name in ["practiceWithout", "practiceWithoutAreas", "hidden", "homeOpen", "verdictIn", "rhythm.against", "leads.tunes", "leads.styles", "reading.kinds", "reading.metres", "reading.marks", "byEar.chosen", "heard.chosen", "shifted.chosen", "theory.chosen"] { lists[name] = ["one"] }
        for name in ["note", "byEar", "theory", "chord", "key", "technique", "harmony", "solo", "leads", "transposing", "rhythm", "passage", "spare", "shift", "finding", "perform", "others", "finger", "rapid"] { lists[name + "Order"] = ["one", "two"] }

        func other(_ value: Any, _ path: String) -> Any {
            if let list = lists[path] { return list }
            // At each start all kinds of question have been met.
            if path.hasSuffix(".met") { return value }
            if let group = value as? [String: Any] {
                // What is nothing at first is not named there.
                let inside = path.isEmpty ? "" : path + ".", missing = lists.filter { $0.key.hasPrefix(inside) }.map { (String($0.key.dropFirst(inside.count)), $0.value) }.filter { !$0.0.contains(".") }
                return Dictionary(uniqueKeysWithValues: group.map { ($0, other($1, path.isEmpty ? $0 : "\(path).\($0)")) }).merging(missing) { own, _ in own }
            }
            if let text = value as? String { return choices[path] ?? text }
            if value is [Any] { return [Any]() }
            guard let number = value as? NSNumber else { return value }
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return !number.boolValue }
            if let whole = value as? Int { return whole + 1 }
            return number.doubleValue + 0.5
        }
        let first = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Settings()))
        return try Settings(saved: JSONSerialization.data(withJSONObject: other(first, "")))
    }
}

/// No setting is ever lost or changed by the way to the next start of the app.
@MainActor struct KeptSettingsTests {
    init() { begin() }

    private func keep(_ text: String) { UserDefaults.standard.set(Data(text.utf8), forKey: "settings") }
    /// The settings at the next start, and what the log says of it.
    private func start() -> (settings: Settings, log: [String]) {
        (Log.on, Log.lines) = (true, [])
        defer { Log.on = false }
        let own = Settings.load()
        return (own, Log.lines)
    }

    @Test func theFirstStartHasTheFirstValues() {
        let start = start()
        #expect(start.settings == Settings())
        #expect(start.log.isEmpty)
    }

    /// Every setting there is, changed to something else.
    @Test func whatWasChangedIsThereAtTheNextStart() throws {
        let own = try Settings.others(), same = Set(Settings().values.map(\.path)).subtracting(own.changes(since: Settings()))
        #expect(same.isSubset(of: ["harmony.own", "byEar.place", "heard.place", "shifted.place", "theory.place", "byEar.met", "heard.met", "shifted.met", "theory.met", "fingering.speed"]), "Settings.others() needs another value for these, or this test says nothing of them")
        own.save()
        let start = start()
        #expect(start.settings.changes(since: own) == [])
        #expect(start.log.isEmpty)
    }

    /// Saved again and again it stays the same.
    @Test func aSecondStartChangesNothing() throws {
        try Settings.others().save()
        let first = Settings.load()
        first.save()
        #expect(Settings.load() == first)
    }

    /// The app of the App Store is put over a newer one: a choice that it does not know begins anew, and nothing beside it.
    @Test func aChoiceThatThisVersionDoesNotKnowIsLostAlone() {
        keep(#"{"heard":{},"cursor":"Backwards","tempo":84,"rhythm":{"bars":8},"practiceWithout":["solo"]}"#)
        let own = Settings.load()
        #expect(own.cursor == .notes)
        #expect((own.tempo, own.rhythm.bars, own.practiceWithout) == (84, 8, ["solo"]))
    }

    /// The same for each kind of place: a choice by itself, one of a training, one deeper in it, one in a list, and one that is nothing at first.
    @Test(arguments: [("cursor", "cursor"), ("chordSource", "chordSource"), ("rhythm.kind", "rhythm.kind"), ("harmony.shown", "harmony.shown"), ("byEar.first", "byEar.first"), ("technique.drill.touch", "technique.drill"), ("playing.shade.shape", "playing.shade"), ("options.pedal", "options.pedal")])
    func nothingElseChanges(_ place: String, _ path: String) throws {
        var own = try Settings.others()
        own.technique.drill.touch = .staccato
        func with(_ value: Any, _ names: ArraySlice<String>) -> Any {
            guard let name = names.first, var group = value as? [String: Any] else { return "Of a later version" }
            group[name] = with(group[name] ?? "", names.dropFirst())
            return group
        }
        let saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(own))
        UserDefaults.standard.set(try JSONSerialization.data(withJSONObject: with(saved, place.components(separatedBy: ".")[...])), forKey: "settings")
        #expect(start().settings.changes(since: own) == [path])
    }

    /// In a list one that is not known puts the list back, and nothing beside it.
    @Test func aListWithSomethingUnknown() {
        keep(#"{"heard":{},"technique":{"forms":["Scale or arpeggio","Of a later version"],"tempo":90}}"#)
        let start = start()
        #expect(start.settings.technique.forms == [.run] && start.settings.technique.tempo == 90)
        #expect(start.log.contains { $0.contains(#"begin anew: ["technique.forms"];"#) }, "\(start.log)")
    }

    /// The old state is put aside, and the log says which one begins anew.
    @Test func whatIsNotKnownIsToldAndPutAside() {
        keep(#"{"heard":{},"cursor":"Backwards","tempo":84}"#)
        let log = start().log
        #expect(log.contains { $0.hasSuffix(#"ERROR settings that begin anew: ["cursor"]; all of them kept as settings.json"#) }, "\(log)")
    }

    /// What is no settings at all: broken off while it was written.
    @Test(arguments: ["", "{\"tempo\":84,", "84", "[84]"]) func whatCannotBeReadBeginsAnewAndIsPutAside(_ text: String) {
        keep(text)
        let start = start()
        #expect(start.settings == Settings())
        #expect(start.log.contains { $0.hasSuffix("ERROR all settings begin anew, \(text.utf8.count) bytes kept as settings.json") }, "\(start.log)")
    }

    /// A word is taken by a number, and there is none for another one: the page with its row opens all the same, and has the nearest.
    @Test(arguments: [(-1, "one", "Once", "Right"), (4, "all", "4 times", "Both"), (1000, "all", "4 times", "Both")]) func aNumberWithoutAWord(_ number: Int, notes: String, times: String, hands: String) throws {
        keep(#"{"heard":{},"autoSolo":false,"autoTechnique":false,"solo":{"notes":\#(number),"goal":"own","ways":["tones"]},"technique":{"drill":{"repeats":\#(number),"hands":\#(number)}},"fingering":{"hands":\#(number)},"options":{"hands":\#(number)}}"#)
        let own = start().settings, menu = OpenMenu { $0 = own }
        #expect(try menu.says("Notes of each chord", Subject.solo.title) == notes)
        #expect((own.solo.notes, own.technique.drill.repeats) == (notes == "one" ? 1 : 3, times == "Once" ? 1 : 4))
        #expect([own.technique.drill.hands, own.fingering.hands, own.options.hands] == Array(repeating: hands == "Right" ? 0 : 2, count: 3))
    }

    /// The lowest note above the highest one: both as at first. One of them alone goes as far as its row does.
    @Test func twoThatHaveChangedPlaces() {
        keep(#"{"heard":{},"autoLow":80,"autoHigh":50,"solo":{"first":200,"most":-5},"leads":{"first":-5,"most":90},"practiceLow":60,"practiceHigh":61}"#)
        let own = start().settings, first = Settings()
        #expect((own.autoLow, own.autoHigh) == (first.autoLow, first.autoHigh))
        #expect((own.solo.first, own.solo.most) == (first.solo.first, first.solo.most))
        #expect((own.leads.first, own.leads.most) == (20, 90))
        #expect((own.practiceLow, own.practiceHigh) == (first.practiceLow, first.practiceHigh))
    }

    /// A keyboard is kept with as few keys as none is built with.
    @Test(arguments: [-1000, 0, 1]) func keysThatNoKeyboardHas(_ keys: Int) {
        keep(#"{"heard":{},"keyCount":\#(keys)}"#)
        #expect(start().settings.room.range == 48...72)
    }

    /// Every number of the settings at once, far from what a button sets: no page ends the app.
    @Test(arguments: [-1000, -1, 0, 1, 4, 1000]) func anyNumberInEveryRow(_ number: Int) throws {
        func changed(_ value: Any) -> Any {
            if let group = value as? [String: Any] { return group.mapValues(changed) }
            return value is Int && CFGetTypeID(value as CFTypeRef) != CFBooleanGetTypeID() ? number : value
        }
        let first = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Settings()))
        UserDefaults.standard.set(try JSONSerialization.data(withJSONObject: changed(first)), forKey: "settings")
        let own = start().settings
        for isAutomatic in [true, false] {
            let menu = OpenMenu {
                $0 = own
                ($0.autoNotes, $0.autoChords, $0.autoKeys, $0.autoHarmony, $0.autoSolo, $0.autoLeads, $0.autoTransposing, $0.autoRhythm, $0.autoTechnique, $0.autoByEar, $0.autoTheory) = (isAutomatic, isAutomatic, isAutomatic, isAutomatic, isAutomatic, isAutomatic, isAutomatic, isAutomatic, isAutomatic, isAutomatic, isAutomatic)
            }
            var left = [""] + Subject.allCases.map(\.title), rows = 0
            while let page = left.popLast() {
                let lines = menu.lines(page)
                for line in lines where line.row != nil { _ = line.says; rows += 1 }
                if page.components(separatedBy: " › ").count < 3 { left += lines.filter { $0.row == nil && !["Order", "Tunes"].contains($0.name) && !Subject.allCases.map(\.title).contains($0.name) }.map { page.isEmpty ? $0.name : "\(page) › \($0.name)" } }
            }
            #expect(rows > 300)
        }
    }

    // MARK: While the app is open

    @Test func aChangeIsKeptAtOnce() {
        Store.shared.settings = Settings()
        Store.shared.settings.rhythm.bars = 8
        #expect(Settings.load().changes(since: Settings()) == ["rhythm.bars"])
    }

    /// What is set to what it was is written once more by nobody.
    @Test func nothingIsWrittenWithoutAChange() {
        Store.shared.settings = Settings()
        UserDefaults.standard.removeObject(forKey: "settings")
        Store.shared.settings = Settings()
        #expect(UserDefaults.standard.data(forKey: "settings") == nil)
    }

    /// Each keyboard has its own trainings of Automatic practice: what is left out is left out for the one in use.
    @Test func theKeyboardInUseKeepsWhatIsLeftOut() {
        Store.shared.settings = Settings()
        Keyboards.shared.pair("test-piano", "Test piano")
        defer { Keyboards.shared.forget("test-piano") }
        Store.shared.settings.practiceWithout = ["solo"]
        #expect(Keyboards.shared.book["test-piano"]?.without == ["solo"])
    }
}
