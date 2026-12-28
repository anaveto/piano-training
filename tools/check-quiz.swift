// Playing by ear and Theory: every item in every key can be asked, what sounds is what is asked, and the answers are judged as a player means them.
//   swiftc -swift-version 5 -o check-quiz check-quiz.swift(as main.swift) ../PianoTraining/{Quiz,Theory,TheoryOrder,KeyOrder,Examples,Harmonising,Solo,Rhythm,RhythmWriter,Course,SkillMap,Placement,Pieces,Repertoire,Books,ContentsPage,Taste,LevelGuess,OwnLevels,PieceLookup,SheetEdit,SheetRepair,Sheet,SheetSigns,Signs,SheetPlayed,SheetNotation,TechniqueForms,TechniqueNotation,Engraver,Passage,Swing,Expression,Library,Fit,Statistics,Notices,NoteLog,OwnVerdict,Music,Evenness,Push,Kept,Day,Shade,Bank,ChordTypes,ChordOrder,Technique,Harmony,OwnChords,Accompaniment,Voicing,Lead,Transposing,Leaps,FirstSteps,Explained,Guide,RhythmPieces,RhythmOrder,Areas,Practice,Ticks,Scale,Together,WorkTime,Returning,SongExamples,SignExamples,SoloSong,Ideas,SameTune,Song,EarRows,Learning,SongOrder,Sparing,Recall,Shift,PieceExamples,Performing,Finding,Slips,OwnPlaying,Figures,Styles,Others,Climbing,FigureOrder,Finds,Stumbles,Fingers,Fingering,FingerOrder,Wall,FingerPassages}.swift; check-quiz FOLDER_FOR_FILES [LIST: print the explanations]
import Foundation
import os
import SwiftUI

/// In the app from Palette.swift.
extension Color { static let paper = Color.white }
extension ShapeStyle where Self == Color { static var reading: Color { .gray } }

let log = Logger(OSLog.disabled)
var bad = 0
func expect(_ name: String, _ ok: Bool, _ more: @autoclosure () -> String = "") { print(ok ? "ok  " : "BAD ", name, ok ? "" : more()); if !ok { bad += 1 } }

/// Plays the answer, moved by so many half steps; `rolled`: a chord note by note, and the next one while the last one is held. Says what came of each key.
func play(_ heard: Question, by shift: Int = 0, exact: Bool = false, change: (inout [[Int]]) -> Void = { _ in }) -> [Attempt.Verdict] {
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

/// A mistake at a place, and at once the right answer: from its beginning, or of a chord with the keys that are down. A wrong key on the way is searched on from. Nothing where
/// the mistake is none.
func corrected(_ heard: Question, at place: Int, holds: Bool) -> Bool? {
    var attempt = Attempt(heard, exact: false), down: Set<Int> = [], isWrong = false
    let moments = heard.answer.map { $0.map(\.key) }
    func key(_ key: Int, _ isDown: Bool) -> Attempt.Verdict {
        if isDown { down.insert(key) } else { down.remove(key) }
        let verdict = attempt.key(key, isDown)
        if verdict == .wrong, isWrong { attempt = attempt.again(down) }
        return verdict
    }
    func play(_ keys: [Int]) -> Attempt.Verdict {
        var last = Attempt.Verdict.open
        for one in keys { last = key(one, true) }
        if last == .complete { last = attempt.advance() }
        for one in keys where last != .right { _ = key(one, false) }
        return last
    }
    for moment in moments.prefix(place) { _ = play(moment) }
    let right = moments[place], wrong = right.last! + 1
    let first = (right.dropLast() + [wrong]).map { key($0, true) }
    guard first.contains(.wrong) else { return nil }
    (isWrong, attempt) = (true, attempt.again(down))
    if holds, place == 0, right.count > 1 {
        _ = key(wrong, false)
        var last = key(right.last!, true)
        if last == .complete { last = attempt.advance() }
        if last == .right { return true }
        right.forEach { _ = key($0, false) }
        return moments.dropFirst().map(play).last == .right
    }
    // The key of a line stays until the next one is down.
    if holds { _ = key(moments[0][0], true); _ = attempt; down.remove(wrong); _ = attempt.key(wrong, false); return moments.count == 1 ? attempt.done == 1 : moments.dropFirst().map(play).last == .right }
    (right.dropLast() + [wrong]).forEach { _ = key($0, false) }
    return moments.map(play).last == .right
}

@MainActor func go() {
    let settings = Quiz(), items = Quiz.items
    print("     \(items.count) items: " + Quiz.Kind.allCases.map { kind in "\(kind.title) \(items.filter { Quiz.kind($0) == kind }.count)" }.joined(separator: ", "))
    print("     first: " + items.prefix(40).map { Quiz.name($0)! }.joined(separator: "; "))
    expect("each item has a name of its own", Set(items.compactMap(Quiz.name)).count == items.count, "\(Dictionary(grouping: items) { Quiz.name($0) ?? "-" }.filter { $0.value.count > 1 })")
    var none: [String] = [], few: [String] = [], unlike: [String] = [], wrong: [String] = [], odd: [String] = [], signs: [String] = [], longest = (0.0, ""), asked = 0
    for item in items {
        let keys = settings.keys(for: item, all: true), kind = Quiz.kind(item)!
        if keys.count < 15 { few.append(item) }
        for key in keys {
            for turn in 0..<(kind == .melody ? 40 : kind == .degree || kind == .side || kind == .voices ? 4 : 1) {
                guard let heard = Question(item, in: key, tempo: 90, given: true, phrase: turn * 7) else { none.append("\(item) in \(key.name)"); continue }
                asked += 1
                if heard.end > longest.0 { longest = (heard.end, "\(item)") }
                // What sounds last, or in all, is the answer.
                let sounding = Set(heard.sounds.map(\.key))
                if !heard.notes.allSatisfy(sounding.contains) { unlike.append("\(item) in \(key.name)") }
                if heard.answer.joined().contains(where: { abs($0.alter) > 2 }) { signs.append("\(item) in \(key.name)") }
                if play(heard, exact: true).last != .right { wrong.append("\(item) in \(key.name): \(play(heard, exact: true))") }
                if let side = heard.side {
                    // Every key on that side of the first note is right, and none on the others.
                    let first = heard.given[0][0].key, judged = (-14...14).map { play(heard, by: first + $0 - heard.notes[0]).last == .right }
                    if judged != (-14...14).map({ $0.signum() == side }) || (heard.notes[0] - first).signum() != side { wrong.append("\(item) in \(key.name): side \(side)") }
                    continue
                }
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

    // After a mistake.
    var stuck: [String] = [], tried = 0
    for item in items + Quiz.theory where !item.hasPrefix("tune") && !item.hasPrefix("side") {
        let keys = settings.keys(for: item, all: true), key = keys[tried % keys.count]
        guard let own = Quiz.kind(item)!.isTheory ? Question.theory(item, in: key, tempo: 90) : Question(item, in: key, tempo: 90, given: true, phrase: 7) else { continue }
        for place in own.answer.indices { for holds in [false, true] where !holds || place == 0 {
            guard let isRight = corrected(own, at: place, holds: holds) else { continue }
            tried += 1; if !isRight { stuck.append("\(item) in \(key.name), \(place)\(holds ? ", keys down" : "")") }
        } }
    }
    expect("after a mistake at any place the right answer counts at once, \(tried) tried", tried > 500 && stuck.isEmpty, "\(stuck.count), as \(stuck.prefix(9))")

    // The keys of a kind: major and minor take turns, and none comes twice before all had theirs.
    var twice = 0
    for _ in 0..<200 {
        var deck = KeyDeck(), met: [Bool: [MusicKey]] = [:]
        for _ in 0..<90 { let isMinor = Bool.random(); met[isMinor, default: []].append(deck.next("scale", from: (isMinor ? MusicKey.minor : MusicKey.major).sorted { $0.rawValue < $1.rawValue })) }
        for own in met.values { for first in stride(from: 0, to: own.count - 14, by: 15) where Set(own[first..<first + 15]).count < 15 { twice += 1 } }
    }
    expect("no key twice before all had their turn, major and minor in turns", twice == 0, "\(twice)")

    // Two voices: no fifths or octaves in a row, the lower one below, and at the end the tonic with its third.
    var bare: [String] = [], samples: [String] = []
    for level in 1...Duet.levels {
        for number in 0..<400 {
            let own = Duet(level, minor: number % 2 == 1), whole = own.moments.reduce(into: [(Int, Int)]()) { all, next in all.append((next[0] ?? all.last!.0, next[1] ?? all.last!.1)) }
            let strict = own.moments.filter { $0[0] != nil && $0[1] != nil }.map { $0[1]! - $0[0]! }
            if own.moments.isEmpty || whole.contains(where: { $0.0 >= $0.1 }) || zip(strict, strict.dropFirst()).contains(where: { $0 == $1 && [4, 7, 11].contains($0) }) || (whole.last!.0 + 7) % 7 != 0 { bare.append("level \(level): \(whole)") }
            if level > 4, own.moments.count == strict.count { bare.append("level \(level): no voice by itself") }
            if number == 0 { samples.append("\(level): " + own.moments.map { "\($0[0].map(String.init) ?? "-")/\($0[1].map(String.init) ?? "-")" }.joined(separator: " ")) }
        }
    }
    print("     two voices, " + samples.joined(separator: "; "))
    expect("two voices keep their rules", bare.isEmpty, "\(bare.count), as \(bare.prefix(3))")

    // Theory.
    expect("a title and a description of each kind", Set(Quiz.Kind.allCases.map { $0.title + $0.details }).count == Quiz.Kind.allCases.count, "\(Quiz.Kind.allCases.map(\.title))")
    let theory = Quiz(.theory), questions = Quiz.theory
    expect("theory: each kind belongs to one of the three parts, and each part has some", Quiz.Kind.theory.allSatisfy { $0.part != nil } && Set(Quiz.Kind.theory.compactMap(\.part)).count == 3 && !Quiz.Kind.all(in: .notes).contains { $0.part != nil })
    print("     \(questions.count) questions of theory: " + Quiz.Kind.theory.map { kind in "\(kind.title) \(questions.filter { Quiz.kind($0) == kind }.count)" }.joined(separator: ", "))
    print("     first: " + questions.prefix(40).map { Quiz.name($0) ?? "-" }.joined(separator: "; "))
    expect("each has a name of its own", Set(questions.compactMap(Quiz.name)).count == questions.count, "\(Dictionary(grouping: questions) { Quiz.name($0) ?? "-" }.filter { $0.value.count > 1 }) \(questions.filter { Quiz.name($0) == nil })")
    (none, wrong, odd) = ([], [], [])
    for item in questions where !item.hasPrefix("tune") {
        for key in theory.keys(for: item, all: true) {
            for _ in 0..<(item.hasPrefix("figures") ? 12 : 1) {
                guard let own = Question.theory(item, in: key, tempo: 90) else { none.append("\(item) in \(key.name)"); continue }
                if own.asks == nil || play(own, exact: true).last != .right || play(own, by: 1).last != .wrong { wrong.append("\(item) in \(key.name): \(own.asks ?? "-")") }
                // The last note a half step higher, unless that one may be there.
                let last = play(own) { $0[$0.count - 1][$0[$0.count - 1].count - 1] += 1 }
                // V in minor may go to ♭VI, which is the tonic chord with its fifth a half step higher.
                let changed = Set(own.answer.last!.dropLast().map { $0.key % 12 } + [(own.answer.last!.last!.key + 1) % 12]), isOther = own.kind == .leads && own.others.values.joined().contains { Set($0.map { $0.key % 12 }) == changed }
                if last.last == .right || last.last == .complete, !isOther { odd.append("\(own.asks ?? ""): \(last)") }
            }
        }
    }
    expect("every question in each of its keys", none.isEmpty, "\(none.count), as \(none.prefix(12))")
    expect("the right keys are right, a half step higher wrong", wrong.isEmpty, "\(wrong.count), as \(wrong.prefix(5))")
    expect("a wrong last note is wrong", odd.isEmpty, "\(odd.count), as \(odd.prefix(5))")
    func says(_ item: String, _ key: Int) -> String { Question.theory(item, in: MusicKey(rawValue: key), tempo: 90).map { "\($0.asks ?? ""): \($0.says)" } ?? "none" }
    for (item, key, text) in [("signature:tonic4", 4, "Play the tonic of the major key: E♭ major"), ("signature:signs26", 26, "Play the sharps or flats of C♯ minor in their order, then C♯: F♯ C♯ G♯ D♯"), 
                              ("place:major8", 4, "Play ♭6 in E♭ major: C♭"), ("numeral:major:V7/ii", 3, "Play V7/ii in A♭ major: F7"), ("numeral:major:Ger+6", 7, "Play Ger+6 in C major: A♭ C E♭ F♯"), ("numeral:minor:vii°7", 22, "Play vii°7 in A minor: G♯dim7"),
                              ("numeral:major:vii°7/V", 7, "Play vii°7/V in C major: F♯dim7"), ("scale:dorian", 22, "Play D Dorian scale, up to the octave: D E F G A B C D"), ("scale:altered", 18, "Play G altered scale, up to the octave: G A♭ B♭ C♭ D♭ E♭ F G"),
                              ("cadence:minor:perfect", 22, "Play a perfect cadence in A minor: E – Am"), ("cadence:major:two", 5, "Play ii7–V7–Imaj7 in B♭ major: Cm7 – F7 – B♭maj7"), ("tones:tritone", 8, "Play the tritone substitute of G7: D♭7"),
                              ("far:treble:19", 3, "Play the note, treble clef: C7"), ("far:bass:-11", 11, "Play the note, bass clef: C♯1"), ("clef:alto:4", 7, "Play the note, alto clef: C4"), ("clef:tenor:6", 5, "Play the note, tenor clef: C4"),
                              ("clef:soprano:0", 7, "Play the note, soprano clef: C4"), ("clef:alto:3", 4, "Play the note, alto clef: B♭3"), ("tones:relative:major", 22, "Play the tonic chord of the relative major of A minor: C major"), ("tones:m7♭5", 24, "Play the third and the seventh of Bm7♭5: D A")] {
        expect(text, says(item, key) == text, says(item, key))
    }
    // The keys that occur most come first, major and minor in one order, each on a place of its own, from 0 to 7: so up to three signs open 13 keys, up to seven all of them.
    let ranked = (Array(MusicKey.major) + Array(MusicKey.minor)).sorted { $0.place < $1.place }, open = (0...7).map { signs in ranked.filter { $0.place <= Double(signs) }.count }
    expect("the keys by their use: \(ranked.map(\.name).joined(separator: " ")); up to 0 to 7 signs: \(open)",
           ranked.map(\.place) == (0..<30).map { Double($0) * 7 / 29 } && zip(ranked, ranked.dropFirst()).allSatisfy { MusicKey.uses[$0.rawValue] >= MusicKey.uses[$1.rawValue] }
               && ranked.prefix(12).map(\.rawValue) == [7, 22, 8, 6, 9, 4, 5, 21, 23, 20, 19, 10] && open == [1, 5, 9, 13, 17, 21, 25, 30], "")
    // Both notes of an interval are in the key that is named, and it is as wide as its name says.
    var outside: [String] = [], intervals = 0
    for item in Quiz.theory where Quiz.kind(item) == .above { for key in theory.keys(for: item, all: true) { for _ in 0..<8 {
        guard let own = Question.theory(item, in: key, tempo: 90), let first = own.given.first?.first, let second = own.answer.first?.first, let size = Quiz.distance(Quiz.rest(item)) else { outside.append("\(item) in \(key.name): none"); continue }
        intervals += 1
        let scale = Quiz.places(size.letters, size.semitones).scale.enumerated().map { Question.above(Question.tonic(key, from: 48), $0.offset, $0.element) }, names = Set(scale.map { "\(($0.step % 7 + 7) % 7) \($0.alter)" })
        if ![first, second].allSatisfy({ names.contains("\(($0.step % 7 + 7) % 7) \($0.alter)") }) || abs(second.key - first.key) != size.semitones || (second.key > first.key) != Quiz.rest(item).hasPrefix("u") || min(first.key, second.key) < 48 || max(first.key, second.key) > 84 { outside.append("\(own.asks ?? ""): \(own.says)") }
    } } }
    expect("both notes of an interval are in its key, \(intervals) asked", outside.isEmpty && intervals > 1000, "\(outside.count), as \(outside.prefix(6))")
    // Nothing on the page tells how many signs a key has, or of which kind; one too few, one too many and the other kind are wrong.
    for number in 0..<30 where number % 15 != 7 {
        let key = MusicKey(rawValue: number), own = Question.theory("signature:signs\(number)", in: key, tempo: 90)!, keys = own.answer.map { $0[0].key }, tonic = keys.last!
        func plays(_ keys: [Int]) -> Attempt.Verdict {
            var attempt = Attempt(own, exact: false)
            for key in keys { let last = attempt.key(key, true); _ = attempt.key(key, false); if [.right, .wrong].contains(last) { return last } }
            return .open
        }
        let order = key.sharps > 0 ? [66, 61, 68, 63, 70, 65, 72] : [70, 63, 68, 61, 66, 71, 64], others = key.sharps < 0 ? [66, 61, 68] : [70, 63, 68], signs = Array(order.prefix(abs(key.sharps)))
        let more = signs.count < 7 ? signs + [order[signs.count], tonic] : []
        expect("signs of \(key.full)", own.hidesCount && own.answer.count == signs.count + 1 && plays(signs + [tonic]) == .right && plays(signs.dropLast() + [tonic]) == .wrong && (more.isEmpty || plays(more) == .wrong)
               && plays(others + [tonic]) == .wrong && !own.asks!.contains("\(signs.count)"), "\(own.asks!) \(keys)")
    }
    expect("the steps of a scale are not told", Quiz.theory.filter { $0.hasPrefix("scale:") }.allSatisfy { item in Question.theory(item, in: Quiz.theoryKeys(item)![7 % Quiz.theoryKeys(item)!.count], tempo: 90)?.hidesCount == true }, "")
    // "I don't know" is no slip: an easy question less, a harder one leaves the kind's beginning to an easy one.
    for isKnown in [false, true] {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), course = Course(.theory, Settings(), folder)
        course.startCheckUp()
        var questions = 0, last: String?, kinds: Set<String> = []
        while course.isPlacing, questions < 100 {
            let item = course.next(not: last)
            (questions, last) = (questions + 1, item)
            kinds.insert(Quiz.rest(item).isEmpty ? item : String(item.prefix { $0 != ":" }))
            if isKnown, ["name", "staff"].contains(item.prefix { $0 != ":" }) { course.answer(heard: item, right: true, seconds: 1) } else { course.pass(item) }
        }
        expect("nothing known is found soon, \(isKnown)", !course.isPlacing && questions <= (isKnown ? 14 : 3) && course.items(.known).allSatisfy { isKnown && ($0.hasPrefix("name") || $0.hasPrefix("staff")) }, "\(questions) \(kinds) \(course.items(.known).count)")
    }
    // What the signs and words mean: for every item but written notes, tunes, and what needs no word.
    let every = items + questions, without: Set<Quiz.Kind> = [.side, .voices, .melody, .staff, .far, .tune]
    var silent: [String] = [], long: [String] = [], answers: [String] = [], away: [String] = [], lacks: [String] = []
    for item in every {
        guard let kind = Quiz.kind(item) else { continue }
        let isPlain = without.contains(kind) || kind == .name && Quiz.rest(item).count == 1
        guard let text = Quiz.explained(item) else { if !isPlain { silent.append(item) }; continue }
        if isPlain { silent.append("\(item): \(text)") }
        if CommandLine.arguments.contains("LIST") { print("TEXT \(text.count) \(Quiz.name(item) ?? "-") | \(text)") }
        if text.count > 220 || text.contains("  ") || !text.hasSuffix(".") { long.append("\(text.count) \(item): \(text)") }
        for key in settings.keys(for: item, all: true) {
            // While the question is open the example is in another key, and what is the answer is not said.
            if !Quiz.isAnswer(item), [.above, .place, .numeral, .cadence, .tones].contains(kind), let own = Question.theory(item, in: key, tempo: 90), let open = Quiz.explained(item, besides: key),
               own.says.count > 3, open.contains(" " + own.says) || open.contains(own.says + ".") { answers.append("\(item) in \(key.name): \(open)") }
            let check = Guide.of(Subject(rawValue: kind.place.rawValue)!, item, Settings(), .init(isCheckUp: true, isOpen: true, asked: key))!
            if !check.words.isEmpty || check.rows.contains(where: { $0.text == text || $0.text == kind.help || $0.head == Quiz.name(item) }) || check.rows.count != 2 { away.append(item) }
            let work = Guide.of(Subject(rawValue: kind.place.rawValue)!, item, Settings(), .init(isOpen: true, asked: key))!
            if work.rows.first != .init(head: Quiz.name(item)!, text: text) { lacks.append(item) }
            let open = Guide.of(Subject(rawValue: kind.place.rawValue)!, item, Settings(), .init(asked: key))!
            if Quiz.isAnswer(item) == open.rows.contains(where: { $0.head == Quiz.name(item) }) { lacks.append("open \(item)") }
        }
    }
    expect("a text for every item that needs one, and for no other", silent.isEmpty, "\(silent.count), as \(silent.prefix(9))")
    expect("no text is longer than four lines", long.isEmpty, "\(long.count), as \(long.prefix(5))")
    expect("an open question is not answered by its text", answers.isEmpty, "\(answers.count), as \(answers.prefix(5))")
    expect("nothing is explained in a check-up", away.isEmpty, "\(away.count), as \(away.prefix(9))")
    expect("the info button has the text where it is worked on", lacks.isEmpty, "\(lacks.count), as \(Set(lacks).prefix(9))")
    let symbols = Guide.of(.chords, "", Settings(), .init(isCheckUp: true))!, song = Guide.of(.harmony, "I-V-vi-IV:close", Settings(), .init(isCheckUp: true))!
    expect("in the check-ups of chords and progressions no symbol is explained", !(symbols.rows + song.rows).contains { $0.text.contains("m7♭5") || $0.text.contains("minor chord") } && symbols.words.isEmpty && song.words.isEmpty, "\(symbols.rows + song.rows)")
    // Chords as keys from the bottom, one after the other: each struck, a moment of waiting, and let go.
    func hands(_ question: Question, _ chords: [[Int]]) -> Attempt.Verdict {
        var attempt = Attempt(question, exact: false), last = Attempt.Verdict.open
        for chord in chords {
            for key in chord { last = attempt.key(key, true); if last == .wrong { return last } }
            if last == .complete { last = attempt.advance() } else {
                for (index, key) in chord.enumerated() {
                    last = attempt.key(key, false)
                    if last == .complete { last = attempt.advance(); chord[(index + 1)...].forEach { _ = attempt.key($0, false) }; break }
                }
            }
            if last == .right || last == .wrong { return last }
            chord.forEach { _ = attempt.key($0, false) }
        }
        return last
    }
    func ask(_ item: String, _ key: Int) -> Question { Question.theory(item, in: MusicKey(rawValue: key), tempo: 90)! }
    for (name, question, chords, right) in [
        ("V7 without its fifth", ask("numeral:major:V7", 7), [[55, 59, 65]], true), ("V7 without its third", ask("numeral:major:V7", 7), [[55, 62, 65]], false), ("V7 with its fifth", ask("numeral:major:V7", 7), [[55, 59, 62, 65]], true),
        ("viiø7 without its fifth", ask("numeral:major:viiø7", 7), [[59, 62, 69]], false), ("V without its fifth", ask("numeral:major:V", 7), [[55, 59]], false),
        ("ii7–V7–Imaj7 without fifths", ask("cadence:major:two", 7), [[50, 53, 60], [55, 59, 65], [48, 52, 59]], true), ("the same with triads", ask("cadence:major:two", 7), [[50, 53, 57], [55, 59, 62], [48, 52, 55]], false),
        ("half cadence I–V", ask("cadence:major:half", 7), [[48, 52, 55], [55, 59, 62]], true), ("half cadence IV–V", ask("cadence:major:half", 7), [[53, 57, 60], [55, 59, 62]], true),
        ("half cadence ii–V7", ask("cadence:major:half", 7), [[50, 53, 57], [55, 59, 62, 65]], true), ("half cadence iii–V", ask("cadence:major:half", 7), [[52, 55, 59], [55, 59, 62]], false),
        ("half cadence IV–I", ask("cadence:major:half", 7), [[53, 57, 60], [48, 52, 55]], false), ("half cadence ♭VI–V in A minor", ask("cadence:minor:half", 22), [[53, 57, 60], [52, 56, 59]], true),
        ("V7♭9 by ear with its ninth", Question("progression:iiø7-V7♭9-i7*2", in: MusicKey(rawValue: 19), tempo: 90, given: true)!, [[50, 53, 56, 60], [55, 59, 62, 65, 68], [48, 51, 55, 58]], true),
        ("figured ♮ in C minor", ask("figures:#", 19), [[55, 59, 62]], true), ("the same with B♭", ask("figures:#", 19), [[55, 58, 62]], false), ("6/4–5/♯ in A minor", ask("figures:6/4–5/#", 22), [[52, 57, 60], [52, 56, 59]], true)] {
        let last = hands(question, chords)
        expect("\(name) is \(right ? "right" : "wrong")", right ? last == .right : last != .right, "\(last)")
    }
    expect("the sign in the figure", ask("figures:#", 19).figures == "♮" && ask("figures:7/#", 22).figures == "7/♯" && ask("figures:#", 27).figures == "×", "\(ask("figures:#", 19).figures ?? "") \(ask("figures:#", 27).figures ?? "")")
    // Notes far from the staff and other clefs: only the octave that is written is right.
    let read = questions.filter { ["far", "clef"].contains(Quiz.kind($0)?.rawValue) }.compactMap { Question.theory($0, in: MusicKey(rawValue: 7), tempo: 90) }
    expect("\(read.count) places on five clefs: an octave higher is wrong", read.count == 72 && read.allSatisfy { play($0, by: 12).last == .wrong && play($0, exact: false).last == .right }, "\(read.count)")
    for clef in Clef.allCases {
        // Every sharp and flat stands on its own letter, no further than one place outside the staff.
        let letters = [clef.signs(7).map { (clef.bottom + $0) % 7 }, clef.signs(-7).map { (clef.bottom + $0) % 7 }]
        expect("signs in the \(clef) clef", letters == [[3, 0, 4, 1, 5, 2, 6], [6, 2, 5, 1, 4, 0, 3]] && (clef.signs(7) + clef.signs(-7)).allSatisfy { (-1...9).contains($0) }, "\(clef.signs(7)) \(clef.signs(-7))")
    }
    // Tunes: their own chords are right in every key and position, so is each chord that fits; one of only wrong notes is not.
    print("     four bars of a tune: " + (1...Harmonising.levels).map { "\(Harmonising.count($0))" }.joined(separator: " "))
    var tunes = 0, places = 0, choices = 0, bad: [String] = [], sheets: [String] = []
    for level in 1...Harmonising.levels {
        for key in theory.keys(for: "tune:\(level)", all: true) {
            for number in 0..<12 {
                guard let own = Harmonising(level, in: key, number: number) else { bad.append("level \(level) in \(key.name): none"); continue }
                tunes += 1
                (places, choices) = (places + own.places.count, choices + own.fits.map { Set($0.map(\.classes)).count }.reduce(0, +))
                var question = Question(item: "tune:\(level)", kind: .tune, key: key)
                (question.tune, question.answer) = (own, own.own.map { numeral in let root = numeral.root(in: key); return numeral.type.intervals.map { Question.above(Written(step: root.letter + 28, alter: root.alter), $0.letters, $0.semitones) } })
                for picks in 0..<3 {
                    var attempt = Attempt(question, exact: false), verdicts: [Attempt.Verdict] = [], keys: [Int] = []
                    for (place, fits) in own.fits.enumerated() {
                        // Its own chord; any that fits; and the own one with the keys of the last still down.
                        let classes = picks == 1 ? fits.randomElement()!.classes : Set(question.answer[place].map { $0.key % 12 })
                        let next = classes.map { 48 + $0 }.sorted()
                        if picks == 2 { keys.filter { !next.contains($0) }.forEach { _ = attempt.key($0, false) } } else { keys.forEach { _ = attempt.key($0, false) } }
                        for note in next where picks != 2 || !keys.contains(note) { verdicts.append(attempt.key(note, true)) }
                        // The same chord again, or one that lies in the last, with all its keys down, has to be struck again.
                        if picks == 2, Set(next).isSubset(of: keys) { next.forEach { _ = attempt.key($0, false) }; next.forEach { verdicts.append(attempt.key($0, true)) } }
                        keys = next
                        if verdicts.last != .complete { bad.append("\(own.title) level \(level) in \(key.name), place \(place), way \(picks): \(verdicts.last!) \(next)"); break }
                        verdicts.append(attempt.advance())
                    }
                    if verdicts.last == .right {
                        let sheet = own.sheet(attempt.found.map(\.notes)), whole = sheet.begins
                        if attempt.found.count != own.places.count || sheet.bars.contains(where: { $0.voices.count != 2 }) || whole.count != 5 { sheets.append(own.title) }
                        for (index, bar) in sheet.bars.enumerated() where bar.voices.contains(where: { Sheet.starts($0.events, bar: whole[index + 1] - whole[index]).last != whole[index + 1] - whole[index] }) { sheets.append("\(own.title) bar \(index + 1)") }
                        if attempt.found.flatMap(\.notes).contains(where: { !(28...64).contains($0.key) }) { sheets.append("\(own.title): \(attempt.found.flatMap(\.notes).map(\.key))") }
                    }
                }
                // Keys that no fitting chord has.
                for (place, fits) in own.fits.enumerated() {
                    guard let odd = (0..<12).first(where: { note in !fits.contains { $0.classes.contains(note) } }), place == 0 else { continue }
                    var attempt = Attempt(question, exact: false)
                    if attempt.key(60 + odd, true) != .wrong { bad.append("\(own.title): \(odd) is not wrong") }
                }
            }
        }
    }
    expect("tunes: chords that fit are right", bad.isEmpty, "\(bad.count), as \(bad.prefix(5))")
    expect("tunes: the chords stand under them", sheets.isEmpty, "\(sheets.count), as \(sheets.prefix(5))")
    print("     \(tunes) tunes tried, \(places) places, \(choices / max(1, places)) chords fit at each")
    for level in 1...Harmonising.levels { if let own = Harmonising(level, in: MusicKey(rawValue: 7), number: 3) { print("     level \(level): \(own.title): \(own.own.map { $0.symbol(in: own.key) }), fit at the first: \(Array(NSOrderedSet(array: own.fits[0].map { $0.numeral.symbol(in: own.key) })))") } }

    let figured = (0..<60).compactMap { _ in Question.theory("figures:6/5", in: MusicKey(rawValue: 8), tempo: 90)?.says }
    expect("6/5 on F♯ in G major", figured.contains("F♯ A C D"), "\(Set(figured))")
    print("     " + ["scale:lydianDominant", "scale:wholeHalf", "cadence:major:full", "cadence:major:half", "tones:7"].map { says($0, $0.hasPrefix("scale:w") ? 22 : 5) }.joined(separator: "\n     "))

    let c = MusicKey(rawValue: 7), triad = Question("chord:m7:1", in: c, tempo: 90, given: true)!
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
    let four = Question("progression:I-IV-V-I", in: c, tempo: 90, given: true) ?? Question("progression:I-IV-I-V", in: c, tempo: 90, given: true)!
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
    // A phrase of a swung tune: its off-beats come late, and nothing else moves; the others sound as they are written.
    var late = 0, onTime: [String] = [], moved: [String] = [], swung = 0
    for level in 1...Phrase.levels {
        for (number, own) in Phrase.all(level, minor: false).enumerated() {
            guard let asked = Question("melody:\(level)", in: c, tempo: 90, given: true, phrase: number) else { continue }
            let begin = own.notes[0].start - (own.swing?.from ?? 0), pair = own.swing.map { 3840 / $0.unit } ?? 0
            if own.swing != nil { swung += 1 }
            // One that begins on an off-beat counts its time from there.
            let isOff = pair > 0 && begin % pair != 0
            for (note, sound) in zip(own.notes, asked.sounds) {
                let into = pair > 0 ? (note.start - (own.swing?.from ?? 0)) % pair : 0, far = sound.on - Double(note.start) / 480 * 60 / 90
                if pair > 0, 2 * into == pair, !isOff {
                    let isEven = own.notes.contains { other in [other.start, other.start + other.length].contains { ($0 - note.start + into) / pair == 0 && $0 >= note.start - into && ($0 - note.start + into) % (pair / 2) != 0 } }
                    if far > 0.05 { late += 1 } else if !isEven { onTime.append("\(own.title) \(note.start)") }
                } else if !isOff, into == 0, abs(far) > 0.001 { moved.append("\(own.title) \(note.start)") }
            }
        }
    }
    expect("phrases of swung tunes are swung", late > 0 && onTime.isEmpty && moved.isEmpty, "\(swung) phrases, \(late) off-beats late, even \(onTime.count) \(onTime.prefix(3)), moved \(moved.count) \(moved.prefix(3))")
    // The key is the tune's: a phrase of its beginning in C and in E♭ is the same three half steps higher.
    let one = Question("melody:5", in: c, tempo: 90, given: true, phrase: 3)!, other = Question("melody:5", in: MusicKey(rawValue: 4), tempo: 90, given: true, phrase: 3)!
    expect("a melody moves with the key", Set(zip(one.notes, other.notes).map { ($1 - $0 + 120) % 12 }) == [3] && Set(zip(one.notes, other.notes).map { $1 - $0 }).count == 1)

    var deck = KeyDeck()
    let all = settings.keys(for: "chord::0", all: true), drawn = (0..<45).map { _ in deck.next("chord", from: all) }
    expect("each key once before one comes again", (0..<3).allSatisfy { Set(drawn[15 * $0..<15 * $0 + 15]).count == 15 } && zip(drawn, drawn.dropFirst()).allSatisfy { $0 != $1 })

    // The automatic mode, with players of different ears: what each gets right of a kind.
    for subject in [Subject.notes, .byEar, .theory] {
    for (name, ear) in [("a beginner", 0.0), ("someone in the middle", 5.0), ("a good ear", 8.0)] {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1]).appending(path: "\(subject.rawValue) \(name)")
        try? FileManager.default.removeItem(at: folder)
        var day = 1, own = Settings()
        (own.byEar.showNew, own.heard.showNew) = (true, true)
        let course = Course(subject, own, folder), name = "\(subject.title), \(name)"
        course.today = { day }
        let place = Dictionary(uniqueKeysWithValues: course.path.enumerated().map { ($1, Double($0) / 20) })
        /// A single note is answered as itself or as the one beside it.
        func tell(_ item: String, _ right: Bool) {
            guard subject == .notes, Quiz.kind(item) == nil else { return course.answer(heard: item, right: right, seconds: 3) }
            let question = Int(item).map { [$0] } ?? course.question(item, after: []).notes
            course.answer(question, right ? question : question.dropLast() + [question.last! + 1], seconds: 0.5 * Double(question.count))
        }
        var skill = ear, right = 0, count = 0, kinds: Set<Quiz.Kind> = [], shares: [Double] = []
        course.begin()
        if !course.isPlacing { course.startCheckUp() }
        var questions = 0
        while course.isPlacing, questions < 200 {
            let item = course.next()
            tell(item, Double.random(in: 0..<1) < 1 / (1 + exp(1.5 * (place[item]! - skill))))
            questions += 1
        }
        print("     \(name): check-up of \(questions) questions, \(course.items(.known).count) known, \(course.learning.count) learning, next \(course.upcoming.map(course.name) ?? "-")")
        course.steer(0.8...0.9)
        for _ in 0..<42 {
            var here = 0
            for _ in 0..<60 {
                let item = course.next()
                if let kind = Quiz.kind(item) { kinds.insert(kind) }
                if course.isNew(item) { course.shown(item); continue }
                let good = Double.random(in: 0..<1) < 0.97 / (1 + exp(1.5 * (place[item]! - skill - 0.25 * Double(course[item].steps) - 1.2)))
                tell(item, good)
                (count, right, here) = (count + 1, right + (good ? 1 : 0), here + (good ? 1 : 0))
                skill += good ? 0.002 : 0.004
            }
            shares.append(Double(here) / 60)
            day += 1
        }
        let share = Double(right) / Double(count)
        print("     \(name): after 6 weeks \(course.items(.known).count) of \(course.path.count) known, \((100 * share).rounded()) % right, kinds \(kinds.count)")
        // The melodies are twelve levels: once most of them are known there is little left to get wrong.
        expect("\(name): between 75 and \(subject == .byEar ? 98 : 95) % right", (0.75...(subject == .byEar ? 0.98 : 0.95)).contains(share), "\(share)")
        expect("\(name): several kinds", subject == .byEar ? kinds == [.melody] : kinds.count >= 3)
    }
    }
}
MainActor.assumeIsolated { go() }

// What was played in place of the answer stands there, and when the question is put again all that was right before is right.
func line(_ keys: [Int]) -> [[Written]] { keys.map { [Written(key: $0)] } }
for (name, second) in [("another way", [62, 60, 62, 60]), ("another note", [60, 61, 60, 62])] {
    var own = Question(item: "ornament:trill", kind: .ornament, key: MusicKey(rawValue: 7)); (own.answer, own.isLine) = (line([60, 62, 60, 62]), true)
    if name == "another way" { own.ways = [line(second)] } else { own.others = [1: line([61])] }
    for played in [second, [60, 62, 60, 62], second] {
        own.stand(played.map { [$0] })
        let again = [[60, 62, 60, 62], second].map { keys in play(own) { $0 = keys.map { [$0] } }.last == .right }
        expect("\(name): \(played) stands there, and both are right again", own.notes == played && again == [true, true], "\(own.notes) \(again)")
    }
}

// How much of the chords of tunes the progressions by ear have, known one after the other.
let byEar = Quiz.items.filter { $0.hasPrefix("progression:") }.map { Progression.named[String($0.dropFirst(12))]! }, shares = byEar.indices.map { Numeral.share(of: Array(byEar[...$0])) }
expect("the chords of tunes by ear: \([1, 5, 10, 20, byEar.count].map { shares[$0 - 1] })", zip(shares, shares.dropFirst()).allSatisfy { $0 <= $1 } && shares.last! > 0.9 && shares.last! <= 1)
print(bad == 0 ? "all checks passed" : "\(bad) BAD")
exit(bad == 0 ? 0 : 1)
