// Improvisation by imitation: each idea of the tunes over each progression and in each way of playing, in every key: it fits, lies where the hand is, stands on the
// staff, and does not sound while it counts. Then the steps: copied, changed, one like it; what is right, a plain copy, something else, and notes at random.
//   tools/session/build.sh OUT tools/check-ideas.swift -O; beside the check Tunes.ideas
// check-ideas [record]: with a folder that holds a copy of the user's course and settings, what is there is the same after it was opened and saved
import Foundation
import os

let log = Logger(OSLog.disabled)
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func fail(_ text: String) { bad += 1; if bad < 40 { print("BAD ", text) } }
func say(_ text: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", text); if !ok { bad += 1 } }
typealias Hit = SoloExercise.Hit
var seed = UInt64(11)
func chance(_ count: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(count)) }

/// The nearest key that fits at a beat, another one than `old`.
func near(_ own: SoloExercise, _ key: Int, _ beat: Double, not old: Int? = nil) -> Int {
    let allowed = own.moments[own.moment(at: beat)], open = own.way == .tones || own.way == .few ? allowed.tones : allowed.scale
    let fits = (45...100).filter { open.contains($0 % 12) && $0 != old }, others = fits.filter { $0 % 12 != old.map { $0 % 12 } }
    // Where one note alone fits, that one in another octave.
    return (others.isEmpty ? fits : others).min { (abs($0 - key), $0) < (abs($1 - key), $1) }!
}
func plain(_ own: SoloExercise, from start: Double) -> [Hit] { own.line.map { Hit(key: $0.key, beat: $0.on + start, end: $0.off + start) } }
/// The second time as it is asked for: from the beginning of it on.
func asked(_ own: SoloExercise) -> [Hit] {
    let start = own.copied, line = plain(own, from: start)
    switch (own.step, own.change) {
    case (.copy, _), (.own, _): return line
    case (.change, .rhythm):
        // Long notes struck twice; where there are few of them every third note left out.
        guard 3 * line.filter({ $0.end! - $0.beat >= 1 }).count >= line.count else { return line.enumerated().compactMap { $0.offset % 3 == 2 ? nil : Hit(key: $0.element.key, beat: $0.element.beat, end: $0.element.end! + 0.5) } }
        return line.flatMap { hit in hit.end! - hit.beat >= 1 ? [Hit(key: hit.key, beat: hit.beat, end: hit.beat + 0.5), Hit(key: hit.key, beat: hit.beat + 0.5, end: hit.end)] : [hit] }
    case (.change, .end): return line.filter { $0.beat < own.beats - 4 } + [0, 1, 2].map { let at = own.beats - 4 + Double($0); return Hit(key: near(own, 76 - 3 * ($0 % (own.notes == 0 ? 3 : own.notes)), at, not: line.last!.key), beat: at, end: at + 1) }
    case (.change, .place): return stride(from: 0, to: own.round, by: 4).flatMap { bar -> [Hit] in
        var out: [Hit] = []
        for (index, note) in own.line.enumerated() {
            let at = start + bar + note.on, way = index == 0 ? 0 : note.key - own.line[index - 1].key, here = own.moments[own.moment(at: at)], open = (40...100).filter { (own.way == .tones || own.way == .few ? here.tones : here.scale).contains($0 % 12) }
            out.append(Hit(key: index == 0 ? near(own, note.key, at) : way > 0 ? open.first { $0 > out.last!.key }! : way < 0 ? open.last { $0 < out.last!.key }! : out.last!.key, beat: at, end: at + note.off - note.on))
        }
        return out
    }
    case (.manner, _): return line.map { Hit(key: near(own, $0.key + 2, $0.beat, not: $0.key), beat: $0.beat, end: $0.end) }
    }
}
func share(_ own: SoloExercise, _ hits: [Hit]) -> Double { let result = own.judged(hits); return result.right / Double(max(1, result.count)) }

/// A course that finds everything by itself.
@MainActor func course() {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    let folder = FileManager.default.temporaryDirectory.appending(path: "check-ideas-\(ProcessInfo.processInfo.processIdentifier)")
    (Repertoire.shared, Pieces.shared) = (Repertoire(folder.appending(path: "none")), Pieces(folder.appending(path: "none")))
    var day = 100
    let own = Course(.solo, Settings(), folder); own.today = { day }
    own.focus(on: SoloWay.tones.rawValue)
    let one = own.learning.first!
    var seen: [SoloStep] = [], notes: [Int] = []
    // Once a day.
    for _ in 0..<12 where own[one].stage != .known { notes.append(own.notes(solo: one)); seen.append(own.step(solo: one)); own.played(harmony: one, share: 0.95); day += 1 }
    own.focus(on: nil)
    say("over new chords one note of each, then two, then all: \(notes)", Array(notes.prefix(3)) == [1, 2, 0] && Set(notes.dropFirst(2)) == [0] && own.notes(solo: one) == 0)
    say("the scale has no such bound", own.path.first { Solo.way($0) == .scale }.map { own.notes(solo: $0) } == 0)
    say("an item goes from copying on, and leaves nothing out: \(seen.map(\.rawValue).joined(separator: " "))", Array(seen.prefix(3)) == [.copy, .change, .manner] && Set(seen.dropFirst(2)) == [.manner] && own[one].stage == .known)
    let name = String(one.prefix { $0 != ":" }), key = one.split(separator: ":")[2]
    say("copied, changed and twice one like it: now one's own, there", own.step(solo: one) == .own)
    // One idea after the other is copied, as many as there are progressions and keys: nothing opens anywhere else.
    let others = own.path.filter { $0 != one && Solo.way($0) != nil && Songs.split($0) == nil && Solo.way($0) != .few }
    say("not in another key, not over another progression, not with the scale: \(others.count) looked at", !others.isEmpty && others.allSatisfy { own.step(solo: $0) == .copy })
    let few = "\(name):few:\(key)"
    own.keep(few, isKnown: true, steps: 0, due: 999)
    say("on two notes it stays one like it", !own.path.contains(few) || own.step(solo: few) == .manner)
    let fresh = Course(.solo, Settings(), folder.appending(path: "fresh"))
    say("no song before that, nor with two notes alone", { () -> Bool in
        fresh.keep(few, isKnown: true, steps: 0, due: 999)
        return !fresh.hasWork("half") && !fresh.hasWork("chorus")
    }())
    if !Songs.all.isEmpty {
        say("the songs come with the first ideas of one's own", own.hasWork("half") && own.hasWork("chorus"))
        let first = Songs.first(Songs.all, [])!, blues = first.item(.chorus), others = Songs.all.filter { $0.id != first.id }.map { $0.item(.chorus) }
        say("nothing is known of the player: a blues of twelve bars is the first chorus: \(first.title)", first.isBlues && first.bars == 12 && Songs.played(nil, met: []).isEmpty)
        for style in SongStyle.allCases {
            let own = Songs.first(Songs.all, [style])!, isLike = SongStyle.of(LeadBook.shared.named[own.id]!.styles).contains(style)
            say("who plays \(style): \(own.title), \(own.bars) bars, level \(own.level)", isLike && (own.bars <= 16 || !Songs.all.contains { $0.bars <= 16 && SongStyle.of(LeadBook.shared.named[$0.id]!.styles).contains(style) }) || !isLike && own.isBlues)
        }
        Songs.arrange([.solo: own], isStrict: true)
        say("the other choruses wait for it, tunes to vary do not", own.later == Set(others))
        // Where the style comes from: what was played in Lead sheets, unless something was chosen; that, or a piece in Repertoire that is more than wanted.
        let pop = LeadBook.shared.tunes.first { SongStyle.of($0.styles) == [.pop] }!, jazz = Songs.all.filter { SongStyle.of(LeadBook.shared.named[$0.id]!.styles) == [.jazz] }.map { Songs.mark($0.id) }
        var liked = Settings(); liked.leads.styles = ["Pop"]
        let leads = Course(.leads, liked, folder.appending(path: "leads"))
        say("tunes that were met: \(Songs.played(nil, met: Set(jazz)))", Songs.played(nil, met: Set(jazz)) == [.jazz])
        say("a style that was chosen in Lead sheets goes before them: \(Songs.played(leads, met: Set(jazz)))", Songs.played(leads, met: Set(jazz)) == [.pop])
        Repertoire.shared.put(OwnPiece(id: "own-1", state: .want, title: pop.title, composer: pop.by, level: 3))
        say("a piece that is only wanted says nothing", Songs.played(nil, met: []).isEmpty)
        Repertoire.shared.put(OwnPiece(id: "own-1", state: .can, title: pop.title, composer: pop.by, level: 3))
        say("\(pop.title) in Repertoire: \(Songs.played(nil, met: []))", Songs.played(nil, met: []) == [.pop])
        Songs.arrange([.solo: own], isStrict: true)
        let like = Songs.first(Songs.all, [.pop])!
        say("then \(like.title) is the first, and the blues waits, too", own.later == Set(Songs.all.filter { $0.id != like.id }.map { $0.item(.chorus) }))
        Repertoire.shared = Repertoire(folder.appending(path: "none"))
        own.keep(blues, isKnown: false, steps: 1, due: 0); own.see(Songs.mark(first.id))
        Songs.arrange([.solo: own], isStrict: true)
        say("once it was played they come", own.later.isEmpty)
        var some = Settings(); (some.solo.chosen, some.solo.ways, some.solo.songs) = (true, [.chorus], [Songs.all.first { !$0.isBlues }!.id])
        let chosen = Course(.solo, some, folder.appending(path: "chosen"))
        Songs.arrange([.solo: chosen], isStrict: true)
        say("a song that was chosen waits for none", chosen.later.isEmpty && chosen.path.count == 1)
    }
    own.flush()
}

/// A copy of a record: nothing of it is lost.
@MainActor func record(_ path: String) throws {
    struct Item: Decodable, Equatable { var stage = "", steps = 0, due = 0, gap = 0, misses = 0, shown = false }
    struct Record: Decodable { let items: [String: Item], levels: [String: Double]?, isPlaced: Bool?, asked: Int, ladder: Int? }
    let old = URL(fileURLWithPath: path).appending(path: "solo.json"), folder = FileManager.default.temporaryDirectory.appending(path: "check-ideas-record-\(ProcessInfo.processInfo.processIdentifier)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: old, to: folder.appending(path: "solo.json"))
    UserDefaults.standard.register(defaults: ["checkUp": true])
    let before = try JSONDecoder().decode(Record.self, from: Data(contentsOf: old)), own = Course(.solo, Settings(), folder)
    print("the record: \(before.items.count) items, steps \(Dictionary(grouping: before.items.values, by: \.steps).mapValues(\.count).sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", ")), ways \(Set(before.items.keys.compactMap(Solo.way)).map(\.rawValue).sorted().joined(separator: " "))")
    // One from before the easier beginnings (no `ladder`) has been due once more since version 23; nothing else asks for one.
    let isOld = (before.ladder ?? 0) < 3
    say(isOld ? "the check-up that is due since version 23 still is" : "no check-up again", own.awaitsPlacement == isOld)
    say("each item with its stage and steps", before.items.allSatisfy { name, item in own[name].steps == item.steps && own[name].stage.rawValue == item.stage && own[name].due == item.due })
    say("each tempo", (before.levels ?? [:]).allSatisfy { abs(own.tempo(harmony: $0) - $1) < 0.01 || $1 > 200 })
    let next = own.next()
    print("     first there: \(Solo.name(next) ?? next), \(own.step(solo: next).name.lowercased()); items with three steps: \(Set(before.items.keys.filter { own[$0].steps == 3 }.map { own.step(solo: $0).rawValue }).sorted().joined(separator: " "))")
    own.played(harmony: next, share: 0.9)
    own.flush()
    let after = try JSONDecoder().decode(Record.self, from: Data(contentsOf: folder.appending(path: "solo.json")))
    say("after an exercise and saving: \(after.items.count) items, only that one is changed", before.items.allSatisfy { after.items[$0] == $1 || $0 == next })
    guard isOld else { return }
    var kept = try JSONSerialization.jsonObject(with: Data(contentsOf: old)) as! [String: Any]
    kept["ladder"] = 3
    let done = folder.appending(path: "done")
    try FileManager.default.createDirectory(at: done, withIntermediateDirectories: true)
    try JSONSerialization.data(withJSONObject: kept).write(to: done.appending(path: "solo.json"))
    say("the same record with a check-up of today's kind: none comes", !Course(.solo, Settings(), done).awaitsPlacement)
    for share in [1, 0.0] {
        let place = folder.appending(path: "placed \(share)")
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: old, to: place.appending(path: "solo.json"))
        let own = Course(.solo, Settings(), place)
        own.begin()
        var count = 0
        while own.isPlacing, count < 60 { own.placed(own.next(), share); count += 1 }
        let steps = Dictionary(grouping: before.items.keys) { own[$0].stage == .waiting ? "none" : "\(own[$0].steps)" }.mapValues(\.count).sorted { $0.key < $1.key }, next = own.next()
        print("     after that check-up, \(share == 0 ? "nothing" : "all") right, \(count) exercises: steps \(steps.map { "\($0.key): \($0.value)" }.joined(separator: ", ")); first \(Solo.name(next) ?? next), \(own.step(solo: next).name.lowercased())")
        say("it ends, and no other one comes", !own.isPlacing && !own.awaitsPlacement)
        own.flush()
    }
}
try MainActor.assumeIsolated {
    course()
    if CommandLine.arguments.count > 1 { try record(CommandLine.arguments[1]) }
}

struct Rate { var met = 0, all = 0; mutating func add(_ ok: Bool) { all += 1; if ok { met += 1 } }; var text: String { "\(met) of \(all)" }; var share: Double { Double(met) / Double(max(1, all)) } }
var narrow: [String: Set<String>] = [:], exercises = 0, real: Set<String> = [], every: Set<String> = [], phrases: Set<String> = [], rates: [String: Rate] = [:], first: [String: String] = [:]
print("\(Ideas.all.bars.count) ideas of one bar, \(Ideas.all.phrases.values.map(\.count).reduce(0, +)) phrases over \(Ideas.all.phrases.count) progressions")
for progression in Progression.all {
    for way in SoloWay.allCases where way.suits(progression) && !way.isOnSongs {
        let group = "\(progression.id):\(way.rawValue)", ideas = Ideas.order(progression, way)
        every.insert(group)
        var used = 0
        // The notes of the chord also one and two at a time, as over new chords.
        for (idea, notes) in ideas.map({ ($0, 0) }) + [(nil, 0)] + (way == .tones ? [1, 2].flatMap { notes in Ideas.order(progression, way, notes: notes).prefix(5).map { ($0, notes) } + [(nil, notes)] } : []) as [(Idea?, Int)] where used < 12 || idea == nil || notes > 0 {
            for (place, key) in progression.keys.enumerated() where used < 1 || place < 2 {
                for step in SoloStep.allCases where step != .own {
                    for change in step == .change ? SoloChange.allCases : [.rhythm] where change != .place || idea?.isBar ?? true {
                        let own = SoloExercise(progression, way, in: key, turn: used, plan: .init(step: step, change: change, notes: notes), idea: idea), name = "\(group) \(key.name) \(step) \(change) \(notes) \(idea?.id ?? "made up")"
                        // Not what the way asks for: the next one comes.
                        if idea != nil, own.source == nil { continue }
                        exercises += 1
                        if notes > 0 {
                            narrow["\(notes) \(idea == nil ? "made up" : "from tunes")", default: []].insert(progression.id)
                            for moment in own.moments where moment.from < own.round && Set(own.line.filter { $0.on >= moment.from && $0.on < moment.to }.map { $0.key % 12 }).count > notes { fail("\(name): more than \(notes) notes over \(moment.symbol)") }
                        }
                        if place == 0, step == .copy, notes == 0 {
                            used += 1
                            if let idea { real.insert(group); if !idea.isBar { phrases.insert(progression.id) } }
                            if used <= 5, idea != nil { first[group, default: ""] += (first[group] == nil ? "" : " | ") + own.line.prefix(6).map { "\($0.key)@\($0.on.formatted())" }.joined(separator: " ") }
                        }
                        if own.beats != 2 * own.round || own.copied != own.round || own.listened != own.round { fail("\(name): \(own.beats) beats, \(own.round) once round") }
                        for note in own.line where !(55...93).contains(note.key) || !own.moments[own.moment(at: note.on)].scale.contains(note.key % 12) || note.off <= note.on || note.off > own.round + 0.01 { fail("\(name): \(note.key) at \(note.on) to \(note.off)") }
                        if zip(own.line, own.line.dropFirst()).contains(where: { $1.on < $0.on }) { fail("\(name): the notes are not in their order") }
                        if own.phrases.contains(where: { $0.off > own.copied + 0.01 }) { fail("\(name): the idea sounds while it counts") }
                        if own.stage(at: -own.round) != .listen || own.stage(at: 0) != .copy || own.stage(at: own.copied) != (step == .copy ? .copy : .own) { fail("\(name): what is asked when") }
                        if let sheet = own.written { for bar in sheet.bars.indices where sheet.excess(bar) != 0 { fail("\(name): bar \(bar + 1) on the staff \(sheet.excess(bar))") } } else { fail("\(name): not on the staff") }
                        let once = plain(own, from: 0), right = share(own, once + asked(own)), label = (step == .change ? "\(change)" : "\(step)") + (notes == 0 ? "" : ", \(notes) of each chord")
                        // A motif, guide tones and altered scales have a rule of their own beside the step, which this player does not know.
                        let isPlain = ![.motif, .guide, .altered].contains(way)
                        if step == .copy ? right < 0.999 : isPlain && right < 0.8 { rates["\(label): as it is asked, fails", default: Rate()].add(true); if rates["\(label): as it is asked, fails"]!.met < 4 { print("     \(name): \(Int(100 * right)) %, \(own.judged(once + asked(own)).text)") } } else { rates["\(label): as it is asked, fails", default: Rate()].add(false) }
                        if step != .copy { rates["\(label): a plain copy passes", default: Rate()].add(share(own, once + plain(own, from: own.copied)) >= 0.8) }
                        let wild = stride(from: own.copied, to: own.beats, by: 1).map { Hit(key: 60 + chance(24), beat: $0, end: $0 + 1) }
                        rates["\(label): notes at random pass", default: Rate()].add(share(own, once + wild) >= 0.8)
                        let fitting = stride(from: own.copied, to: own.beats, by: 0.5).map { Hit(key: near(own, 60 + chance(24), $0), beat: $0, end: $0 + 0.5) }
                        rates["\(label): a line of eighths that fits passes", default: Rate()].add(share(own, once + fitting) >= 0.8)
                        if notes > 0, step == .manner {
                            // All notes of the chord where one or two are asked for: four over the shortest one.
                            var count = 0
                            let long = min(1, own.moments.map { $0.to - $0.from }.min()! / 4), all = stride(from: own.copied, to: own.beats, by: long).map { beat -> Hit in count += 1; return Hit(key: near(own, 64 + 4 * (count % 4), beat), beat: beat, end: beat + long) }
                            rates["\(label): all notes of the chord pass", default: Rate()].add(share(own, once + all) >= 0.8)
                        }
                        if share(own, once) != 0 { fail("\(name): the first time alone counts") }
                        if step == .copy {
                            // Slips as they happen: a key beside it, a note late or left out.
                            let slips = plain(own, from: own.copied).enumerated().compactMap { index, hit in chance(10) == 0 ? nil : Hit(key: hit.key + (chance(20) == 0 ? 1 : 0), beat: hit.beat + Double(chance(41) - 20) / 100, end: hit.end) }
                            rates["copy: with 15 slips in 100 notes passes", default: Rate()].add(share(own, once + slips) >= 0.8)
                        }
                    }
                }
            }
        }
    }
}
print("\(exercises) exercises; \(real.count) of \(every.count) pairs of progression and way have ideas from tunes, \(phrases.count) progressions whole phrases")
print("so many notes of each chord: \(narrow.map { "\($0.key) \($0.value.count) progressions" }.sorted().joined(separator: ", "))")
for (name, rate) in rates.sorted(by: { $0.key < $1.key }) { print("  \(name): \(rate.text)") }
for name in ["I*2:few", "I-V-vi-IV:tones", "I-V-vi-IV:scale", "ii7-V7-Imaj7*2:tones", "ii7-V7-Imaj7*2:scale", "ii7-V7-Imaj7*2:guide", "ii7-V7-Imaj7*2:fours", "i-♭VI-♭VII-i:scale"] { print("  first ideas, \(name): \(first[name] ?? "none")") }
for label in ["rhythm", "end", "place", "manner"].flatMap({ own in ["", ", 1 of each chord", ", 2 of each chord"].map { own + $0 } }) {
    say("\(label): what is asked for passes", rates["\(label): as it is asked, fails"]!.share <= 0.02)
    say("\(label): a plain copy does not", rates["\(label): a plain copy passes"]!.share <= 0.01)
    say("\(label): notes at random do not, but for one of twenty", rates["\(label): notes at random pass"]!.share <= 0.05)
}
for notes in 1...2 { say("\(notes) of each chord: ideas from tunes over \(narrow["\(notes) from tunes"]?.count ?? 0) progressions; all notes of the chord do not pass", rates["manner, \(notes) of each chord: all notes of the chord pass"]!.share <= 0.05) }
say("copied: the idea passes, notes at random and another line do not", rates["copy: as it is asked, fails"]!.met == 0 && rates["copy: notes at random pass"]!.met == 0 && rates["copy: a line of eighths that fits passes"]!.met == 0)

print(bad == 0 ? "all passed" : "\(bad) bad")
exit(bad == 0 ? 0 : 1)
