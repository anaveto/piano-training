// Transposing by ear: what sounds is what has to be played, moved; every kind in its keys; played where it was heard is wrong; the steps come in their order, each time in another key; and Playing by ear loses nothing.
//   tools/session/build.sh OUT tools/check-shift.swift -O     with the keys of tools/player.swift
//   check-shift FOLDER, beside it the .leads and .scores and the folder `data`
import Foundation
import os

let log = Logger(subsystem: "check", category: "shift")
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func expect(_ name: String, _ isRight: Bool, _ more: String = "") { print(isRight ? "ok  " : "BAD ", name, more); if !isRight { bad += 1 } }
let root = URL(fileURLWithPath: CommandLine.arguments[1]).appending(path: "shift-\(ProcessInfo.processInfo.processIdentifier)")
UserDefaults.standard.register(defaults: ["checkUp": false])

var t0 = Date()
_ = WholeTunes.all.count
print("     the whole tunes in \(Int(1000 * Date().timeIntervalSince(t0))) ms"); t0 = Date()
let items = Shift.items, kinds = Quiz.Kind.all(in: .shift)
print("     \(items.count) items in \(Int(1000 * Date().timeIntervalSince(t0))) ms: " + kinds.map { kind in "\(kind.title) \(items.filter { Quiz.kind($0) == kind }.count)" }.joined(separator: ", "))
expect("each item once, with a name and a kind of this training", Set(items).count == items.count && items.allSatisfy { Quiz.name($0) != nil && Quiz.kind($0)?.isShift == true })
expect("the eight kinds are there, each with a title and a line of its own", kinds.count == 8 && kinds.allSatisfy { !$0.title.isEmpty && !$0.details.isEmpty } && Set(kinds.map(\.title)).count == 8, kinds.map(\.title).joined(separator: ", "))
expect("none of them is asked by another training, and none of the others here", Set(items).isDisjoint(with: Quiz.items) && Quiz(.byEar).all.allSatisfy { Quiz.kind($0)?.isShift == false } && Quiz.theory.allSatisfy { Quiz.kind($0)?.isTheory == true } && !Quiz.theory.isEmpty)
let firsts = kinds.map { kind in items.firstIndex { Quiz.kind($0) == kind } ?? .max }
expect("the kinds begin in the order of the steps", firsts == firsts.sorted(), "\(firsts)")
for kind in kinds { print("     \(kind.title): " + items.filter { Quiz.kind($0) == kind }.prefix(9).compactMap(Quiz.name).joined(separator: ", ")) }

/// So far is what sounds from what is asked, when it is the same distance everywhere.
func off(_ own: Question) -> Int? {
    guard let heard = own.asHeard, heard.count == own.sounds.count else { return nil }
    let all = Set(zip(heard, own.sounds).map { $0.key - $1.key })
    return all.count == 1 && zip(heard, own.sounds).allSatisfy { $0.on == $1.on && $0.off == $1.off } ? all.first : nil
}
/// All moments, and what the judge says at the end; `by`: so much higher.
func judge(_ own: Question, by off: Int = 0) -> Attempt.Verdict {
    var attempt = Attempt(own, exact: false), verdict = Attempt.Verdict.open
    for moment in own.answer {
        for note in moment { verdict = attempt.key(note.key + off, true); if verdict == .wrong { return .wrong } }
        if verdict == .complete { verdict = attempt.advance() }
        for note in moment { _ = attempt.key(note.key + off, false) }
    }
    return verdict
}
/// What is wrong with a question that is judged note by note.
func faults(_ own: Question, _ heard: MusicKey) -> [String] {
    var out: [String] = []
    if off(own) != -Shift.distance(heard, own.key) || off(own) == 0 { out.append("moved by \(off(own).map(String.init) ?? "different distances")") }
    if !(own.sounds.map(\.key) + own.notes + (own.asHeard ?? []).map(\.key)).allSatisfy({ (28...103).contains($0) }) { out.append("beyond the keyboard: \(own.notes)") }
    if judge(own) != .right { out.append("the answer is not right") }
    if let off = off(own), judge(own, by: off) == .right { out.append("played where it was heard it is right") }
    guard let back = own.back.first, let goal = back.goal.first else { return out + ["no way back"] }
    if back.key != heard || back.notes != own.notes.map({ $0 + (off(own) ?? 0) }) || judge(back) != .right || back.asHeard != nil { out.append("where it was heard it is another one") }
    if goal.notes != own.notes || !goal.back.isEmpty || !goal.goal.isEmpty { out.append("the second go is another one") }
    if (back.answer + own.answer).joined().contains(where: { abs($0.alter) > 2 }) { out.append("three signs") }
    if own.keys != "Heard in \(heard.full). Play it in \(own.key.full)." || back.keys != "First in \(heard.full), as it was heard" || goal.keys != "Now in \(own.key.full)" { out.append("words: \(own.keys ?? ""), \(back.keys ?? ""), \(goal.keys ?? "")") }
    return out
}

let quiz = Quiz(.shift), used = Shift.used((0..<30).map(MusicKey.init))
print("     keys in their order: " + Shift.used((0..<15).map(MusicKey.init)).map(\.name).joined(separator: " ") + " | " + Shift.used((15..<30).map(MusicKey.init)).map(\.name).joined(separator: " "))
for kind in [Quiz.Kind.familiar, .phrase, .row] {
    var odd: [String: Int] = [:], count = 0, widths: [Int] = [], counts: [Int] = []
    for item in items where Quiz.kind(item) == kind {
        for key in quiz.keys(for: item, all: true) {
            for heard in [Shift.other(than: key, among: used), Shift.others(than: [key], among: used)[0]] {
                guard let own = Question.shifted(item, in: key, heard: heard, tempo: 90, given: true) else { odd["\(item) in \(key.name), heard in \(heard.name): none", default: 0] += 1; continue }
                count += 1
                if kind != .row { widths.append(own.notes.max()! - own.notes.min()!); counts.append(own.notes.count) }
                for fault in faults(own, heard) { odd["\(item) in \(key.name), heard in \(heard.name): \(fault)", default: 0] += 1 }
            }
        }
    }
    expect("\(kind.title): \(count) questions, in every key: the answer moved, within the keyboard, wrong in the other key, the way back", odd.isEmpty && count > 0, odd.isEmpty ? "" : "\(odd.count): \(odd.keys.sorted().prefix(5))")
    if !widths.isEmpty { expect("\(kind.title): so wide at the most \(widths.max()!), \(counts.min()!) to \(counts.max()!) notes", widths.max()! <= (kind == .familiar ? 7 : 12)) }
}
do {
    let levels = (1...Phrase.levels).map { level in (0..<200).compactMap { _ in Question.shifted("phrase:\(level)", in: MusicKey(rawValue: 8), heard: MusicKey(rawValue: 7), tempo: 90, given: true)?.notes.count }.reduce(0, +) / 200 }
    expect("phrases get longer", levels == levels.sorted() && levels.last! > 2 * levels[0], "\(levels) notes")
}
if Library.isThere {
    var odd: [String] = [], made = 0, asked = 0
    for item in items where Quiz.kind(item) == .both { for number in [7, 8, 6, 9, 4, 5, 10, 22, 21, 23] {
        let key = MusicKey(rawValue: number), heard = Shift.other(than: key, among: used)
        asked += 1
        guard let own = Question.shifted(item, in: key, heard: heard, tempo: 80, given: true) else { continue }
        made += 1
        if off(own) != -Shift.distance(heard, key) { odd.append("\(item) \(key.name): not the same moved") }
        guard let want = own.want else { odd.append("\(item): not judged as a piece"); continue }
        if want.bars != (Int(Quiz.rest(item))! <= 4 ? 2 : 4) || own.example == nil || !own.back.isEmpty { odd.append("\(item): \(want.bars) bars") }
        if !Recall.listen(play(want), to: want).isRight { odd.append("\(item) \(key.name): right is wrong") }
        if Recall.listen(play(want).map { .init(key: $0.key + off(own)!, on: $0.on, off: $0.off) }, to: want).isRight { odd.append("\(item) \(key.name), heard in \(heard.name): right where it was heard") }
    } }
    expect("both hands: \(made) of \(asked) made, two bars, then four, the answer moved, wrong in the other key", made * 10 >= asked * 9 && odd.isEmpty, "\(odd.count) \(odd.prefix(5))")
}

// MARK: Tunes

/// Plays it as it stands, the chords under it; `octave`: of all of it.
func play(_ want: Recall.Want, slips: Double = 0) -> [Recall.Stroke] {
    var out: [Recall.Stroke] = []
    for (index, note) in want.line.enumerated() {
        let next = index + 1 < want.line.count ? want.line[index + 1].at : note.at + 480
        out.append(.init(key: note.key + (Double.random(in: 0..<1) < slips ? [-2, -1, 1, 2].randomElement()! : 0), on: Double(note.at) / 900, off: Double(next) / 900 - 0.02))
    }
    for note in want.low { out.append(.init(key: note.key, on: Double(note.at) / 900 + 0.004, off: Double(note.at) / 900 + 0.4)) }
    for chord in want.chords {
        let low = 36 + chord.bass
        out.append(.init(key: low, on: Double(chord.from) / 900 + 0.003, off: Double(chord.to) / 900 - 0.05))
        if let third = chord.core.min() { out.append(.init(key: low + ((third - chord.bass) % 12 + 12) % 12, on: Double(chord.from) / 900 + 0.005, off: Double(chord.to) / 900 - 0.05)) }
    }
    return out.sorted { $0.on < $1.on }
}

var counted = (right: 0, elsewhere: 0, slips: 0, all: 0), tunes = 0
for kind in [Quiz.Kind.memory, .bassed, .chorded, .song] {
    var odd: [String] = [], steps = 0, made = 0, forms: Set<String> = []
    let own = items.filter { Quiz.kind($0) == kind }
    for (index, item) in own.enumerated() where kind != .song || index % 5 == 0 {
        guard let tune = Shift.tune(item), let song = Shift.song(item) else { odd.append("\(item): no tune"); continue }
        let heard = MusicKey(rawValue: song.sharps + (tune.minor ? 22 : 7)), others = Shift.others(than: [heard], among: used), key = others[index % others.count]
        guard let whole = WholeTune(tune, song, in: key, isNumbered: true) else { odd.append("\(tune.title) in \(key.name): not made"); continue }
        made += 1
        let walk = whole.walk(kind)
        if walk.last!.phrases.count != whole.parts.count || walk.last!.form != .free { odd.append("\(tune.title): does not end with all of it") }
        for (number, step) in walk.enumerated() {
            guard var asked = whole.question(item, step, tempo: 100, given: kind != .song, upper: 40, low: 72) else { odd.append("\(tune.title): step \(number) not made"); continue }
            asked.hear(in: heard)
            steps += 1; forms.insert("\(step.form)")
            if step.form != .listen, off(asked) != -Shift.distance(heard, key) { odd.append("\(tune.title) step \(number): moved by \(off(asked) ?? 99)") }
            if asked.kind != kind { odd.append("\(tune.title): \(asked.kind)") }
            if [.bass, .chords].contains(step.form), asked.names.contains(where: { !["I", "i", "V", "v", "♭", "♯"].contains($0.prefix(1)) }) { odd.append("\(tune.title): names \(asked.names)") }
            guard let want = asked.want else {
                if step.form != .listen { odd += faults(asked, heard).map { "\(tune.title) \(heard.name)-\(key.name) step \(number) \(step.form): \($0)" } }
                continue
            }
            if !asked.back.isEmpty { odd.append("\(tune.title): two goes for what is played in one's own way") }
            if number == walk.count - 1, index % 7 == 0 {
                let off = -Shift.distance(heard, key)
                counted.all += 1
                if Recall.listen(play(want), to: want).isRight { counted.right += 1 } else { odd.append("\(tune.title): right is wrong") }
                if Recall.listen(play(want).map { .init(key: $0.key + off, on: $0.on, off: $0.off) }, to: want).isRight { counted.elsewhere += 1; print("     right where it was heard: \(tune.title) \(heard.name)-\(key.name), \(want.line.count) notes") }
                if Recall.listen(play(want, slips: 0.1), to: want).isRight { counted.slips += 1 }
            }
        }
    }
    tunes += made
    expect("\(kind.title): \(made) tunes, \(steps) steps (\(forms.sorted().joined(separator: ", "))): the answer moved, judged, the numbers of the chords", odd.isEmpty && made > 0, "\(odd.count) \(odd.prefix(6))")
}
expect("the whole of \(counted.all) tunes, played in the new key: \(counted.right) right; where they were heard \(counted.elsewhere); with one slip of ten \(counted.slips)", counted.all >= 32 && counted.right == counted.all && counted.elsewhere == 0 && counted.slips * 10 >= counted.all * 9)
do {
    // Its chords are I and V, then IV as well.
    let sets = items.filter { Quiz.kind($0) == .chorded }.map { item in Set(Shift.song(item)!.changes.map { $0.chord.semitones % 12 }) }, firstWith = sets.firstIndex { $0.contains(5) } ?? sets.count
    expect("eight bars with I and V first (\(firstWith)), then with IV (\(sets.count - firstWith))", sets.prefix(firstWith).allSatisfy { $0 == [0, 7] } && sets.dropFirst(firstWith).allSatisfy { $0 == [0, 5, 7] } && firstWith > 20)
    let narrow = items.filter { Quiz.kind($0) == .memory }.map { item in let keys = Shift.song(item)!.line.map(\.key); return keys.max()! - keys.min()! }
    expect("whole tunes within an octave: \(narrow.count)", narrow.max()! <= 12)
    // In the middle it goes up.
    var odd: [String] = [], count = 0
    for item in items.filter({ Quiz.kind($0) == .song }).prefix(60) { for by in 1...2 {
        guard let tune = Shift.tune(item), let song = tune.song, song.phrases.count > 1 else { continue }
        let heard = MusicKey(rawValue: song.sharps + (tune.minor ? 22 : 7)), key = Shift.others(than: [heard], among: used)[1], middle = song.phrases.count / 2
        guard let plain = WholeTune(tune, song, in: key, isNumbered: true), let own = WholeTune(tune, song, in: key, turn: (middle, Shift.moved(key, by: by)), isNumbered: true) else { odd.append("\(tune.title): not made"); continue }
        let place = own.parts[middle].lowerBound, last = own.walk(.song).last!
        if zip(own.line, plain.line).contains(where: { $0.note.key - $1.note.key != ($0.start < place ? 0 : by) || abs($0.note.alter) > 2 }) || zip(own.chords, plain.chords).contains(where: { ($0.bass.key - $1.bass.key - ($0.from < place ? 0 : by)) % 12 != 0 || $0.name != $1.name }) { odd.append("\(tune.title): not \(by) higher from phrase \(middle + 1)") }
        guard let asked = own.question(item, last, tempo: 100, given: false, upper: 40, low: 72), let without = plain.question(item, last, tempo: 100, given: false, upper: 40, low: 72), let want = asked.want, let old = without.want else { continue }
        count += 1
        if !Recall.listen(play(want), to: want).isRight { odd.append("\(tune.title): right is wrong") }
        if by == 2, Recall.listen(play(old), to: want).isRight { odd.append("\(tune.title): right without the change") }
    } }
    expect("the key goes up in the middle of a song: \(count)", odd.isEmpty && count > 60, "\(odd.count) \(odd.prefix(5))")
}
do {
    let c = MusicKey(rawValue: 7), all = Shift.others(than: [c], among: used)
    expect("the new keys from C on", all.prefix(6).map(\.name) == ["G", "F", "D", "E♭", "B♭", "A"], all.map(\.name).joined(separator: " "))
    let words = used.flatMap { from in used.filter { $0.isMinor == from.isMinor && !Shift.isSame($0, from) }.map { Shift.way(from: from, to: $0) } }
    print("     ways: \(Dictionary(grouping: words) { $0 }.map { "\($0.key) \($0.value.count)" }.sorted().joined(separator: ", "))")
    expect("the distance in words, the nearer way", Shift.way(from: c, to: MusicKey(rawValue: 5)) == "a whole step lower" && Shift.way(from: c, to: MusicKey(rawValue: 8)) == "a fourth lower" && Shift.way(from: c, to: MusicKey(rawValue: 6)) == "a fourth higher" && Set(words).count == 11)
}

// MARK: Weeks

@MainActor func weeks() {
    let folder = root.appending(path: "course"), settings = Settings()
    var now = 100
    // Playing by ear knows some tunes, each in its key.
    let tunes = Course(.byEar, settings, folder)
    tunes.today = { now }
    tunes.settled([])
    let known = Array(items.filter { Quiz.kind($0) == .memory }.map(Quiz.rest).dropFirst(6).prefix(2)) + ["\(Shift.openings[60].id)"]
    for (id, key) in zip(known, [8, 5, 9]) {
        let mode = LeadBook.shared.named[id]!.minor ? key + 15 : key
        tunes.walk("whole:\(id)", .init(key: mode, step: 9))
        tunes.answer(whole: "whole:\(id)", right: true, isAlone: true)
    }
    tunes.flush()
    let file = folder.appending(path: "byEar.json"), before = try! Data(contentsOf: file)
    let course = Course(.shift, settings, folder)
    course.today = { now }
    expect("what Playing by ear knows is known here, with its key", course.learned.count == 3 && Set(course.learned.keys) == Set(known), "\(course.learned.mapValues(\.name))")
    expect("these come first", course.path[0] == "familiar:\(known[2])" && course.path.first { Quiz.kind($0) == .memory }.map(Quiz.rest).map(known.contains) == true, course.path.prefix(4).joined(separator: ", "))
    expect("no phrase goes well yet: only the tune that is known by heart can come", !course.isReached(items.first { Quiz.kind($0) == .song }!) && !course.isReached(items.first { Quiz.kind($0) == .bassed && WholeTunes.phrases[Shift.tune($0)!.id] ?? 12 > 4 } ?? "bassed:") && course.isReached("memory:\(known[0])"))
    course.settled([])
    course.begin()
    var deck = KeyDeck(), met: [Quiz.Kind: Int] = [:], keysOf: [String: [MusicKey]] = [:], firstKeys: [String] = [], late = 0, wrong = 0, same = 0, day0: [String: Int] = [:]
    for day in 0..<150 {
        now = 100 + day
        course.begin()
        for _ in 0..<40 {
            // The parts in turns, as Automatic practice has them.
            let item = course.next(), kind = Quiz.kind(item)!
            if met[kind] == nil { met[kind] = day }
            var keys = quiz.keys(for: item, all: true)
            let few = keys.filter { $0.place <= Double(course.signs(for: item)) }
            if !few.isEmpty { keys = few }
            guard let (key, heard) = course.keys(shifted: item, among: keys, &deck, isAutomatic: true) else { wrong += 1; continue }
            if Shift.isSame(key, heard) { same += 1 }
            if kind == .familiar, course[item].steps == 0, course[item].stage == .learning, course.learned[Quiz.rest(item)] == nil { firstKeys.append(key.name) }
            if kind == .memory, course.isBuilt(item) {
                if keysOf[item]?.last.map({ Shift.isSame($0, key) }) == true { late += 1 }
            }
            if kind.isWhole {
                // Built up at once, and from memory on the days after that.
                if course.isBuilt(item), let first = day0[item], first == day { late += 1000 }
                if day0[item] == nil { day0[item] = day }
                course.walk(item, .init(key: key.rawValue, step: 9))
                if course.learned[Quiz.rest(item)] == nil || course.isBuilt(item) { keysOf[item, default: []].append(key) }
                course.answer(whole: item, right: Double.random(in: 0..<1) < 0.85, isAlone: true)
            } else {
                if course.isNew(item) { course.shown(item) } else { course.answer(heard: item, right: Double.random(in: 0..<1) < 0.88, seconds: 3) }
            }
        }
    }
    let order = kinds.map { met[$0] ?? .max }
    print("     first day of each kind: " + kinds.map { "\($0.title) \(met[$0].map(String.init) ?? "–")" }.joined(separator: ", ") + "; " + course.standing)
    expect("150 days: every question has its two keys, never the same", wrong == 0 && same == 0, "\(wrong) \(same)")
    expect("tunes within five fingers: the first new key is G, of those in minor D minor or the like", Set(firstKeys).count <= 2 && firstKeys.first == "G", "\(Set(firstKeys))")
    expect("whole tunes: from memory each time in another key, on another day", late == 0, "\(late); \(keysOf.values.filter { $0.count > 2 }.prefix(3).map { $0.map(\.name) })")
    expect("the easy kinds come before the others", order[0] == 0 && order[1] <= order[7] && order[2] <= order[7] && order[3] <= order[4], "\(order)")
    course.flush()
    expect("the file of Playing by ear is as it was", try! Data(contentsOf: file) == before)
    let again = Course(.shift, settings, folder)
    expect("opened again it is the same", again.items(.known) == course.items(.known) && !course.items(.known).isEmpty, "\(course.items(.known).count) known")
    // What is left out is left out.
    var few = Settings(); (few.shifted.limited, few.shifted.kinds) = (true, [.phrase])
    course.adopt(few)
    expect("only phrases, when only they are chosen", Set(course.path.compactMap(Quiz.kind)) == [.phrase])
}
@MainActor func older() {
    // A course folder and settings from before this training: nothing of them changes, and it begins as a new one.
    let folder = root.appending(path: "older"), old = Course(.byEar, Settings(), folder)
    old.settled([])
    for _ in 0..<30 { old.answer(heard: old.next(), right: true, seconds: 2) }
    old.flush()
    let file = folder.appending(path: "byEar.json"), before = try! Data(contentsOf: file), new = Course(.shift, Settings(), folder)
    expect("an older install: this training begins untouched, the others stay", new.isUntouched && (try! Data(contentsOf: file)) == before)
    var plain = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(Settings())) as! [String: Any]
    for name in ["shifted", "autoShift", "shiftRule", "shiftOrder"] { plain[name] = nil }
    (plain["hidden"], plain["practiceWithout"], plain["errors"]) = (["byEar"], ["leads"], 7)
    let settings = try! Settings(saved: JSONSerialization.data(withJSONObject: plain))
    expect("settings from before it: what was set stays, this one has its own first values", settings.errors == 7 && settings.hidden == ["byEar"] && settings.practiceWithout == ["leads"] && settings.shifted == Settings().shifted && settings.shifted.help == 3 && settings.shifted.kinds == Set(kinds) && settings.autoShift)
    plain["practiceWithout"] = ["byEar"]
    let without = try! Settings(saved: JSONSerialization.data(withJSONObject: plain))
    var off = without
    off.practiceWithout = ["shift"]
    expect("in Automatic practice each of the two has its own switch", without.practiceWithout == ["byEar"] && (try! Settings(saved: JSONEncoder().encode(without))).practiceWithout == ["byEar"] && (try! Settings(saved: JSONEncoder().encode(off))).practiceWithout == ["shift"])
    // It waits for the first phrases of Playing by ear.
    UserDefaults.standard.register(defaults: ["checkUp": true])
    let tunes = Course(.byEar, Settings(), root.appending(path: "wait")), own = Course(.shift, Settings(), root.appending(path: "wait"))
    let before2 = Practice.waits(.shift, [.byEar: tunes, .shift: own])
    tunes.settled(["melody:1"])
    expect("Automatic practice: it waits until phrases go well in their own key, and not where that training is off", before2 && !Practice.waits(.shift, [.byEar: tunes, .shift: own]) && !Practice.waits(.shift, [.shift: own]))
}
/// Check-ups of players who can do this up to a kind.
@MainActor func checkUps() {
    UserDefaults.standard.register(defaults: ["checkUp": true])
    var firm: [Int] = []
    for (name, can) in [("nothing", [Quiz.Kind]()), ("known tunes and phrases", [.familiar, .phrase]), ("all", kinds)] {
        let course = Course(.shift, Settings(), root.appending(path: "check-up \(name)"))
        course.begin()
        var questions = 0, asked: Set<Quiz.Kind> = []
        while course.isPlacing, questions < 200 {
            let item = course.next(), kind = Quiz.kind(item)!
            (questions, _) = (questions + 1, asked.insert(kind))
            course.answer(heard: item, right: can.contains(kind), seconds: 3)
        }
        firm.append(course.path.filter(course.isFirm).count)
        expect("a check-up of someone who can do \(name): \(questions) questions, \(firm.last!) items taken as learned", !course.isPlacing && questions < 40 && asked.allSatisfy { !$0.isWhole } && course.path.filter(course.isFirm).allSatisfy { can.contains(Quiz.kind($0)!) })
    }
    expect("the more is known the more is taken as learned", firm[0] == 0 && firm[1] > 0 && firm[2] > firm[1], "\(firm)")
}
MainActor.assumeIsolated { weeks(); older(); checkUps() }
try? FileManager.default.removeItem(at: root)
print(bad == 0 ? "all right" : "\(bad) BAD")
exit(bad == 0 ? 0 : 1)
