// Changes the settings while an exercise is open, in each training with a beat and in the questions: which exercise stands there after it, from where,
// what is counted. Built and run as check-session.swift; a word as the argument runs only the parts whose name has it.
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
UserDefaults.standard.register(defaults: ["checkUp": false])
nonisolated(unsafe) var failed = 0
func expect(_ name: String, _ ok: Bool) { if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name) }
let chosen = CommandLine.arguments.dropFirst().first
@MainActor func part(_ name: String, _ run: @MainActor () -> Void) { if chosen == nil || name.contains(chosen!) { settle(); run() } }

typealias Change = (inout Settings) -> Void
struct Case { let name: String, subject: Subject, begin: Change, none: Change, rules: Change, other: Change }
let quiet: Change = { ($0.weakBeat, $0.noteColors, $0.lineSize, $0.theoryErrors, $0.solo.tempo) = (13, false, 90, 9, 99) }
let cases = [
    Case(name: "reading by hand", subject: .keys, begin: { ($0.autoKeys, $0.sightKeys, $0.levelLow, $0.levelHigh) = (false, [MusicKey(rawValue: 7), MusicKey(rawValue: 8)], 1, 8) }, none: quiet, rules: { $0.timing = 60 }, other: { $0.sightKeys = [MusicKey(rawValue: 5)] }),
    Case(name: "technique by hand", subject: .technique, begin: { ($0.autoTechnique, $0.technique.order) = (false, .fourths) }, none: quiet, rules: { $0.strict.share = 5 }, other: { $0.technique.tempo = 77 }),
    Case(name: "technique pushed", subject: .technique, begin: { ($0.autoTechnique, $0.technique.pushes) = (false, true) }, none: quiet, rules: { $0.metronome = false }, other: { $0.technique.materials = ["chromatic"] }),
    Case(name: "technique automatic", subject: .technique, begin: { _ in }, none: { quiet(&$0); $0.technique.tempo = 90 }, rules: { $0.countdown = 7 }, other: { $0.autoTechnique = false }),
    Case(name: "rhythm by hand", subject: .rhythm, begin: { $0.autoRhythm = false }, none: { quiet(&$0); $0.timing = 40 }, rules: { $0.rhythm.timing = 45 }, other: { $0.rhythm.skills = ["triplets"] }),
    Case(name: "rhythm automatic", subject: .rhythm, begin: { _ in }, none: quiet, rules: { $0.rhythm.share = 20 }, other: { $0.rhythm.bars = 2 }),
    Case(name: "progressions by hand", subject: .harmony, begin: { $0.autoHarmony = false }, none: { quiet(&$0); $0.strict.share = 4 }, rules: { $0.harmony.exact = true }, other: { $0.harmony.keys = [MusicKey(rawValue: 3)] }),
    Case(name: "progressions automatic", subject: .harmony, begin: { _ in }, none: quiet, rules: { $0.divideBelow = 300 }, other: { $0.harmony.rounds = 1 }),
]

/// A session that is played up to a moment, held, changed and gone on with.
@MainActor func open(_ own: Case, _ more: Change = { _ in }) -> (s: (r: SightReader, player: Player, st: Statistics, hand: Hand), settings: Settings) {
    var settings = Settings()
    (settings.reading, settings.waitForPedal) = (Reading(), false)
    own.begin(&settings); more(&settings)
    let s = session(own.subject, settings)
    s.r.start(settings, waiting: false)
    return (s, settings)
}

@MainActor func kinds(_ own: Case) {
    for moment in ["ready", "count-off", "middle", "second", "running"] {
        for (kind, change) in [("none", own.none), ("rules", own.rules), ("other", own.other), ("back", own.other)] {
            let (s, settings) = open(own), r = s.r
            guard r.phase == .playing else { return expect("\(own.name) begins", false) }
            func middle(_ n: Int) { s.hand.go(Clock.now + 300) { r.playing == n && r.passages[n].tick > 0 && !r.passages[n].isFree && Clock.now > (r.passages[n].start + r.passages[n].end) / 2 || r.passages[n].isFree && r.playing == n && r.passages[n].played.contains { $0[3] > 0 } } }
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
            expect("\(name): \(r.passages.count) stand there, rows in order", r.passages.count > number && r.rows.indices.allSatisfy { r.rows[$0].id == $0 } && r.rows.allSatisfy { row in r.passages.contains { $0 === row.passage } } && r.turns.values.allSatisfy { r.runs.indices.contains($0.run) })
            if moment != "running" { r.resume() }
            s.hand.done = []; s.hand.queue = []
            s.hand.go(Clock.now + 200) { r.answered > number || r.phase == .stopped }
            let last = r.passages[number]
            expect("\(name): judged once and played to its end\(free ? " in free tempo" : "")", r.answered == number + 1 && (free || last.isPlayed))
            r.stop()
        }
    }
}

MainActor.assumeIsolated {
for own in cases { part(own.name) { kinds(own) } }

part("list") {
    let paths = Settings().values.map(\.path)
    expect("each of \(paths.count) settings has its place in Changes.swift: \(paths.filter { !Act.isKnown($0) })", paths.allSatisfy(Act.isKnown))
}
part("twice") {
    let own = cases[1], (s, settings) = open(own), r = s.r
    s.hand.go(Clock.now + 9); r.pause()
    var new = settings; own.rules(&new); r.adopt(new)
    let whole = r.passages[r.playing]
    own.other(&new); r.adopt(new)
    expect("two changes: whole, then another at \(r.passages[r.playing].tempo)", r.passages[r.playing] !== whole && r.passages[r.playing].tempo == 77)
}
part("rest") {
    var (s, settings) = open(cases[1]); let r = s.r, old = r.passages.map(\.id), items = r.passages.map(\.item)
    s.hand.go(Clock.now + 9); r.pause(); settings.strict.share = 5; r.adopt(settings)
    expect("those after it are the same keys, by the new rules", r.passages.map(\.id) == old && r.passages.map(\.item) == items && r.passages.allSatisfy { $0.strict?.share == 5 })
}
part("free tempo") {
    var (s, settings) = open(cases[1]) { $0.technique.isFree = true }; let r = s.r
    s.hand.go(Clock.now + 2); r.pause(); let own = r.passages[r.playing], number = r.playing
    settings.theoryErrors = 8; r.adopt(settings); expect("free tempo: it goes on", r.passages[number] === own)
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
    let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!).appending(path: UUID().uuidString), st = Statistics(folder.appending(path: "s"))
    let notes = Trainer(Player(), st, Course(.notes, settings, folder.appending(path: "n"))), chords = ChordTrainer(Player(), st, Course(.chords, settings, folder.appending(path: "c")))
    (notes.kept, notes.settings) = (([64], false, false, true), settings); settings.theoryErrors = 7; notes.adopt(settings)
    expect("notes: the open question stays with its misses", notes.kept?.question == [64] && notes.kept?.isCounted == true)
    settings.keys = [0]; notes.adopt(settings); expect("notes: E goes where only C is chosen", notes.kept == nil)
    chords.start(settings); let first = chords.chord?.id; chords.stop(); settings.chordSpacing = 2; chords.adopt(settings); chords.start(settings)
    expect("chords: \(first ?? "none") stays", first != nil && chords.chord?.id == first)
    settings.roots = [(chords.chord!.root + 1) % 12]; chords.adopt(settings); expect("chords: another root", chords.chord != nil && chords.chord?.id != first); chords.stop()
}
part("improvisation") {
    var settings = Settings(); settings.autoSolo = false
    let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!).appending(path: UUID().uuidString), own = Soloist(Player(), Statistics(folder.appending(path: "s")), Course(.solo, settings, folder.appending(path: "c")))
    own.start(settings, waiting: true); let key = own.exercise?.key, bars = own.exercise?.bars
    settings.solo.bars = 8; own.adopt(settings); expect("improvisation: the same key in \(own.exercise?.bars ?? 0) bars, before \(bars ?? 0)", key != nil && own.exercise?.key == key && own.exercise?.bars != bars && own.report == nil)
    settings.solo.keys = [MusicKey(rawValue: key!.rawValue == 9 ? 6 : 9)]; own.adopt(settings); expect("improvisation: another key, \(own.report ?? "nothing said")", own.exercise != nil && own.exercise?.key != key && own.report != nil && own.phase == .ready)
}
part("session") {
    var settings = Settings()
    let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!).appending(path: UUID().uuidString), course = Course(.rhythm, settings, folder.appending(path: "c"))
    let own = Practice([.rhythm: course], Statistics(folder.appending(path: "s")), settings); own.start(); own.begin()
    let block = own.block
    settings.rhythm.share = 20; settings.autoRhythm = false; own.adopt(settings)
    expect("Automatic practice: \(block?.title ?? "no block") stays and is steered", block != nil && own.block == block && own.stage == .training && own.settings.rhythm.share == 20 && own.settings.autoRhythm && !own.isOver())
    settings.practiceWithout = ["Rhythm", Subject.rhythm.rawValue]; own.adopt(settings); expect("Automatic practice: a training that is switched off ends", own.isOver())
    settings.practiceWithout = []; own.adopt(settings); expect("Automatic practice: and goes on when it is on again", !own.isOver())
}
}
print(failed == 0 ? "ALL OK" : "\(failed) FAILED")
exit(failed == 0 ? 0 : 1)
