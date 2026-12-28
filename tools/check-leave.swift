// Leaving notes out: what counts on the extracts of the app, whether pages are found at every level and how long that takes, who passes and who does not,
// and the order of the steps over eight weeks.
//   tools/session/build.sh OUT tools/check-leave.swift; HOMEDIR=(an empty folder) CFFIXED_USER_HOME=(the same) OUT [rule [EVERY] | course | pages | players], beside it the .scores and a folder `data`, see Engraver.swift
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
UserDefaults.standard.register(defaults: ["checkUp": false])
nonisolated(unsafe) var failed = 0
func expect(_ name: String, _ ok: Bool) { if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name) }
func per(_ share: Double) -> String { "\(Int((100 * share).rounded())) %" }
func one(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }

/// Every so many extracts, each in another key: the bass and the tune are there on the strong beats, and a note that gives the chord where the music has one.
@MainActor func rule(_ every: Int) {
    let library = Library.shared, steps: [SpareStep] = [.first, .strong, .outer, .tune, .chord]
    var count = 0, spans = 0, bare = 0, thirds = 0, without = 0, wrong: [String: [String]] = [:], shares: [Int: (Double, Int)] = [:], kinds: [Spare.Kind: Int] = [:], all = 0, unread = 0, sung = (before: 0, now: 0)
    for index in stride(from: 0, to: library.extracts.count, by: every) where library.extracts[index].layout == .two {
        let key = MusicKey(rawValue: count % 15 + (library.extracts[index].isMinor ? 15 : 0)), id = library.id(index)
        guard let piece = try? library.piece(index, in: key) else { unread += 1; continue }
        count += 1
        let notes = piece.notes, struck = notes.indices.filter { notes[$0].key > 0 && notes[$0].end > notes[$0].start && notes[$0].touch != .grace }
        func bad(_ what: String) { wrong[what, default: []].append(id) }
        var before: Set<Int> = []
        for step in steps {
            let spare = Spare(piece, step), own = Set(spare.parts.keys)
            if !before.isSubset(of: own) { bad("\(step.rawValue) without a note of the step before") }
            before = own
            if own.union(spare.kinds.keys) != Set(notes.indices.filter { notes[$0].key > 0 }) { bad("a note that is neither") }
            func isThere(_ note: Int) -> Bool { own.contains { notes[$0].key == notes[note].key && notes[$0].start == notes[note].start } }
            for span in spare.spans {
                let left = struck.filter { notes[$0].staff == 1 && span.contains(notes[$0].start) }, first = left.map { notes[$0].start }.min()
                if let low = left.filter({ notes[$0].start == first }).min(by: { notes[$0].key < notes[$1].key }), !isThere(low) { bad("\(step.rawValue) without the bass") }
                if step.hasTune, let top = struck.filter({ notes[$0].staff == 0 && notes[$0].start == span.lowerBound }).max(by: { notes[$0].key < notes[$1].key }),
                   !struck.contains(where: { notes[$0].staff == 0 && notes[$0].start < span.lowerBound && notes[$0].end > span.lowerBound && notes[$0].key > notes[top].key }), !isThere(top) { bad("\(step.rawValue) without the tune") }
                guard step == .chord else { continue }
                (spans, bare) = (spans + 1, bare + (left.isEmpty ? 1 : 0))
                guard let bass = left.filter({ notes[$0].start == first }).map({ notes[$0].key }).min() else { continue }
                func has(_ steps: Set<Int>, _ some: [Int]) -> Bool { some.contains { steps.contains((notes[$0].key - bass + 120) % 12) } }
                let here = struck.filter { span.contains(notes[$0].start) }, held = own.filter { notes[$0].start < span.lowerBound && notes[$0].end > span.lowerBound }, counted = here.filter(own.contains) + held
                if has([3, 4], counted) { thirds += 1 } else if has([3, 4], here) { bad("a third is left out") } else if !has([10, 11], counted), has([10, 11], here) { bad("a seventh is left out") } else { without += 1 }
            }
            if step == .chord {
                let level = Int(library.level(index, sharps: key.sharps).rounded()), old = shares[level] ?? (0, 0)
                shares[level] = (old.0 + spare.share, old.1 + 1)
                for kind in spare.kinds.values { kinds[kind, default: 0] += 1 }
                all += spare.parts.count + spare.kinds.count
                // The singer's own notes are left to them.
                if library.work(index).isSong { sung.before += spare.parts.values.filter { $0 == .tune }.count; sung.now += Spare(piece, .singer).parts.values.filter { $0 == .tune }.count }
            }
        }
    }
    print("    \(count) extracts, \(unread) not read; strong beats \(spans), without a note in the left hand \(per(Double(bare) / Double(max(1, spans)))), with a third \(per(Double(thirds) / Double(max(1, spans)))), with neither third nor seventh \(per(Double(without) / Double(max(1, spans))))")
    print("    what counts, by level: \(shares.sorted { $0.key < $1.key }.map { "\($0.key): \(per($0.value.0 / Double($0.value.1)))" }.joined(separator: ", ")); may go: \(kinds.sorted { $0.value > $1.value }.map { "\($0.key.rawValue) \(per(Double($0.value) / Double(max(1, all))))" }.joined(separator: ", "))")
    print("    songs: \(sung.before) notes of the tune in the piano, \(sung.now) where nobody sings")
    expect("what counts by the rule, on \(count) extracts: \(wrong.map { "\($0.key) \($0.value.count) \($0.value.prefix(3))" })", count > 0 && wrong.isEmpty && unread == 0)
    expect("the harder the page, the more may go: about half of it at levels 4 to 10", (4...10).allSatisfy { level in shares[level].map { (0.3...0.65).contains($0.0 / Double($0.1)) } ?? true })
    expect("the singer has a part of the tune", sung.now < sung.before)
}

/// Where the strong beats are.
func beats() {
    let all = [(4, 4), (2, 2), (3, 4), (2, 4), (6, 8), (12, 8), (9, 8), (3, 8), (5, 4), (3, 2), (6, 4), (4, 8)].map { "\($0)/\($1) \(Spare.strong($0, $1).map { $0 / 240 })" }
    expect("strong beats in eighths: \(all.joined(separator: ", "))", Spare.strong(4, 4) == [0, 960] && Spare.strong(6, 8) == [0, 720] && Spare.strong(3, 4) == [0] && Spare.strong(2, 4) == [0] && Spare.strong(12, 8) == [0, 720, 1440, 2160] && Spare.strong(5, 4) == [0, 1440])
}

@MainActor func chosen(_ step: SpareStep, _ level: Double) -> Settings {
    var settings = Settings()
    (settings.autoSpare, settings.spare.step, settings.spare.levelLow, settings.spare.levelHigh) = (false, step, Int(10 * level) - 5, Int(10 * level) + 5)
    return settings
}

/// For each step and for players of several levels: pages are found, near the level that is wanted, with something to leave out, and in no time. Of the chosen music,
/// but for the step that has none of it.
@MainActor func pages(_ music: SpareMusic) {
    var slow = Duration.zero, works: Set<String> = [], operas = (pages: 0, sung: 0)
    let library = Library.shared
    print("    \(music.rawValue): \(library.works.filter { music == .all || $0.isTheatre }.count) pieces, \(library.extracts.filter { music == .all || library.works[$0.work].isTheatre }.count) extracts")
    for step in SpareStep.allCases {
        var rows: [String] = [], odd: [String] = []
        for own in [2.0, 3, 4, 5, 6, 8] {
            let level = min(SpareStep.hardest(for: own), own + step.above(3))
            var settings = chosen(step, level)
            settings.spare.music = music
            Clock.now = 2000
            let (reader, _, _, _) = session(.spare, settings)
            reader.start(settings, waiting: false)
            guard reader.phase == .playing else { odd.append("none at \(one(level))"); continue }
            var times: [Duration] = [], shares: [Double] = [], levels: [Double] = [], lines: [Int] = []
            for _ in 0..<6 {
                var next: Passage?
                reader.following = []
                times.append(ContinuousClock().measure { next = reader.nextPage() })
                guard let next, let spare = next.spare else { odd.append("none at \(one(level))"); continue }
                shares.append(step.kind.map(spare.share) ?? spare.share); levels.append(next.level ?? 0); lines.append(1 + reader.following.count)
                if step == .singer, next.sung.isEmpty { odd.append("nobody sings") }
                if let index = library.index(of: String(next.id.drop { $0 != ":" }.dropFirst())) {
                    let work = library.work(index)
                    works.insert(work.id)
                    if music == .theatre, step != .choir, !work.isTheatre { odd.append("not from an opera: \(work.title)") }
                    if step == .stage, work.isSong { operas = (operas.pages + 1, operas.sung + (next.sung.isEmpty ? 0 : 1)) }
                    if !step.sings, !next.sung.isEmpty { odd.append("somebody sings") }
                } else { odd.append("no extract \(next.id)") }
                if step != .stage, spare.kinds.isEmpty { odd.append("nothing to leave out") }
                if next.piece.key.name.isEmpty || next.source == nil { odd.append("no source") }
            }
            slow = max(slow, times.max()!)
            func mean(_ all: [Double]) -> Double { all.reduce(0, +) / Double(max(1, all.count)) }
            if let far = levels.map({ abs($0 - level) }).max(), far > 1.5 { odd.append("level \(levels.map(one)) for \(one(level))") }
            rows.append("\(one(level)): \(per(mean(shares)))\(step == .stage ? ", lines \(lines.map(String.init).joined())" : ""), \(Int(times.max()! / .milliseconds(1))) ms")
            reader.stop()
        }
        expect("\(step.name): \(rows.joined(separator: "; "))\(odd.isEmpty ? "" : " \(odd)")", odd.isEmpty)
    }
    print("    pages from \(works.count) pieces; on \(operas.sung) of \(operas.pages) pages from operas somebody sings")
    expect("\(music.rawValue): the slowest page took \(Int(slow / .milliseconds(1))) ms", slow < .seconds(4))
}

/// Whoever plays only what counts passes, also with the bass and the chord in other octaves; whoever loses the beat, the bass or the keys does not.
@MainActor func players() {
    struct Way { let name: String, isGood: Bool, steps: [SpareStep], play: (Passage, [Spare.Part], Int, Int, Hit) -> [Hit] }
    let early: [SpareStep] = [.first, .strong, .outer, .tune, .chord], all = SpareStep.allCases.filter { $0 != .stage }
    /// The strong beat to which a moment belongs, from the beginning.
    func span(_ page: Passage, _ tick: Int) -> Int { page.spare!.spans.lastIndex { page.sounds($0.lowerBound) <= Double(tick) + 1 } ?? 0 }
    let ways = [
        Way(name: "only what counts", isGood: true, steps: all) { _, parts, _, _, hit in parts.isEmpty ? [] : [hit] },
        Way(name: "every note as written", isGood: true, steps: all) { _, _, _, _, hit in [hit] },
        Way(name: "the bass an octave lower and the note of the chord an octave higher", isGood: true, steps: early + [.own]) { _, parts, _, _, hit in
            guard let part = parts.first else { return [] }
            return [Hit(key: part == .bass && hit.key > 33 ? hit.key - 12 : part == .chord ? hit.key + 12 : hit.key, on: hit.on, off: hit.off)]
        },
        Way(name: "one note in twenty-five left out", isGood: true, steps: [.tune, .chord, .own]) { _, parts, number, _, hit in parts.isEmpty || number % 25 == 24 ? [] : [hit] },
        Way(name: "stands still for two strong beats, then goes on late", isGood: false, steps: all) { page, parts, _, tick, hit in
            let spans = page.spare!.spans, lost = 1, late = Double(spans[min(spans.count - 1, lost + 2)].lowerBound - spans[lost].lowerBound) * page.tick
            return parts.isEmpty ? [] : span(page, tick) < lost ? [hit] : [Hit(key: hit.key, on: hit.on + late, off: hit.off + late)]
        },
        Way(name: "without the bass", isGood: false, steps: early) { _, parts, _, _, hit in parts.isEmpty || parts.contains(.bass) ? [] : [hit] },
        Way(name: "one key in six wrong besides", isGood: false, steps: [.chord, .own]) { page, parts, number, _, hit in
            if parts.isEmpty { return [] }
            guard number % 6 == 5 else { return [hit] }
            let tick = (hit.on - page.start) / page.tick, tones = (1..<12).filter { step in [-60.0, 0, 60].allSatisfy { !page.spare!.isThere(hit.key + step, at: tick + $0) } }
            return [hit] + (tones.first.map { [Hit(key: hit.key + $0, on: hit.on + 0.01, off: hit.off)] } ?? [])
        },
        Way(name: "nothing", isGood: false, steps: early) { _, _, _, _, _ in [] },
    ]
    for way in ways {
        var rows: [String] = [], good = 0, count = 0, least = 1.0, examples: [String] = []
        for step in way.steps {
            Clock.now = 2000
            let settings = chosen(step, step.above(3) + 3.5), (reader, _, _, hand) = session(.spare, settings)
            var numbers: [Int: Int] = [:]
            hand.step = 0.01
            hand.change = { page, tick, key, hit in
                let own = reader.passages[page], notes = own.piece.notes, spare = own.spare!
                let parts = notes.indices.filter { notes[$0].key + own.shift == key && abs(own.sounds(notes[$0].start) - Double(tick)) < 2 }.compactMap { spare.parts[$0] }
                if !parts.isEmpty { numbers[page, default: 0] += 1 }
                return way.play(own, parts, numbers[page] ?? 0, tick, hit)
            }
            reader.start(settings, waiting: false)
            hand.go(Clock.now + 3000) { reader.answered >= 6 }
            let results = reader.passages.prefix(reader.answered).compactMap(\.spared).filter { way.isGood || $0.beats.count > 3 && ($0.count > 11 || !way.name.hasPrefix("one key")) }, passed = results.filter(reader.course.isGood)
            (good, count, least) = (good + passed.count, count + results.count, min(least, results.map(\.share).min() ?? 1))
            rows.append("\(step.rawValue) \(passed.count)/\(results.count)")
            if way.isGood != (passed.count == results.count) { examples += results.filter { reader.course.isGood($0) != way.isGood }.prefix(2).map { "\(step.rawValue): \($0.words)\($0.isStopped ? ", stopped" : "")" } }
            if way.name.hasPrefix("every"), !results.contains(where: { $0.more > 0 }) { examples.append("\(step.rawValue): nothing more") }
            if way.name.hasPrefix("stands"), results.contains(where: { !$0.isStopped }) { examples.append("\(step.rawValue): not stopped") }
            reader.stop()
        }
        expect("\(way.name): \(good) of \(count) pages good, \(rows.joined(separator: ", ")); least \(per(least))\(examples.isEmpty ? "" : " \(examples.prefix(6))")", count > 0 && (way.isGood ? Double(good) >= 0.95 * Double(count) : Double(good) <= 0.03 * Double(count)))
    }
}

/// What stands there in grey, when; and another line that is named as the tune.
@MainActor func shown() {
    Clock.now = 2000
    for (step, before, during, after) in [(SpareStep.chord, 1.0, 1.0, 1.0), (.own, 1, 0, 1), (.stage, 0, 0, 1)] {
        let settings = chosen(step, 6), (reader, _, _, hand) = session(.spare, settings)
        reader.start(settings, waiting: false)
        let page = reader.passages[0], open = page.spare!.kinds.keys
        func grey() -> Double { Double(open.filter(page.isGrey).count) / Double(max(1, open.count)) }
        let first = grey()
        hand.go(page.start + 0.1)
        let begun = grey()
        hand.go(page.end + 1.5)
        expect("\(step.name): grey \(per(first)) of what may go before the first beat, \(per(begun)) after it, \(per(grey())) at the end", (first, begun, grey()) == (before, during, after) && !page.spare!.parts.keys.contains(where: page.isGrey))
        reader.stop()
    }
    let settings = chosen(.chord, 5), (reader, _, _, hand) = session(.spare, settings)
    hand.change = { page, tick, key, hit in
        let own = reader.passages[page], notes = own.piece.notes
        return notes.indices.contains { notes[$0].key + own.shift == key && abs(own.sounds(notes[$0].start) - Double(tick)) < 2 && own.spare!.counts($0) } ? [hit] : []
    }
    reader.start(settings, waiting: false)
    let page = reader.passages[0], id = String(page.id.drop { $0 != ":" }.dropFirst())
    expect("no line is named while it is played", !reader.canChoose(page))
    hand.go(page.end + 0.4); reader.pause()
    let before = page.spared!, notes = page.piece.notes, low = page.spare!.kinds.keys.filter { notes[$0].staff == 1 && notes[$0].end > notes[$0].start }.min() ?? page.spare!.parts.first { $0.value == .bass }!.key
    expect("in a break it is", reader.canChoose(page))
    reader.choose(low, of: page)
    let now = page.spared!, lines = Set(page.spare!.parts.filter { $0.value == .tune }.map { notes[$0.key].staff })
    expect("the tune is in the left hand now: \(before.words), then \(now.words)", TuneLine.all[id] != nil && lines == [1] && now.keys == before.keys && now.beats.count == before.beats.count)
    let again = Spare(page.piece, .tune, line: TuneLine.all[id])
    expect("and stays there", again.parts.filter { $0.value == .tune }.allSatisfy { notes[$0.key].staff == 1 })
    hand.go(Clock.now + 5); reader.resume(); hand.again()
    let answered = reader.answered
    hand.go(Clock.now + 120) { reader.answered > answered }
    expect("and the training goes on", reader.answered > answered && reader.phase == .playing)
    reader.stop()
}

/// Eight weeks with six pages a day: one step after the other, never harder than what bass and tune allow, an easier page of strong beats after a stop.
@MainActor func weeks() {
    let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!)
    for (own, most) in [(3.0, 5.0), (4, 6), (5, 7), (6, 9), (7, 10)] {
        for (name, start, gain) in [("quick", 0.75, 0.05), ("slow", 0.3, 0.03), ("never", 0.0, 0.0)] {
            let folder = home.appending(path: UUID().uuidString), reading = Course(.keys, Settings(), folder), course = Course(.spare, Settings(), folder)
            var day = 200, page = 0, firsts: [(step: String, day: Int)] = [], odd: [String] = [], skill: [String: Double] = [:], stops = 0, highest = 0.0, lowest = 10.0, due = false, again = 0
            (reading.today, course.today, course.reading) = ({ day }, { day }, reading)
            reading.reach(level: own)
            course.begin()
            for number in 0..<56 {
                for _ in 0..<6 {
                    page += 1
                    let item = course.next(), step = SpareStep(rawValue: item)!, level = course.pageLevel(step), isLow = step.hasTune && course.takeStop()
                    if step.hasTune, isLow != due { odd.append("a stop is \(due ? "not " : "")followed by the strong beats") }
                    if step.hasTune { due = false }
                    if !firsts.contains(where: { $0.step == item }) {
                        if item != course.path[firsts.count] { odd.append("\(item) out of turn") }
                        if let last = firsts.last, !course.isFirm(last.step) { odd.append("\(item) before \(last.step) is firm") }
                        firsts.append((item, number + 1))
                    } else if firsts.last!.step != item { again += 1 }
                    (highest, lowest) = (max(highest, level), min(lowest, level))
                    if level > most { odd.append("\(one(level)) for \(one(own))") }
                    let chance = min(0.97, start + (skill[item] ?? 0) + (isLow ? 0.3 : 0)); skill[item, default: 0] += gain
                    let isGood = Double.random(in: 0..<1) < chance, isStop = !isGood && Double.random(in: 0..<1) < 0.3
                    let share = isGood ? Double.random(in: 0.85...1) : .random(in: 0.4...0.75)
                    if isStop { (stops, due) = (stops + 1, true) }
                    course.played(spare: item, ids: ["page \(page)"], .init(beats: (0..<8).map { isGood || (isStop ? $0 < 4 : $0 % 3 > 0) }, points: 20 * share, count: 20, keys: 20), isLow: isLow)
                    if !course.seen.contains("page \(page)") || !reading.seen.contains("page \(page)") { odd.append("not kept as seen") }
                }
                day += 1
            }
            print("    reads level \(one(own)), \(name): \(firsts.map { "\($0.step) \($0.day)" }.joined(separator: ", ")); levels \(one(lowest)) to \(one(highest)), \(stops) stops, \(again) pages of earlier steps of \(page)")
            expect("level \(one(own)), \(name): \(firsts.count) steps in order\(odd.isEmpty ? "" : " \(odd.count) \(odd.prefix(4))")", odd.isEmpty && (name == "quick" ? firsts.count > 6 : name == "never" ? firsts.count == 1 : firsts.count > 1))
        }
    }
}

MainActor.assumeIsolated {
    let what = CommandLine.arguments.dropFirst().first
    if what == nil || what == "rule" { beats(); rule(CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2])! : 40) }
    if what == nil || what == "course" { weeks() }
    if what == nil || what == "pages" { for music in SpareMusic.allCases { pages(music) } }
    if what == nil || what == "players" { shown(); players() }
    print(failed == 0 ? "all checks passed" : "\(failed) checks failed")
}
