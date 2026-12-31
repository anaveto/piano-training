// Playing by ear against the real SightReader and Passage, as a keyboard plays it by time.
//   tools/session/build.sh OUT tools/check-byear.swift; beside OUT the folder `data` (Engraver.swift) and the *.leads; HOMEDIR=an empty folder OUT
import Foundation

var bad = 0
func expect(_ name: String, _ ok: Bool, _ more: String = "") { if !ok { bad += 1 }; print(ok ? "ok  " : "BAD ", name, more) }
typealias Plan = ([Hit], Passage) -> [Hit]
/// What is checked here goes in time: free tempo, as it is at first, is off. That one has RuleTests/SeekTests.swift and check-seeking.swift. Playing by ear asks for melodies alone: whole tunes are asked by EarTrainer, not by the reader.
@MainActor func inTime() -> Settings { var own = Settings(); (own.byEar.isFree, own.heard.isFree, own.byEar.kinds, own.byEar.limited) = (false, false, [.melody], true); return own }
struct Run { let r: SightReader, st: Statistics, hand: Hand, course: Course }

@MainActor func begin(_ level: Int, _ tempo: Int = 90, exact: Bool = false, alone: Bool = false, automatic: Bool = false, stays: Bool = false, _ plan: Plan? = nil) -> Run {
    var settings = inTime()
    (settings.autoByEar, settings.byEar.chosen, settings.byEar.tempo, settings.byEar.exact) = (automatic, ["melody:\(level)"], tempo, exact)
    // One wrong note is below it, however long the phrase.
    if stays { (settings.practiceLow, settings.practiceHigh) = (95, 100) }
    let (r, _, st, hand) = session(.byEar, settings)
    if !alone { r.course.phraseWasRight() }
    var planned: Set<Int> = []
    if let plan { hand.change = { n, _, _, _ in planned.insert(n).inserted ? plan(exact2(r.passages[n]), r.passages[n]) : [] } }
    r.start(settings, waiting: false)
    return Run(r: r, st: st, hand: hand, course: r.course)
}
@MainActor func exact2(_ p: Passage) -> [Hit] { exact(p) }
/// The phrase before the exercise of this number comes again.
@MainActor func again(_ r: SightReader, _ number: Int = 2) -> Bool { r.repeated != nil || r.asked[number].map { $0.time > 1 || $0.question.notes == r.asked[number - 1]?.question.notes && $0.question.key == r.asked[number - 1]?.question.key } ?? false }
@MainActor func finish(_ run: Run, _ answered: Int) { run.hand.go(Clock.now + 240) { run.r.answered >= answered || run.r.phase == .stopped } }
/// What the page tells of what is asked: the notes that stand there, but for the first ones where they are given, and the names of chords before all of it was found.
@MainActor func told(_ p: Passage) -> Int {
    let given = p.tapping?.shown ?? 0, isRight = p.isPlayed && p.score.points == Double(p.score.count) && p.extras.isEmpty
    return p.piece.notes.indices.filter { (p.isSeen($0) || p.shown($0) != nil) && p.piece.notes[$0].start >= given }.count + p.shownExtras.count + (isRight ? 0 : p.symbols.filter { $0.name != " " }.count)
}
/// What came: heard, in free tempo, with the beat; and whether anything of it was told.
@MainActor func way(_ r: SightReader) -> String {
    r.passages[..<r.answered].map { $0.tapping?.isHeard == true ? "heard" : ($0.isPractice ? "free" : "beat") + (told($0) > 0 ? " with \(told($0)) notes" : "") }.joined(separator: ", ")
}
@MainActor func rest(_ p: Passage) -> Piece.Note? { let first = p.piece.notes.filter { $0.key > 0 }.map(\.start).min()!, last = p.piece.notes.filter { $0.key > 0 }.map(\.start).max()!; return p.piece.notes.first { $0.key == 0 && $0.staff == 0 && $0.start > first && $0.start < last && $0.end > $0.start } }

@MainActor func go() {
    settle()
    // MARK: The phrases
    var metres: [String: Int] = [:], unwritten = 0, all = 0
    for level in 1...Phrase.levels {
        let own = Phrase.all(level, minor: false) + Phrase.all(level, minor: true)
        func share(_ test: (Phrase) -> Bool) -> String { "\(100 * own.filter(test).count / max(1, own.count)) %" }
        print("level \(level): \(own.count) phrases; rests", share { zip($0.notes, $0.notes.dropFirst()).contains { $0.start + $0.length < $1.start } }, "upbeats", share { $0.upbeat > 0 }, "triplets", share { $0.notes.contains { $0.start % 30 != 0 } }, "off the beat", share { own in own.notes.contains { $0.start % own.time.beat != 0 } })
        // The last note at 80 % is less than 0.2 s late.
        print("    too short to tell 80 % of the tempo: at 160", share { Double($0.notes.last!.start) / 480 * 60 / 160 < 0.8 }, "at 90", share { Double($0.notes.last!.start) / 480 * 60 / 90 < 0.8 })
        for one in own.shuffled().prefix(5) { print("    \(one.time.beats)/\(one.time.unit)\(one.upbeat > 0 ? " upbeat \(one.upbeat)" : "")", one.notes.map { "\($0.semitones)@\($0.start):\($0.length)" }.joined(separator: " ")) }
        for (index, one) in Phrase.all(level, minor: false).enumerated() where index % 7 == 0 {
            all += 1
            metres["\(one.time.beats)/\(one.time.unit)", default: 0] += 1
            guard let question = Question("melody:\(level)", in: MusicKey(rawValue: 7), tempo: 90, given: true, phrase: index), let sheet = question.sheet(tempo: 90), let piece = try? sheet.engraved(theEngraver, flows: true).piece else { unwritten += 1; continue }
            // What is written sounds as the phrase does, ties joined.
            var line: [(Int, Int, Int)] = []
            for note in piece.notes.filter({ $0.key > 0 && $0.end > $0.start }).sorted(by: { $0.start < $1.start }) { line.append((note.key, note.start, note.end)) }
            let asked = zip(question.notes, one.notes).map { ($0, $1.start, $1.start + $1.length) }
            if line.count != asked.count || !zip(line, asked).allSatisfy({ $0.0 == $1.0 && abs($0.1 - $1.1) < 2 && abs($0.2 - $1.2) < 2 }) || piece.upbeat != one.upbeat { unwritten += 1; if unwritten < 4 { print("    not as asked:", line, asked, piece.upbeat, one.upbeat) } }
        }
    }
    // The first note stands there, and no beam, slur or tie tells what follows; with all of them seen each stands there.
    var beams = 0, telling = 0
    for level in 3...Phrase.levels { for index in 0..<6 {
        guard let piece = try? Question("melody:\(level)", in: MusicKey(rawValue: 7), tempo: 90, given: true, phrase: index)?.sheet(tempo: 90)?.engraved(theEngraver, flows: true).piece else { continue }
        let own = piece.notes.indices.filter { piece.notes[$0].key > 0 }, first = own.map { piece.notes[$0].start }.min()!, secret = Set(own.filter { piece.notes[$0].start > first })
        for line in piece.lines {
            // The brace stands before the staves.
            for shape in line.shapes where shape.note == -1 && shape.points.map({ Int($0.x) }).max()! > line.heads.map(\.x).min() ?? .max {
                beams += 1
                let low = shape.points.map(\.x).min()!, high = shape.points.map(\.x).max()!
                // A tie of the first note itself tells nothing else.
                let isOver = line.heads.contains { secret.contains($0.note) && Double($0.x) + 420 >= low && Double($0.x) <= high }
                if (piece.hidden(at: shape, in: line, line.heads, secret) != nil) != isOver || piece.hidden(at: shape, in: line, line.heads, []) != nil { telling += 1 }
            }
        }
    } }
    expect("no beam over hidden notes: \(beams) beams and curves", beams > 20 && telling == 0, "\(telling) stand there")
    expect("written as they sound: \(all) phrases", unwritten == 0, "\(unwritten) are not; metres \(metres)")

    // MARK: Judged
    let second: (Passage) -> Double = { p in exact(p).map(\.on).sorted()[1] }
    let plans: [(String, Bool?, Plan)] = [
        ("all right", true, { h, _ in h }),
        ("another octave", true, { h, _ in h.map { Hit(key: $0.key + 12, on: $0.on, off: $0.off) } }),
        ("a little detached", true, { h, p in h.map { Hit(key: $0.key, on: $0.on, off: $0.off - min(0.4, 0.2 * ($0.off - $0.on), 96 * p.tick)) } }),
        ("wrong lengths", false, { h, _ in h.map { Hit(key: $0.key, on: $0.on, off: $0.on + 0.25 * ($0.off - $0.on)) } }),
        ("a rest left out", false, { h, p in rest(p).map { r in h.map { let by = $0.on >= p.start + Double(r.end) * p.tick - 0.01 ? Double(r.end - r.start) * p.tick : 0; return Hit(key: $0.key, on: $0.on - by, off: $0.off - by) } } ?? [] }),
        ("at 80 %", false, { h, p in h.map { Hit(key: $0.key, on: p.start + ($0.on - p.start) / 0.8, off: p.start + ($0.off - p.start) / 0.8) } }),
        ("300 ms early", false, { h, _ in h.map { Hit(key: $0.key, on: $0.on - 0.3, off: $0.off - 0.3) } }),
        ("a wrong note", false, { h, p in h.map { $0.on == second(p) ? Hit(key: $0.key + 1, on: $0.on, off: $0.off) : $0 } }),
        ("a note left out", false, { h, p in h.filter { $0.on != second(p) } }),
        ("nothing", nil, { _, _ in [] })]
    func plan(_ name: String) -> Plan { plans.first { $0.0 == name }!.2 }
    var passed: [String] = []
    let kinds: [(String, (Sheet) -> Bool)] = [("3/4", { $0.bars[0].time!.beats == 3 && $0.bars[0].time!.unit == 4 }), ("6/8", { $0.bars[0].time!.beats == 6 && $0.bars[0].time!.unit == 8 }),
        ("an upbeat", { $0.bars[0].ticks != nil }), ("a rest", { sheet in
            let all = sheet.bars.flatMap { $0.voices[0].events.map(\.pitches.isEmpty) }
            return zip(all, all.dropFirst()).contains { !$0 && $1 } && all.lastIndex(of: false)! > all.firstIndex { $0 && !all[0] } ?? .max
        })]
    var cases = [1, 3, 6, 12].flatMap { level in [50, 160].flatMap { tempo in plans.map { (level, tempo, "", $0) } } }
    for (kind, _) in kinds { for tempo in [50, 160] { cases += plans.map { (6, tempo, kind, $0) } } }
    var met: [String: Int] = [:]
    // Three quick notes at 80 % come hardly later than any note may: the last one has to be late by twice what is allowed, or nobody could tell.
    func isLong(_ p: Passage, _ allowed: Int) -> Bool { 0.25 * Double(p.piece.notes.filter { $0.key > 0 }.map(\.start).max()!) * p.pace >= 2 * Double(allowed) / 1000 }
    for (level, tempo, kind, (name, isRight, plan)) in cases {
        var run = begin(level, tempo, plan)
        let fits = kinds.first(where: { $0.0 == kind })?.1
        // A key that is struck again has to come up before: not of too many notes.
        func isStruckAgain(_ p: Passage) -> Bool { let keys = p.piece.notes.filter { $0.key > 0 }.sorted { $0.start < $1.start }.map(\.key); return zip(keys, keys.dropFirst()).filter { $0 == $1 }.count * 4 >= keys.count }
        // A rest that is hardly longer than any note may be early is no fault when it is left out.
        func isHeard(_ p: Passage, _ allowed: Int) -> Bool { rest(p).map { Double($0.end - $0.start) * p.pace >= 2 * Double(allowed) / 1000 } ?? true }
        func isFit() -> Bool { fits?(run.r.asked[1]!.sheet) != false && (name != "at 80 %" || isLong(run.r.passages[1], run.r.settings.timing)) && (name != "a rest left out" || isHeard(run.r.passages[1], run.r.settings.timing))
            && (name != "wrong lengths" || !isStruckAgain(run.r.passages[1])) }
        for _ in 0..<3000 where !isFit() { run = begin(level, tempo, plan) }
        guard isFit() else { expect("a phrase\(kind.isEmpty ? "" : " with \(kind)") for \(name)", false); continue }
        if fits != nil { met[kind, default: 0] += 1 }
        finish(run, 2)
        let p = run.r.passages[1], asked = run.st.session(.byEar).values.reduce(Tally(), +), time = run.r.asked[1]!.sheet.bars[0].time!
        if name == "a rest left out", rest(p) == nil { print("--   level \(level) at \(tempo) \(name): the phrase has none"); continue }
        // From the lower end of the range on the next one comes, also where a note is missing and it does not count as right.
        let stays = again(run.r), share = p.score.count == 0 ? 0 : p.score.points / Double(p.score.count), got = asked.points == 1
        let want = isRight == true
        if got, isRight == false { passed.append("level \(level) at \(tempo) \(name) \(Int(100 * share)) %") }
        let isIt: Bool = isRight == nil ? asked.count == 0 && stays : got == want && asked.count == 1 && stays == (AtSight.percent(share) < run.r.settings.bars.first)
        expect("level \(level) at \(tempo) \(time.beats)/\(time.unit)\(p.piece.upbeat > 0 ? " upbeat" : "") \(name)", isIt, "\(summary(p)); course \(asked.points)/\(asked.count); \(row(p))")
    }
    print("forced: \(met)")
    print("right, but should not be: \(passed)")
    do {
        let run = begin(3, 90, exact: true, plan("another octave"))
        finish(run, 2)
        expect("another octave where the right one is asked for", again(run.r), summary(run.r.passages[1]))
    }
    // MARK: Until enough of it is right
    do {
        let run = begin(3, 90, stays: true, plan("a wrong note")), r = run.r
        finish(run, 10)
        let same = r.asked.filter { $0.key < 10 }.allSatisfy { $0.value.question.notes == r.asked[1]!.question.notes }, tally = run.st.session(.byEar).values.reduce(Tally(), +)
        expect("a wrong one stays: \(way(r))", way(r) == "heard, beat, heard, free, heard, beat, heard, free, heard, beat" && same)
        expect("only the first answer counts", tally.count == 1, "\(tally.count)")
        run.hand.change = { _, _, _, hit in [hit] }
        finish(run, 14)
        run.hand.go(Clock.now + 6) { r.passages.count > 15 }
        expect("perfect once, another one comes", r.asked[13]?.question.notes == r.asked[1]!.question.notes && r.asked[15]?.time == 1 && r.asked[15]?.question.notes != r.asked[1]!.question.notes)
    }
    // MARK: Notes alone
    do {
        let run = begin(1, alone: true), r = run.r
        expect("the first phrase of all: no beat", r.passages[1].isFree && !r.passages[1].isPractice)
        finish(run, 2)
        expect("its notes are right: counted", !again(r) && run.st.session(.byEar).values.reduce(Tally(), +).points == 1, summary(r.passages[1]))
        run.hand.go(Clock.now + 60) { r.passages.count > 3 }
        let after = r.passages.count > 3 && !r.passages[3].isFree
        finish(run, 4)
        expect("from then on with the beat", after && r.passages[3].isScheduled, summary(r.passages[min(3, r.passages.count - 1)]))
        run.course.answer(heard: "melody:1", right: false, seconds: 1)
        expect("a wrong one brings notes alone not back", !run.course.countsNotesAlone("melody:1"))
    }
    // MARK: Pause
    for (name, stop) in [("listening", 0.5), ("count-off", -0.5), ("playing", 0.4)] {
        let run = begin(3, 90), r = run.r
        run.hand.go(Clock.now + 60) { name == "listening" ? Clock.now > r.passages[0].start + stop : r.passages[1].isScheduled && Clock.now > r.passages[1].start + stop }
        r.pause()
        let playing = r.playing, from = r.from
        Clock.now += 3
        r.resume(); run.hand.again()
        finish(run, 2)
        expect("a pause while \(name), then on", (name == "listening" ? playing == 0 && from == 0 : playing == 1) && !again(r), "from \(from) of \(playing); \(summary(r.passages[1]))")
    }
    page()
    rows(second)
    // MARK: The check-up
    do {
        let run = begin(1, alone: true, automatic: true), r = run.r
        expect("the check-up: with the beat", run.course.isPlacing && !r.passages[1].isFree)
        run.hand.change = { _, _, _, h in [Hit(key: h.key + 1, on: h.on, off: h.off)] }
        finish(run, 2)
        expect("a wrong one is not heard again", !again(r))
        run.hand.go(Clock.now + 30) { r.passages.count > 3 }
        let before = r.passages.count
        r.pass()
        expect("I don't know: goes on", r.phase == .stopped || r.passages.count >= 3, "\(before) stood, \(r.passages.count) stand, \(r.phase); \(run.st.session(.byEar).values.reduce(Tally(), +).count) answers")
    }
}
/// What the page shows of everything asked with a beat, in each round: the struck keys, each right or wrong, and nothing of what is asked.
@MainActor func page() {
    let keys = MusicKey(rawValue: 7), rows: [(String, Question?)] = [("a melody", nil), ("3 notes", Question(row: [60, 64, 62]))] + ["voices:3", "bass:ii7-V7-Imaj7*2", "progression:I-V-vi-IV", Quiz.items.first { Quiz.kind($0) == .mode }!].map { ($0, Question($0, in: keys, tempo: 90, given: true)) }
    for (name, question) in rows { for ticks in [false, true] {
        var settings = inTime()
        (settings.autoByEar, settings.byEar.chosen, settings.autoNotes, settings.duration, settings.spacing, settings.earMetronome) = (false, ["melody:3"], false, 0.5, 0.25, ticks)
        (settings.practiceLow, settings.practiceHigh) = (95, 100)
        let (r, player, _, hand) = session(question == nil ? .byEar : .notes, settings)
        r.course.phraseWasRight()
        // Every third key a half step too high.
        var sum = 0, struck: [Int: [(key: Int, isRight: Bool)]] = [:]
        hand.change = { number, _, _, hit in sum += 1; let isRight = sum % 3 != 0; struck[number, default: []].append((hit.key + (isRight ? 0 : 1), isRight)); return [Hit(key: hit.key + (isRight ? 0 : 1), on: hit.on, off: hit.off)] }
        var most = 0, blind = 0
        if let question { r.ask(question, settings, isNew: false) } else { r.start(settings, waiting: false) }
        // Looked at all the time, not only when it is over.
        for _ in 0..<4000 where r.phase != .stopped && r.answered < 10 {
            hand.go(Clock.now + 0.25) { false }
            let shown = r.passages[r.playing]
            most = max(most, r.passages.map(told).max()!)
            if shown.isFree || !ticks, r.rows.contains(where: { $0.passage === shown && r.position(in: $0) != nil }) { blind += 1 }
        }
        let played = r.passages.indices.filter { $0 < r.answered && r.passages[$0].tapping?.isHeard == false }
        var odd: [String] = []
        for number in played {
            let p = r.passages[number], own = p.isFree ? p.piece.notes.filter { $0.key > 0 && $0.end > $0.start && p.hand ?? $0.staff == $0.staff }.map { (key: $0.key, isRight: true) } : struck[number] ?? [], there = p.presses.map(\.pressed).sorted()
            if there != own.map(\.key).sorted() { odd.append("\(number): \(there) of \(own.map(\.key).sorted())") }
            // Without a beat only what is certain has a colour.
            if !p.isFree { for (press, hit) in zip(p.presses.sorted { ($0.tick, $0.pressed) < ($1.tick, $1.pressed) }, own) where own.map(\.key).count == Set(own.map(\.key)).count && !own.contains(where: { $0.key == press.pressed && $0.isRight == (p.mark(press) != .wrong) }) { odd.append("\(number): \(press.pressed) is \(p.mark(press).map { "\($0)" } ?? "nothing"), \(hit)") } }
        }
        expect("\(name), \(ticks ? "with" : "without") the metronome: the page shows what was struck in \(played.count) rounds, right and wrong, and nothing of what is asked", played.count >= 3 && most == 0 && odd.isEmpty, "told \(most); \(odd.prefix(4))")
        // Ticks between the first and the last beat of what is heard and played: none but those of the count-offs.
        let spans = r.passages[..<r.answered].filter { !$0.isFree }.map { ($0.start + 0.05, $0.start + $0.sounds($0.piece.ticks) * $0.pace - 0.05) }, inside = player.clicks.filter { own in spans.contains { own.at > $0.0 && own.at < $0.1 } }.count, before = player.clicks.count - inside
        expect("\(name): \(inside) ticks while it is heard and played, \(before) at the count-offs, the place marked \(blind) times where it should not be", (ticks ? inside > 0 : inside == 0) && before > 0 && blind == 0)
    } }
    // In free tempo each key has its color, also where it was certain only later: a search for the first key, a wrong one in the middle, and all of it once more.
    var bare = 0, unlike: [String] = [], all = 0
    for level in 1...Phrase.levels { for index in 0..<8 {
        guard let piece = try? Question("melody:\(level)", in: keys, tempo: 90, given: true, phrase: index)?.sheet(tempo: 90)?.engraved(theEngraver, flows: true).piece else { continue }
        var tapping = Passage.Tapping(share: 100, isByEar: true, isCopied: true); (tapping.secret, tapping.isMovable) = (Set(piece.notes.indices), true)
        let p = Passage(piece, Settings(), tempo: 90, hand: nil, caption: "", item: "melody:\(level)", extract: ("", "", 0), tapping: tapping).practice(isFree: true, keepsSecret: true, round: "")
        p.free()
        let own = piece.notes.filter { $0.key > 0 && $0.end > $0.start }.sorted { $0.start < $1.start }.map(\.key), wrong = (own[0] - 6 ..< own[0]).filter { !own.contains($0) }.prefix(2), half = own.count / 2, off = own[half] + 1
        let struck = wrong.map { ($0, false) } + own[..<half].map { ($0, true) } + (own.contains(off) ? [] : [(off, false)]) + own[half...].map { ($0, true) } + own.map { ($0, true) }
        for (number, one) in struck.enumerated() { let time = 0.5 * Double(number + 1); p.add(press: one.0, at: time, as: p.follow(p.own(one.0, at: time), at: time, velocity: 60)) }
        all += struck.count; bare += p.presses.filter { p.mark($0) == nil }.count
        for (press, one) in zip(p.presses, struck) where p.mark(press) != nil && (p.mark(press) == .right) != one.1 { unlike.append("level \(level), \(index): \(one.0) \(p.mark(press)!)") }
    } }
    expect("free tempo: of \(all) keys \(bare) have no color, \(unlike.count) have another than they are meant", bare == 0 && 100 * unlike.count <= 2 * all, "\(unlike.prefix(6))")
    // What the version before kept: the click of reading stays, by ear it is off; the beats that were set stay; who had turned the first note off never has it.
    for (given, first) in [(true, Quiz.First.start), (false, .never)] {
        let old = try! Settings(saved: Data("{\"cursor\":\"Beat by beat\",\"metronome\":true,\"gapSame\":4,\"gap\":8,\"countdown\":4,\"solo\":{\"writes\":true},\"heard\":{\"given\":\(given)},\"byEar\":{\"given\":\(given)}}".utf8))
        expect("settings of the version before, the first note \(given ? "on" : "off"): \(old.byEar.first.rawValue)", old.metronome && !old.earMetronome && (old.gapSame, old.gap, old.countdown) == (4, 8, 4) && !old.solo.writes && old.byEar.first == first && old.heard.first == first)
        let kept = try! Settings(saved: JSONEncoder().encode({ var own = old; (own.earMetronome, own.solo.writes, own.byEar.first) = (true, true, .always); return own }()))
        expect("what is chosen from then on stays", kept.earMetronome && kept.solo.writes && kept.byEar.first == .always)
    }
    // The first note, at the very beginning alone; tied, it has two heads.
    for (first, want) in [(Quiz.First.start, [1, 0]), (.always, [1, 1]), (.never, [0, 0])] {
        var settings = inTime()
        (settings.autoByEar, settings.byEar.chosen, settings.byEar.first) = (false, ["melody:1"], first)
        let (r, _, _, hand) = session(.byEar, settings)
        r.start(settings, waiting: false)
        hand.go(Clock.now + 400) { r.passages.count > 3 }
        let own = [1, 3].map { number in let p = r.passages[number]; return p.piece.notes.indices.filter { p.isSeen($0) && p.piece.notes[$0].end > p.piece.notes[$0].start }.count }
        expect("the first note \(first.rawValue): \(own) stand there in the first phrase and in the one after it", own == want)
    }
}
/// The rows of Notes and chords by ear.
@MainActor func rows(_ second: @escaping (Passage) -> Double) {
    let c = MusicKey(rawValue: 7), a = MusicKey(rawValue: 22)
    var unwritten: [String] = [], count = 0
    for item in Quiz.items where Quiz.kind(item)!.hasBeat && Quiz.kind(item) != .melody { for key in [c, a, MusicKey(rawValue: 3)] {
        guard let own = Question(item, in: key, tempo: 90, given: true) else { continue }
        count += 1
        // Written, it sounds as the app played it before.
        let old = Set(own.sounds.map { "\($0.key) \(Int(($0.on * 1.5 * 480).rounded()))" })
        guard let piece = try? own.sheet(tempo: 90)?.engraved(theEngraver, flows: true).piece else { unwritten.append(item); continue }
        if Set(piece.notes.filter { $0.key > 0 && $0.end > $0.start }.map { "\($0.key) \($0.start)" }) != old { unwritten.append("\(item) sounds otherwise") }
    } }
    expect("\(count) rows are written as they sounded", unwritten.isEmpty, "\(unwritten.prefix(5)) \(unwritten.count)")
    @MainActor func ask(_ question: Question, isNew: Bool = false, exact: Bool = false, stays: Bool = false, _ plan: Plan?) -> (r: SightReader, st: Statistics, hand: Hand, player: Player) {
        var settings = inTime()
        (settings.autoNotes, settings.heard.exact, settings.duration, settings.spacing) = (false, exact, 0.5, 0.25)
        if stays { (settings.practiceLow, settings.practiceHigh) = (95, 100) }
        let (r, player, st, hand) = session(.notes, settings)
        var planned: Set<Int> = []
        if let plan { hand.change = { n, _, _, _ in planned.insert(n).inserted ? plan(exact2(r.passages[n]), r.passages[n]) : [] } }
        r.ask(question, settings, isNew: isNew)
        return (r, st, hand, player)
    }
    func item(_ kind: String) -> Question { Question(kind, in: c, tempo: 90, given: true)! }
    let wrong: Plan = { h, p in h.map { $0.on == second(p) ? Hit(key: $0.key + 1, on: $0.on, off: $0.off) : $0 } }, slow: Plan = { h, p in h.map { Hit(key: $0.key, on: p.start + ($0.on - p.start) / 0.8, off: p.start + ($0.off - p.start) / 0.8) } }
    let short: Plan = { h, _ in h.map { Hit(key: $0.key, on: $0.on, off: $0.on + 0.25 * ($0.off - $0.on)) } }, up: Plan = { h, _ in h.map { Hit(key: $0.key + 12, on: $0.on, off: $0.off) } }
    // The lowest note of each chord goes on top.
    let turned: Plan = { h, _ in Dictionary(grouping: h, by: \.on).values.flatMap { all in let low = all.map(\.key).min()!; return all.map { Hit(key: $0.key == low && all.count > 1 ? $0.key + 12 : $0.key, on: $0.on, off: $0.off) } } }
    let fifth: Plan = { h, p in h.map { $0.on == second(p) ? Hit(key: $0.key + 7, on: $0.on, off: $0.off) : $0 } }
    let all: [(String, Question, [(String, Bool, Plan)])] = [
        ("3 notes", Question(row: [60, 64, 62]), [("in another octave", false, up)]), ("5 low notes", Question(row: [48, 45, 52, 50, 43]), []), ("a scale", item(Quiz.items.first { Quiz.kind($0) == .mode }!), [("in another octave", true, up)]),
        ("two voices", item("voices:3"), [("in another octave", true, up)]), ("two voices, one moving", item("voices:6"), []), ("a bass line", item("bass:ii7-V7-Imaj7*2"), [("a fifth for the root", false, fifth), ("in another octave", true, up)]),
        ("a progression", item("progression:I-V-vi-IV"), [("in another position", true, turned), ("in another octave", true, up)])]
    for (name, question, more) in all {
        for (what, isRight, plan) in [("all right", true, { h, _ in h } as Plan), ("wrong lengths", false, short), ("at 80 %", false, slow), ("a wrong note", false, wrong)] + more {
            let (r, st, hand, _) = ask(question, plan)
            hand.go(Clock.now + 240) { r.answered >= 2 || r.phase == .stopped }
            let p = r.passages[1], share = p.score.points / Double(max(1, p.score.count))
            expect("\(name) \(what)", again(r) == (question.isRow ? !isRight : AtSight.percent(share) < r.settings.bars.first) && r.score.answers == 1 && r.score.right == (isRight ? 1 : 0), "\(Int(100 * share)) %; \(summary(p)); answers \(st.session(.notes).values.reduce(Tally(), +)); \(row(p))")
        }
        let (r, _, hand, player) = ask(question, stays: true, wrong)
        var ended = 0
        r.onEnd = { ended += 1 }
        let isHidden = r.passages[0].symbols.allSatisfy { $0.name == " " }
        hand.go(Clock.now + 400) { r.phase == .stopped }
        let last = r.passages.last!
        guard question.isRow else {
            // Never right: four tries with the beat, and it is handed back.
            expect("\(name): it stays for four tries", ended == 1 && r.score.answers == 1 && isHidden && way(r) == "heard, beat, heard, free, heard, beat, heard, free, heard, beat, heard, free, heard, beat", "ended \(ended); \(way(r))")
            let (other, _, player, _) = ask(question, stays: true, wrong)
            var isBack = 0
            other.onEnd = { isBack += 1 }
            player.go(Clock.now + 300) { other.readings.first?.runs == 2 }
            player.change = { _, _, _, hit in [hit] }
            player.go(Clock.now + 200) { other.phase == .stopped }
            expect("\(name): perfect at the third try, it is handed back", isBack == 1 && other.score.answers == 1 && other.readings.first?.runs == 3, "ended \(isBack); \(way(other)); \(summary(other.passages.last!))")
            continue
        }
        expect("\(name): three times, then handed back", ended == 1 && r.passages.count == 6 && told(last) == 0 && way(r) == "heard, beat, heard, beat, heard, beat" && r.score.answers == 1 && isHidden, "\(way(r)); \(r.passages.count) exercises, ended \(ended)")
        expect("\(name): the app plays all of it, three times", player.performed.count == 3 && player.performed.allSatisfy { $0.notes.count == question.sounds.count || question.isRow && $0.notes.count == question.notes.count }, "\(player.performed.map { $0.notes.count }) of \(question.sounds.count), as loud as \(Set(player.performed[0].notes.map { $0.velocity ?? 0 }).sorted())")
        let (same, _, again2, _) = ask(question, nil)
        again2.go(Clock.now + 60) { same.passages[1].isScheduled && Clock.now > same.passages[1].start + 0.3 }
        same.pause(); Clock.now += 2; same.resume(); again2.again()
        again2.go(Clock.now + 240) { same.phase == .stopped }
        expect("\(name): a pause while playing", same.score.right == 1 && same.passages.count == 2, summary(same.passages[1]))
    }
    // Playing by ear with whole tunes: after a melody the next one is drawn by the one who asked it, or a tune drawn here would be lost.
    for (automatic, isFree) in [(false, true), (true, true), (false, false), (true, false)] {
        var settings = Settings(), ended = 0
        (settings.autoByEar, settings.byEar.isFree, settings.byEar.chosen, settings.duration, settings.spacing) = (automatic, isFree, ["melody:1", "melody:2"], 0.5, 0.25)
        let (r, _, _, hand) = session(.byEar, settings)
        r.onEnd = { ended += 1 }
        r.ask(item("melody:1"), settings, isNew: false)
        hand.go(Clock.now + 200) { r.phase == .stopped || r.passages.count > 2 }
        expect("a melody that EarTrainer asks\(automatic ? ", automatic" : "")\(isFree ? "" : ", in time"): handed back after it", ended == 1 && r.passages.count == 2 && r.score.right == 1, "ended \(ended), \(r.passages.count) exercises; \(summary(r.passages.last!))")
    }
    do {
        let (r, st, hand, _) = ask(item("progression:I-V-vi-IV"), isNew: true, stays: true, wrong)
        hand.go(Clock.now + 200) { r.answered >= 6 }
        expect("a new one stays too, and nothing is counted: \(way(r))", r.score.answers == 0 && st.session(.notes).isEmpty && way(r) == "heard, beat, heard, free, heard, beat")
    }
    // A check-up asks what lies around a player's limit: one whose limit is near the rows is asked for one.
    for limit in 0..<40 {
        let (r, _, st, hand) = session(.notes, inTime())
        r.course.begin()
        guard let plan = r.course.placement?.plan, limit < plan.count else { return expect("the check-up asks for a row", false) }
        var ended = 0
        r.onEnd = { ended += 1 }
        var own = r.course.next()
        for _ in 0..<60 where r.course.isPlacing && Quiz.kind(own)?.hasBeat != true {
            let isRight = plan.firstIndex(of: r.course.kind(of: own))! <= limit
            if let note = Int(own) { r.course.answer([note], [isRight ? note : note + 1], seconds: 1) } else if let count = Int(own.dropFirst()), own.hasPrefix("x") { let row = (0..<count).map { 60 + $0 % 2 }; r.course.answer(row, isRight ? row : row.dropLast() + [64], seconds: 1) } else { r.course.answer(heard: own, right: isRight, seconds: 1) }
            own = r.course.next()
        }
        guard r.course.isPlacing, Quiz.kind(own)?.hasBeat == true else { continue }
        r.ask(item(own), inTime(), isNew: false)
        hand.go(Clock.now + 30) { Clock.now > r.passages[0].start + 0.5 }
        let placing = r.course.isPlacing
        r.pass()
        expect("the check-up: I don't know, and it is handed back", placing && ended == 1 && r.phase == .stopped && r.score.answers == 1 && r.score.right == 0, "\(own) placing \(placing), ended \(ended), \(st.session(.notes).values.reduce(Tally(), +))")
        return
    }
}
MainActor.assumeIsolated { go() }
print(bad == 0 ? "all checks passed" : "\(bad) bad")
exit(bad == 0 ? 0 : 1)
