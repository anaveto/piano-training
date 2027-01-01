// Changes the settings while an exercise is open, in each training with a beat and in the questions: which exercise stands there after it, from where,
// what is counted. Run as check-session.swift; a word as the argument runs only the parts whose name has it.
//   tools/session/build.sh OUT tools/check-change.swift
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
UserDefaults.standard.register(defaults: ["checkUp": false])
nonisolated(unsafe) var failed = 0
nonisolated(unsafe) var lookedAt = 0
func expect(_ name: String, _ ok: Bool) { lookedAt += 1; if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name) }
let chosen = CommandLine.arguments.dropFirst().first
@MainActor func part(_ name: String, _ run: @MainActor () -> Void) { if chosen == nil || name.contains(chosen!) { settle(); run() } }

typealias Change = (inout Settings) -> Void
struct Case { let name: String, subject: Subject, begin: Change, none: Change, rules: Change, other: Change }
let quiet: Change = { ($0.weakBeat, $0.noteColors, $0.lineSize, $0.errors, $0.solo.tempo) = (13, false, 90, 9, 99) }
let cases = [
    Case(name: "reading by hand", subject: .keys, begin: { ($0.autoKeys, $0.sightKeys, $0.levelLow, $0.levelHigh) = (false, [MusicKey(rawValue: 7), MusicKey(rawValue: 8)], 1, 8) }, none: quiet, rules: { $0.timing = 60 }, other: { $0.sightKeys = [MusicKey(rawValue: 5)] }),
    Case(name: "technique by hand", subject: .technique, begin: { ($0.autoTechnique, $0.technique.order) = (false, .fourths) }, none: quiet, rules: { $0.strict.share = 5 }, other: { $0.technique.tempo = 40 }),
    Case(name: "technique pushed", subject: .technique, begin: { ($0.autoTechnique, $0.technique.pushes) = (false, true) }, none: quiet, rules: { $0.metronome = false }, other: { $0.technique.materials = ["chromatic"] }),
    Case(name: "technique automatic", subject: .technique, begin: { _ in }, none: { quiet(&$0); $0.technique.tempo = 90 }, rules: { $0.countdown = 7 }, other: { $0.autoTechnique = false }),
    Case(name: "rhythm by hand", subject: .rhythm, begin: { $0.autoRhythm = false }, none: { quiet(&$0); $0.timing = 40 }, rules: { $0.rhythm.timing = 45 }, other: { $0.rhythm.skills = ["triplets"] }),
    Case(name: "rhythm automatic", subject: .rhythm, begin: { _ in }, none: quiet, rules: { $0.rhythm.share = 20 }, other: { $0.rhythm.bars = 2 }),
    Case(name: "progressions by hand", subject: .harmony, begin: { ($0.autoHarmony, $0.harmony.isFree) = (false, false) }, none: { quiet(&$0); $0.strict.share = 4 }, rules: { $0.exact = true }, other: { $0.harmony.keys = [MusicKey(rawValue: 3)] }),
    Case(name: "reading automatic", subject: .keys, begin: { _ in }, none: { quiet(&$0); $0.rhythm.timing = 40 }, rules: { $0.judgeRests.toggle() }, other: { $0.tempo = 52 }),
    Case(name: "lead sheets by hand", subject: .leads, begin: { $0.autoLeads = false }, none: { quiet(&$0); $0.timing = 40 }, rules: { $0.leads.timing = 55 }, other: { $0.leads.tempo = 66 }),
    Case(name: "lead sheets automatic", subject: .leads, begin: { _ in }, none: { quiet(&$0); $0.leads.tempo = 66 }, rules: { $0.playsBass.toggle() }, other: { $0.autoLeads = false }),
    Case(name: "transposing by hand", subject: .transposing, begin: { ($0.autoTransposing, $0.transposing.music) = (false, [.five]) }, none: { quiet(&$0); $0.leads.timing = 55; $0.options.hands = 1 }, rules: { $0.timing = 60 }, other: { $0.transposing.tempo = 77 }),
    Case(name: "transposing automatic", subject: .transposing, begin: { _ in }, none: { quiet(&$0); $0.transposing.tempo = 77 }, rules: { $0.timing = 60 }, other: { $0.autoTransposing = false }),
    Case(name: "passages automatic", subject: .passages, begin: { _ in }, none: { quiet(&$0); $0.options.look = 3 }, rules: { $0.playing.isStrict = false }, other: { $0.playing.options.hands = 0 }),
    Case(name: "progressions automatic", subject: .harmony, begin: { $0.harmony.isFree = false }, none: quiet, rules: { $0.divideBelow = 300 }, other: { $0.harmony.rounds = 1 }),
    Case(name: "by ear by hand", subject: .byEar, begin: { ($0.autoByEar, $0.byEar.kinds, $0.byEar.keys) = (false, [.melody], [MusicKey(rawValue: 7)]) }, none: { quiet(&$0); $0.byEar.showNew.toggle() }, rules: { $0.byEar.exact.toggle() }, other: { $0.byEar.keys = [MusicKey(rawValue: 5)] }),
    Case(name: "by ear in time", subject: .byEar, begin: { ($0.autoByEar, $0.byEar.isFree, $0.byEar.kinds, $0.byEar.chosen) = (false, false, [.melody], ["melody:3"]) }, none: quiet, rules: { $0.byEar.isFree = true }, other: { $0.byEar.chosen = ["melody:9"] }),
    Case(name: "by ear automatic", subject: .byEar, begin: { ($0.byEar.kinds, $0.byEar.limited) = ([.melody], true) }, none: quiet, rules: { $0.timing = 60 }, other: { $0.autoByEar = false }),
    Case(name: "leaving out by hand", subject: .spare, begin: { ($0.autoSpare, $0.spare.step) = (false, .strong) }, none: quiet, rules: { $0.countdown = 7 }, other: { $0.spare.step = .tune }),
    Case(name: "leaving out automatic", subject: .spare, begin: { _ in }, none: { quiet(&$0); $0.spare.levelLow = 30 }, rules: { $0.countdown = 7 }, other: { $0.autoSpare = false; $0.spare.step = .tune }),
    // With several chords: one alone is over with its first stroke.
    Case(name: "progressions in free tempo", subject: .harmony, begin: { ($0.harmony.chosen, $0.harmony.progressions, $0.harmony.voicings) = (true, ["I-V-vi-IV"], [.close]) }, none: quiet, rules: { $0.exact = true }, other: { $0.harmony.isFree = false }),
]

/// A session that is played up to a moment, held, changed and gone on with.
@MainActor func open(_ own: Case, _ more: Change = { _ in }) -> (s: (r: SightReader, player: Player, st: Statistics, hand: Hand), settings: Settings) {
    var settings = Settings()
    (settings.reading, settings.waitForPedal) = (Reading(), false)
    own.begin(&settings); more(&settings)
    // What had its turn today in the session before is there again.
    anew()
    let s = session(own.subject, settings)
    s.r.start(settings, waiting: false)
    return (s, settings)
}

@MainActor func kinds(_ own: Case) {
    for moment in ["ready", "count-off", "middle", "second", "running"] {
        for (kind, change) in [("none", own.none), ("rules", own.rules), ("other", own.other), ("back", own.other)] {
            let (s, settings) = open(own), r = s.r
            guard r.phase == .playing else { return expect("\(own.name) begins", false) }
            func middle(_ n: Int) { s.hand.go(Clock.now + 300) { r.playing == n && r.passages.count > n && r.passages[n].tick > 0 && !r.passages[n].isFree && Clock.now > (r.passages[n].start + r.passages[n].end) / 2 || r.passages.count > n && r.passages[n].isFree && r.playing == n && r.passages[n].played.contains { $0[3] > 0 } } }
            switch moment {
            case "ready": r.pause()
            case "count-off": s.hand.go(Clock.now + 1); r.pause()
            case "second": middle(1); r.pause()
            case "middle": middle(0); r.pause()
            default: middle(0)
            }
            let passage = r.passages[r.playing], number = r.playing, from = r.from, title = r.title(number), answered = r.answered, free = passage.isFree
            var new = settings
            change(&new)
            // Taken back before the menu closes, the engine is told what it knows already.
            r.adopt(kind == "back" ? settings : new)
            let now = r.passages.indices.contains(r.playing) ? r.passages[r.playing] : nil, name = "\(own.name), \(moment), \(kind)"
            let isSame = now === passage, isMusic = now?.piece.notes.map(\.key) == passage.piece.notes.map(\.key) && now?.tempo == passage.tempo
            switch kind {
            case "none", "back": expect("\(name): the same goes on from \(r.from)", isSame && r.playing == number && (moment == "running" || r.from == from) && r.answered == answered)
            case "rules": expect("\(name): it comes again whole", !isSame && isMusic && r.from == 0 && r.playing == number && now!.played.allSatisfy { $0[3] <= 0 } && r.answered == number)
            default: expect("\(name): another one, \(r.report ?? "nothing said")", !isSame && r.playing == number && r.from == 0 && r.report?.contains(title) == true && r.answered == number)
            }
            if ["rules", "other"].contains(kind), number == 0 { expect("\(name): nothing of it is counted", r.accuracy == nil && r.tallies.isEmpty) }
            expect("\(name): \(r.passages.count) stand there, rows in order", r.passages.count > number && r.rows.indices.allSatisfy { r.rows[$0].id == $0 } && r.rows.allSatisfy { row in r.passages.contains { $0 === row.passage } } && r.turns.values.allSatisfy(r.runs.indices.contains))
            if moment != "running" { r.resume() }
            s.hand.done = []; s.hand.queue = []
            s.hand.go(Clock.now + 200) { r.answered > number || r.phase == .stopped }
            let last = r.passages[number]
            expect("\(name): judged once and played to its end\(free ? " in free tempo" : "")", r.answered == number + 1 && (free || last.tapping?.isHeard == true || last.isPlayed))
            r.stop()
        }
    }
}

MainActor.assumeIsolated {
for own in cases {
    part(own.name) {
        var work = Work(id: Pieces.newID(), sheet: sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]), source: .hand)
        work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]; Pieces.shared.save(work)
        kinds(own)
    }
}
part("mistake") {
    var (s, settings) = open(cases[2]); let r = s.r
    s.hand.change = { number, tick, _, hit in number == 1 && tick < 481 ? [] : [hit] }
    s.hand.go(Clock.now + 300) { r.answered == 2 && r.playing == 2 && r.passages[2].isScheduled }; r.pause()
    let account = r.runs[0].climb.account, own = r.passages[2], next = r.passages.last!, tempo = next.tempo
    expect("a mistake at \(r.passages[1].tempo): \(r.passages.count - 2) rounds follow, the last one at \(tempo)", own.isPractice && own.isFree && !next.isPractice && tempo < r.passages[1].tempo)
    settings.push.slips += 1; r.adopt(settings); expect("a rule of the climb changes: the same goes on at \(tempo)", r.passages[2] === own && r.runs[0].climb.account == account)
    settings.strict.share = 5; r.adopt(settings); let last = r.passages.last!
    expect("the climb stays: \(account); \(r.passages[2].caption ?? "")", r.passages[2] !== own && r.passages[2].isFree && r.passages[2].caption == own.caption && last !== next && last.tempo == tempo && last.strict?.share == 5 && r.runs[0].climb.account == account && r.turns[2] == 0 && r.turns[r.passages.count - 1] == 0)
    let climb = "\(r.runs[0].climb)", count = r.passages.count; r.resume(); s.hand.done = []; s.hand.go(Clock.now + 900) { r.answered == count }; expect("it climbs on: \(r.runs[0].climb.account)", r.answered == count && "\(r.runs[0].climb)" != climb)
}
part("practice round") {
    var (s, settings) = open(cases[5]); let r = s.r, id = r.passages[1].id, own = r.passages[0], next = r.passages[1]
    // As soon as its first note is played: after 6 s a short one was over at times, and one that is over does not come again.
    s.hand.go(Clock.now + 60) { !own.heard.isEmpty }; r.pause(); settings.rhythm.practice = .beat; r.adopt(settings)
    expect("a practice round comes again with the beat, before the same exercise", !own.isDone && own.isPractice && own.isFree && r.passages[0].isPractice && !r.passages[0].isFree && r.passages[1].id == id && r.passages[1].piece.notes.map(\.start) == next.piece.notes.map(\.start))
    r.resume(); s.hand.done = []; s.hand.go(Clock.now + 300) { r.answered == 2 }; expect("the exercise after it is judged", r.answered == 2 && r.passages[1].isPlayed)
}
part("last one") {
    for (name, change) in [("a rule of later ones", { $0.push.slips += 1 }), ("another one", { $0.rhythm.bars = 2 })] as [(String, Change)] {
        var (s, settings) = open(cases[5]); let r = s.r; var ended = 0
        (r.isOver, r.onEnd) = ({ _ in true }, { ended += 1 })
        s.hand.go(Clock.now + 900) { r.isLast }; let count = r.passages.count
        s.hand.go(Clock.now + 900) { r.playing == count - 1 && r.passages[count - 1].tick > 0 && Clock.now > r.passages[count - 1].start + 1 }; r.pause(); change(&settings); r.adopt(settings)
        expect("the last one, \(name): \(count) stood there, \(r.passages.count) now", r.playing == count - 1 && r.passages.count >= count)
        r.resume(); s.hand.done = []; s.hand.go(Clock.now + 900) { r.phase == .stopped }; expect("the last one, \(name): it ends once", r.phase == .stopped && ended == 1 && r.answered == r.passages.count)
    }
}
part("area off") {
    var (s, settings) = open(cases[5]) { $0.leavesAreas = true }; let r = s.r; var ended = 0; r.onEnd = { ended += 1 }
    s.hand.go(Clock.now + 6); r.pause(); let own = r.passages[0]
    settings.practiceWithoutAreas = [Area(subject: .rhythm, part: r.course.part(of: r.item(of: 0)!)).id]; r.adopt(settings)
    let count = r.passages.count; expect("an area that is switched off: what stands open stays, \(count) on the page", r.passages[0] === own && count <= 2)
    r.resume(); s.hand.done = []; s.hand.go(Clock.now + 300) { r.phase == .stopped }; expect("it is played and judged, then the area ends", ended == 1 && r.answered == count && r.passages[count - 1].isPlayed)
}
part("shown") {
    var (s, settings) = open(cases[1]); let r = s.r
    s.hand.go(r.passages[0].start + 1.5); r.pause(); let own = r.passages[0]
    settings.scoresBars = false; r.adopt(settings); expect("the colours come note by note at once", r.passages[0] === own && own.isScored(at: Double(own.piece.ticks)))
}

part("list") {
    let paths = Settings().values.map(\.path)
    expect("each of \(paths.count) settings has its place in Changes.swift: \(paths.filter { !Effect.isKnown($0) })", paths.allSatisfy(Effect.isKnown))
}
part("twice") {
    let own = cases[1], (s, settings) = open(own), r = s.r
    s.hand.go(Clock.now + 9); r.pause()
    var new = settings; own.rules(&new); r.adopt(new)
    let whole = r.passages[r.playing]
    own.other(&new); r.adopt(new)
    expect("two changes: whole, then another at \(r.passages[r.playing].tempo)", r.passages[r.playing] !== whole && r.passages[r.playing].tempo == 40)
}
/// What nobody plays well comes so many times and is over, whenever a setting is changed on the way: in each round, before each of the tries, by a rule and by one of what comes later.
part("tries") {
    let names = ["reading by hand", "reading automatic", "lead sheets by hand", "lead sheets automatic", "transposing by hand", "progressions automatic", "by ear by hand", "by ear in time", "by ear automatic"]
    let own = names.map { name in cases.first { $0.name == name }! } + [Case(name: "rhythm to copy", subject: .rhythm, begin: { ($0.autoRhythm, $0.rhythm.kind, $0.practiceLow, $0.practiceHigh) = (false, .echo, 95, 100) }, none: quiet, rules: quiet, other: quiet)]
    for one in own { for (kind, change) in [("nothing", { _ in }), ("a rule", { ($0.timing, $0.leads.timing, $0.rhythm.share, $0.byEar.exact) = ($0.timing + 1, $0.leads.timing + 1, $0.rhythm.share + 1, !$0.byEar.exact) }), ("the metronome", { $0.earMetronome.toggle(); $0.countdown += 1 }),
                                                 ("the order", { $0.gap += 1; $0.byEarRule.known += 1 }), ("the tempo", { $0.byEar.tempo += 6 }), ("free tempo", { $0.byEar.isFree.toggle() }), ("fewer tries", { $0.replayMost = 3 })] as [(String, Change)] {
        if ["the tempo", "free tempo"].contains(kind), one.subject != .byEar { continue }
        var odd: [String] = [], rounds = 0
        for stop in 0..<(kind == "nothing" ? 1 : 40) {
            let (s, begun) = open(one), r = s.r
            var settings = begun
            // Two of three notes are another key; where any key is right they are left out.
            var struck = 0
            s.hand.change = { number, _, _, hit in struck += 1; return struck % 3 > 0 ? one.subject == .rhythm ? [] : [Hit(key: s.hand.stranger(number), on: hit.on, off: hit.off)] : [hit] }
            // Without a beat, as a new melody by ear comes, a wrong key is tried before each right one.
            s.hand.tries = { [unowned hand = s.hand] number, _ in [hand.stranger(number)] }
            if kind != "nothing" {
                let melody = r.passages[0].piece.notes.map(\.key)
                if r.readings.isEmpty, stop > 0 { s.hand.go(Clock.now + 900) { r.playing == stop }; if r.passages[r.playing].piece.notes.map(\.key) != melody { r.stop(); rounds = stop; break } }
                s.hand.go(Clock.now + 900) { r.playing == stop && (r.passages[stop].isFree || Clock.now > r.passages[stop].start + 0.3) || r.read[r.playing] ?? 0 > 0 }
                // The first one is over: every place in it has had its turn.
                if r.read[r.playing] ?? 0 > 0 { r.stop(); rounds = stop; break }
                r.pause(); change(&settings); r.adopt(settings); r.resume(); s.hand.done = []; s.hand.queue = []
            }
            // Without a beat it has no tries that are counted: it comes so many times.
            if kind == "free tempo" || r.readings.isEmpty {
                let melody = r.passages[0].piece.notes.map(\.key)
                s.hand.go(Clock.now + 1500) { r.passages[r.playing].piece.notes.map(\.key) != melody }
                let asked = r.passages.prefix(r.playing).filter { $0.tapping?.isHeard != true && !$0.isPractice }
                if !(1...4).contains(asked.count) || r.passages[r.playing].piece.notes.map(\.key) == melody { odd.append("round \(stop): \(asked.count) times, now at \(r.playing) of \(r.passages.count)") }
                r.stop()
                continue
            }
            s.hand.go(Clock.now + 1500) { r.read[r.playing] ?? 0 > 0 && r.answered == r.playing }
            let most = kind == "fewer tries" ? 3 : 4, tried = r.readings[0].tries, next = r.playing
            @MainActor func notes(_ number: Int) -> [Int] { r.passages[number].piece.notes.flatMap { [$0.key, $0.start] } }
            let first = r.passages.indices.first { r.read[$0] == 0 }!
            if tried != max(most, min(4, tried)) || kind != "fewer tries" && tried != 4 { odd.append("round \(stop): \(tried) tries") }
            if notes(next) == notes(first) { odd.append("round \(stop): the same once more after \(tried) tries") }
            r.stop()
        }
        expect("\(one.name), nobody plays it well, \(kind) is changed in \(kind == "nothing" ? "none" : "each of \(rounds)") rounds: 4 tries, then another one \(odd.prefix(4))", odd.isEmpty && (kind == "nothing" || rounds > (["by ear by hand", "by ear automatic"].contains(one.name) ? 1 : 3)))
    } }
}
part("rest") {
    var (s, settings) = open(cases[1]); let r = s.r, old = r.passages.map(\.id), items = r.passages.map(\.item)
    s.hand.go(Clock.now + 9); r.pause(); settings.strict.share = 5; r.adopt(settings)
    expect("those after it are the same keys, by the new rules", r.passages.map(\.id) == old && r.passages.map(\.item) == items && items.count > 1 && r.passages.allSatisfy { $0.isPractice || $0.strict?.share == 5 } && !r.passages.allSatisfy(\.isPractice))
}
part("free tempo") {
    var (s, settings) = open(cases[1]) { $0.technique.isFree = true }; let r = s.r
    s.hand.go(Clock.now + 2); r.pause(); let own = r.passages[r.playing], number = r.playing
    settings.errors = 8; r.adopt(settings); expect("free tempo: it goes on", r.passages[number] === own)
    settings.technique.isFree = false; r.adopt(settings); expect("a beat instead: another one", r.passages[number] !== own && !r.isFree)
    r.resume(); s.hand.go(Clock.now + 60) { r.answered > number }; expect("it is judged with the beat", r.answered > number)
}
part("piece") {
    let work = Work(id: Pieces.newID(), sheet: sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 F4:4 E4:4 D4:4 | C4:1")]), source: .hand); Pieces.shared.save(work)
    var settings = Settings(); let s = session(.passages, settings), r = s.r
    r.start(settings, waiting: false, part: .init(id: work.id, bars: 0..<3, tempo: 90))
    s.hand.go(Clock.now + 5); r.pause(); let own = r.passages[0]
    settings.timing = 50; r.adopt(settings); expect("a piece by itself comes again whole, the only one", r.passages.count == 1 && r.passages[0] !== own && r.passages[0].settings.timing == 50 && r.from == 0)
    r.resume(); s.hand.done = []; s.hand.go(Clock.now + 60) { r.phase == .stopped }; expect("it ends by itself: \(r.report ?? "")", r.phase == .stopped && r.answered == 1)
    let two = session(.passages, settings), p = two.r
    p.start(settings, waiting: false, part: .init(id: work.id, bars: 0..<3, tempo: 90, pushes: true)); two.hand.go(Clock.now + 1); p.pause()
    settings.playing.options.hands = 0; p.adopt(settings); expect("a piece that is worked comes anew, and is worked on: \(p.passages.map { $0.caption ?? "" })", p.phase != .stopped && p.runs.count == 1 && p.turns[p.passages.count - 1] == 0)
}
part("check-up") {
    UserDefaults.standard.set(true, forKey: "checkUp")
    var settings = Settings(); let s = session(.rhythm, settings), r = s.r
    r.start(settings, waiting: false); s.hand.go(Clock.now + 12); r.pause()
    let asked = r.item(of: r.playing); settings.timing = 50; settings.rhythm.timing = 50; r.adopt(settings)
    expect("a check-up asks the same: \(asked ?? "nothing"), check-up \(r.course.isPlacing)", asked != nil && r.item(of: r.playing) == asked && r.questions.keys.allSatisfy { $0 < r.passages.count })
    UserDefaults.standard.set(false, forKey: "checkUp")
}
part("block") {
    var settings = Settings(); let s = session(.rhythm, settings), r = s.r; var asked = 0
    r.isOver = { _ in asked += 1; return asked > 1 }
    r.start(settings, waiting: false); s.hand.go(Clock.now + 8); r.pause(); let number = r.playing
    settings.rhythm.share = 20; r.adopt(settings); r.resume(); s.hand.done = []; s.hand.go(Clock.now + 900) { r.phase == .stopped }
    expect("near the end of a block it ends after what stands open: \(r.answered)", r.phase == .stopped && r.answered > number)
}
part("questions") {
    var settings = Settings(); settings.autoNotes = false; settings.autoChords = false
    let folder = ownFolder(), st = Statistics(folder.appending(path: "s"))
    let notes = Trainer(Player(), st, Course(.notes, settings, folder.appending(path: "n"))), chords = ChordTrainer(Player(), st, Course(.chords, settings, folder.appending(path: "c")))
    (notes.kept, notes.settings) = ((EarRow([64]), true), settings); settings.errors = 7; notes.adopt(settings)
    expect("notes: the open question stays with its misses", notes.kept?.row.notes == [64] && notes.kept?.isCounted == true)
    settings.keys = [0]; notes.adopt(settings); expect("notes: E goes where only C is chosen: \(notes.gone ?? "nothing said")", notes.kept == nil && notes.gone != nil)
    settings.autoNotes = false
    let asker = Asker(Player(), st, Course(.notes, settings, folder.appending(path: "b"))); asker.settings = settings
    if let item = settings.heard.list.first(where: { !Quiz.kind($0)!.hasBeat }), let key = settings.heard.keys(for: item, all: false).first, let own = Question(item, in: key, tempo: 90, given: true, bass: 72, upper: 40) {
        asker.kept = (own, false, false, 2, true); settings.errors = 8; asker.adopt(settings)
        expect("by ear: \(item) stays with its 2 misses", asker.gone == nil && asker.kept?.misses == 2 && asker.kept?.isCounted == true)
        settings.heard.keys.remove(key); asker.adopt(settings); expect("by ear: \(key.name) is no longer chosen, its question goes: \(asker.gone ?? "nothing said")", asker.kept == nil && asker.gone != nil)
    } else { expect("a question by ear is made", false) }
    chords.start(settings); let first = chords.chord?.id; chords.stop(); settings.chordSpacing = 2; chords.adopt(settings); chords.start(settings)
    expect("chords: \(first ?? "none") stays", first != nil && chords.chord?.id == first)
    settings.roots = [(chords.chord!.root + 1) % 12]; chords.adopt(settings); expect("chords: another root: \(chords.gone ?? "nothing said")", chords.gone != nil && chords.chord != nil && chords.chord?.id != first); chords.stop()
}
part("rows") {
    // What has a beat in Notes and chords by ear: a row of notes, and a scale; each handed over by the trainer that drew it.
    for (name, own) in [("a row", true), ("a scale", false)] {
        var settings = Settings(); (settings.autoNotes, settings.asksNotes, settings.count, settings.keys, settings.firstWait) = (false, own, 3, [0, 2, 4, 5, 7], 0)
        (settings.heard.kinds, settings.heard.keys) = ([.mode], [MusicKey(rawValue: 7)])
        let folder = ownFolder(), ear = EarTrainer(Player(), Statistics(folder.appending(path: "s")), Course(.notes, settings, folder.appending(path: "c")))
        let question = own ? Question(row: [60, 62, 64]) : settings.heard.list.lazy.compactMap { Question($0, in: MusicKey(rawValue: 7), tempo: 90, given: true) }.first!
        ear.settings = settings; ear.part = own ? .notes : .short; (ear.notes.settings, ear.short.settings) = (settings, settings)
        guard ear.take(question, false), ear.rows.phase == .playing else { expect("\(name) is played", false); continue }
        ear.stop(); let r = ear.rows, first = r.passages[0]
        settings.errors = 7; ear.adopt(settings); expect("\(name): it goes on", ear.part == .rows && r.passages[0] === first && r.phase == .paused && ear.gone == nil)
        if own { settings.spacing += 0.5 } else { settings.heard.tempo = 60 }
        ear.adopt(settings); expect("\(name) at another tempo: \(first.tempo), then \(r.passages[0].tempo), the same notes", ear.part == .rows && r.passages[0] !== first && r.passages[0].tempo < first.tempo && r.passages[0].piece.notes.map(\.key) == first.piece.notes.map(\.key) && r.passages[0].tapping?.isHeard == true && r.passages.count == 2)
        ear.start(settings); expect("\(name): it is heard again", ear.part == .rows && r.phase == .playing); ear.stop()
        if own { settings.keys = [1, 3] } else { settings.heard.keys = [MusicKey(rawValue: 3)] }
        ear.adopt(settings); expect("\(name) is no longer asked for: \(ear.gone ?? "nothing said")", ear.part == (own ? .notes : .short) && ear.gone != nil && r.phase == .stopped)
        ear.stop()
    }
}
part("kept bars") {
    // Automatic: the bars that are worked stay from day to day, but not where another number of them is asked for.
    var (s, settings) = open(cases[5]); let r = s.r; r.pause()
    let bars = r.passages[0].bars.count, item = r.item(of: 0)
    settings.rhythm.bars = settings.rhythm.bars == 2 ? 4 : 2; r.stop()
    let again = SightReader(Player(), s.st, r.course); r.course.adopt(settings); again.start(settings, waiting: true)
    expect("\(item ?? "nothing") with \(bars - 1) bars, then \(again.passages[0].bars.count - 1) of \(again.item(of: 0) ?? "nothing")", again.passages[0].bars.count != bars)
    again.stop()
}
part("improvisation") {
    var settings = Settings(); settings.autoSolo = false
    let folder = ownFolder(), own = Soloist(Player(), Statistics(folder.appending(path: "s")), Course(.solo, settings, folder.appending(path: "c")))
    own.start(settings, waiting: true); let key = own.exercise?.key, sounds = own.exercise?.backing.count ?? 0
    settings.solo.chords = false; own.adopt(settings); expect("improvisation: the same key with \(own.exercise?.backing.count ?? 0) notes of the app, before \(sounds)", key != nil && own.exercise?.key == key && own.exercise!.backing.count < sounds && own.gone == nil)
    settings.solo.keys = [MusicKey(rawValue: key!.rawValue == 9 ? 6 : 9)]; own.adopt(settings); expect("improvisation: another key, \(own.gone ?? "nothing said")", own.exercise != nil && own.exercise?.key != key && own.gone != nil && own.phase == .ready)
}
part("session") {
    var settings = Settings()
    let folder = ownFolder(), course = Course(.rhythm, settings, folder.appending(path: "c"))
    let own = Practice([.rhythm: course], Statistics(folder.appending(path: "s")), settings); own.start(); own.begin()
    let block = own.block
    settings.rhythm.share = 20; settings.autoRhythm = false; own.adopt(settings)
    expect("Automatic practice: \(block?.title ?? "no block") stays and is steered", block != nil && own.block == block && own.stage == .training && own.settings.rhythm.share == 20 && own.settings.autoRhythm && !own.isOver())
    settings.practiceWithout = ["Rhythm", Subject.rhythm.rawValue]; own.adopt(settings); expect("Automatic practice: a training that is switched off ends", own.isOver())
    settings.practiceWithout = []; own.adopt(settings); expect("Automatic practice: and goes on when it is on again", !own.isOver())
    @MainActor func second(_ isOff: Bool) -> Bool {
    let folder = folder.appending(path: "\(isOff)"); var settings = settings
    let two = Practice([.rhythm: Course(.rhythm, settings, folder.appending(path: "c2")), .harmony: Course(.harmony, settings, folder.appending(path: "c3"))], Statistics(folder.appending(path: "s2")), settings)
    two.start(); let first = two.block!.subject, other: Subject = first == .rhythm ? .harmony : .rhythm; two.begin()
    if isOff { settings.practiceWithout = [other.rawValue]; two.adopt(settings) }
    for _ in 0..<6 where two.stage != .done { two.finish(share: 1); two.begin() }
    return two.blocks.contains { $0.home == other }
    }
    let (on, off) = (second(false), second(true)); expect("Automatic practice: the other training comes \(on), and once it is switched off meanwhile \(off)", on && !off)
}
}
needs(lookedAt)
// What was read for one exercise is let go again: all of this held 26 GB once, and this Mac stood still.
var info = task_vm_info_data_t(), size = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
_ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &size) } }
expect("at most \(info.ledger_phys_footprint_peak / 1_000_000) MB held at any time, 2000 are allowed", info.ledger_phys_footprint_peak > 0 && info.ledger_phys_footprint_peak < 2_000_000_000)
print(failed == 0 ? "ALL OK" : "\(failed) FAILED")
exit(failed == 0 ? 0 : 1)
