// What was learned in Playing by ear until version 34 goes with its kinds of question to Notes and chords by ear.
//   tools/session/build.sh OUT tools/check-moved.swift
//   check-moved SCRATCH [RECORD]    RECORD: a folder with the app's "Application Support" and settings.plist; it is only read, a copy in SCRATCH is changed
import Foundation

nonisolated(unsafe) var bad = 0
func expect(_ what: String, _ ok: Bool, _ more: String = "") { print("\(ok ? "ok  " : "BAD ") \(what)\(ok || more.isEmpty ? "" : ": \(more)")"); if !ok { bad += 1 } }
typealias Plain = [String: Any]
func json(_ file: URL) -> Plain { (try? JSONSerialization.jsonObject(with: Data(contentsOf: file))) as? Plain ?? [:] }
func items(_ file: URL) -> [String: Plain] { json(file)["items"] as? [String: Plain] ?? [:] }

@MainActor func go() {
    let root = CommandLine.folder(1).appending(path: "moved"), files = FileManager.default
    try? files.removeItem(at: root); try! files.createDirectory(at: root, withIntermediateDirectories: true)
    func isShort(_ item: String) -> Bool { Quiz.kind(item)?.place == .notes }
    /// Everything that an item keeps but the number of the question, which is counted on.
    func same(_ one: Plain, _ other: Plain) -> Bool {
        var (one, other) = (one, other)
        for key in ["when", "since"] { (one[key], other[key]) = (nil, nil) }
        return NSDictionary(dictionary: one).isEqual(to: other)
    }
    func check(_ name: String, _ course: URL, _ settings: Settings) {
        let old = [items(course.appending(path: "notes.json")), items(course.appending(path: "byEar.json"))], before = [json(course.appending(path: "notes.json")), json(course.appending(path: "byEar.json"))]
        let notes = Course(.notes, settings, course), byEar = Course(.byEar, settings, course)
        notes.flush(); byEar.flush()
        let new = [items(course.appending(path: "notes.json")), items(course.appending(path: "byEar.json"))], short = old[1].filter { isShort($0.key) }
        expect("\(name): \(old[0].count) items of single notes and \(short.count) of the other questions stand together", new[0].count == old[0].count + short.count, "\(new[0].count)")
        let lost = old[0].merging(short) { $1 }.filter { !same($0.value, new[0][$0.key] ?? [:]) }
        expect("\(name): each as it was", lost.isEmpty, "\(lost.keys)")
        expect("\(name): \(old[1].count - short.count) melodies stay", new[1].keys.sorted() == old[1].keys.filter { !isShort($0) }.sorted() && new[1].allSatisfy { same($0.value, old[1][$0.key]!) })
        // The questions until the next one of an item, by the counter of its training.
        func left(_ all: Plain, _ own: [String: Plain]) -> [String: Int] { own.mapValues { ($0["when"] as? Int ?? 0) - (all["asked"] as? Int ?? 0) } }
        let now = left(json(course.appending(path: "notes.json")), new[0])
        expect("\(name): each comes back as soon as it would have", left(before[0], old[0]).merging(left(before[1], short)) { $1 }.allSatisfy { now[$0.key] == $0.value })
        expect("\(name): no check-up once more", !notes.awaitsPlacement && !byEar.awaitsPlacement)
        expect("\(name): all of it is in the paths", new[0].keys.allSatisfy(notes.path.contains) && byEar.path.allSatisfy { Quiz.kind($0) == .melody }, "\(new[0].keys.filter { !notes.path.contains($0) }) \(byEar.path.prefix(4))")
        // The second start finds it done.
        let again = Course(.notes, settings, course); again.flush()
        expect("\(name): the next start changes nothing", again.path.allSatisfy { again[$0] == notes[$0] })
        print("     \(name): \(notes.standing); learning \(notes.learning.prefix(6).map(notes.name)); next \(notes.upcoming.map(notes.name) ?? "-"); areas \(notes.parts.map { "\(Area(subject: .notes, part: $0).name) \(Int(100 * notes.strength($0))) %" }.joined(separator: ", "))")
    }

    if CommandLine.arguments.count > 2 {
        let record = URL(fileURLWithPath: CommandLine.arguments[2]), copy = root.appending(path: "record")
        reading("Application Support in \(record.path)") { try files.copyItem(at: record.appending(path: "Application Support"), to: copy) }
        let plist = reading("settings.plist in \(record.path)") { try PropertyListSerialization.propertyList(from: Data(contentsOf: record.appending(path: "settings.plist")), format: nil) } as? Plain ?? stop("settings.plist holds no settings")
        let settings = try! Settings(saved: plist["settings"] as! Data), old = try! JSONSerialization.jsonObject(with: plist["settings"] as! Data) as! Plain, own = old["byEar"] as! Plain
        expect("the record: its settings go with the questions", settings.heard.spacing == own["spacing"] as! Double && settings.heard.tempo == own["tempo"] as! Int && settings.heard.keys == settings.byEar.keys
               && settings.heardRule == settings.byEarRule && settings.byEar.kinds == [.melody] && !settings.heard.kinds.contains(.melody) && settings.spacing == old["spacing"] as! Double)
        expect("the record: saved and read again", try! Settings(saved: JSONEncoder().encode(settings)) == settings)
        func tallies(_ day: URL) -> [String: Plain] { json(day) as? [String: Plain] ?? [:] }
        let days = try! files.contentsOfDirectory(at: copy.appending(path: "statistics"), includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }
        let counted = days.flatMap { Array(tallies($0)) }, times = json(copy.appending(path: "times.json")) as! [String: [String: Double]]
        let statistics = Statistics(copy.appending(path: "statistics"))
        func count(_ subject: Subject) -> Int { statistics.allTime(subject).values.reduce(0) { $0 + $1.count } }
        func was(_ start: String, _ fits: (String) -> Bool) -> Int { counted.filter { $0.key.hasPrefix(start + " ") && fits(String($0.key.dropFirst(start.count + 1))) }.reduce(0) { $0 + ($1.value["count"] as! Int) } }
        expect("the record: \(was("byEar", isShort)) answers of the past days stand with their questions", count(.notes) == was("notes") { _ in true } + was("byEar", isShort) && count(.byEar) == was("byEar") { !isShort($0) })
        expect("the record: the minutes of past days stay where they were", statistics.times == times)
        let log = copy.appending(path: "notes"), map = SkillMap(copy)
        map.refreshNow()
        expect("the record: the skills know both trainings by their answers\(files.fileExists(atPath: log.path) ? "" : " (no log)")", map.report.lines.allSatisfy { !$0.id.hasPrefix("b.") || $0.id.hasPrefix("b.keys") || $0.id.hasPrefix("b.kind.melody") })
        print("     skills by ear: \(map.report.lines.filter { "eb".contains($0.id.first!) }.map { "\($0.ability.subject.title): \($0.ability.name) \(Int(100 * $0.share)) %" }.prefix(12).joined(separator: "; "))")
        check("the record", copy.appending(path: "course"), settings)
        // Several notes at once are new since version 37.
        let on = Course(.notes, settings, copy.appending(path: "course")), known = on.items(.known), met = on.items(.learning)
        on.begin()
        expect("the record: \(known.count) known and \(met.count) being learned stay so, no check-up; of what is new nothing is taken as learned", on.items(.known) == known && met.allSatisfy(on.items(.learning).contains) && !on.isPlacing
               && on.path.filter(EarRow.isTogether).allSatisfy { on[$0].steps == 0 && on[$0].stage != .known })
        print("     new: \(on.items(.learning).filter { !met.contains($0) }.map(on.name)); \(on.path.filter { EarRow.isTogether($0) && on.waits($0) }.count) of \(on.path.filter(EarRow.isTogether).count) with several notes wait")
        // What Automatic practice would begin with.
        let courses = Dictionary(uniqueKeysWithValues: Subject.there.map { ($0, Course($0, settings, copy.appending(path: "course"))) })
        print("     weakest areas: \(Practice.weakest(courses, 8).map(\.title).joined(separator: "; "))")
    }

    // Made up: much learned in both, melodies too, one asked more than the other.
    func make(_ name: String, _ change: (inout Plain, inout Plain) -> Void) -> URL {
        let folder = root.appending(path: name)
        try! files.createDirectory(at: folder, withIntermediateDirectories: true)
        func state(_ steps: Int, _ when: Int) -> Plain { ["stage": steps > 4 ? "known" : "learning", "steps": steps, "when": when, "due": 370, "gap": 2, "misses": 0, "since": when - 5, "shown": true] }
        var notes: Plain = ["version": 2, "asked": 400, "times": [1.5], "seen": [], "isPlaced": true, "ladder": 3, "trained": ["": 360], "broken": ["": 4],
                            "items": Dictionary(uniqueKeysWithValues: Settings().noteItems.prefix(14).enumerated().map { ($1, state($0 % 8, 390 + $0)) })]
        var byEar: Plain = ["version": 2, "asked": 900, "times": [], "seen": [], "isPlaced": true, "ladder": 3, "trained": ["interval": 361, "melody": 360], "began": ["interval": 350, "melody": 351],
                            "broken": ["interval": 6, "melody": 5], "doubts": ["interval": 1, "melody": 1], "day": ["day": 361, "parts": ["interval": 30, "melody": 12], "tries": [String: Int](), "done": [String]()] as Plain,
                            "items": Dictionary(uniqueKeysWithValues: Quiz.items.prefix(60).enumerated().map { ($1, state($0 % 6, 880 + $0)) })]
        change(&notes, &byEar)
        for (subject, own) in [("notes", notes), ("byEar", byEar)] where !own.isEmpty { try! JSONSerialization.data(withJSONObject: own).write(to: folder.appending(path: subject + ".json")) }
        return folder
    }
    let both = make("both") { _, _ in }
    check("made up", both, Settings())
    let moved = json(both.appending(path: "notes.json")), stayed = json(both.appending(path: "byEar.json"))
    func numbers(_ all: Plain, _ key: String) -> [String: Int] { all[key] as? [String: Int] ?? [:] }
    expect("made up: the days of each area go with it", numbers(moved, "trained") == ["": 360, "interval": 361] && numbers(moved, "broken") == ["": 4, "interval": 6] && numbers(moved, "doubts") == ["interval": 1]
           && numbers(stayed, "trained") == ["melody": 360] && numbers(stayed, "began") == ["melody": 351])
    // Broken off after the first of the two files.
    let half = make("half") { _, _ in }
    try! files.removeItem(at: half.appending(path: "notes.json")); try! files.copyItem(at: both.appending(path: "notes.json"), to: half.appending(path: "notes.json"))
    _ = Course(.notes, Settings(), half); _ = Course(.byEar, Settings(), half)
    expect("broken off between the two files: the same in the end", NSDictionary(dictionary: items(half.appending(path: "notes.json"))).isEqual(to: moved["items"] as! Plain) && items(half.appending(path: "byEar.json")).keys.allSatisfy { !isShort($0) })
    // Only one of the two had its check-up: one for all of it, and what is known stays.
    for (name, without) in [("only single notes", true), ("only the other questions", false)] {
        let folder = make(name) { notes, byEar in if without { byEar = [:] } else { notes = [:] } }
        let old = items(folder.appending(path: without ? "notes.json" : "byEar.json")).filter { without || isShort($0.key) }, own = Course(.notes, Settings(), folder)
        expect("\(name) begun: a check-up comes, and \(old.count) items stay", own.awaitsPlacement && old.allSatisfy { own[$0.key].steps == $0.value["steps"] as! Int && own[$0.key].stage.rawValue == $0.value["stage"] as! String })
    }
    let fresh = Course(.notes, Settings(), root.appending(path: "fresh")), tunes = Course(.byEar, Settings(), root.appending(path: "fresh"))
    expect("nothing begun: check-ups, nothing written", fresh.awaitsPlacement && tunes.awaitsPlacement && !files.fileExists(atPath: root.appending(path: "fresh/notes.json").path))

    // The settings of version 34 and before.
    func read(_ change: Plain) -> Settings {
        var all = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(Settings())) as! Plain
        for key in ["heard", "heardRule", "asksNotes"] { all[key] = nil }
        for key in ["byEar", "theory"] { var own = all[key] as! Plain; own["met"] = nil; all[key] = own }
        for (key, value) in change { if let value = value as? Plain, let old = all[key] as? Plain { all[key] = old.merging(value) { $1 } } else { all[key] = value } }
        return try! Settings(saved: JSONSerialization.data(withJSONObject: all))
    }
    let kinds = Quiz.Kind.allCases.filter { !$0.isTheory }.map(\.rawValue), areas = Set(Quiz.Kind.all(in: .notes).map { "notes." + $0.rawValue })
    let plain = read(["byEar": ["kinds": kinds, "tempo": 70, "spacing": 1.3] as Plain, "byEarRule": ["known": 6]])
    expect("settings: tempo, pause and rule go with the questions", plain.heard.tempo == 70 && plain.heard.spacing == 1.3 && plain.heardRule.known == 6 && plain.noteRule == Settings().noteRule && plain.heard.kinds == Set(Quiz.Kind.all(in: .notes))
           && plain.practiceWithoutAreas.isEmpty)
    expect("settings: single areas that are off stay off", read(["practiceWithoutAreas": ["byEar.interval", "byEar.melody", "theory.scale"]]).practiceWithoutAreas == ["notes.interval", "byEar.melody", "theory.scale"])
    let noEar = read(["practiceWithout": ["byEar"]]), noNotes = read(["practiceWithout": ["notes", "keys"]]), none = read(["practiceWithout": ["notes", "byEar"]])
    expect("settings: Playing by ear left out of the practice: its questions stay out, Transposing by ear does not", noEar.practiceWithout == ["byEar"] && noEar.practiceWithoutAreas == areas)
    expect("settings: single notes left out: they stay out, the others come", noNotes.practiceWithout == ["keys"] && noNotes.practiceWithoutAreas == ["notes"])
    expect("settings: both left out: both stay out", none.practiceWithout == ["notes", "byEar"])
    var practice = noNotes; practice.leavesAreas = true
    let only = Course(.notes, practice, root.appending(path: "only")); practice = noEar; practice.leavesAreas = true; let alone = Course(.notes, practice, root.appending(path: "alone"))
    expect("then the practice has the others alone, or single notes alone", only.path.allSatisfy(isShort) && !only.path.isEmpty && alone.path.allSatisfy { !isShort($0) } && !alone.path.isEmpty)
    expect("settings: one of the two on the home screen: the training stands there", read(["hidden": ["notes"]]).hidden.isEmpty && read(["hidden": ["byEar"]]).hidden == ["byEar"] && read(["hidden": ["notes", "byEar"]]).hidden == ["notes", "byEar"])
    let chosen = read(["autoByEar": false, "byEar": ["kinds": ["chord", "melody"], "chosen": ["chord:m7:0", "melody:3"], "limited": true] as Plain])
    expect("settings: what was chosen by hand is chosen still", chosen.heard.list == ["chord:m7:0"] && chosen.byEar.list == ["melody:3"] && chosen.heard.path.allSatisfy { $0.hasPrefix("chord") } && chosen.practiceWithoutAreas.isEmpty, "\(chosen.heard.list) \(chosen.byEar.list) \(chosen.heard.path.prefix(3)) \(chosen.practiceWithoutAreas)")
    let tune = read(["byEar": ["kinds": ["melody"], "limited": true] as Plain]), short = read(["byEar": ["kinds": ["interval"], "limited": true] as Plain])
    expect("settings: only melodies, or none: the others stay out of the practice", tune.practiceWithoutAreas == areas && short.practiceWithoutAreas == ["byEar.melody"] && short.heard.path.allSatisfy { $0.hasPrefix("interval") })
    let order = read(["noteOrder": ["66"] + Settings().noteItems.filter { $0 != "66" }, "byEarOrder": ["chord:m7:0"] + Quiz.items.filter { $0 != "chord:m7:0" }]), path = Course(.notes, order, root.appending(path: "order")).path
    expect("settings: the user's own orders, in turns", path.prefix(3) == ["66", "chord:m7:0", "60"] && Set(path) == Set(Course(.notes, Settings(), root.appending(path: "order")).path) && order.byEarOrder.allSatisfy { !isShort($0) })
    let before = Quiz.Kind.theory.filter { !$0.isExample && $0 != .circle }.map(\.rawValue), all = read(["theory": ["kinds": before]]), few = read(["theory": ["kinds": ["name", "staff"]]])
    expect("settings: who had chosen all kinds of Theory has the questions on real pieces, too; who had chosen some keeps them", all.theory.kinds == Set(Quiz.Kind.theory) && few.theory.kinds == [.name, .staff])
    var without = all
    without.theory.kinds.remove(.made)
    expect("settings: a kind that is taken out stays out", try! Settings(saved: JSONEncoder().encode(without)).theory.kinds == without.theory.kinds)
}
MainActor.assumeIsolated { go() }
print(bad == 0 ? "all checks passed" : "\(bad) BAD")
exit(bad == 0 ? 0 : 1)
