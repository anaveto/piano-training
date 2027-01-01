// Real pieces after the exercises: every extract has the pattern that it was chosen for, each group has its pieces, and the automatic mode takes them at the right time and as hard as they should be.
//   tools/session/build.sh OUT tools/check-piece-figures.swift
//   check-piece-figures FOLDER, with the .scores and .figures files beside it
import Foundation
import os

let log = Logger(OSLog.disabled)
UserDefaults.standard.register(defaults: ["checkUp": false])
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func expect(_ name: String, _ isRight: Bool, _ more: String = "") { print(isRight ? "ok  " : "BAD ", name, more); if !isRight { bad += 1 } }
@MainActor func go() {
    let root = CommandLine.folder(1), library = Library.shared
    var day = 100, number = 0
    func course(_ settings: Settings = .byGroups, at place: Int? = nil) -> Course {
        if place == nil { number += 1 }
        let course = Course(.technique, settings, root.appending(path: "figures-\(place ?? number)"))
        course.today = { day }
        // As in Automatic practice: an exercise is put away after one key, and its piece follows.
        course.hasOneKey = true
        return course
    }
    // The extracts.
    expect("\(figuresInPieces.count) patterns, each with extracts, easy ones first", !figuresInPieces.isEmpty && figuresInPieces.allSatisfy { Figures.book.all($0).count > 2 } && figuresInPieces.allSatisfy { let all = Figures.book.all($0); return zip(all, all.dropFirst()).allSatisfy { $0.level <= $1.level } })
    var seen = 0, without: [String] = [], keys: [String] = [], thick: [String] = [], unread: [String] = []
    for name in figuresInPieces.sorted() {
        for row in Figures.book.all(name) {
            seen += 1
            guard var sheet = try? Sheet(library.music(row.extract).root) else { unread.append(row.id); continue }
            sheet.isMinor = library.extracts[row.extract].isMinor
            if !(0...1).contains(where: { sheet.figures(staff: $0).contains(name) }) { without.append("\(name) \(row.id)") }
            if sheet.sharps(at: 0) != row.key.sharps { keys.append(row.id) }
            if sheet.density != row.density { thick.append(row.id) }
        }
    }
    expect("\(seen) extracts: each has its pattern, its key, its notes in a beat", without.isEmpty && keys.isEmpty && thick.isEmpty && unread.isEmpty, "\(without.prefix(3)) \(keys.prefix(3)) \(thick.prefix(3)) \(unread.prefix(3))")
    let singers = figuresInPieces.flatMap { Figures.book.all($0) }.filter { ["Hymns", "Four parts"].contains(library.work($0.extract).style) || library.work($0.extract).kind == "Mass" }
    expect("none written for singers", singers.isEmpty, "\(singers.prefix(3).map(\.id))")

    // The groups.
    let plain = course(), groups = plain.parts.flatMap { plain.patterns[$0] ?? [] }, bare = groups.filter { Figures.name($0) == nil }
    print("     without pieces, \(bare.count) of \(groups.count):", bare.joined(separator: " "))
    print("     order of each family:"); for part in plain.parts { print("       \(part):", (plain.patterns[part] ?? []).prefix(12).map { "\($0) \(Figures.name($0) == nil ? "-" : String(Int(figureUses[Figures.name($0)!] ?? 0)))" }.joined(separator: ", ")) }
    expect("more than half of the groups have pieces", bare.count * 2 < groups.count)
    let moved = groups.compactMap { group in Figures.name(group).map { (group, $0) } }.filter { $0.0.split(separator: ":")[1] != $0.1.split(separator: ":")[1] }
    print("     found under another movement:", moved.map { "\($0.0) → \($0.1)" }.joined(separator: ", "))
    expect("major stays major, minor stays minor, but where there is only the plain pattern", groups.allSatisfy { group in Figures.name(group).map { figuresInPieces.contains($0) } ?? true })
    var far: [String] = []
    for name in figuresInPieces { for level in 1...10 {
        guard let row = Figures.row(name, Double(level)) else { far.append("\(name) \(level): none"); continue }
        let all = Figures.book.all(name)
        if row.level > Double(level), all.filter({ $0.level <= Double(level) }).count >= 6 { far.append("\(name) \(level): \(row.level)") }
        if !(40...100).contains(Figures.tempo(60, row)) || !(40...100).contains(Figures.tempo(600, row)) { far.append("\(name): tempo") }
    } }
    expect("none harder than it should be where there are enough, tempo 40 to 100", far.isEmpty, far.prefix(4).joined(separator: ", "))

    // The automatic mode.
    (Speeds.shared, Shades.shared) = (Speeds(isKept: false), Shades(isKept: false))
    Speeds.shared.today = { day }; Shades.shared.today = { day }
    var push = Push()
    /// The next turns up to `most` exercises; each is clean at a share of its goal. What came, in order.
    func turns(_ course: Course, _ most: Int, clean: Double, share: Double = 0.85) -> [(name: String, isPiece: Bool)] {
        var out: [(String, Bool)] = [], climbs = 0
        while out.count < 60, climbs < most, let turn = course.nextTurn(push) {
            switch turn {
            case .loudness: Shades.shared.played(Shades.shared.next { _ in true }!, right: 8, of: 8)
            case .piece(let group): out.append((group, true)); course.played(piece: group, share: share)
            case .climb(let own, var climb):
                climb.seconds = 600   // its time for the day: without it the next key of it would follow
                while !climb.isOver {
                    let tempo = climb.tempo, turn: Climb.Turn = Double(tempo) <= clean * Double(course.goal(own.group)) ? .clean : .mistake
                    _ = climb.count(turn, push); _ = Speeds.shared.keep(climb, of: own.id, clean: turn == .clean ? tempo : nil)
                }
                course.climbed(own, climb); climbs += 1; out.append((own.group, false))
            }
        }
        return out
    }
    let slow = course(), first = turns(slow, 6, clean: 0.2)
    expect("not while an exercise is still slow", first.count == 6 && !first.contains { $0.isPiece }, "\(first.map(\.name))")
    day += 1
    let fast = turns(slow, 6, clean: 0.6)
    print("     ", fast.map { ($0.isPiece ? "piece with " : "") + $0.name })
    let owed = fast.enumerated().filter { !$0.element.isPiece && Figures.name($0.element.name) != nil && $0.offset + 1 < fast.count }
    expect("right after each one that is fast enough, with the same pattern, and once", !owed.isEmpty && owed.allSatisfy { fast[$0.offset + 1].isPiece && fast[$0.offset + 1].name == $0.element.name } && zip(fast, fast.dropFirst()).allSatisfy { !($0.isPiece && $1.isPiece) })
    let last = fast.last { Figures.name($0.name) != nil }!.name, name = Figures.name(last)!
    var levels: [Double] = []
    for _ in 0..<60 { slow.played(piece: last, share: 1); levels.append(slow.pieceLevel(figure: name)) }
    expect("harder as they go well, up to 10", zip(levels, levels.dropFirst()).allSatisfy { $0 <= $1 } && levels.last == 10 && levels[0] < 5, "\(levels.prefix(8).map { ($0 * 10).rounded() / 10 })")
    for _ in 0..<60 { slow.played(piece: last, share: 0.3) }
    expect("easier as they go badly, down to 1", slow.pieceLevel(figure: name) == 1)
    slow.played(piece: last, share: 1); let kept = slow.pieceLevel(figure: name), place = number
    slow.flush()
    expect("read again after a new start", course(at: place).pieceLevel(figure: name) == kept && kept > 1)
    // Focus on one group: only what belongs to it.
    day += 1
    let other = slow.parts.first { part in part != Area.dynamics && part != Area.keys && slow.patterns[part]?.contains(last) != true }!
    var settings = Settings.byGroups; settings.technique.pieces = false
    let switched = course(settings), none = turns(switched, 6, clean: 0.7)
    expect("none when it is switched off", none.count == 6 && !none.contains { $0.isPiece })
    // One key that goes is enough, and the piece stands in it where there is one.
    (Speeds.shared, day) = (Speeds(isKept: false), day + 1); Speeds.shared.today = { day }
    push.keys = 1; defer { push.keys = 0 }
    let few = Settings.byGroups
    let single = course(few), one = turns(single, 6, clean: 0.6), played = one.first { $0.isPiece }.map(\.name)
    expect("after an exercise in one key", played.map { single.fast($0).count == 1 } ?? false, "\(one.map(\.name))")
    if let played, let key = single.fast(played).first {
        let there = Figures.book.all(Figures.name(played)!).contains { $0.key == key }, keys = (0..<20).compactMap { _ in Figures.row(played, 3, in: [key])?.key }
        expect("in \(key.name), where there is such a piece", !there || keys.allSatisfy { $0 == key })
    }
    day += 1
    let focused = course(); focused.focus(on: other)
    let own = turns(focused, 2, clean: 0.7)
    expect("in one group only its own pieces: \(other)", !own.isEmpty && own.allSatisfy { focused.patterns[other]!.contains($0.name) })
    // On 25 keys only patterns with a piece that lies there come; the others wait for the piano.
    (Speeds.shared, day) = (Speeds(isKept: false), day + 1); Speeds.shared.today = { day }
    var small = Settings.byGroups
    (small.keyCount, small.mostKeys) = (25, 88)
    var isKnown = Lying.technique.knows(slow.path, on: small.room)   // found beside everything else when the page opens
    Lying.technique.measure(slow.path, on: small.room) { isKnown = true }
    wait(120) { isKnown }
    expect("what lies on 25 keys is known", isKnown)
    let tiny = course(small), some = turns(tiny, 12, clean: 0.6).filter(\.isPiece).map(\.name)
    expect("on 25 keys each pattern that comes has a piece there", !some.isEmpty && some.allSatisfy { group in (0..<5).allSatisfy { _ in Figures.row(group, 3, on: small.room).map { library.reach($0.extract).fits(small.room, sharps: $0.key.sharps) } == true } }, "\(some)")
    while tiny.takePiece() != nil {}
    let waiting = tiny.owed
    tiny.adopt(.byGroups)
    expect("\(waiting.count) without one wait, and come at the piano", waiting.allSatisfy { !Figures.isThere($0, on: small.room) } && waiting.allSatisfy { $0 == tiny.takePiece() } && tiny.owed.isEmpty, "\(waiting)")
    // What an older version saved.
    number += 1
    let before = root.appending(path: "figures-\(place)/technique.json"), old = root.appending(path: "figures-\(number)/technique.json")
    try? FileManager.default.createDirectory(at: old.deletingLastPathComponent(), withIntermediateDirectories: true)
    var all = (try? Data(contentsOf: before)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
    let fields = all.count
    for key in ["pieces", "piecesPlayed", "owed"] { all[key] = nil }
    try? JSONSerialization.data(withJSONObject: all).write(to: old)
    let older = course(at: number)
    expect("what was saved without pieces is read: level 1, none to come, the exercises as they were", fields > all.count && !all.isEmpty && older.pieceLevel(figure: name) == 1 && older.owed.isEmpty && slow.path.allSatisfy { older[$0].stage == slow[$0].stage && older[$0].steps == slow[$0].steps })
    let read = try? JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(Settings()))
    expect("the settings are read again", read?.technique.pieces == true && read?.technique.inPieces == false && read?.technique.piecesFrom == 40)
    print(bad == 0 ? "All well." : "\(bad) BAD"); exit(bad == 0 ? 0 : 1)
}
MainActor.assumeIsolated { go() }
