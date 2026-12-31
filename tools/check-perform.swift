// The judge of one take (Take.swift): made-up playings of real pieces and extracts, with wrong notes, a stop, going back, jumping ahead, a slower tempo, an early end, long
// holds at fermatas, rests and ends of sections, written repeats, any bars of a piece, a page that goes dark, a place in the middle. For each kind: how many of how many are judged rightly.
// Then what is kept of it (Takes.swift): one cold start a day, which piece, how much of it is known, the places to begin at; and the steps of the course.
//   tools/session/build.sh OUT tools/check-perform.swift -O
//   beside it the .scores, Repertoire.pieces and Verovio's data; check-perform EMPTY_FOLDER [PLAYINGS]
import Foundation
import os

let log = Logger(subsystem: "check", category: "perform")
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func expect(_ name: String, _ isRight: Bool, _ more: String = "") { print(isRight ? "ok  " : "BAD ", name, more); if !isRight { bad += 1 } }
let folder = URL(fileURLWithPath: CommandLine.arguments[1]), rounds = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2])! : 200

/// A pianist: the tempo wavers and bends, chords are not quite together, and so many notes are left out, wrong or too many.
struct Pianist {
    var left = 0.035, wrong = 0.016, added = 0.037, spread = 0.02, waver = 0.02
    static let beginner = Pianist(left: 0.06, wrong: 0.04, added: 0.05, spread: 0.035, waver: 0.05)

    /// Chords in the order in which they are played, and seconds that pass before each besides its own.
    func play(_ ground: Terrain, _ order: [(chord: Int, wait: Double)], tempo: Double) -> [Stroke] {
        var out: [Stroke] = [], now = 0.5, pace = 60 / tempo, last: Int?
        for (chord, wait) in order {
            if let last {
                let next = min(ground.chords.count - 1, last + 1)
                now += (ground.chords[next].at - ground.chords[last].at) * pace
            }
            now += wait
            last = chord
            pace = min(75 / tempo, max(48 / tempo, pace * Double.random(in: 1 - waver...1 + waver)))
            for note in ground.firsts[chord]..<ground.firsts[chord + 1] {
                if Double.random(in: 0..<1) < left { continue }
                let own = ground.notes[note], off = Double.random(in: 0..<1) < wrong ? [-2, -1, 1, 2].randomElement()! : 0, on = now + Double.random(in: 0...max(0.0001, spread))
                out.append(Stroke(key: own.key + off, on: on, off: on + max(0.05, 0.9 * (own.off - own.on) * pace), velocity: 60))
                if Double.random(in: 0..<1) < added { out.append(Stroke(key: own.key + [-2, -1, 1, 2].randomElement()!, on: on + Double.random(in: 0...0.08), off: on + 0.2, velocity: 40)) }
            }
        }
        return out.sorted { $0.on < $1.on }
    }
}

@MainActor func go() throws {
    // MARK: The music
    let pieces = Pieces(folder.appending(path: "pieces")), library = Library.shared
    var music: [(name: String, sheet: Sheet, sections: [Int])] = [], repeated: [(name: String, sheet: Sheet, marks: Marks)] = []
    guard let shelf = pieces.scores else { return expect("Repertoire.pieces beside the check", false) }
    for entry in shelf.entries.shuffled() where music.count < 60 {
        guard let file = try? pieces.file(entry, of: shelf), let sheet = try? Sheet(file: file), sheet.bars.count >= 12, sheet.bars.count <= 160 else { continue }
        let marks = Marks(sheet)
        if !marks.jumps.isEmpty { repeated.append((entry.title, sheet, marks)) }
        music.append((entry.title, sheet, Work(id: "x", sheet: sheet, source: .own).sections.map(\.lowerBound)))
    }
    let whole = music.count, shorts = Shorts(library)
    var tries = 0
    while music.count < whole + 60, tries < 400 {
        tries += 1
        guard let own = shorts.next(level: Double.random(in: 1...5), bars: 8...16, not: []), let sheet = shorts.sheet(own) else { continue }
        music.append((shorts.title(own), sheet, Work(id: "x", sheet: sheet, source: .own).sections.map(\.lowerBound)))
    }
    let grounds = music.map { Terrain($0.sheet, sections: $0.sections) }
    func bars(_ part: some Sequence<(name: String, sheet: Sheet, sections: [Int])>) -> String { let all = part.map(\.sheet.bars.count); return "\(all.min() ?? 0) to \(all.max() ?? 0) bars" }
    expect("music", whole >= 40 && music.count >= whole + 40, "\(whole) pieces of \(bars(music[..<whole])), \(music.count - whole) extracts of \(bars(music[whole...])) in \(tries) tries")
    print("     fermatas in \(music.filter { $0.sheet.bars.contains { $0.voices.contains { $0.events.contains { $0.marks.contains("fermata") } } } }.count) of them")

    // MARK: Kinds of playing
    enum Kind: String, CaseIterable { case clean = "to the end, no slip", slow = "at half the tempo", stop = "one stop, then on", back = "a stop, then back a bar or two", again = "back without a stop", ahead = "a stop, then ahead", early = "ends early", fermata = "long hold at a fermata", rest = "long hold at a rest or the end of a section", other = "another piece" }
    for (player, name, least) in [(Pianist(), "as a concert pianist", 0.9), (Pianist.beginner, "with twice as many wrong notes", 0.8)] {
        for kind in Kind.allCases {
            var right = 0, all = 0, wrongs: [String] = []
            for _ in 0..<rounds {
                let pick = Int.random(in: 0..<music.count), ground = grounds[pick], sheet = music[pick].sheet, count = ground.chords.count
                guard count > 16 else { continue }
                var order = (0..<count).map { (chord: $0, wait: 0.0) }, tempo = Double.random(in: 0.7...1.1) * Double(min(140, max(50, sheet.tempo)))
                // Where something happens: not at once, and not at a place where time may pass.
                let open = (count / 6..<count * 5 / 6).filter { !ground.loose.contains($0) && ground.chords[$0 + 1].at - ground.chords[$0].at < 2.1 }
                guard let place = open.randomElement() else { continue }
                var wanted: (slips: Int, way: Outcome.Way?, bar: Int, to: Int, last: Int) = (0, nil, 0, 0, ground.bars.count - 2)
                switch kind {
                case .clean: break
                case .slow: tempo *= 0.5
                case .stop:
                    order[place + 1].wait = Double.random(in: 2.6...8)
                    wanted = (1, .on, ground.bar(place + 1), ground.bar(place + 1), wanted.last)
                case .back, .again:
                    let bar = max(0, ground.bar(place) - Int.random(in: 0...1)), to = (0...place).first { ground.chords[$0].at >= ground.bars[bar] - 0.01 }!
                    guard place - to + 1 >= 4 else { continue }
                    order.insert(contentsOf: (to...place).map { ($0, 0) }, at: place + 1)
                    if kind == .back { order[place + 1].wait = Double.random(in: 1.5...5) }
                    wanted = (1, .back, ground.bar(place + 1), ground.bar(to), wanted.last)
                case .ahead:
                    let bar = ground.bar(place) + Int.random(in: 2...4)
                    guard bar < ground.bars.count - 3, let to = (place + 5..<count).first(where: { ground.chords[$0].at >= ground.bars[bar] - 0.01 }), count - to > 4 else { continue }
                    order.removeSubrange(place + 1..<to)
                    order[place + 1].wait = Double.random(in: 1.5...5)
                    wanted = (1, .ahead, ground.bar(place + 1), ground.bar(to), wanted.last)
                case .early:
                    guard place > 4 else { continue }
                    order.removeSubrange((place + 1)...)
                    wanted.last = ground.bar(place)
                case .fermata:
                    let held = Set(sheet.bars.indices.flatMap { bar in sheet.bars[bar].voices.flatMap { voice in zip(voice.events, Sheet.starts(voice.events, bar: sheet.ticks(of: bar))).filter { $0.0.marks.contains("fermata") }.map { ground.bars[bar] + Double($0.1) / 480 } } })
                    let places = (0..<count - 1).filter { index in held.contains { abs($0 - ground.chords[index].at) < 0.01 } }
                    guard !places.isEmpty else { continue }
                    for own in places { order[own + 1].wait = Double.random(in: 1...4) }
                case .rest:
                    let places = ground.loose.filter { $0 < count - 1 }.shuffled().prefix(3)
                    guard !places.isEmpty else { continue }
                    for own in places { order[own + 1].wait = Double.random(in: 1...4) }
                case .other:
                    // Neither the end nor nearly all of the notes may come out of it.
                    let other = (pick + Int.random(in: 1..<music.count)) % music.count
                    let verdict = Judge(player.play(grounds[other], (0..<grounds[other].chords.count).map { ($0, 0) }, tempo: 90), on: ground).verdict
                    all += 1
                    if !verdict.isReached || verdict.wentBack || verdict.share < 0.9 { right += 1 }
                    continue
                }
                let verdict = Judge(player.play(ground, order, tempo: tempo), on: ground).verdict
                all += 1
                let near = wanted.way == .on ? 0 : 1
                let isEnd = verdict.isReached == (kind != .early) && abs(verdict.last - wanted.last) <= (kind == .early ? 1 : 0)
                let isSlip = verdict.slips.count == wanted.slips && (wanted.slips == 0 || verdict.slips[0].way == wanted.way && abs(verdict.slips[0].bar - wanted.bar) <= near && abs(verdict.slips[0].to - wanted.to) <= near)
                let isNotes = abs(verdict.share - (1 - player.left - player.wrong)) < 0.12
                if isEnd && isSlip && isNotes { right += 1 } else if wrongs.count < 3 { wrongs.append("\(music[pick].name) (\(count) chords): wanted \(wanted), said \(sheet.line(verdict)) \(Int(100 * verdict.share)) \(verdict.slips.map { "\($0.bar) \(Int($0.seconds)) s \($0.way.rawValue) \($0.to)" })") }
            }
            let share = Double(right) / Double(max(1, all))
            expect("\(name): \(kind.rawValue)", all > 0 && share >= least, "\(right) of \(all)")
            if share < 0.97 { wrongs.forEach { print("       ", $0) } }
        }
    }

    // MARK: Written repeats
    for isRepeated in [true, false] {
        var right = 0, all = 0, wrongs: [String] = []
        for own in repeated {
            let ground = Terrain(own.sheet, sections: own.marks.doubles, jumps: own.marks.jumps, fine: own.marks.fine), chords = Dictionary(grouping: ground.chords.indices, by: ground.bar)
            let bars = isRepeated ? own.sheet.order : Array(own.sheet.bars.indices)
            for _ in 0..<5 {
                let verdict = Judge(Pianist().play(ground, bars.flatMap { (chords[$0] ?? []).map { ($0, 0) } }, tempo: 90), on: ground).verdict
                all += 1
                if verdict.isReached, verdict.slips.isEmpty { right += 1 } else if wrongs.count < 4 { wrongs.append("\(own.name): \(own.sheet.line(verdict)) jumps \(own.marks.jumps.map { "\($0.from + 1)>\($0.to + 1)" })") }
            }
        }
        expect(isRepeated ? "repeats as written are no slips" : "nor is leaving them out", all > 0 && Double(right) >= 0.9 * Double(all), "\(right) of \(all), \(repeated.count) pieces, \(repeated.count { $0.marks.fine != nil }) with a da capo to a fine")
        wrongs.forEach { print("       ", $0) }
    }

    // MARK: Going on, and Starting anywhere
    let limits = Performing()
    for (kind, wanted) in [("plays on in the dark", true), ("stops for five seconds", false), ("goes back a bar", false)] {
        var right = 0, all = 0
        for _ in 0..<rounds {
            let ground = grounds[Int.random(in: 0..<whole)], count = ground.chords.count, tempo = Double.random(in: 60...110)
            var order = (0..<count).map { (chord: $0, wait: 0.0) }
            guard let place = (count / 5..<count * 3 / 4).filter({ index in !ground.loose.contains(index) && !ground.loose.contains(index + 1) }).randomElement(), ground.bar(place) + 2 < ground.bars.count - 1 else { continue }
            // It happens at a chord; the stop comes with the next one.
            if kind.hasPrefix("stops") { order[place + 1].wait = Double(limits.within) * (ground.bars[ground.bar(place) + 1] - ground.bars[ground.bar(place)]) * 60 / tempo + 5 }
            if kind.hasPrefix("goes") {
                let to = ground.chords.firstIndex { $0.at >= ground.bars[max(0, ground.bar(place) - 1)] - 0.01 }!
                guard place - to >= 4 else { continue }
                order.insert(contentsOf: (to...place).map { ($0, 0) }, at: place + 1)
            }
            // The moment itself, from a playing without scatter.
            let strokes = Pianist(left: 0.02, wrong: 0.01, added: 0.02, spread: 0.01, waver: 0.001).play(ground, order, tempo: tempo), take = Judge(strokes, on: ground)
            guard let time = take.moments.first(where: { $0.chord >= place })?.time else { continue }
            all += 1
            if take.goesOn(after: time - 0.01, in: ground.bar(place), limits) == wanted { right += 1 }
        }
        expect("dark page: \(kind)", Double(right) >= 0.9 * Double(all), "\(right) of \(all)")
    }
    for (kind, wanted) in [("begins there and plays eight bars", true), ("begins after nine seconds", false), ("begins somewhere else", false), ("stops in the third bar", false), ("plays three bars", false)] {
        var right = 0, all = 0
        for _ in 0..<rounds {
            let pick = Int.random(in: 0..<whole), ground = grounds[pick], work = Work(id: "x", sheet: music[pick].sheet, source: .own)
            guard let bar = work.starts(limits.places).filter({ ground.bars.count - 1 - $0 >= limits.bars }).randomElement() else { continue }
            let from = kind.hasSuffix("else") ? (bar + 6) % (ground.bars.count - 8) : bar
            if kind.hasSuffix("else"), abs(from - bar) < 2 { continue }
            var order = ground.chords.indices.filter { ground.bar($0) >= from && ground.bar($0) < from + (kind.hasPrefix("plays") ? 3 : limits.bars) }.map { (chord: $0, wait: 0.0) }
            guard order.count > 8 else { continue }
            if kind.hasPrefix("stops") {
                guard let index = order.indices.dropFirst().first(where: { ground.bar(order[$0].chord) == from + 2 && !ground.loose.contains(order[$0 - 1].chord) }) else { continue }
                order[index].wait = 5
            }
            all += 1
            if (Judge(Pianist().play(ground, order, tempo: 80), on: ground).start(in: bar, after: kind.hasSuffix("seconds") ? 9 : 2, to: ground.bars.count - 1, limits) == nil) == wanted { right += 1 }
        }
        expect("a place: \(kind)", all > 0 && Double(right) >= 0.9 * Double(all), "\(right) of \(all)")
    }

    // MARK: Any bars
    for (kind, bars) in [("one bar", 1...1), ("two to eight bars", 2...8), ("more than eight", 9...1000)] {
        var right = 0, all = 0, wrongs: [String] = []
        for _ in 0..<rounds {
            let pick = Int.random(in: 0..<whole), own = music[pick], count = own.sheet.bars.count, long = Int.random(in: bars.lowerBound...min(bars.upperBound, count)), from = Int.random(in: 0...count - long), part = from..<from + long
            let ground = Terrain(own.sheet, of: part, sections: own.sections)
            // A bar of rests has nothing to play.
            guard ground.bar(ground.start) == from, part.contains(ground.bar(ground.goal)) else { continue }
            all += 1
            let verdict = Judge(Pianist().play(ground, (ground.start...ground.goal).map { ($0, 0) }, tempo: 80), on: ground).verdict
            if verdict.isReached, verdict.slips.isEmpty, abs(verdict.first - from) <= 1 { right += 1 } else if wrongs.count < 3 { wrongs.append("\(own.name) \(part): \(own.sheet.line(verdict))") }
        }
        expect("chosen bars, \(kind): from the first to the last", Double(right) >= 0.9 * Double(all), "\(right) of \(all) \(wrongs)")
    }
    // The same eight bars twice: what is played belongs to those that were chosen.
    var twice = music.first { !$0.sheet.hasUpbeat }!.sheet
    twice.bars = Array(twice.bars.prefix(8))
    twice.join(twice)
    var same = [0, 0]
    for _ in 0..<rounds { for (index, part) in [0..<8, 8..<16].enumerated() {
        let ground = Terrain(twice, of: part), verdict = Judge(Pianist().play(ground, (ground.start...ground.goal).map { ($0, 0) }, tempo: 80), on: ground).verdict
        if verdict.isReached, verdict.first / 8 == index, verdict.last / 8 == index, verdict.slips.isEmpty { same[index] += 1 }
    } }
    expect("a passage that comes twice: the chosen one", same.allSatisfy { Double($0) >= 0.9 * Double(rounds) }, "\(same) of \(rounds)")
    let turns = repeated.flatMap { own in own.marks.jumps.filter { $0.to + 1 < $0.from && $0.from - $0.to < 40 }.map { (own.name, own.sheet, own.marks, $0) } }
    var turned = 0
    for (_, sheet, marks, jump) in turns {
        // From the middle of what is repeated: the repeat goes back to where the player began.
        let part = (jump.to + jump.from) / 2..<jump.from + 1, ground = Terrain(sheet, of: part, jumps: marks.jumps), order = (0..<2).flatMap { _ in (ground.start...ground.goal).map { (chord: $0, wait: 0.0) } }
        if !Judge(Pianist().play(ground, order, tempo: 80), on: ground).verdict.wentBack { turned += 1 }
    }
    expect("a repeat in the chosen bars goes back to the first of them", !turns.isEmpty && Double(turned) >= 0.9 * Double(turns.count), "\(turned) of \(turns.count)")

    // MARK: What is kept
    let home = folder.appending(path: "takes"), sheet = music[0].sheet, bars = sheet.bars.count
    (Pieces.shared, Takes.shared, Repertoire.shared) = (Pieces(home.appending(path: "pieces")), Takes(home.appending(path: "performing")), Repertoire(home))
    var takes: Takes { Takes.shared }
    var today = 100
    takes.today = { today }
    expect("without a piece there is no cold start", takes.piece(limits) == nil && takes.isFresh)
    func piece(_ id: String, _ days: [Int], share: Double = 1, added: Double) -> Work {
        var own = Work(id: id, sheet: sheet, source: .own, added: Date(timeIntervalSince1970: added))
        for bar in sheet.bars.indices { own.plays[bar] = days.map { Work.Play(share: share, day: $0) } }
        return own
    }
    Pieces.shared.save(piece("a", [40, 99], added: 1))
    Pieces.shared.save(piece("b", [98], added: 2))
    Pieces.shared.save(piece("c", [50], added: 3))
    expect("in work: the pieces of the last days, the last one first", takes.inWork(limits).map(\.id) == ["a", "b"], "\(takes.inWork(limits).map(\.id))")
    expect("the cold start takes the piece of yesterday", takes.piece(limits)?.id == "a")
    var good = Outcome()
    (good.isReached, good.last, good.share) = (true, bars - 1, 0.97)
    var broken = good
    broken.slips = [.init(bar: 7, seconds: 3, to: 7)]
    func entry(_ work: String, _ outcome: Outcome, cold: Bool) -> Takes.Entry { .init(day: today, isCold: cold, step: cold ? "cold" : nil, work: work, title: work, bars: 0..<bars, verdict: outcome, line: sheet.line(outcome), more: sheet.more(outcome, limits), isRight: outcome.isReached && !outcome.wentBack) }
    takes.add(entry("a", broken, cold: true), [Stroke(key: 60, on: 5, off: 5.4, velocity: 70), Stroke(key: 64, on: 5.5, off: 6, velocity: 71)], pedal: [(5.2, true), (5.9, false)])
    takes.struck()
    expect("after the first key no second cold start that day", !takes.isFresh && takes.cold?.work == "a")
    let sound = takes.sound(takes.all[0].id) ?? []
    expect("the recording begins at once, and the pedal holds its notes", sound.map(\.key) == [60, 64] && sound[0].on == 0 && abs(sound[0].off - 0.9) < 0.002 && abs(sound[1].off - 1) < 0.002, "\(sound.map { [$0.on, $0.off] })")
    today = 101
    expect("the next day there is one, of the piece whose cold take is oldest", takes.isFresh && takes.cold == nil && takes.piece(limits)?.id == "b")
    takes.choose("c")
    expect("a piece that was chosen comes that day", takes.piece(limits)?.id == "c")
    today = 102
    expect("and only that day", takes.piece(limits)?.id == "b")
    for day in 102...103 { today = day; takes.add(entry("a", broken, cold: true), [], pedal: []) }
    expect("a bar that broke on three mornings is named", takes.breaks(Pieces.shared["a"]!, limits) == [7])
    takes.flush()
    let again = Takes(home.appending(path: "performing"))
    expect("all of it is read again", again.all == takes.all && again.all.count == 3)
    var due = limits
    due.isFirst = true
    today = 104
    expect("Automatic practice has the cold start only where it is wanted", !takes.isThere(.cold, limits) && takes.isThere(.cold, due))
    expect("by heart and several pieces wait for finished ones", !takes.isThere(.heart, limits) && !takes.isThere(.row, limits))
    for id in ["a", "b"] { Repertoire.shared.put(OwnPiece(id: id, state: .can, title: id, composer: "", work: id)) }
    expect("two finished pieces are a programme, the one that rested longest first", takes.isThere(.row, limits) && takes.programme(pieces: 2, minutes: 0).map(\.id) == ["b", "a"] && takes.isThere(.heart, limits))

    // MARK: What the user chooses
    takes.programme = ["c", "a"]
    expect("a programme takes pieces that are not finished, too", takes.programme(pieces: 2, minutes: 0).map(\.id) == ["c", "a"] && !takes.finished.contains { $0.id == "c" })
    takes.programme = []
    expect("the app suggests only finished ones", takes.programme(pieces: 9, minutes: 99).map(\.id) == ["b", "a"])
    let c = Pieces.shared["c"]!, usual = takes.bars(c)
    takes.setBars(4..<9, of: "c")
    expect("chosen bars, and the places in them", takes.bars(c) == 4..<9 && takes.places(c, limits).allSatisfy { (4..<9).contains($0) } && !takes.places(c, limits).isEmpty, "\(takes.places(c, limits))")
    for day in 105...107 {
        today = day
        var own = entry("c", good, cold: true)
        (own.bars, own.verdict.first, own.verdict.slips) = (4..<9, 4, [.init(bar: 6, seconds: 3, to: 6)])
        takes.add(own, [], pedal: [])
    }
    expect("a bar that broke is that bar, wherever the take began", takes.breaks(c, limits) == [6], "\(takes.breaks(c, limits))")
    takes.flush()
    let file = home.appending(path: "performing/takes.json")
    expect("the bars are read again", Takes(home.appending(path: "performing")).bars(c) == 4..<9)
    var older = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
    older["begins"] = nil
    try JSONSerialization.data(withJSONObject: older).write(to: file)
    let before = Takes(home.appending(path: "performing"))
    expect("a file from before has its ends, and loses nothing", before.bars(c) == 0..<9 && before.all.count == takes.all.count)
    takes.setBars(nil, of: "c")
    expect("without a choice what is known", takes.bars(c) == usual && !takes.hasBars("c"), "\(usual)")

    // MARK: What is known
    var learned = Work(id: "d", sheet: music.max { $0.sheet.bars.count < $1.sheet.bars.count }!.sheet, source: .own)
    let sections = learned.sections, all = 0..<learned.sheet.bars.count
    expect("a piece that was never played is taken as a whole", learned.known == all)
    learned.way = Way()
    learned.way!.readings = [.init(day: 1, share: 0.8, slow: 0)]
    for bar in all { learned.plays[bar] = [.init(share: 0.7, day: 1)] }
    expect("one that was only read: its first section", learned.known == 0..<sections[0].upperBound, "\(learned.known) of \(all)")
    for bar in 0..<sections[1].upperBound { learned.plays[bar] = Array(repeating: .init(share: 1, day: 2), count: 3) }
    expect("two secure sections", learned.known == 0..<sections[1].upperBound)
    learned.way!.wholes = [.init(day: 3, share: 0.96, slow: 0)]
    expect("played as a whole", learned.known == all)

    // MARK: Places
    var counts: [Int] = [], wrong = 0, near = 0
    for own in music[..<whole] {
        let work = Work(id: "x", sheet: own.sheet, source: .own), starts = work.starts(limits.places)
        counts.append(starts.count)
        if starts.first != 0 || starts != starts.sorted() || starts.contains(where: { $0 >= own.sheet.bars.count }) { wrong += 1 }
        if zip(starts, starts.dropFirst()).contains(where: { $1 - $0 < 4 }) { near += 1 }
    }
    expect("places to begin at: in order, the beginning first, four bars apart", wrong == 0 && near == 0, "\(counts.min()!) to \(counts.max()!) in a piece")
    let doubles = repeated.filter { !$0.marks.doubles.isEmpty }, taken = doubles.filter { own in !Set(Work(id: "x", sheet: own.sheet, source: .own).starts(limits.places)).isDisjoint(with: own.marks.doubles) }
    expect("a double bar is one of them", taken.count == doubles.count, "in \(taken.count) of \(doubles.count) pieces")

    // MARK: The steps
    var settings = Settings()
    let course = Course(.performing, settings, home.appending(path: "course"))
    course.today = { today }
    expect("eight steps", course.path == Performing.Step.allCases.map(\.rawValue) && course.parts == course.path, "\(course.path)")
    expect("the first one is open, the second one not", course.hasWork("take") && !course.hasWork("cold"))
    course.answer(step: "take", right: true)
    course.answer(step: "take", right: true)
    expect("two right takes of a day are one step, and open the next", course["take"].steps == 1 && course.hasWork("cold") && !course.hasWork("take") && !course.hasWork("on"))
    settings.performing.isShown = false
    course.adopt(settings)
    expect("without the cold start the way goes on after the first step", course.hasWork("on"))
    course.isThere = { step, _ in step != .on }
    expect("without its music a step does not come", !course.hasWork("on"))
    for _ in 0..<2 { today += 1; course.answer(step: "take", right: true) }
    expect("known after three good days", course["take"].stage == .known, "\(course["take"])")
    course.answer(step: "row", right: false)
    expect("a step that was taken by hand counts, too", course["row"].stage == .learning)
    course.flush()
    let kept = Course(.performing, settings, home.appending(path: "course"))
    expect("the steps are read again", kept["take"] == course["take"] && kept["row"] == course["row"])

    settings.performOrder = ["take", "start", "cold", "on", "heart", "row", "listeners", "recital"]
    course.adopt(settings)
    course.isThere = nil
    expect("in an order of one's own the step before it opens the next one", course.path == settings.performOrder && course.opener(of: "start") == "take" && course.opener(of: "on") == "start" && course.isReached("start") && !course.isReached("on"), "\(course.path)")
    settings.performOrder = []

    // MARK: Few keys
    library.measure(folder)
    while !library.isMeasured { RunLoop.main.run(mode: .default, before: .now + 0.05) }
    let few = Room(keys: 25), shorts = Shorts(library)
    var lying: Set<String> = [], beside: [String] = [], slowest = 0.0
    for number in 0..<40 {
        let begin = Date()
        guard let own = shorts.next(level: 1 + Double(number % 5), bars: 8...16, not: lying, on: few), let sheet = shorts.sheet(own) else { beside.append("none"); continue }
        slowest = max(slowest, Date().timeIntervalSince(begin))
        lying.insert(shorts.id(own))
        if !few.fits(sheet.ends(sheet.bars.indices)) || !(8...16).contains(sheet.bars.count) { beside.append(shorts.id(own)) }
    }
    expect("forty short pieces on 25 keys, another one each time, all of each on the keys", shorts.isThere(8...16, on: few) && beside.isEmpty && lying.count == 40, "\(beside)")
    print("      the slowest was found in \(Int(1000 * slowest)) ms")

    // MARK: Settings of an older version
    var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as! [String: Any]
    for name in ["performing", "performRule", "performOrder"] { old[name] = nil }
    old["saysWhy"] = false
    let read = try Settings(saved: JSONSerialization.data(withJSONObject: old))
    expect("settings without the training keep all others", !read.saysWhy && read.performing == Performing() && read.performRule == Settings().performRule)
    old["performing"] = ["stop": 3.5]
    let part = try Settings(saved: JSONSerialization.data(withJSONObject: old))
    expect("and one with less of it, too", part.performing.stop == 3.5 && part.performing.good == 90)
}
try MainActor.assumeIsolated { try go() }
print(bad == 0 ? "all right" : "\(bad) BAD")
exit(bad == 0 ? 0 : 1)
