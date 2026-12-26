// Playing by ear: every item in every key can be asked, what sounds is what is asked, and the answers are judged as a player means them.
//   swiftc -swift-version 5 -o check-listening check-listening.swift(as main.swift) ../PianoTraining/{Listening,Rhythm,RhythmWriter,Course,SkillMap,Placement,Pieces,SheetEdit,SheetRepair,Sheet,SheetNotation,TechniqueForms,TechniqueNotation,Engraver,Passage,Expression,Library,Statistics,NoteLog,Music,Bank,ChordTypes,ChordOrder,Technique,Harmony,Voicing,Lead}.swift; check-listening FOLDER_FOR_FILES
import Foundation
import os

let log = Logger(OSLog.disabled)
var bad = 0
func expect(_ name: String, _ ok: Bool, _ more: @autoclosure () -> String = "") { print(ok ? "ok  " : "BAD ", name, ok ? "" : more()); if !ok { bad += 1 } }

/// Plays the answer, moved by so many half steps; `rolled`: a chord note by note, and the next one while the last one is held. Says what came of each key.
func play(_ heard: Heard, by shift: Int = 0, exact: Bool = false, change: (inout [[Int]]) -> Void = { _ in }) -> [Attempt.Verdict] {
    var attempt = Attempt(heard, exact: exact), out: [Attempt.Verdict] = [], keys = heard.answer.map { $0.map { $0.key + shift } }
    change(&keys)
    for moment in keys {
        for key in moment {
            var verdict = attempt.key(key, true)
            if verdict == .complete, key == moment.last { verdict = attempt.advance() }
            out.append(verdict)
            if verdict == .wrong || verdict == .right { return out }
        }
        for key in moment { let verdict = attempt.key(key, false); if verdict == .wrong { return out + [verdict] } }
    }
    return out
}

@MainActor func go() {
    let settings = Listening(), items = Listening.items
    print("     \(items.count) items: " + Listening.Kind.allCases.map { kind in "\(kind.title) \(items.filter { Listening.kind($0) == kind }.count)" }.joined(separator: ", "))
    print("     first: " + items.prefix(40).map { Listening.name($0)! }.joined(separator: "; "))
    expect("each item has a name of its own", Set(items.compactMap(Listening.name)).count == items.count, "\(Dictionary(grouping: items) { Listening.name($0) ?? "-" }.filter { $0.value.count > 1 })")
    var none: [String] = [], few: [String] = [], unlike: [String] = [], wrong: [String] = [], odd: [String] = [], signs: [String] = [], longest = (0.0, ""), asked = 0
    for item in items {
        let keys = settings.keys(for: item, all: true), kind = Listening.kind(item)!
        if keys.count < 15 { few.append(item) }
        for key in keys {
            for turn in 0..<(kind == .melody ? 40 : kind == .degree ? 4 : 1) {
                guard let heard = Heard(item, in: key, tempo: 90, given: true, phrase: turn * 7) else { none.append("\(item) in \(key.name)"); continue }
                asked += 1
                if heard.end > longest.0 { longest = (heard.end, "\(item)") }
                // What sounds last, or in all, is the answer.
                let sounding = Set(heard.sounds.map(\.key))
                if !heard.notes.allSatisfy(sounding.contains) { unlike.append("\(item) in \(key.name)") }
                if heard.answer.joined().contains(where: { abs($0.alter) > 2 }) { signs.append("\(item) in \(key.name)") }
                if play(heard, exact: true).last != .right { wrong.append("\(item) in \(key.name): \(play(heard, exact: true))") }
                // An octave higher it is right, unless the octave counts; a half step higher it is not.
                let isHigh = heard.notes.max()! + 12 <= 108
                if isHigh, play(heard, by: 12).last != .right || play(heard, by: 12, exact: true).last != .wrong || play(heard, by: 1).last != .wrong { wrong.append("\(item) in \(key.name), moved") }
                // The last note a half step higher.
                let last = play(heard) { $0[$0.count - 1][$0[$0.count - 1].count - 1] += 1 }
                if last.last != .wrong, !(kind == .chord || kind == .progression || heard.turned) || last.last == .right { odd.append("\(item) in \(key.name): \(last)") }
            }
        }
    }
    print("     \(asked) questions, the longest \(longest.0.formatted(.number.precision(.fractionLength(1)))) s: \(longest.1)")
    expect("every item in 15 keys", few.isEmpty, "\(few.prefix(9))")
    expect("every item can be asked in every key", none.isEmpty, "\(none.count), as \(none.prefix(9))")
    expect("the answer is among what sounds", unlike.isEmpty, "\(unlike.prefix(5))")
    expect("no note has three signs", signs.isEmpty, "\(signs.count), as \(signs.prefix(9))")
    expect("the right keys are right, also an octave higher, and a half step higher wrong", wrong.isEmpty, "\(wrong.count), as \(wrong.prefix(5))")
    expect("a wrong last note is wrong", odd.isEmpty, "\(odd.count), as \(odd.prefix(5))")

    let c = MusicKey(rawValue: 7), triad = Heard("chord:m7:1", in: c, tempo: 90, given: true)!
    expect("Cm7/E♭", triad.says == "Cm7/E♭" && triad.answer[0].map(\.key) == [51, 55, 58, 60], "\(triad.says) \(triad.answer)")
    var attempt = Attempt(triad, exact: false)
    _ = [60, 63, 67].map { attempt.key($0, true) }
    expect("another lowest note is said", attempt.key(70, true) == .turned)
    expect("the right one below it makes it right", attempt.key(51, true) == .complete)
    attempt = Attempt(triad, exact: false)
    _ = [51, 55, 58].map { attempt.key($0, true) }
    expect("let go before it is complete", [51, 55, 58].map { attempt.key($0, false) } == [.open, .open, .wrong])
    attempt = Attempt(triad, exact: false)
    expect("single notes are a search", [(51, true), (51, false), (55, true), (55, false)].map { attempt.key($0.0, $0.1) } == [.open, .open, .open, .open])
    // C, F with the common note held, over both hands.
    let four = Heard("progression:I-IV-V-I", in: c, tempo: 90, given: true) ?? Heard("progression:I-IV-I-V", in: c, tempo: 90, given: true)!
    attempt = Attempt(four, exact: false)
    _ = [48, 60, 64].map { attempt.key($0, true) }
    expect("a chord with its bass", attempt.key(67, true) == .complete && attempt.advance() == .moment)
    _ = [48, 64, 67].map { attempt.key($0, false) }
    expect("the next one with a note held", attempt.key(65, true) == .open && attempt.key(69, true) == .complete)

    print("     phrases by level, major and minor: " + (1...Phrase.levels).map { "\(Phrase.all($0, minor: false).count)+\(Phrase.all($0, minor: true).count)" }.joined(separator: " "))
    for level in [1, 4, 8, 12] {
        let own = Phrase.all(level, minor: false), sizes = own.map(\.notes.count)
        print("     level \(level): \(sizes.min()!) to \(sizes.max()!) notes, as \(own[own.count / 2].title) \(own[own.count / 2].notes.map(\.semitones))")
    }
    // The key is the tune's: a phrase of its beginning in C and in E♭ is the same three half steps higher.
    let one = Heard("melody:5", in: c, tempo: 90, given: true, phrase: 3)!, other = Heard("melody:5", in: MusicKey(rawValue: 4), tempo: 90, given: true, phrase: 3)!
    expect("a melody moves with the key", Set(zip(one.notes, other.notes).map { ($1 - $0 + 120) % 12 }) == [3] && Set(zip(one.notes, other.notes).map { $1 - $0 }).count == 1)

    var deck = KeyDeck()
    let all = settings.keys(for: "chord::0", all: true), drawn = (0..<45).map { _ in deck.next("chord", from: all) }
    expect("each key once before one comes again", (0..<3).allSatisfy { Set(drawn[15 * $0..<15 * $0 + 15]).count == 15 } && zip(drawn, drawn.dropFirst()).allSatisfy { $0 != $1 })

    // The automatic mode, with players of different ears: what each gets right of a kind.
    for (name, ear) in [("a beginner", 0.0), ("someone in the middle", 5.0), ("a good ear", 8.0)] {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1]).appending(path: name)
        try? FileManager.default.removeItem(at: folder)
        var day = 1, own = Settings()
        own.byEar.showNew = true
        let course = Course(.byEar, own, folder)
        course.today = { day }
        let place = Dictionary(uniqueKeysWithValues: course.path.enumerated().map { ($1, Double($0) / 20) })
        var skill = ear, right = 0, count = 0, kinds: Set<Listening.Kind> = [], shares: [Double] = []
        course.begin()
        if !course.isPlacing { course.startCheckUp() }
        var questions = 0
        while course.isPlacing, questions < 200 {
            let item = course.next()
            course.answer(heard: item, right: Double.random(in: 0..<1) < 1 / (1 + exp(1.5 * (place[item]! - skill))), seconds: 3)
            questions += 1
        }
        print("     \(name): check-up of \(questions) questions, \(course.items(.known).count) known, \(course.learning.count) learning, next \(course.upcoming.map(course.name) ?? "-")")
        course.steer(0.8...0.9)
        for _ in 0..<42 {
            var here = 0
            for _ in 0..<60 {
                let item = course.next()
                kinds.insert(Listening.kind(item)!)
                if course.isNew(item) { course.shown(item); continue }
                let good = Double.random(in: 0..<1) < 0.97 / (1 + exp(1.5 * (place[item]! - skill - 0.25 * Double(course[item].steps) - 1.2)))
                course.answer(heard: item, right: good, seconds: 3)
                (count, right, here) = (count + 1, right + (good ? 1 : 0), here + (good ? 1 : 0))
                skill += good ? 0.002 : 0.004
            }
            shares.append(Double(here) / 60)
            day += 1
        }
        let share = Double(right) / Double(count)
        print("     \(name): after 6 weeks \(course.items(.known).count) of \(course.path.count) known, \((100 * share).rounded()) % right, kinds \(kinds.count)")
        expect("\(name): between 75 and 95 % right", (0.75...0.95).contains(share), "\(share)")
        expect("\(name): several kinds", kinds.count >= 3)
    }
}
MainActor.assumeIsolated { go() }
print(bad == 0 ? "all checks passed" : "\(bad) BAD")
exit(bad == 0 ? 0 : 1)
