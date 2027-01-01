// The player's own verdict on sheet music, messages between exercises, and what the pedals do, with a clock and a keyboard of their own: nothing shows
// before the verdict, the exercise counts by the app's or, where the player chooses so, by the player's, the next one is counted off after it.
//   tools/session/build.sh OUT tools/check-verdict.swift; HOMEDIR=(an empty folder) OUT, beside it what check-session.swift needs
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
nonisolated(unsafe) var failed = 0
nonisolated(unsafe) var lookedAt = 0
func expect(_ name: String, _ ok: Bool) { lookedAt += 1; if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name) }

@MainActor func piece(_ sheet: Sheet) -> Work { let own = Work(id: Pieces.newID(), sheet: sheet, source: .hand); Pieces.shared.save(own); return own }

/// What anything on the page would tell of an exercise that is not judged by the player yet.
@MainActor func leaks(_ own: Passage) -> [String] {
    let notes = own.piece.notes.indices
    return [notes.contains { own.shown($0) != nil } ? "a colour" : nil, own.extras.contains { own.isScored(at: $0.tick) } ? "a wrong key" : nil, own.scoreShown.count > 0 ? "the share" : nil,
            own.moved(with: theEngraver) != nil ? "the same as it was to be played" : nil].compactMap { $0 }
}

/// The share of the last exercise in the record.
@MainActor func lastShare(_ statistics: Statistics) -> Double? {
    statistics.notes.flush()
    let own = Mirror(reflecting: statistics.notes).children.first { $0.label == "folder" }?.value as? URL
    let files = (own.flatMap { FileManager.default.enumerator(at: $0, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } } ?? []).filter { $0.pathExtension == "jsonl" }.sorted { $0.path < $1.path }
    let lines = files.flatMap { (try? String(contentsOf: $0, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? [] }
    return lines.reversed().lazy.compactMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any])?["share"] as? Double }.first
}

/// As it is written: a note with a dot is let go early. Held to its end it is yellow, and with too many of them the app rightly says incorrect.
@MainActor func asWritten(_ r: SightReader) -> (Int, Int, Int, Hit) -> [Hit] {
    return { number, tick, key, hit in [Hit(key: hit.key, on: hit.on, off: isShort(r.passages[number], key, tick) ? (hit.on + hit.off) / 2 : hit.off)] }
}

/// Exercises one after the other: exact, with a wrong key, with a late note, one that was left alone; then the same where the player says something else
/// than the app, and that counts.
@MainActor func music(_ subject: Subject, isAutomatic: Bool, isCheckUp: Bool, tempo: Int, isFree: Bool = false, part: SightReader.Part? = nil, isJazz: Bool = false) {
    UserDefaults.standard.register(defaults: ["checkUp": isCheckUp]); Speeds.shared = Speeds(isKept: false); Shades.shared = Shades(isKept: false)
    var settings = Settings()
    (settings.verdictEverywhere, settings.tempo, settings.options.dynamics) = (true, tempo, .no)
    // What is looked for in free tempo is not asked about: its keys tell.
    settings.harmony.isFree = false
    (settings.autoKeys, settings.autoRhythm, settings.autoTechnique, settings.autoHarmony, settings.autoLeads, settings.autoTransposing) = (isAutomatic, isAutomatic, isAutomatic, isAutomatic, isAutomatic, isAutomatic)
    settings.readsFree = isFree
    if isJazz { (settings.reading.chosen, settings.levelHigh) = (Set(Library.shared.works.filter { $0.style == "Jazz and blues" }.map(\.place)), 50) }
    let name = "\(subject.title)\(isJazz ? ", jazz" : ""), \(isCheckUp ? "check-up" : isAutomatic ? "automatic" : "chosen")\(part == nil ? "" : ", a piece by itself")\(isFree || part?.isFree == true ? ", free tempo" : "") at \(tempo)"
    let isFree = isFree || part?.isFree == true
    let (r, _, statistics, hand) = session(subject, settings), own = r.verdict
    var odd: [String] = [], ways: [String] = [], shown = 0, overruled = 0
    var wrong: (number: Int, tick: Int, key: Int)?
    hand.step = 0.01
    var looked = 0.0
    r.start(settings, waiting: false, part: part)
    guard r.phase == .playing else { return expect("\(name): nothing to play", false) }
    if isFree {
        hand.go(Clock.now + 400) { own.isOpen || r.phase == .stopped || r.answered > 3 }
        expect("\(name): nothing is asked, \(r.answered) played", !own.isOpen && r.answered > 3 && !r.passages.prefix(r.answered).contains(where: \.isWithheld))
        return r.stop()
    }
    for turn in 0..<8 {
        let way = ["exact", "wrong", "late", "alone"][turn % 4], isMine = turn > 3
        wrong = nil
        hand.change = { number, tick, key, hit in
            guard !r.passages[number].isPractice else { return [hit] }
            switch way {
            case "wrong" where wrong == nil || wrong! == (number, tick, key):
                guard r.passages[number].piece.notes.contains(where: { $0.start > 0 }) == false || tick > 0 else { return [hit] }
                wrong = (number, tick, key)
                // Where any key counts, only one that is left out is a mistake.
                if r.passages[number].tapping?.split != nil { return [] }
                return [Hit(key: hit.key + 1, on: hit.on, off: hit.off)]
            case "late": return [Hit(key: hit.key, on: hit.on + 0.13, off: hit.off + 0.13)]
            case "alone": return []
            default: return asWritten(r)(number, tick, key, hit)
            }
        }
        let before = r.playing, begun = Clock.now
        hand.go(Clock.now + 400) {
            for number in r.answered..<r.passages.count where Clock.now > looked + 0.1 && !r.passages[number].isPractice && r.passages[number].tapping?.isHeard != true { odd += leaks(r.passages[number]).map { "\($0) shows in exercise \(number)" } }
            if Clock.now > looked + 0.1 { looked = Clock.now }
            return own.isOpen || r.phase == .stopped || way == "alone" && r.answered > before + 1
        }
        if r.phase == .stopped { ways.append("over"); break }
        if way == "alone" {
            if own.isOpen { odd.append("asked after \(Int(Clock.now - begun)) s of nothing played") }
            ways.append("alone, not asked")
            r.pause(); if own.isOpen { own.drop() }
            r.resume(); hand.again()
            continue
        }
        guard own.stage == .asked, let asked = r.atVerdict, r.phase == .paused else { odd.append("\(way): not asked after \(Int(Clock.now - begun)) s: \(r.phase), exercise \(r.playing), free \(r.passages[r.playing].isFree), waits at \(r.passages[r.playing].waiting ?? -1), wrong key \(wrong.map { "\($0.key) at \($0.tick)" } ?? "none")"); break }
        let report = r.report, accuracy = r.accuracy, answered = r.answered, playing = r.playing
        hand.go(Clock.now + 30)
        if own.stage != .asked || r.answered != answered || r.playing != playing { odd.append("goes on without a verdict") }
        if r.report != report || r.accuracy != accuracy { odd.append("the figures changed before the verdict") }
        if !leaks(asked).isEmpty { odd.append("while it asks: \(leaks(asked))") }
        if way == "exact", isMine {
            // Nothing was wrong, and the player says that a note in the middle was.
            let all = asked.piece.notes.indices.filter { asked.places(of: asked.piece.notes[$0].key + asked.shift).map(\.note).contains($0) }
            own.act(.left)
            if let note = all.isEmpty ? nil : all[all.count / 2] { own.mark(.init(note: note, tick: asked.piece.notes[note].start, staff: asked.piece.notes[note].staff)) }
            own.act(.confirm)
        } else if way == "wrong", !isMine, let wrong {
            own.act(.left)
            if own.stage != .marking { odd.append("Incorrect does not ask where") }
            // By the piano: the key as it is written, as often as it takes to come to its note. With swing that note sounds later than it is written.
            var steps = 0
            repeat { own.key(wrong.key); steps += 1 } while steps < 60 && !own.marks.contains { abs(asked.sounds($0.tick) - Double(wrong.tick)) < 1 }
            if own.marks.count != 1 { odd.append("\(own.marks.count) marks by the piano") }
            own.act(.confirm)
        } else { own.act(.right) }
        guard own.stage == .told, let judged = own.judged else { odd.append("no verdict of the app"); break }
        shown += 1
        let differs = judged.isCorrect != own.isCorrect
        if own.differs != differs { odd.append("the verdicts differ: \(own.differs)") }
        if r.answered != answered + (differs ? 0 : 1) { odd.append("\(r.answered - answered) exercises judged by one verdict\(differs ? ", before the player has chosen" : "")") }
        if differs, r.accuracy != accuracy { odd.append("the share changed before the player has chosen") }
        if r.report?.contains("% right") != true { odd.append("told without the share: \(r.report ?? "")") }
        if way == "exact", !judged.isCorrect { odd.append("exact, and the app says incorrect: \(asked.reasons.flatMap(\.info))") }
        if way == "wrong", isMine ? judged.isCorrect : judged.isCorrect || OwnVerdict.found(own.marks, judged, .beat) < 1 { odd.append("the wrong key was not found: \(own.said ?? "") \(own.marks) \(judged.mistakes)") }
        if asked.reasons.isEmpty != (judged.isCorrect && !judged.hasMore) { odd.append("reasons and verdict do not agree") }
        ways.append("\(way)\(asked.piece.lastSwing == 0 ? "" : ", swung") → \(own.said!)")
        let now = Clock.now, score = asked.score, says = own.isCorrect == true
        own.act(isMine && differs ? .left : .confirm)
        if r.answered < answered + 1 { odd.append("not counted") }
        if isMine, differs {
            overruled += 1
            let mine = asked.score, share = mine.points / Double(max(1, mine.count))
            if asked.isClean != says { odd.append("the player says \(says ? "correct" : "incorrect"), and it counts as \(asked.isClean ? "clean" : "a mistake: \(asked.reasons.flatMap(\.info))")") }
            if says, mine.count == 0 || share < 0.9999 || !asked.extras.isEmpty { odd.append("\(mine) where the player says correct") }
            if !says, asked.wrong != 1 || score.points - mine.points > 1.001 || score.points - mine.points < 0.4 { odd.append("\(mine) after \(score) with one note marked, \(asked.wrong) wrong") }
            if let last = lastShare(statistics), abs(last - share) > 0.001 { odd.append("\(share), and \(last) in the record") }
        }
        if r.phase == .stopped { ways.append("over"); break }
        guard r.phase == .playing, r.playing == playing + 1 else { odd.append("does not go on: \(r.phase), \(r.playing) after \(playing)"); break }
        let next = r.passages[r.playing]
        if !isFree, !next.isFree, next.tapping?.isHeard != true {
            // What is set is a time, in beats at 60 a minute.
            let seconds = next.start + next.sounds(0) * next.tick - now, least = Double(next.beats.span(next.beats.counted(settings.countdown, at: next.pace))) * next.pace
            if seconds < least - 0.01 { odd.append("counted off for \(seconds) s, not \(least)") }
        }
        hand.again()
    }
    r.stop()
    expect("\(name): \(shown) verdicts, \(overruled) by the player\(odd.isEmpty ? "" : "; " + Array(Set(odd)).sorted().prefix(6).joined(separator: "; ")) [\(ways.joined(separator: " | "))]", odd.isEmpty && shown >= 2)
}

/// A pause between the last note and the question, and leaving the page before the verdict.
@MainActor func pauses() {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    var settings = Settings(); (settings.verdictEverywhere, settings.options.dynamics) = (true, .no)
    let (r, _, _, hand) = session(.keys, settings)
    hand.change = asWritten(r)
    r.start(settings, waiting: false)
    hand.go(r.passages[0].end + 0.3)
    r.pause()
    expect("a pause just after the last note asks for the verdict", r.verdict.stage == .asked && r.atVerdict === r.passages[0] && r.passages[0].isWithheld)
    r.verdict.act(.right); r.verdict.act(.confirm); hand.again()
    let half = r.passages[1].start + (r.passages[1].end - r.passages[1].start) / 2
    hand.go(half); r.pause()
    expect("a pause within one shows nothing", leaks(r.passages[1]).isEmpty && !r.verdict.isOpen && r.phase == .paused)
    r.resume(); hand.again()
    hand.go(Clock.now + 200) { r.verdict.isOpen }
    let answered = r.answered
    r.verdict.drop(); r.stop()
    expect("left before the verdict: the exercise counts all the same", r.answered == answered + 1)
    // The verdicts differ, and the player goes, or was wrong only somewhere.
    for isLeft in [true, false] {
        let (r, _, _, hand) = session(.keys, settings)
        hand.change = asWritten(r)
        r.start(settings, waiting: false)
        hand.go(Clock.now + 200) { r.verdict.isOpen }
        guard let asked = r.atVerdict else { return expect("asked", false) }
        r.verdict.act(.left); r.verdict.act(.confirm)
        let before = asked.score, waits = r.verdict.differs && r.answered == 0
        if isLeft {
            r.verdict.drop(); r.stop()
            expect("left where the verdicts differ: it counts as the app says", waits && r.answered == 1 && asked.isClean && asked.score == before)
        } else {
            r.verdict.act(.left)
            expect("incorrect without a mark: one mistake, in no bar: \(asked.score) after \(before)", waits && r.answered == 1 && asked.wrong == 1 && asked.score == (before.points, before.count + 1) && asked.shares(asked.piece.begins + [asked.piece.ticks]).allSatisfy { ($0 ?? 1) > 0.9999 })
            r.stop()
        }
    }
}

/// The moments around the end of an exercise: a pause, a key, "I can't play this", what the app plays, and free tempo.
@MainActor func edges() {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    var settings = Settings(); (settings.verdictEverywhere, settings.options.dynamics) = (true, .no)
    typealias Change = (Int, Int, Int, Hit) -> [Hit]
    let nothing: Change = { _, _, _, _ in [] }
    do {
        let (r, player, _, hand) = session(.keys, settings)
        func strange(at time: Double) { hand.strike(Hit(key: 22, on: time, off: time + 0.1), at: time) }
        hand.change = nothing
        r.start(settings, waiting: false)
        hand.go(r.passages[0].end + 0.3); r.pause(); hand.go(Clock.now + 30)
        expect("a pause just after one that was left alone holds: \(r.phase), exercise \(r.playing)", !r.verdict.isOpen && (r.phase == .ready && r.playing == 1 || r.phase == .paused))
        // Sometimes the last beat of the one that was left alone comes again.
        if r.phase == .paused, r.playing == 0 { r.resume(); hand.again(); hand.go(Clock.now + 60) { r.phase == .ready } }
        hand.change = asWritten(r); r.resume(); hand.again()
        hand.go(r.passages[1].end + 0.3); strange(at: Clock.now)
        hand.go(Clock.now + 30) { r.verdict.isOpen }
        r.verdict.act(.right)
        expect("a key after the last bar is no mistake: \(r.verdict.said ?? "not asked")", r.verdict.judged?.isCorrect == true)
        guard let asked = r.atVerdict else { return }
        r.hear(asked, asWritten: true)
        let isHeard = r.hearing != nil, stops = player.stops
        r.verdict.act(.confirm); hand.again()
        expect("a recording ends where the music goes on", isHeard && r.hearing == nil && player.stops > stops && r.phase == .playing)
        hand.go(r.passages[2].start + r.passages[2].sounds(0) * r.passages[2].tick - 0.03); strange(at: Clock.now)
        hand.go(Clock.now + 200) { r.verdict.isOpen }
        r.verdict.act(.left); r.verdict.key(22); r.verdict.act(.confirm)
        expect("a key just before the first beat is found: \(r.verdict.said ?? "not asked")", r.verdict.said?.hasSuffix("Found 1 of 1.") == true)
        r.stop()
    }
    // The other hand is the app's, and the count is shorter than the wait for the verdict.
    do {
        var own = settings; (own.options.accompanied, own.options.hands, own.countdown, own.tempo) = (true, 0, 1, 60)
        let (r, player, _, hand) = session(.keys, own)
        r.start(own, waiting: false)
        hand.go(Clock.now + 200) { r.verdict.isOpen }
        let before = player.performed.count
        r.verdict.act(.right); r.verdict.act(.confirm); hand.again(); hand.go(r.passages[1].start + 1)
        expect("the app's part of the next one sounds after the verdict, not before: \(before), then \(player.performed.count)", r.passages[0].isPerformed && r.passages[1].isPerformed && before == 1 && player.performed.count == 2)
        r.stop()
    }
    UserDefaults.standard.register(defaults: ["checkUp": true])
    for isAlone in [false, true] {
        let (r, _, _, hand) = session(.keys, settings)
        r.start(settings, waiting: false)
        if isAlone { hand.change = nothing }
        let own = r.passages[r.playing]
        hand.go(own.end + 0.3); r.pass(); hand.change = asWritten(r); hand.again()
        let next = r.passages[r.playing]
        expect("I can't play this, just after one that was \(isAlone ? "left alone" : "played"): it is passed once", !r.verdict.isOpen && r.phase == .playing && next !== own && r.answered == r.playing)
        hand.go(Clock.now + 300) { r.verdict.isOpen }
        expect("the next one is asked about as always", r.atVerdict != nil && r.atVerdict?.isPlayed == true && r.atVerdict === r.passages[r.playing])
        r.stop()
    }
    UserDefaults.standard.register(defaults: ["checkUp": false])
    settings.readsFree = true
    do {
        let (r, _, _, hand) = session(.keys, settings)
        var isEnded = false
        (r.isOver, r.onEnd) = ({ _ in true }, { isEnded = true })
        r.start(settings, waiting: false)
        hand.go(Clock.now + 400) { r.verdict.isOpen || r.phase == .stopped }
        expect("free tempo: the time is over, and it ends without a verdict", isEnded && r.phase == .stopped && !r.verdict.isOpen)
    }
    settings.verdictEverywhere = false
    let (r, _, _, hand) = session(.keys, settings), notices = Notices.shared
    notices.dismiss(); _ = notices.gap(breakAfter: 0)
    (notices.settings, notices.breakAfter, notices.isAtWork) = (settings, 0, true)
    r.start(settings, waiting: false)
    notices.add(.init(id: "test", text: "test"))
    hand.go(Clock.now + 400) { notices.open != nil }
    expect("free tempo: a message comes between two exercises", notices.open != nil && r.playing == 1 && r.phase == .playing)
    r.stop(); notices.dismiss()
}

/// In real time, which goes on by itself meanwhile: the trainers around the reader wait by it.
@MainActor func wait(_ seconds: Double, until isDone: () -> Bool) {
    let end = Date.now + seconds, ahead = Clock.now - ProcessInfo.processInfo.systemUptime
    while Date.now < end, !isDone() { RunLoop.main.run(mode: .default, before: min(end, .now + 0.001)); Clock.now = ProcessInfo.processInfo.systemUptime + ahead }
}

/// What is heard and played back in its time by ear: three notes in a row (no `item`), a scale, two voices, a bass line, a progression, a melody. Nothing tells before the verdict; the
/// first answer counts, as the app says or as the player does, and what was not right comes again; one that is left at the verdict counts, too.
@MainActor func byEar(_ item: String?) {
    let kind = item.flatMap(Quiz.kind), subject = kind?.place == .byEar ? Subject.byEar : .notes
    var settings = Settings()
    (settings.verdictEverywhere, settings.options.dynamics, settings.autoNotes, settings.autoByEar, settings.asksNotes, settings.count, settings.firstWait) = (true, .no, false, false, item == nil, 3, 0.02)
    // In free tempo each key says at once whether it was right, and nobody is asked.
    settings[quiz: subject].isFree = false
    if let item, let kind { (settings[quiz: subject].kinds, settings[quiz: subject].chosen, settings[quiz: subject].spacing) = ([kind], [item], 0.02) }
    let (reader, player, statistics, _) = session(subject, settings), trainer = EarTrainer(player, statistics, reader.course), r = trainer.rows
    var odd: [String] = [], said: [String] = []
    trainer.enter(); trainer.start(settings)
    for way in ["right, says right", "wrong, says right, mine", "right, says wrong, mine", "right, says right", "wrong, says wrong", "right, says right", "wrong, says right", "alone", "right, says wrong", "right, left", "wrong, told and left"] {
        func wrong(_ what: String) { odd.append("\(way): \(what)") }
        wait(20) { r.phase == .playing }
        guard trainer.part == .rows, r.phase == .playing else { wrong("no question"); break }
        let hand = Hand(r, statistics), isRight = way.hasPrefix("right"), before = trainer.score, begin = r.playing
        var strange: (on: Double, key: Int, struck: Int)?, leaked: Set<String> = [], looked = 0.0
        hand.step = 0.01
        hand.change = { number, tick, key, hit in
            if way == "alone" { return [] }
            let own = r.passages[number]
            // Not the first note, which may tell in which octave it is played; and a key that belongs nowhere in it.
            if !isRight, strange == nil, exact(own).contains(where: { $0.on < hit.on - 0.01 }) {
                let there = Set(exact(own).map { $0.key % 12 } + (own.tapping?.tensions.flatMap(\.keys) ?? []))
                strange = (1...11).first { !there.contains((key + $0) % 12) }.map { (hit.on, key, key + $0) }
            }
            if let strange, strange.on == hit.on, strange.key == key { return [Hit(key: strange.struck, on: hit.on, off: hit.off)] }
            return asWritten(r)(number, tick, key, hit)
        }
        func isGraded(_ own: Passage) -> Bool { !own.isPractice && own.tapping?.isHeard != true }
        func counted(_ isIt: Bool, _ right: Bool) -> Bool { trainer.score.answers == before.answers + (isIt ? 1 : 0) && trainer.score.right == before.right + (isIt && right ? 1 : 0) }
        hand.go(Clock.now + 400) {
            if Clock.now > looked + 0.1, r.phase == .playing {
                looked = Clock.now
                if isGraded(r.passages[r.playing]) { leaked.formUnion(leaks(r.passages[r.playing])) }
                if !counted(false, false) { leaked.insert("the score") }
            }
            return r.verdict.isOpen || r.phase == .stopped || way == "alone" && r.playing > begin && r.passages[begin..<r.playing].contains { isGraded($0) }
        }
        if way == "alone" {
            if r.verdict.isOpen || !counted(false, false) { wrong("asked, or counted: \(trainer.score) after \(before)") }
            continue
        }
        guard r.verdict.stage == .asked, let asked = r.atVerdict, let own = r.asked[r.playing] else { wrong("no verdict is asked for: \(r.phase), \(r.playing) after \(begin)"); break }
        leaked.formUnion(leaks(asked))
        if !leaked.isEmpty { wrong("before the verdict there show \(leaked.sorted())") }
        let isFirst = own.time == 1
        if way.hasSuffix("left") {
            if way.contains("told") { r.verdict.act(.right) }
            // As the page does it.
            r.verdict.drop(); trainer.stop()
            if !counted(isFirst, isRight) { wrong("\(trainer.score) after \(before)") }
            trainer.start(settings)
            continue
        }
        let saysRight = way.contains("says right"), isMine = way.hasSuffix("mine"), counts = isMine ? saysRight : isRight
        if saysRight { r.verdict.act(.right) } else {
            r.verdict.act(.left)
            let keys = exact(asked).map(\.key)
            r.verdict.key(strange?.struck ?? keys[keys.count / 2])
            if r.verdict.stage != .marking || r.verdict.marks.count != 1 { wrong("\(r.verdict.marks.count) marks by the piano") }
            r.verdict.act(.confirm)
        }
        guard r.verdict.stage == .told, let judged = r.verdict.judged else { wrong("no verdict of the app"); break }
        said.append(r.verdict.said!)
        if judged.isCorrect != isRight { wrong("the app says \(judged.isCorrect ? "correct" : "incorrect: \(asked.reasons.flatMap(\.info))")") }
        if !isRight, !saysRight, OwnVerdict.found(r.verdict.marks, judged, .beat) < 1 { wrong("the wrong key was not found: \(r.verdict.marks) \(judged.mistakes)") }
        // Where the two differ nothing counts, and nothing is said of it, before the player has chosen.
        if isRight == saysRight ? !counted(isFirst, isRight) || r.report?.contains("% right") != true : !counted(false, false) || r.report != nil { wrong("told: \(trainer.score) after \(before), \(r.report ?? "no report")") }
        r.verdict.act(isMine ? .left : .confirm)
        if r.verdict.isOpen || !counted(isFirst, counts) { wrong("\(trainer.score) after \(before)") }
        // A row comes again until it is right, three times at the most; all else until as much of it is right as Sight reading asks for.
        let score = asked.score, isAgain = kind == nil ? !counts && own.time < 3 : own.time < settings.bars.most && AtSight.percent(score.points / Double(max(1, score.count))) < (own.time == 1 ? settings.bars.first : settings.bars.done)
        wait(20) { r.phase == .playing }
        if (r.asked[r.playing].map { $0.time > 1 } == true) != isAgain { wrong("\(score): \(isAgain ? "it does not come again" : "it comes again")") }
    }
    trainer.stop()
    expect("by ear, \(item ?? "three notes in a row"): \(said.count) verdicts\(odd.isEmpty ? "" : "; " + odd.prefix(6).joined(separator: "; ")) [\(said.joined(separator: " | "))]", odd.isEmpty && said.count == 8)
}

/// The words, and what is near enough.
@MainActor func words() {
    typealias Place = OwnVerdict.Place
    let judged = OwnVerdict.Judged(isCorrect: false, mistakes: [Place(note: 3, tick: 480, staff: 0), Place(note: nil, tick: 1000, staff: 1)]) { ($0 / 480, $0 / 1920) }
    func found(_ mark: Place, _ near: Nearness) -> Int { OwnVerdict.found([mark], judged, near) }
    expect("the note itself", Nearness.allCases.allSatisfy { found(Place(note: 3, tick: 480, staff: 0), $0) == ($0 == .bar ? 2 : 1) })
    expect("its neighbour in the beat, the bar, the other hand", [found(Place(note: 4, tick: 720, staff: 0), .note), found(Place(note: 4, tick: 720, staff: 0), .beat), found(Place(note: 9, tick: 1700, staff: 0), .beat), found(Place(note: 9, tick: 1700, staff: 0), .bar), found(Place(note: 9, tick: 480, staff: 1), .beat)] == [0, 1, 0, 2, 0])
    expect("a key too many, by its beat also where the note is wanted", found(Place(note: nil, tick: 1100, staff: 1), .note) == 1)
    expect("a key too many in either hand, a note that is written only in its own", found(Place(note: 7, tick: 1100, staff: 0), .beat) == 1 && found(Place(note: 7, tick: 500, staff: 1), .beat) == 0)
    expect("the words", OwnVerdict.words(false, judged, 1) == "You: incorrect. The app: incorrect. Found 1 of 2." && OwnVerdict.words(true, judged, nil) == "You: correct. The app: incorrect. 2 mistakes."
           && OwnVerdict.words(true, .init(isCorrect: true, mistakes: []), nil) == "You: correct. The app: correct." && OwnVerdict.words(false, .init(isCorrect: true, mistakes: []), 0) == "You: incorrect. The app: correct.")
}

/// Messages: after so many minutes of practice, at the next place for it and one at a time.
@MainActor func messages() {
    let notices = Notices(), begin = Date(timeIntervalSince1970: 1_800_000_000)
    var settings = Settings()
    /// Practice in steps of a second; the minutes after which each message came.
    func practise(_ minutes: Int, every gap: Int, suggests: Int, from: Date) -> [Int] {
        var out: [Int] = []
        for second in 1...60 * minutes {
            notices.practised(1, now: from + Double(second))
            if second % gap == 0 { notices.gap(breakAfter: suggests); if notices.open != nil { out.append(Int((Double(second) / 60).rounded())); notices.dismiss() } }
        }
        return out
    }
    notices.settings = settings
    for (index, minutes) in [5, 30, 60, 120, 0].enumerated() {
        let came = practise(250, every: 20, suggests: minutes, from: begin + Double(100_000 * index)), wanted = minutes == 0 ? [] : Array(stride(from: minutes, through: 250, by: minutes))
        expect("a break after \(minutes) min: at \(came)", zip(came, wanted).allSatisfy { abs($0 - $1) <= 2 } && abs(came.count - wanted.count) <= 1)
    }
    let late = begin + 10_000_000
    _ = practise(25, every: 60, suggests: 30, from: late)
    expect("25 min, 4 min away, 6 min more: the break comes", !practise(6, every: 60, suggests: 30, from: late + 29 * 60).isEmpty)
    _ = practise(25, every: 60, suggests: 30, from: late + 100_000)
    expect("25 min, 5 min away, 6 min more: that was the break", practise(6, every: 60, suggests: 30, from: late + 100_000 + 30 * 60).isEmpty)
    for (away, comes) in [(4, true), (5, false), (60, false)] {
        let from = late + Double(200_000 + 10_000 * away)
        for second in 1...31 * 60 { notices.practised(1, now: from + Double(second)) }
        notices.gap(breakAfter: 30, now: from + Double((31 + away) * 60))
        expect("31 min, \(away) min away: \(comes ? "the break comes" : "none") at the first count-off", (notices.open != nil) == comes)
        notices.dismiss()
    }

    var opened = 0
    for id in ["writing", "other"] { notices.add(.init(id: id, text: id, button: "Open") { opened += 1 }) }
    notices.add(.init(id: "writing", text: "writing, now two", button: "Open") { opened += 10 })
    notices.gap(breakAfter: 0)
    expect("two are due: one stands, with its last words", notices.open?.text == "writing, now two")
    notices.gap(breakAfter: 0); expect("the other waits as long as it stands", notices.open?.id == "writing")
    notices.isAtWork = true
    expect("the right pedal is no button during a count-off", !notices.act(.right) && notices.open != nil)
    expect("the middle pedal takes it away, and does nothing else", notices.act(.confirm) && notices.open == nil && opened == 0)
    expect("then it pauses", !notices.act(.confirm))
    notices.gap(breakAfter: 0); expect("the next one at the next place", notices.open?.id == "other")
    notices.played(); expect("the first key takes it away", notices.open == nil)
    notices.add(.init(id: "break", text: "break")); notices.gap(breakAfter: 0)
    expect("a key that is the left button takes it away, and is a note", !notices.act(.left) && notices.open == nil)
    notices.isAtWork = false
    notices.add(.init(id: "writing", text: "writing", button: "Open") { opened += 1 }); notices.gap(breakAfter: 0)
    expect("on a page that waits for the pedal the same press begins it", !notices.act(.confirm) && notices.open == nil)

    settings.noticeHolds = true; notices.settings = settings; notices.isAtWork = true
    for id in ["writing", "other"] { notices.add(.init(id: id, text: id, button: "Open") { opened += 1 }) }
    expect("a pop-up holds the work", notices.gap(breakAfter: 0) && notices.holds)
    notices.played(); expect("no key takes it away", notices.open != nil)
    expect("the right pedal opens what is due", notices.act(.right) && opened == 1 && !notices.holds)
    expect("the work goes on, and the next one comes at the next place", !notices.gap(breakAfter: 0) && notices.open == nil && notices.gap(breakAfter: 0))
    expect("the left pedal says not now", notices.act(.left) && opened == 1 && notices.open == nil)
}

/// A pop-up between two exercises: the music waits, and is counted off once it is gone.
@MainActor func waits() {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    for holds in [false, true] {
        var settings = Settings(); (settings.noticeHolds, settings.options.dynamics) = (holds, .no)
        let (r, _, _, hand) = session(.keys, settings), notices = Notices.shared
        notices.dismiss(); _ = notices.gap(breakAfter: 0)
        (notices.settings, notices.breakAfter, notices.isAtWork) = (settings, 0, true)
        r.start(settings, waiting: false)
        notices.add(.init(id: "test", text: "test"))
        var early = false
        hand.go(Clock.now + 100) { if r.playing == 0, notices.open != nil { early = true }; return notices.open != nil }
        let into = Clock.now - r.passages[0].end, next = r.passages[1]
        expect("\(holds ? "a pop-up" : "a notice") comes \(Int(into * 1000)) ms after the last bar, \(Int((next.start - Clock.now) * 1000)) ms before the next exercise, and not during one", !early && into >= 0 && into < 1.1 && Clock.now < next.start)
        if holds {
            r.pause(); hand.go(Clock.now + 60)
            let own = r.passages[1], first = own.piece.notes.indices.filter { own.isPlayed($0) && own.piece.notes[$0].key > 0 && own.piece.notes[$0].end > own.piece.notes[$0].start }.map { own.piece.notes[$0].start }.min() ?? 0
            // Where the hands begin with rests, it goes on with the beat of their first note.
            expect("the music waits for it", r.phase == .paused && r.playing == 1 && r.from <= first && own.next == first)
            _ = notices.act(.confirm); r.resume(); hand.again()
            let number = max(0, own.beats.number(at: Double(r.from))), before = own.beats.span(own.beats.counted(settings.countdown, at: own.pace, before: number), before: number)
            expect("then it is counted off anew", r.phase == .playing && own.start + own.sounds(r.from - before) * own.pace >= Clock.now - 0.01 && before > 0 && notices.open == nil)
        } else {
            let start = next.start
            hand.go(start - 0.05)
            expect("the count goes on under it", r.phase == .playing && r.passages[1].start == start)
        }
        hand.go(r.passages[1].end + 0.1)
        expect("the exercise after it is judged as always: \(summary(r.passages[1]))", r.passages[1].score.count > 0 && r.passages[1].wrong == 0)
        // What an exact hand gets a yellow note for, before the message and after it.
        for number in 0...1 {
            let own = r.passages[number], why = Dictionary(grouping: own.reasons.flatMap(\.slips).map { "\($0)" }, by: { $0 }).mapValues(\.count)
            let short = own.piece.notes.indices.filter { own.marks[$0] == .off }.filter { own.piece.notes[$0].touch == .staccato }.count
            print("     exercise \(number): \(own.id) at \(own.tempo): \(summary(own)) \(why)\(why.isEmpty ? "" : ", \(short) of the yellow notes have a staccato dot, and the hand holds each note to its end")")
        }
        r.stop(); notices.dismiss()
    }
}

/// Who does what.
func acts() {
    var settings = Settings()
    expect("at first: middle confirms, left and right are the buttons", settings.acts == [66: .confirm, 67: .left, 64: .right])
    settings.turn(66, for: .left)
    expect("the only one of another act changes places", settings.acts == [67: .confirm, 66: .left, 64: .right])
    settings = Settings(); settings.turn(Act.number(ofKey: 60), for: .confirm); settings.turn(Act.number(ofKey: 36), for: .confirm)
    expect("several do the same", settings[act: .confirm] == [66, 1060, 1036] && settings.acts.count == 5)
    expect("their names: \(Act.title(settings[act: .confirm]))", Act.names(settings[act: .confirm]) == "the middle pedal or the key C4 or the key C2" && Act.title([1021]) == "Key A0" && Act.title([64, 1108]) == "Right pedal or key C8")
    settings.turn(1060, for: .right)
    expect("one of several goes over to another act", settings[act: .confirm] == [66, 1036] && settings[act: .right] == [64, 1060])
    for number in [66, 1036, 66] { settings.turn(number, for: .confirm) }
    expect("the last one stays, and what was taken away comes back", settings[act: .confirm] == [1036, 66])
    let saved = try! Settings(saved: JSONEncoder().encode(settings))
    expect("they are saved", saved.acts == settings.acts && saved[act: .right] == [64, 1060])
    // Each pedal and each key of the longest and the shortest keyboard, for each act, one after the other.
    var odd: [String] = []
    let numbers = Act.pedals + (21...108).map(Act.number(ofKey:))
    for act in Act.allCases {
        for number in numbers {
            var own = Settings()
            for other in numbers {
                own.turn(number, for: act); own.turn(other, for: act); own.turn(other, for: .left)
                let all = Act.allCases.flatMap { own[act: $0] }
                if Set(all).count != all.count || Act.allCases.contains(where: { own[act: $0].isEmpty }) || own.acts.count != all.count { odd.append("\(act) \(number) \(other)") }
            }
        }
    }
    expect("each of \(numbers.count) pedals and keys for every act: \(odd.count) with two acts on one, or an act with none", odd.isEmpty)
    for (pedal, wanted) in [(66, [66: Act.confirm, 67: .left, 64: .right]), (67, [67: .confirm, 66: .left, 64: .right]), (64, [64: .confirm, 67: .left, 66: .right])] {
        expect("saved before with the \(pedalNames[pedal]!) pedal", try! Settings(saved: Data("{\"pedal\":\(pedal)}".utf8)).acts == wanted)
    }
    var own = Settings()
    own.askVerdict(true, in: .rhythm)
    expect("the verdict in one training alone", Subject.allCases.filter(own.asksVerdict) == [.rhythm])
    Subject.allCases.forEach { own.askVerdict(true, in: $0) }
    expect("in all, also those that come later", own.verdictEverywhere)
    own.askVerdict(false, in: .keys)
    expect("in all but one", Subject.allCases.filter { $0.hasVerdict && !own.asksVerdict($0) } == [.keys])
    expect("off at first, and no break but in automatic practice", !Subject.allCases.contains(where: Settings().asksVerdict) && Settings().otherBreak == 0 && Settings().practiceBreak == 30)
}

/// `rules`, or a training by its name in the code, as `keys`, and one case of it, as `check-up`; or a share of all cases, `2/3` every third of them from the second on; without either all of it.
let part = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "", only = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : ""
let share = part.split(separator: "/").compactMap { Int($0) }
nonisolated(unsafe) var number = 0
/// Whether this case is run. `isAt`: an argument names it.
@MainActor func runs(_ isAt: Bool) -> Bool {
    guard share.count == 2 else { return part.isEmpty || isAt }
    number += 1
    return (number - share[0]) % share[1] == 0
}
MainActor.assumeIsolated {
    settle()
    if runs(part == "rules") { acts(); words(); messages(); waits(); pauses(); edges() }
    let heard: [String?] = [Quiz.Kind.mode, .voices, .bass, .progression].map { kind in Quiz.items.first { Quiz.kind($0) == kind } }
    for item in [nil, "melody:3"] + heard where runs(part == "ear") { byEar(item) }
    if runs(part == "passages") {
        var work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1"), (1, "C3:1 | G3:1 | C3:1")]))
        work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]; Pieces.shared.save(work)
        music(.passages, isAutomatic: true, isCheckUp: false, tempo: 60)
        for free in [false, true] { music(.passages, isAutomatic: true, isCheckUp: false, tempo: 60, part: .init(id: work.id, bars: 0..<3, tempo: 60, isFree: free, repeats: true)) }
    }
    for subject in [Subject.keys, .rhythm, .technique, .harmony, .leads, .transposing] {
        @MainActor func isAt(_ name: String) -> Bool { runs(part == subject.rawValue && (only.isEmpty || only == name)) }
        for tempo in subject == .keys ? [20, 60, 200] : [60] where isAt("\(tempo)") { music(subject, isAutomatic: true, isCheckUp: false, tempo: tempo) }
        if isAt("check-up") { music(subject, isAutomatic: true, isCheckUp: true, tempo: 60) }
        if isAt("chosen") { music(subject, isAutomatic: false, isCheckUp: false, tempo: 60) }
        if subject == .keys { for _ in 0..<5 where isAt("jazz") { music(.keys, isAutomatic: false, isCheckUp: false, tempo: 60, isJazz: true) } }
        if subject == .keys, isAt("free") { music(.keys, isAutomatic: false, isCheckUp: false, tempo: 60, isFree: true) }
    }
}
needs(lookedAt)
print(failed == 0 ? "all right" : "\(failed) BAD")
