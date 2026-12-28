// Counts answers over several days in a folder of its own, and reads them back as a new start of the app does.
//   swiftc -swift-version 5 -o check-statistics check-statistics.swift(as main.swift) ../PianoTraining/{Rhythm,RhythmWriter,Course,SkillMap,Placement,Pieces,Repertoire,Books,SheetEdit,SheetRepair,Sheet,SheetSigns,SheetNotation,TechniqueNotation,Engraver,Passage,Swing,Expression,Library,Fit,Statistics,NoteLog,Music,Evenness,Push,Kept,Day,Shade,Bank,ChordTypes,ChordOrder,Technique,Leaps,FirstSteps,TechniqueForms,Harmony,OwnChords,Accompaniment,Voicing,Quiz,Theory,TheoryOrder,KeyOrder,Examples,SongExamples,SignExamples,PieceExamples,Harmonising,Solo,SoloSong,Ideas,SameTune,Song,Lead,Transposing,Scale,Sparing,OwnVerdict,Notices,RhythmPieces,Areas,EarRows,Shift,Together,Recall,Practice,Ticks,WorkTime,Returning,Performing,Finding,Figures,OwnPlaying,Slips,Styles,Others,Climbing,FigureOrder,Finds,Stumbles,Fingers,Fingering,FingerOrder,Wall,RhythmOrder,SongOrder,FingerPassages}.swift; check-statistics EMPTY_FOLDER
import Foundation
import os

let log = Logger(OSLog.disabled)
var bad = 0
func expect(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", name); if !ok { bad += 1 } }
@MainActor func go() {
    let folder = URL(fileURLWithPath: CommandLine.arguments[1]).appending(path: "statistics")
    func day(_ number: Int, _ hour: Int = 12) -> Date { Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: number, hour: hour))! }
    let placed = Category.allCases.flatMap(\.subjects)
    expect("each training stands in one category", placed.count == Subject.allCases.count && Set(placed) == Set(Subject.allCases))
    expect("those of a list by category, and only the categories that have one", Category.of([.solo, .rhythm, .technique]) == [.technique, .music] && Category.technique.among([.solo, .rhythm, .technique]) == [.technique, .rhythm])
    var s = Statistics(folder)
    expect("nothing at first", s.history(.notes).isEmpty && s.allTime(.keys).isEmpty)
    s.begin(.notes, now: day(24))
    expect("no file without an answer", { s.flush(); return !FileManager.default.fileExists(atPath: folder.path) }())
    s.add(.notes, [("60", true), ("61", false)]); s.add(.notes, [("61", true)]); s.add(.notes, [("73", false)])
    expect("session", s.session(.notes) == ["60": Tally(points: 1, count: 1), "61": Tally(points: 1, count: 2), "73": Tally(points: 0, count: 1)])
    let ranked = Subject.notes.ranked(s.session(.notes))
    expect("octaves together, most errors first", ranked.map(\.name) == ["C♯", "C"] && ranked[0].tally == Tally(points: 1, count: 3))
    s.begin(.notes, now: day(24)); s.add(.notes, [("61", false)])
    expect("a new session counts anew, the day goes on", s.session(.notes).count == 1 && s.allTime(.notes)["61"] == Tally(points: 1, count: 3))
    s.begin(.chords, now: day(24)); s.add(.chords, [("9:m7", false)]); s.add(.chords, [("0:", true)])
    expect("chords beside notes", s.allTime(.notes)["61"]?.count == 3 && Subject.chords.ranked(s.allTime(.chords)).map(\.name) == ["Am7", "C"])
    // Sight reading gives its whole session again and again.
    s.begin(.keys, now: day(24, 23))
    s.set(.keys, ["22": Tally(points: 3.5, count: 5)]); s.set(.keys, ["22": Tally(points: 3.5, count: 5)]); s.set(.keys, ["22": Tally(points: 7.5, count: 10), "7": Tally(points: 1, count: 1)])
    expect("a session given again is counted once", s.allTime(.keys) == ["22": Tally(points: 7.5, count: 10), "7": Tally(points: 1, count: 1)])
    s.begin(.keys, now: day(25, 1)); s.set(.keys, ["22": Tally(points: 0, count: 2)])
    s.begin(.notes, now: day(25)); s.add(.notes, [("61", true)])
    s.flush(); let before = [Subject.notes, .chords, .keys].map { s.allTime($0) }
    s = Statistics(folder)
    expect("the same after a restart", [Subject.notes, .chords, .keys].map { s.allTime($0) } == before && s.session(.notes).isEmpty)
    expect("two days", s.history(.keys).map(\.day) == [day(24, 0), day(25, 0)] && s.history(.keys)[1].tallies == ["22": Tally(points: 0, count: 2)] && s.history(.chords).count == 1)
    s.begin(.notes, now: day(25)); s.add(.notes, [("61", true)])
    expect("goes on after a restart", s.history(.notes)[1].tallies["61"] == Tally(points: 2, count: 2) && s.history(.keys).count == 2)
    expect("names", Subject.keys.name("22") != nil && Subject.chords.name("6:") == "G♭" && Subject.chords.name("x") == nil && Subject.chords.name("3:zz") == nil && Subject.chords.name("0:|4") == "C/E" && Subject.chords.name("0:m7|x") == nil)
    for type in ChordType.allCases { for root in 0..<12 where Subject.chords.name("\(root):\(type.rawValue)") != Chord(root: root, type: type).symbol { expect("name \(root) \(type)", false) } }
    s.flush()
    try! Data("broken".utf8).write(to: folder.appending(path: "2026-12-23.json"))
    expect("a broken day does not take the others along", Statistics(folder).history(.notes).count == 2)

    // The time spent. Signs of practice so many seconds after noon.
    let other = URL(fileURLWithPath: CommandLine.arguments[1]).appending(path: "times"), base = day(24)
    var p = Statistics(other.appending(path: "statistics"))
    func at(_ seconds: Double) -> Date { base.addingTimeInterval(seconds) }
    func spent(_ subject: Subject, _ number: Int = 24) -> Double { p.seconds(subject, on: day(number)) }
    p.rest(now: at(0))
    expect("no time without practice", p.times.isEmpty && p.practised.isEmpty && p.streak(now: base) == (0, 0))
    for second in stride(from: 0.0, through: 60, by: 4) { p.practise(.notes, now: at(second)) }
    p.rest(now: at(65))
    expect("from the first sign to the last: 65 s", abs(spent(.notes) - 65) < 0.001)
    p.practise(.notes, now: at(100)); p.practise(.notes, now: at(130)); p.practise(.notes, now: at(160.5)); p.practise(.notes, now: at(170.5)); p.rest(now: at(900))
    expect("a pause up to 30 s counts, a longer one does not", abs(spent(.notes) - 65 - 40) < 0.001)
    p.practise(.chords, now: at(1000)); p.practise(.keys, now: at(1010)); p.practise(.keys, now: at(1020)); p.rest(now: at(1021)); p.rest(now: at(1025))
    expect("each training for itself, left once", spent(.chords) == 0 && abs(spent(.keys) - 11) < 0.001)
    p.practise(.keys, now: at(14 * 3600)); p.practise(.keys, now: at(14 * 3600 + 10)); p.rest(now: at(14 * 3600 + 10))
    expect("what is played before four at night belongs to the day before", abs(spent(.keys) - 21) < 0.001 && spent(.keys, 25) == 0)
    p.practise(.keys, now: at(16 * 3600 - 5)); p.practise(.keys, now: at(16 * 3600 + 5)); p.rest(now: at(16 * 3600 + 6))
    expect("who plays on past four is still in the same day", spent(.keys, 25) == 0 && abs(spent(.keys) - 32) < 0.001)
    p.practise(.keys, now: at(17 * 3600)); p.practise(.keys, now: at(17 * 3600 + 10)); p.rest(now: at(17 * 3600 + 11))
    expect("later it is the next one", abs(spent(.keys, 25) - 11) < 0.001 && abs(spent(.keys) - 32) < 0.001)
    p.flush()
    let kept = p.times; p = Statistics(other.appending(path: "statistics"))
    expect("the same after a restart", p.times == kept && kept.count == 2)
    p.idle = 5; p.practise(.chords, now: at(2000)); p.practise(.chords, now: at(2006)); p.practise(.chords, now: at(2010)); p.rest(now: at(2010))
    expect("own limit of 5 s", abs(spent(.chords) - 4) < 0.001)
    expect("10 minutes are the first target of the first three, and none of the later ones", Subject.allCases.allSatisfy { p.target($0) == ([.notes, .chords, .keys].contains($0) ? 600 : nil) } && !p.isReached(.notes, on: day(24)))
    p.targets["notes"] = 1; p.targets["keys"] = 0
    expect("own target, or none", p.isReached(.notes, on: day(24)) && !p.isReached(.notes, on: day(25)) && p.target(.keys) == nil && !p.isReached(.keys, on: day(24)) && p.target(.chords) == 600)
    expect("two days in a row, also when today has none yet", p.streak(now: day(25)) == (2, 2) && p.streak(now: day(26)) == (2, 2) && p.streak(now: day(27)) == (0, 2))
    let week = Statistics.last(7, now: day(30, 23))
    // On past four in the morning: the same day, until nothing was played for half an hour.
    let late = Calendar.current.date(bySettingHour: 3, minute: 50, second: 0, of: day(28))!
    func name(_ minutes: Double) -> String { Statistics.name(.practice(at: late + 60 * minutes)) }
    Date.practised(at: late)
    let alone = name(20)
    Date.practised(at: late + 60 * 20)
    expect("past four: \([alone, name(45), name(51)])", [alone, name(45), name(51)] == ["2026-12-27", "2026-12-27", "2026-12-28"])
    Date.practised(at: late + 60 * 60)
    expect("begun after four, or before midnight", name(61) == "2026-12-28" && Statistics.name(.practice(at: day(26, 23))) == "2026-12-26")
    expect("seven days, today at the end", week.map(Statistics.name) == (24...30).map { "2026-12-\($0)" })
    let spring = Statistics.last(400, now: day(30, 1))
    expect("each day once, also where the clocks change", Set(spring.map(Statistics.name)).count == 400 && spring.allSatisfy { Statistics.date(Statistics.name($0)) == $0 })
    for key in ["idle", "targets"] { UserDefaults.standard.removeObject(forKey: key) }
}
MainActor.assumeIsolated { go() }
print(bad == 0 ? "all checks passed" : "\(bad) bad")
