// Begins from what each version kept, and checks that this one reads all of it: tempos, the exercises of today, slips, levels, pieces, times, settings. What cannot be read is told and put aside, and takes nothing with it.
//   tools/session/build.sh OUT tools/check-kept.swift; OUT tools/kept [COPY...]     COPY: a folder with settings.plist and `Application Support` as they are on an iPad; it stays as it is
//   tools/kept/settings: what each version before 35.6 kept as its settings at first, each file what is other than in the one before it. Every value is changed once, as somebody could have chosen it, and must be read.
//   OUT make FILE     what this version keeps, made up: with every version that goes to the iPad one more file for tools/kept, by its number
//   OUT through COPY FILE     opens a copy of the iPad's data and practises on it in every training; FILE: what is kept then, in the form of `make`. An earlier version reads it as another file of tools/kept: the way back
//   OUT variants FILE     every setting at each other value that somebody can choose, one at a time
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
nonisolated(unsafe) var bad = 0
func expect(_ name: String, _ ok: Bool, _ more: @autoclosure () -> String = "") { if !ok { bad += 1; print("BAD ", name, more()) } else if ProcessInfo.processInfo.environment["ALL"] != nil { print("ok  ", name) } }
func json(_ value: Any) -> Data { try! JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys]) }
func object(_ data: Data?) -> Any? { data.flatMap { try? JSONSerialization.jsonObject(with: $0, options: .fragmentsAllowed) } }

/// The app's settings of this program are its own: they are emptied before each case and at the end.
let own = UserDefaults.standard
func empty() {
    own.removePersistentDomain(forName: settingsFile)
    expect("nothing is left of the case before", (lists + ["nextPieces", "settings"]).allSatisfy { own.data(forKey: $0) == nil })
}
let lists = ["speeds", "lastSpeeds", "climbs", "records", "spots", "numbers", "bars", "hands", "shades"]

struct State { var settings: [String: Any] = [:], files: [String: Data] = [:] }

func state(made file: URL) -> State {
    let all = object(try? Data(contentsOf: file)) as! [String: [String: Any]]
    return State(settings: (all["settings"] ?? [:]).mapValues { json($0) }, files: (all["files"] ?? [:]).mapValues { json($0) })
}
func state(copy folder: URL) -> State {
    let root = folder.appending(path: "Application Support").resolvingSymlinksInPath(), all = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
    let files = all.filter { $0.pathExtension == "json" }.map { (String($0.resolvingSymlinksInPath().path.dropFirst(root.path.count + 1)), try! Data(contentsOf: $0)) }
    return State(settings: (try? PropertyListSerialization.propertyList(from: Data(contentsOf: folder.appending(path: "settings.plist")), format: nil)) as? [String: Any] ?? [:], files: Dictionary(uniqueKeysWithValues: files))
}

/// What an earlier version's climb tells of each key: whether it was clean, or failed at which tempo.
func turns(_ climb: [String: Any]) -> [(key: String, clean: Int?, failed: Int?)] {
    let fastest = climb["fastest"] as? [String: Int] ?? [:], reached = climb["reached"] as? [String: Int] ?? [:], missed = climb["missed"] as? [String: Int] ?? [:]
    return (climb["keys"] as? [Int] ?? []).map(String.init).compactMap { key in
        let clean = fastest[key] ?? reached[key], failed = missed[key] ?? ((climb["failed"] as? [Int] ?? []).contains(Int(key)!) ? climb["limit"] as? Int : nil)
        return clean == nil && failed == nil ? nil : (key, clean, failed)
    }
}

@MainActor func start(_ name: String, _ state: State, _ root: URL, again: Bool = false) {
    let before = Kept.lost.count
    Log.lines = []; Log.on = true
    let speeds = Speeds(), shades = Shades(), wish = Kept.defaults(NextPieces.Wish.self, "nextPieces", "what you chose for new pieces"), settings = (own.data(forKey: "settings")).map { data in Result { try Settings(saved: data) } }
    let statistics = Statistics(root.appending(path: "statistics")), pieces = Pieces(root.appending(path: "pieces"))
    Pieces.shared = pieces
    let repertoire = Repertoire(root), books = Books(root), known = Known.read(root), recordings = Recordings(root.appending(path: "recordings"))
    let beside = state.files.keys.filter { $0.hasPrefix("takes/") }.compactMap { path in pieces[String(path.dropFirst(6).dropLast(5))].map { (path, SideBySide($0, Performances(nil), recordings, folder: root.appending(path: "takes")).own.count) } }
    let courses = Subject.allCases.map { Course($0, (try? settings?.get()) ?? Settings(), root.appending(path: "course")) }
    courses.forEach { $0.flush() }
    Log.on = false
    expect("\(name): nothing is told as lost", Kept.lost.count == before, "\(Kept.lost.dropFirst(before))")
    expect("\(name): no fault in the log", !Log.lines.contains { $0.contains("ERROR") }, "\(Log.lines.filter { $0.contains("ERROR") }.map { $0.prefix(300) })")
    if case .failure(let error)? = settings { expect("\(name): the settings are read", false, "\(error)") }
    func saved(_ key: String) -> [String: Any] { object(state.settings[key] as? Data) as? [String: Any] ?? [:] }
    let last = saved("lastSpeeds")
    let read: [(String, Int)] = [("speeds", speeds.best.count), ("records", speeds.records.count), ("spots", speeds.spots.count), ("numbers", speeds.numbers.count), ("bars", speeds.bars.count), ("hands", speeds.hands.count), ("shades", shades.marks.count)]
    for (key, count) in read { expect("\(name): \(key), \(saved(key).count) kept, \(count) read", saved(key).count == count) }
    for (id, one) in last {
        let was = one as! [String: Any], now = speeds.last[id]
        expect("\(name): the last tempo of \(id)", now?.tempo == was["tempo"] as? Int && now?.day == was["day"] as? Int && now?.limit == was["limit"] as? Int && now?.isOver == was["isOver"] as? Bool, "\(was) \(String(describing: now))")
    }
    // The exercises of today: in the form of each key by itself, or of all together.
    let today = speeds.today()
    for place in ["climbs.unread", "climbs"] { for (id, one) in saved(place) {
        let was = one as! [String: Any]
        if was["key"] != nil { expect("\(name): \(id) stands where it did", speeds.climbs[id].map { $0.tempo == was["tempo"] as? Int && $0.clean == was["clean"] as? [Int] && $0.isOver == was["isOver"] as? Bool } ?? false); continue }
        for turn in turns(was) {
            let key = id + ":" + turn.key, now = speeds.last[key]
            if saved("lastSpeeds")[key] == nil, saved("speeds")[key] == nil {
                expect("\(name): \(key) was never clean and failed at \(turn.failed ?? 0)", now?.tempo == turn.clean ?? 0 && (turn.clean != nil || now?.tried == turn.failed), "\(String(describing: now))")
                if turn.clean == nil, let climb = speeds.climb(id, [Int(turn.key)!], start: 60, Push()), was["day"] as? Int != today { expect("\(name): \(key) begins slower than it failed", climb.tempo < turn.failed! || climb.tempo == Climb.slowest, "\(climb.tempo)") }
            }
            if was["day"] as? Int == today { expect("\(name): \(key) was worked today", speeds.climbs[key].map { $0.day == today && $0.isOver == was["isOver"] as? Bool && $0.fastest == turn.clean } ?? false, "\(String(describing: speeds.climbs[key]))") }
        }
    } }
    for (id, keys) in saved("walls") { for (key, tempo) in keys as! [String: Int] where last["\(id):\(key)"] == nil { expect("\(name): \(id) failed in \(key) at \(tempo)", speeds.last["\(id):\(key)"] != nil) } }
    expect("\(name): nothing is left aside", lists.allSatisfy { own.data(forKey: $0 + ".unread") == nil } && own.data(forKey: "walls") == nil)
    // The files, as many entries as they had.
    func file(_ name: String) -> Any? { object(state.files[name]) }
    expect("\(name): your repertoire", repertoire.all.count == ((file("repertoire.json") as? [String: Any])?["pieces"] as? [Any])?.count ?? 0)
    let paired = Keyboards(root.appending(path: "keyboards.json")).book, was = file("keyboards.json") as? [String: Any]
    expect("\(name): the paired keyboards, each with its keys", paired.all.map(\.keys) == (was?["all"] as? [[String: Any]] ?? []).map { $0["keys"] as? Int } && paired.used == was?["used"] as? String, "\(paired)")
    expect("\(name): your books", books.all.count >= (file("books.json") as? [Any])?.count ?? 0)
    expect("\(name): the pieces that you named", known.count == (file("known.json") as? [Any])?.count ?? 0)
    expect("\(name): your recordings", recordings.all.count == (file("recordings/list.json") as? [Any])?.count ?? 0)
    for (path, count) in beside { expect("\(name): your playings beside a pianist", count == (file(path) as? [Any])?.count) }
    // Their list opens the pages with what only an iPad has: here its entries by themselves.
    for one in (file("originals/originals.json") as? [String: Any])?["all"] as? [Any] ?? [] { expect("\(name): one of your scores", (try? JSONDecoder().decode(Taken.self, from: json(one))) != nil, "\(one)") }
    expect("\(name): \(pieces.all.count) pieces", pieces.all.count == state.files.keys.filter { $0.hasPrefix("pieces/") }.count)
    expect("\(name): the minutes of each day", statistics.times.count == (file("times.json") as? [String: Any])?.count ?? 0)
    expect("\(name): what was chosen for new pieces", (wish == nil) == (state.settings["nextPieces"] == nil))
    for subject in Subject.allCases {
        guard let was = file("course/\(subject.rawValue).json") as? [String: Any], was["version"] != nil, let items = was["items"] as? [String: [String: Any]] else { continue }
        let course = courses[Subject.allCases.firstIndex(of: subject)!]
        // Until version 34 the kinds of question by ear stood in the other one of the two.
        let here = (was["version"] as! Int) < 3 && [.notes, .byEar].contains(subject) ? items.filter { (Quiz.kind($0.key)?.place == .notes) == (subject == .notes) } : items
        expect("\(name): \(subject.title), \(here.count) items", here.allSatisfy { (id, one) in course[id].stage.rawValue == one["stage"] as? String ?? "waiting" && course[id].steps == one["steps"] as? Int ?? 0 }, "\(here.filter { (id, one) in course[id].stage.rawValue != one["stage"] as? String ?? "waiting" }.map(\.key).prefix(5))")
    }
    if !again { print("    \(name): \(speeds.last.count) last tempos, \(speeds.best.count) best, \(speeds.climbs.count) exercises of today, \(pieces.all.count) pieces, \(books.all.count) books, \(courses.map { $0.subject.rawValue }.filter { state.files["course/\($0).json"] != nil }.count) trainings") }
}

@MainActor func begin(_ name: String, _ state: State) {
    empty()
    for (key, value) in state.settings { own.set(value, forKey: key) }
    let root = FileManager.default.temporaryDirectory.appending(path: "check-kept-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    for (path, data) in state.files {
        let file = root.appending(path: path)
        try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! data.write(to: file)
    }
    start(name, state, root)
    // An ordinary start after it: the same, by what this version wrote.
    let first = (Speeds().last, Speeds().climbs)
    var after = state
    for key in state.settings.keys.map({ $0 }) + lists { after.settings[key] = own.object(forKey: key) }
    after.settings["climbs.unread"] = nil
    start(name + ", the next start", after, root, again: true)
    let second = Speeds()
    expect("\(name): the second start has the same", second.last == first.0 && second.climbs == first.1)
}

/// The same with the climbs of today: the update came between two exercises.
@MainActor func midday(_ state: State) -> State {
    var state = state
    let today = Date.days(since: 2026)
    for key in ["climbs", "climbs.unread"] { if let all = object(state.settings[key] as? Data) as? [String: [String: Any]] { state.settings[key] = json(all.mapValues { $0.merging(["day": today]) { $1 } }) } }
    return state
}

/// A value that is empty, one entry, and one that no version reads.
@MainActor func cases() {
    func lost(_ run: () -> Void) -> [String] { let before = Kept.lost.count; run(); return Array(Kept.lost.dropFirst(before)) }
    func put(_ key: String, _ text: String) { own.set(Data(text.utf8), forKey: key) }
    func aside(_ key: String) -> [String] { ((object(own.data(forKey: key + ".unread")) as? [String: Any]) ?? [:]).keys.sorted() }
    empty()
    for key in lists { put(key, "{}") }
    expect("empty lists", lost { let all = Speeds(); _ = Shades(); expect("nothing in them", all.last.isEmpty && all.climbs.isEmpty) }.isEmpty)
    empty()
    put("lastSpeeds", #"{"a:0":{"tempo":61,"day":3,"isOver":true}}"#)
    expect("one entry", lost { expect("it is read", Speeds().last["a:0"]?.tempo == 61) }.isEmpty)
    // One among others.
    empty()
    put("lastSpeeds", #"{"a:0":{"tempo":61,"day":3,"isOver":true},"b:0":{"tempo":"fast"},"c:0":{"tempo":63,"day":3,"isOver":false}}"#)
    let told = lost { expect("the others are read", Set(Speeds().last.keys) == ["a:0", "c:0"]) }
    expect("it is told", told == ["Could not be read: 1 of 3 last tempos. What is missing begins anew; the old state is kept."], "\(told)")
    expect("it is put aside", aside("lastSpeeds") == ["b:0"])
    expect("told once", lost { _ = Speeds() }.isEmpty)
    // A second one does not take the place of the first.
    put("lastSpeeds", #"{"a:0":{"tempo":62,"day":4,"isOver":true},"d:0":{}}"#)
    _ = lost { expect("the second one", Speeds().last["a:0"]?.tempo == 62) }
    expect("both stand aside", aside("lastSpeeds") == ["b:0", "d:0"], "\(aside("lastSpeeds"))")
    // A version that reads them has them back, but not over what was played since.
    put("lastSpeeds.unread", #"{"a:0":{"tempo":40,"day":1,"isOver":true},"b:0":{"tempo":70,"day":3,"isOver":true}}"#)
    let back = Speeds().last
    expect("what is read again comes back, the newer one stays", back["b:0"]?.tempo == 70 && back["a:0"]?.tempo == 62 && own.data(forKey: "lastSpeeds.unread") == nil, "\(back)")
    // No list at all, twice.
    for _ in 0..<2 { put("records", "[1"); let all = lost { expect("begins anew", Speeds().records.isEmpty) }; expect("told as a whole", all.count == 1, "\(all)") }
    expect("its bytes are kept", own.dictionaryRepresentation().keys.contains { $0.hasPrefix("records.unread-") })
    put("nextPieces", #"{"shift":"no"}"#)
    expect("a single value", lost { _ = Kept.defaults(NextPieces.Wish.self, "nextPieces", "what you chose for new pieces") }.count == 1 && lost { _ = Kept.defaults(NextPieces.Wish.self, "nextPieces", "") }.isEmpty)
    // Played since, in the new form: the older state fills what is missing and changes nothing else.
    empty()
    put("climbs.unread", #"{"major:leaps":{"before":{},"day":361,"failed":[7,8],"fastest":{"6":60},"isOver":false,"keys":[7,8,6,9],"left":0,"limit":60,"limits":{},"missed":{"7":60,"8":60},"most":288,"per":1,"queue":[9],"reached":{"6":60},"slips":{},"slipsMost":6,"tempo":60,"tried":{"7":1},"tries":2,"walls":{}}}"#)
    put("walls", #"{"major:leaps":{"7":60,"8":60}}"#)
    put("lastSpeeds", #"{"major:leaps:7":{"tempo":48,"day":362,"isOver":true},"major:leaps:6":{"tempo":60,"day":361,"isOver":false}}"#)
    let joined = Speeds().last
    expect("joined with what was played since", joined["major:leaps:7"]?.tempo == 48 && joined["major:leaps:8"]?.tried == 60 && joined["major:leaps:6"]?.tempo == 60 && joined.count == 3, "\(joined)")
}

// MARK: Settings that were chosen

/// Every value of the settings by its place: "options.pedal". A list is one value.
func leaves(_ value: Any, _ place: String = "") -> [String: Any] {
    guard let all = value as? [String: Any], !all.isEmpty else { return [place: value] }
    return all.reduce(into: [:]) { $0.merge(leaves($1.value, place.isEmpty ? $1.key : place + "." + $1.key)) { $1 } }
}
func setting(_ value: Any, _ place: ArraySlice<String>, in all: Any) -> Any {
    guard let name = place.first else { return value }
    var own = all as? [String: Any] ?? [:]
    own[name] = setting(value, place.dropFirst(), in: own[name] ?? [String: Any]())
    return own
}
/// The words that can be chosen in each place.
func words(_ value: Any, _ place: String = "") -> [String: [String]] {
    func all<Own: CaseIterable & RawRepresentable<String>>(_: Own) -> [String] { Own.allCases.map(\.rawValue) }
    if let own = value as? any CaseIterable & RawRepresentable<String> { return [place: all(own)] }
    let mirror = Mirror(reflecting: value)
    guard mirror.displayStyle == .struct else { return [:] }
    return mirror.children.reduce(into: [:]) { all, child in child.label.map { all.merge(words(child.value, place.isEmpty ? $0 : place + "." + $0)) { $1 } } }
}
/// What somebody could have chosen in place of it.
func others(_ value: Any, _ words: [String]?) -> [Any] {
    if let number = value as? NSNumber { return CFGetTypeID(number) == CFBooleanGetTypeID() ? [!number.boolValue] : [number.doubleValue + 1, number.doubleValue - 1] }
    if let word = value as? String { return (words ?? []).filter { $0 != word } }
    return (value as? [Any]).map { $0.count > 1 ? [Array($0.dropLast())] : [] } ?? []
}
func same(_ one: Any?, _ other: Any?) -> Bool {
    if let one = one as? [Any], let other = other as? [Any] { return Set(one.map { "\($0)" }) == Set(other.map { "\($0)" }) }
    return one as? NSObject == other as? NSObject
}
/// A later form over an earlier one (RFC 7396): null takes a value away.
func patched(_ all: [String: Any], _ patch: [String: Any]) -> [String: Any] {
    patch.reduce(into: all) { all, own in all[own.key] = own.value is NSNull ? nil : (own.value as? [String: Any]).map { patched(all[own.key] as? [String: Any] ?? [:], $0) } ?? own.value }
}

/// Settings of earlier versions that nothing of this one answers to, and why. All others are kept where they stood or move on.
let left: [(places: String, why: String)] = [
    ("mostDays", "what is known has no longest time"),
    ("target margin rhythmTarget rhythmMargin harmonyTarget harmonyMargin leadsTarget leadsMargin soloTarget soloMargin techniqueTarget techniqueMargin passageTarget passageMargin", "one range of right notes for all trainings"),
    ("rhythm.judgeLength harmony.judgeLength leads.judgeLength", "one switch for the length of notes; until version 19 it was off here unasked"),
    ("placeMinutes placeQuestions placeExercises", "a check-up has the time of any other area"),
    ("clickLevel", "the metronome has a volume for the beat and one for what is between"),
    ("gapInKey", "the wait in the same key signature has a length of its own"),
    ("options.swing options.swingsAll playing.options.swing playing.options.swingsAll leads.swing", "music that says so is swung"),
    ("staccato repeatShare", "the length of a note is judged by the value that it was read as"),
    ("practiceLong technique.groupsADay technique.keysADay technique.step playing.step playing.first playing.newKeys push.first push.confirms push.clean push.failed push.step push.alone push.fallen push.tries", "one exercise in one key at a time, up its ladder"),
    ("isTheory place met", "says what a training is, nobody chooses it"),
    ("theory.given", "Theory gives no first note"),
    ("showAnswer", "wrong twice by ear, the answer always stands there, sounds and is played"),
    ("playing.apart", "both hands play a new passage from the beginning, where each hand alone was the rule; the switch for it is another one"),
    ("practiceShort practiceStall practiceGap practiceOpen", "a session has one length, what waited longest comes first, and what is weak keeps nothing new out"),
]

/// Numbers that stand in another measure now, where the one beside the first comes out as the first does, and those that are tried. What got faster went by per cent, by five beats at least: 7 % and 9 % of 60 were five beats as 8 % was.
/// The eight levels of loudness count together, each above the one before: others, and not one fewer.
let measured: [String: [Any]] = ["push.faster": [20, 30], "levels": [[20, 30, 42, 54, 66, 80, 94, 108]]]

/// Each value of an earlier version is another one than at first: it is read, and stands where it did or moves on.
func chosen(_ name: String, _ all: [String: Any], _ known: [String: [String]]) {
    func read(_ all: Any) -> [String: Any]? { (try? Settings(saved: json(all))).map { leaves(object(try! JSONEncoder().encode($0))!) } }
    guard let base = read(all) else { return expect("\(name): the settings are read", false) }
    let gone = Set(left.flatMap { $0.places.split(separator: " ").map(String.init) }), own = leaves(all).sorted { $0.key < $1.key }
    nonisolated(unsafe) var faults: [String] = []
    let lock = NSLock()
    DispatchQueue.concurrentPerform(iterations: own.count) { number in
        let (place, value) = own[number], name = place.split(separator: ".").last.map(String.init)!
        if gone.contains(place) || gone.contains(name) && base[place] == nil || ["isTheory", "place", "met"].contains(name) { return }
        // Of the kinds of question nothing counts before one says that only some of them come.
        let all = name == "kinds" ? setting(true, (place.split(separator: ".").dropLast().map(String.init) + ["limited"])[...], in: all) : all, base = name == "kinds" ? read(all)! : base
        var fault: String?
        for other in measured[place] ?? others(value, known[place] ?? (name == "source" ? known["chordSource"] : nil)) {
            guard let now = read(setting(other, place.split(separator: ".").map(String.init)[...], in: all)) else { fault = "\(place) = \(other) is refused"; break }
            fault = same(now[place], other) || Set(now.keys).union(base.keys).contains { !same(now[$0], base[$0]) } ? nil : "\(place) = \(other) is lost"
            if fault == nil { break }
        }
        if let fault { lock.withLock { faults.append(fault) } }
    }
    expect("\(name): each of \(own.count) settings that somebody chose is kept", faults.isEmpty, "\(faults.sorted())")
}

// MARK: What this version keeps

@MainActor func make(_ file: URL) {
    empty()
    let root = FileManager.default.temporaryDirectory.appending(path: "check-kept-\(UUID().uuidString)"), push = Push(), speeds = Speeds()
    defer { try? FileManager.default.removeItem(at: root) }
    func play(_ id: String, _ keys: [Int], _ turns: String) {
        for turn in turns {
            guard var climb = speeds.climb(id, keys, start: 60, push) else { return }
            _ = climb.count(turn == "c" ? .clean : turn == "f" ? .free : .mistake, push)
            _ = speeds.keep(climb, of: id, clean: turn == "c" ? climb.clean.last : nil)
        }
    }
    let skill = Skill.named["ties"]!, bars = "rhythm/\(skill.id):1"
    speeds.today = { 300 }; play("major:run", [7, 8, 6], "fcccmffffcc" + "ccm"); play(bars, [0], "fccmffffcc")
    speeds.today = { 301 }; play("major:run", [7, 8, 6], "ccm"); play("major:leaps", [7, 8, 6], "fmfmfmff"); play(bars, [0], "cm"); play("passage:a", [0], "fcccm")
    speeds.settle("major:run", [7, 8, 6], goal: 144, days: 3, gaps: (3, { days, _ in 2 * days }), stuck: (4, 7))
    speeds.note([(3, 0), (4, 1)], of: "major:run", 8)
    speeds.turnPage("major:run", [7])
    speeds.keep(Rhythm.exercise(skill, with: [], in: skill.metres, bars: 2, .right, on: .scale, key: MusicKey(rawValue: 7), tempo: 60, seed: 1), of: "\(skill.id):1")
    // One that stands at its second step.
    let steps = Rhythm.steps("dotted:1")
    var second = Rhythm.exercise(Skill.named["dotted"]!, with: [], in: [Metre([4], 4)], bars: 2, .right, on: .scale, key: MusicKey(rawValue: 7), tempo: 60, step: steps[1], seed: 1); second.step = 1
    speeds.keep(second, of: "dotted:1"); speeds.learned(step: 0, of: "rhythm/dotted:1", isLast: false)
    let shades = Shades()
    shades.today = { 20_000 }
    for (place, shade) in Shades.all.prefix(3).enumerated() { shades.played(shade, right: 2 - place % 2, of: 2) }
    var wish = NextPieces.Wish(); (wish.shift, wish.focus, wish.eras, wish.fromBooks) = (1, [.leaps], [2], true)
    Kept.set(wish, "nextPieces")
    Settings().save()
    // The files.
    UserDefaults.standard.register(defaults: ["checkUp": false])
    var sheet = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 F4:4 E4:4 D4:4"), (1, "C3:1 | G2:1")], title: "Made up"); sheet.composer = "Nobody"
    var piece = Work(id: "made0001", sheet: sheet, source: .hand); piece.added = Date(timeIntervalSinceReferenceDate: 820_000_000)
    piece.excerpts = [Excerpt(id: "made0001/1", bars: 0..<1)]; piece.plays = [0: [.init(share: 1, isSlow: false, day: 300)]]
    piece.way = Way(); piece.way!.readings = [.init(day: 300, share: 0.9, slow: 0)]
    let pieces = Pieces(root.appending(path: "pieces")); pieces.save(piece); pieces.flush(); Pieces.shared = pieces
    let statistics = Statistics(root.appending(path: "statistics"))
    statistics.begin(.notes, now: piece.added); statistics.add(.notes, [("60", true), ("62", false)]); statistics.flush()
    for subject in [Subject.notes, .chords, .theory] {
        let course = Course(subject, Settings(), root.appending(path: "course"))
        course.today = { 300 }
        for turn in 0..<12 {
            let item = course.next()
            if subject == .notes { course.answer([Int(item) ?? 60], [Int(item) ?? 60], seconds: 1) } else if subject == .chords { course.answer(chord: item, right: turn % 4 != 3, seconds: 2) } else { course.answer(heard: item, right: turn % 4 != 3, seconds: 2) }
        }
        course.flush()
    }
    let repertoire = Repertoire(root)
    repertoire.put(OwnPiece(id: "own-1", state: .learning, title: "Made up", composer: "Nobody", level: 3, added: piece.added, begun: piece.added, played: [piece.added], work: "made0001"))
    let books = Books(root)
    books.put(Book(id: "own-book", title: "A book", composer: "Nobody", lines: ["Made up"], added: piece.added))
    try! Known.write([Known(id: "own-1", title: "Made up", composer: "Nobody", [.init(time: 0, key: 60, length: 0.5), .init(time: 0.5, key: 62, length: 0.5)])], root)
    let recordings = Recordings(root.appending(path: "recordings")), played = [60, 62, 64, 65, 67, 65, 64, 62].enumerated().map { Stroke(key: $1, on: Double($0) / 2, off: Double($0) / 2 + 0.45, velocity: 70) }
    try! recordings.add(played, player: "Nobody", piece: "made0001", title: "Made up")
    try! recordings.choose("aaaaaaaaaaa", player: "Nobody", title: "Made up", place: "jazz/Made up", hasScore: false, start: 5)
    let beside = SideBySide(piece, Performances(nil), recordings, folder: root.appending(path: "takes"))
    for stroke in played { beside.key(stroke.key, true, stroke.on, stroke.velocity); beside.key(stroke.key, false, stroke.off, 0) }
    beside.end(at: 9, on: .whole)
    let keyboards = Keyboards(root.appending(path: "keyboards.json"))
    keyboards.pair("ble:made-up-1", "Made-up piano"); keyboards.output = .keyboard
    keyboards.pair("ble:made-up-2", "Made-up 25"); keyboards.hide("usb:made-up-3", "Made-up 49")
    var files: [String: Any] = [:]
    for (path, data) in state(copy: root.deletingLastPathComponent().appending(path: root.lastPathComponent), at: root).files where !path.hasSuffix(".before") { files[path] = object(data) }
    let taken = Taken(id: "taken001", kind: .file, piece: "own-1", title: "Made up", composer: "Nobody", place: "Files", name: "made-up.musicxml", added: piece.added, work: "made0001")
    files["originals/originals.json"] = ["version": 1, "all": [object(try! JSONEncoder().encode(taken))!], "uses": ["own-1": "made0001"]] as [String: Any]
    files["times.json"] = ["2026-10-28": ["notes": 61.5]]
    var settings: [String: Any] = [:]
    for key in lists + ["nextPieces", "settings"] { settings[key] = object(own.data(forKey: key)) }
    empty()
    try! JSONSerialization.data(withJSONObject: ["settings": settings, "files": files], options: [.sortedKeys]).write(to: file)
    print("made \(settings.keys.sorted()), \(files.keys.sorted())")
}
func state(copy folder: URL, at root: URL) -> State {
    let all = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [], start = root.resolvingSymlinksInPath().path.count + 1
    return State(files: Dictionary(uniqueKeysWithValues: all.filter { $0.pathExtension == "json" }.map { (String($0.resolvingSymlinksInPath().path.dropFirst(start)), try! Data(contentsOf: $0)) }))
}

MainActor.assumeIsolated {
    let arguments = Array(CommandLine.arguments.dropFirst())
    defer { empty() }
    if arguments.first == "through" { return through(URL(fileURLWithPath: arguments[1]), URL(fileURLWithPath: arguments[2])) }
    if arguments.first == "variants" { return variants(URL(fileURLWithPath: arguments[1])) }
    if arguments.first == "make" { return make(URL(fileURLWithPath: CommandLine.arguments[2])) }
    let made = reading(CommandLine.arguments[1]) { try FileManager.default.contentsOfDirectory(at: CommandLine.file(1), includingPropertiesForKeys: nil) }.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedAscending }
    if made.isEmpty { stop("no version is kept in \(arguments[0]): it is tools/kept") }
    expect("there are versions to begin from", made.count > 5, "\(made.count)")
    for file in made { let name = "version " + file.deletingPathExtension().lastPathComponent, all = state(made: file); begin(name, all); begin(name + ", at midday", midday(all)) }
    for path in arguments.dropFirst() { let folder = URL(fileURLWithPath: path), name = "copy " + folder.lastPathComponent, all = state(copy: folder); begin(name, all); begin(name + ", at midday", midday(all)) }
    cases()
    let known = words(Settings()), folder = URL(fileURLWithPath: arguments[0]).appending(path: "settings")
    var all: [String: Any] = [:]
    for file in try! FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).sorted(by: { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedAscending }) {
        all = patched(all, object(try! Data(contentsOf: file)) as! [String: Any])
        chosen("version " + file.deletingPathExtension().lastPathComponent, all, known)
    }
    for file in made { if let own = object(state(made: file).settings["settings"] as? Data) as? [String: Any] { chosen("version " + file.deletingPathExtension().lastPathComponent, own, known) } }
}
print(bad == 0 ? "all right" : "\(bad) bad"); exit(bad == 0 ? 0 : 1)

/// Opens a copy of the iPad's data, practises in every training, and writes down what is kept then, in the form of `make`.
@MainActor func through(_ folder: URL, _ out: URL) {
    hold(); empty()
    let all = state(copy: folder), root = FileManager.default.temporaryDirectory.appending(path: "check-kept-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    for (key, value) in all.settings { own.set(value, forKey: key) }
    for (path, data) in all.files { let file = root.appending(path: path); try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true); try! data.write(to: file) }
    start("the copy, opened", all, root)
    var settings = (try? Settings(saved: own.data(forKey: "settings") ?? Data())) ?? Settings()
    (settings.gap, settings.gapSame, settings.waitForPedal) = (0, 0, false)
    Speeds.shared = Speeds(); Shades.shared = Shades()
    for subject in Subject.allCases where subject.isPlayed {
        let (reader, _, statistics, hand) = session(subject, settings, in: root)
        reader.start(settings, waiting: false)
        hand.go(Clock.now + 900) { reader.answered >= 4 || reader.phase != .playing }
        print("    practised \(subject.rawValue): \(reader.answered) exercises, \(reader.phase)")
        reader.stop(); statistics.flush(); reader.course.flush()
    }
    for subject in Subject.allCases where !subject.isPlayed {
        let statistics = Statistics(root.appending(path: "statistics"))
        statistics.begin(subject, now: .now); statistics.add(subject, [("60", true), ("62", false)]); statistics.flush()
        guard [.notes, .chords, .theory].contains(subject) else { continue }
        let course = Course(subject, settings, root.appending(path: "course"))
        for turn in 0..<12 { let item = course.next(); if subject == .notes { course.answer([Int(item) ?? 60], [Int(item) ?? 60], seconds: 1) } else if subject == .chords { course.answer(chord: item, right: turn % 4 != 3, seconds: 2) } else { course.answer(heard: item, right: turn % 4 != 3, seconds: 2) } }
        course.flush(); print("    practised \(subject.rawValue): 12 questions")
    }
    settings.save()
    var files: [String: Any] = [:], kept: [String: Any] = [:]
    for (path, data) in state(copy: root, at: root).files where !path.hasSuffix(".before") { files[path] = object(data) }
    for key in Set(lists + ["nextPieces", "settings"]).union(all.settings.keys) { if let data = own.data(forKey: key), let value = object(data) { kept[key] = value } }
    empty()
    try! JSONSerialization.data(withJSONObject: ["settings": kept, "files": files], options: [.sortedKeys]).write(to: out)
    print("through: \(kept.keys.count) lists, \(files.count) files")
}

/// Every setting of this version at each other value that somebody can choose, one at a time.
@MainActor func variants(_ out: URL) {
    let base = object(try! JSONEncoder().encode(Settings()))!, known = words(Settings())
    var all: [[String: Any]] = [["place": "nothing", "settings": base]]
    for (place, value) in leaves(base).sorted(by: { $0.key < $1.key }) { for other in others(value, known[place]) { all.append(["place": "\(place) = \(other)", "settings": setting(other, place.split(separator: ".").map(String.init)[...], in: base)]) } }
    try! JSONSerialization.data(withJSONObject: all, options: []).write(to: out); print("\(all.count) settings")
}
