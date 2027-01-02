import Foundation
import Observation

/// What stands at a wall: its music, how many of its notes are a quarter where the tempo is that of the notes, and its fingers as far as they are known, 0 for the others.
struct Walled {
    let id: String, line: Fingering.Line, per: Double, fingers: Fingering.Numbers
    /// Which moment of a hand one of the places in the record is.
    var starts: [Int]?
    /// Of Rhythm: its bars, which are others each time, and what it is.
    var bars: RhythmExercise.Bars?, item = ""
    /// Of a progression: its chords, how many of them are one round, and its style.
    var chords: [(tick: Int, name: String)] = [], round = 1, style: Style?
    /// Of an exercise: over how many octaves it goes.
    var octaves: Int?
    /// Of leaps and of four notes in any order: what was drawn, the key that it is in, and of each hand which leap or step goes to a tick.
    var drill: Drill?, drawn: Drill.Drawn?, key: Int?, shapes: [[Int: Int]] = [[:], [:]]
    var isLeap: Bool { drill?.form == .reach }

    /// The tempo of the beat, also with its name; and in quarter notes a minute.
    func say(_ tempo: Int) -> Int { max(1, Int((Double(tempo) / per).rounded())) }
    func named(_ tempo: Int) -> String { bars?.metre.tempo(quarters(tempo)) ?? "\(say(tempo)) quarter notes a minute" }
    func quarters(_ tempo: Int) -> Int { bars.map { max(1, Int(($0.share * Double(tempo)).rounded())) } ?? say(tempo) }

    private var ticks: [Int] { Set(line.moments.joined().map(\.tick)).sorted() }
    /// How far apart two places are that count as one.
    var near: Int { isLeap ? 1 : 0 }
    /// Which place each tick of a hand is, where a place comes in many groups.
    var places: [[Int: Int]]? {
        if let bars { return line.moments.map { Dictionary($0.map { ($0.tick, Rhythm.place($0.tick, bars.starts)) }) { one, _ in one } } }
        return drill == nil ? nil : shapes
    }
    func tick(_ place: Int) -> Int {
        if drill != nil { return shapes.joined().filter { abs($0.value - place) <= near }.map(\.key).min() ?? ticks.dropFirst().first ?? 0 }
        if let bars {
            // Not the very first note: before that one nothing was played.
            let own = ticks.filter { Rhythm.place($0, bars.starts) == place }
            return own.dropFirst().first ?? own.first ?? 0
        }
        // To the first chord it goes from the last one of the round.
        if !chords.isEmpty { return chords[min(place < 2 ? round : place / 2, chords.count - 1)].tick }
        return starts.map { $0.isEmpty ? 0 : $0[min(max(0, place), $0.count - 1)] } ?? place * Wall.grid
    }

    /// The groups of the trial: a beat and the first note of the next one; in Rhythm up to the next strong beat; in Progressions each change from one chord to the next, once.
    var groups: [ClosedRange<Int>] {
        if let bars { return Wall.groups(line.moments, at: bars.strong) }
        // Each leap by itself; of four notes those on the way up, each with the first one of the next four.
        if isLeap { return zip(ticks, ticks.dropFirst()).filter { _, next in shapes.contains { $0[next] != nil } }.map { $0...$1 } }
        if drill != nil { return stride(from: 0, to: ticks.count / 2, by: 4).map { ticks[$0]...ticks[$0 + 4] } }
        if !chords.isEmpty {
            var met: Set<[String]> = []
            return zip(chords, chords.dropFirst()).compactMap { now, next in
                guard now.name != next.name, met.insert([now.name, next.name]).inserted, let first = ticks.first(where: { $0 >= now.tick }), let last = ticks.first(where: { $0 >= next.tick }), first < last else { return nil }
                return first...last
            }
        }
        let time = line.sheet.time(at: 0)
        return Wall.groups(line.moments, beat: Piece.isCompound(time.beats, time.unit) ? 3 * 1920 / time.unit : min(Piece.quarter, 1920 / time.unit))
    }
    /// All of it; of a progression one round, up to its first chord again.
    var whole: ClosedRange<Int> { let all = ticks; return (all.first ?? 0)...max(all.first ?? 0, chords.isEmpty ? all.last ?? 0 : chords[min(round, chords.count - 1)].tick) }
    /// With what goes before it, and after it.
    func joined(to group: ClosedRange<Int>, before: Bool) -> ClosedRange<Int> {
        let edges = chords.isEmpty ? groups.map(\.lowerBound) + (groups.last.map { [$0.upperBound] } ?? []) : chords.map(\.tick)
        if before { return (edges.last { $0 < group.lowerBound } ?? group.lowerBound)...group.upperBound }
        return group.lowerBound...(edges.first { $0 > group.upperBound } ?? group.upperBound)
    }

    /// Where a tick is, in words; nothing where the notes themselves say it.
    func place(_ tick: Int) -> String? {
        if let now = chords.lastIndex(where: { $0.tick <= tick }), !chords.isEmpty { return now == 0 ? "on \(chords[0].name)" : "from \(chords[now - 1].name) to \(chords[now].name)" }
        if isLeap { return shapes.compactMap { $0[tick] }.max().map { "at leaps of about \(counted($0, "half step"))" } }
        guard let bars, let (skill, _, _) = Rhythm.split(item) else { return nil }
        let index = bars.starts.lastIndex { $0 <= tick } ?? 0, from = bars.starts[index]
        guard let skill, skill.bars.isEmpty else {
            let to = index + 1 < bars.starts.count ? bars.starts[index + 1] : Int.max, strokes = ticks.filter { $0 >= from && $0 < to }
            return "at stroke \((strokes.firstIndex { $0 >= tick } ?? 0) + 1) of \(strokes.count)"
        }
        let beat = index + 1 < bars.starts.count ? bars.starts[index + 1] - from : index > 0 ? from - bars.starts[index - 1] : Piece.quarter, at = tick - from
        if beat > 720 { return "on beat \(at / Piece.quarter + 1) of the bar" }
        if at == 0 { return "on the beat" }
        // The simplest part of the beat that it is.
        let part = Double(at) / Double(beat), names = [2: "half", 3: "third", 4: "quarter", 5: "fifth", 6: "sixth", 7: "seventh", 8: "eighth", 12: "twelfth"]
        let under = names.keys.sorted().first { abs((part * Double($0)).rounded() / Double($0) - part) < 0.015 } ?? 12, over = Int((part * Double(under)).rounded())
        return (under == 2 ? "half a beat" : over == 1 ? "a \(names[under]!) of a beat" : "\(over) \(names[under]!)s of a beat") + " after the beat"
    }
    /// What stands there, where that is not read from the steps of a hand.
    func kinds(_ moments: [Fingering.Moment], at: Int, _ hand: Int) -> [Wall.Kind]? {
        if bars != nil { return [.beat] }
        if isLeap { return [.leap] + Wall.kinds(moments, at: at, hand, fingers: nil).filter { [.octaves, .chords, .black].contains($0) } }
        guard !chords.isEmpty, moments.indices.contains(at), at > 0, moments[at].keys.count > 1 else { return nil }
        return Set(moments[at].keys).isDisjoint(with: moments[at - 1].keys) ? [.chords] : [.common, .chords]
    }

    /// How a part of it is judged: as in its own training.
    func judged(_ settings: Settings) -> (settings: Settings, strict: Strict?) {
        var out = settings, strict: Strict? = settings.strict
        (out.options.rhythmOnly, out.options.accompanied, out.options.transposes, out.options.hidesPlayed, out.options.sings, out.options.hands) = (false, false, false, false, false, 2)
        if bars != nil || !chords.isEmpty { (out.timing, out.judgeTiming, out.judgeRests, out.judgeWrongKeys) = (bars != nil ? settings.rhythm.timing : settings.harmony.timing, true, false, true) }
        if bars != nil { if settings.rhythm.judgesEvenness { strict!.judgesLoudness = false } else { strict = nil } }
        if !chords.isEmpty {
            strict = nil
            if style?.isDry == false { out.judgeLength = false }
        }
        return (out, strict)
    }
    func tapping(_ settings: Settings, _ begins: Int, _ length: Int) -> Passage.Tapping? {
        guard let bars else { return nil }
        var out = Passage.Tapping(split: bars.isTap ? settings.rhythm.split : nil, share: settings.rhythm.share)
        if Rhythm.split(item)?.skill?.swings == true { out.swing = Double(settings.rhythm.swing) / 100 }
        out.bends = bars.bends.compactMap { $0.part(begins..<begins + length) }
        return out
    }
}

extension Course {
    /// The music of an exercise in the key of its wall. Nothing where it cannot be had any more, or needs more keys than there are.
    func walled(_ id: String, _ wall: Wall) -> Walled? { music(id, wall).flatMap { $0.bars?.isTap == true || settings.room.fits($0.line.ends) ? $0 : nil } }
    private func music(_ id: String, _ wall: Wall) -> Walled? {
        switch subject {
        case .technique:
            guard Drill(id) != nil else { return nil }
            var drill = Syllabus.drill(id, at: wall.tempo) ?? Drill(id, speed: Double(wall.tempo), value: value(id, at: wall.tempo), hand: nil, variation: nil), key = MusicKey(rawValue: wall.key), drawn: Drill.Drawn?
            if drill.isDrawn {
                key = keysOf[id]?.first.map(MusicKey.init) ?? MusicKey(rawValue: drill.source.isMinor ? 22 : 7)
                drawn = wall.drawn ?? drill.drawn(for: wall.place, wall.hand, in: key)
                drill = drill.with(drawn!)
            }
            // As many octaves as the keys have, or as it had at the trial.
            let short = drill.fitted(in: key, settings.room)
            if let octaves = wall.octaves, octaves != short.octaves {
                drill = drill.fitted(in: key)
                drill.octaves = min(octaves, drill.octaves)
            } else { drill = short }
            let hands = drill.hands(in: key), lengths = drill.lengths(in: key)
            let line = Fingering.Line(drill.sheet(in: key), .page, source: id, title: drill.title(in: key), level: 0, hand: nil)
            var fingers = line.moments.map { $0.map { Array(repeating: 0, count: $0.keys.count) } }
            for staff in 0...1 {
                let starts = Drill.starts(lengths[staff])
                for (index, own) in drill.numbers(staff, in: key, .all) {
                    if let moment = line.moments[staff].firstIndex(where: { $0.tick == starts[index] }), fingers[staff][moment].count == own.count { fingers[staff][moment] = own }
                }
            }
            // Where the hands play one after the other each counts from the beginning, with its rests.
            let counted = hands[0].isEmpty || drill.exam?.isApart == true && wall.hand == 1 ? 1 : 0
            var out = Walled(id: id, line: line, per: drill.perBeat, fingers: fingers, starts: Drill.starts(lengths[counted]), octaves: drill.octaves)
            if drawn != nil {
                (out.drill, out.drawn, out.key) = (drill, drawn, key.rawValue)
                out.shapes = (0...1).map { staff in Dictionary(uniqueKeysWithValues: zip(Drill.starts(lengths[staff]), drill.shapes(staff, in: key)).compactMap { tick, shape in shape.map { (tick, $0) } }) }
            }
            return line.hands.isEmpty ? nil : out
        case .passages:
            guard let (piece, own, _) = Pieces.shared.find("\(id):\(wall.key)"), let sheet = try? Pieces.shared.sheet("\(id):\(wall.key)") else { return nil }
            let line = Fingering.Line(sheet, .page, source: id, title: piece.name(own), level: 0, hand: nil)
            return line.hands.isEmpty ? nil : Walled(id: id, line: line, per: 1, fingers: line.printed)
        case .fingers:
            let item = String(id.dropFirst(Self.id(fingers: "").count))
            guard let (stage, slot) = Fingering.split(item), let found = Fingering.Shelf.shared[item], let line = settings.fingering.line(stage, slot, item: item), line.source == found.source else { return nil }
            return Walled(id: id, line: line, per: 1, fingers: found.fingers)
        case .rhythm:
            let item = String(id.dropFirst(Self.id(rhythm: "").count))
            guard let bars = wall.bars ?? settings.rhythm.trial(item, tempo: Double(wall.tempo), hand: wall.hand).map({ ($0.lying(on: settings.room) ?? $0.tapped).kept }), let name = Rhythm.name(item) else { return nil }
            let line = Fingering.Line(bars.sheet, .page, source: id, title: name, level: 0, hand: bars.hand)
            return line.hands.isEmpty ? nil : Walled(id: id, line: line, per: bars.metre.quarters / bars.share, fingers: line.printed, bars: bars, item: item)
        case .harmony:
            // Its tempo is the same in all keys: it comes in one that is being learned.
            let group = String(id.dropFirst(Self.id(harmony: "").count)), all = path.filter { Harmony.group($0) == group }
            guard let item = all.first(where: { self[$0].stage == .learning }) ?? all.first, let (progression, voicing) = Harmony.split(item), let key = Harmony.key(item) else { return nil }
            let style = Harmony.style(item), rounds = max(2, settings.harmony.rounds)
            guard let own = (0..<(settings.room.isWhole ? 1 : 4)).lazy.compactMap({ [settings] start in
                HarmonyExercise.lying(progression, voicing, style, in: key, tempo: wall.tempo, rounds: rounds, start: start, on: settings.room)
            }).first else { return nil }
            var sheet = own.sheet
            let begins = sheet.begins
            for symbol in own.symbols {
                guard let bar = begins.dropLast().lastIndex(where: { $0 <= symbol.tick }) else { continue }
                sheet.bars[bar].signs = (sheet.bars[bar].signs ?? []) + [.init(name: "harmony", staff: 0, tick: symbol.tick - begins[bar], text: symbol.name)]
            }
            let line = Fingering.Line(sheet, .page, source: id, title: "\(progression.label) in \(key.name)", level: 0, hand: nil)
            return line.hands.isEmpty ? nil : Walled(id: id, line: line, per: 1, fingers: line.printed, chords: own.symbols.map { ($0.tick, $0.name) }, round: progression.chords.count, style: style)
        default: return nil
        }
    }

    /// Asked for on the page of an exercise: its fastest clean tempo is taken for the wall, and the place that went wrong most.
    func asked(_ id: String, _ key: Int, _ tempo: Int) -> Wall {
        // Of four notes in any order the step that went wrong most.
        if key == Drill.marked, Drill(id)?.form == .orders {
            let all = Speeds.shared.turns, last = settings.wall.turns, own = Drill.everyMark.max { one, other in
                func times(_ mark: Int) -> Int { all["\(id):\(mark)"]?.suffix(last).flatMap(\.missed).filter { $0.count > 1 && $0[1] == mark - Drill.marked }.count ?? 0 }
                return times(one) < times(other)
            }!
            return asked(id, own, tempo)
        }
        let speeds = Speeds.shared, turns = speeds.turns["\(id):\(key)"] ?? [], missed = turns.suffix(settings.wall.turns).flatMap(\.missed).flatMap { missed in stride(from: 1, to: missed.count - 1, by: 2).map { (place: missed[$0], hand: missed[$0 + 1]) } }
        let counts = Dictionary(grouping: missed, by: \.place).mapValues(\.count), drill = key < Drill.marked ? nil : Drill(id)
        // Without a record of a leap it is the widest one.
        let place = drill?.form == .orders ? key - Drill.marked : counts.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key ?? drill?.leap.reach ?? speeds.spot(id, key)?.place ?? 0
        let hands = Set(missed.filter { abs($0.place - place) < 2 }.map(\.hand))
        var wall = Wall(key: key, tempo: turns.flatMap(\.clean).max() ?? speeds.last["\(id):\(key)"]?.tempo ?? tempo, place: place, hand: hands.count == 1 ? hands.first! : 2, day: today())
        if Syllabus.lines[id] != nil { wall.every = Wall.everyInKeys }
        return wall
    }
}

/// Leads through what comes at a wall (Wall.swift): the trial and its answer, the change, both ways at speed, and on the days after that the place by itself.
@MainActor @Observable
final class Waller {
    /// `notice`: a wall was found. `tell`: the fingers of the place. `change`: what to do there in another way. `ways`: both at speed. `place`: on a later day. `said`: what came of it.
    enum Phase: Equatable { case stopped, notice, trial, answer, tell, change, ways, place, said }

    private(set) var phase = Phase.stopped
    private(set) var isOn = false
    private(set) var wall: Wall
    private(set) var plate: Plate?
    private(set) var trial: Wall.Trial?
    private(set) var both: Fingering.Trial?
    private(set) var climb: Climb?
    private(set) var telling: Fingering.Telling?
    private(set) var report: String?
    /// Nobody played: it waits for a key.
    private(set) var isResting = false
    /// The notes of the page that are played now, and the tick from which on.
    private(set) var part: (notes: [Int], begins: Int)?
    /// Over for today: the exercises come.
    private(set) var isDone = false
    private let rounds: RoundPlayer
    var passage: Passage? { rounds.passage }
    var beat: Int? { rounds.beat }
    /// Nobody is asked here: a trial is short, and only what the app hears says where it stops.
    let verdict = OwnVerdict()
    let own: Walled
    let course: Course

    @ObservationIgnored private var settings = Settings()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private let statistics: Statistics
    /// It was asked for on the page of the exercise.
    @ObservationIgnored private let isAsked: Bool

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ own: Walled, _ wall: Wall, isAsked: Bool) {
        (rounds, self.statistics, self.course, self.own, self.wall, self.isAsked) = (RoundPlayer(player, statistics), statistics, course, own, wall, isAsked)
    }

    private var rule: Wall.Rule { settings.wall }
    var line: Fingering.Line { own.line }
    /// What the player is told on few keys, of all the groups alike.
    var octaves: String? {
        guard [.trial, .ways, .place].contains(phase), own.bars?.isTap != true else { return nil }
        return line.ends.first.flatMap { Room.octaves(settings.room.lift($0, line.ends[1])) }
    }
    var isAttended: Bool { [.trial, .ways, .place].contains(phase) && (beat ?? 0) < 0 }

    func start(_ settings: Settings, waiting: Bool) {
        self.settings = settings
        if phase == .stopped { begin() }
        isOn = !waiting
        if isOn { go() }
    }

    /// The settings were changed: the place stays, and what is played begins anew where it is judged or heard by other rules.
    func adopt(_ new: Settings) {
        guard new != settings else { return }
        let act = new.changes(since: settings).map { Effect.of($0, in: course.subject, isAutomatic: true) }.max() ?? .none
        course.adopt(new)
        settings = new
        guard phase != .stopped, act >= .rules else { return }
        halt()
        go()
    }

    func hold() {
        isOn = false
        halt()
    }
    func stop() {
        isOn = false
        halt()
    }
    private func halt() {
        task?.cancel()
        rounds.halt(forgets: true)
    }

    private func begin() {
        log.notice("wall \(self.own.id, privacy: .public) key=\(self.wall.key) at \(self.wall.tempo): \(self.wall.step.rawValue, privacy: .public)\(self.isAsked ? ", asked for" : "", privacy: .public)")
        let sheet = line.sheet
        // The days after this one take the same bars, or the same notes.
        (wall.bars, wall.drawn, wall.octaves) = (own.bars, own.drawn, own.octaves)
        loading = Task { [weak self] in
            let plate = await Task.detached(priority: .userInitiated) { try? Plate(sheet) }.value
            guard let self else { return }
            self.plate = plate
            if plate == nil {
                log.error("wall not engraved: \(self.own.id, privacy: .public)")
                self.save(nil)
                self.isDone = true
            }
        }
        switch wall.step {
        case .trial: if isAsked { test() } else { phase = .notice }
        case .ways: proceed()
        case .groups: alone()
        case .rest:
            let left = wall.table.count - wall.change - 1
            say("The limit still stands after \(tried). Now it rests for \(counted(wall.away, "day")), as long as \(rule.rest) of your turns with it take: a rest is tried in place of another change. \(left > 0 ? "If it stands after that, too, something else comes: there \(left == 1 ? "is one more thing" : "are \(left) more things") to try." : "Then it comes back.")")
        default: say("The limit still stands after \(tried) and a rest: that is all the app has for it. The goal stays. It comes every \(counted(wall.away, "day")) now, up to the tempo that is clean and past it when it can. If it still stops after \(counted(rule.turns, "turn")), the place is looked for anew: it may be another one by then.")
        }
        if !wall.isSaid {
            wall.isSaid = true
            save(wall)
        }
    }

    private var tried: String { counted(min(wall.change + 1, max(1, wall.table.count)), "change") }
    private func save(_ wall: Wall?) { Speeds.shared.stop(wall, own.id) }
    private func say(_ text: String) { (report, phase) = (text, .said) }
    private var nextTime: String { wall.days == 1 ? "tomorrow" : "in \(counted(wall.days, "day"))" }

    /// Not now: tomorrow.
    func later() {
        if !isAsked || wall.step != .trial {
            wall.due = course.today() + 1
            save(wall)
        }
        leave()
    }
    /// Not now. `level`: too easy, and nothing stops there any more, until the tempo stops again; too hard, and it begins again at two thirds of the tempo. The trial has one tempo: it comes tomorrow.
    func skip(_ level: Level? = nil) {
        guard phase != .stopped else { return }
        log.notice("wall \(self.own.id, privacy: .public) \(level?.rawValue ?? "skipped", privacy: .public)")
        if level == .hard, let now = timing, !now.isFree, case let slower = max(course.least, now.tempo * 2 / 3), slower < now.tempo { return set(tempo: slower) }
        guard level == .easy else { return later() }
        let old = wall, id = own.id
        (wall.step, wall.since) = (.past, course.today())
        save(wall)
        Notices.shared.tell(.init(id: "level", text: "This place counts as solved. It comes back if the tempo stops there again.", icon: Level.easy.icon, button: "Undo") {
            log.notice("undone: \(Level.easy.rawValue, privacy: .public)")
            Speeds.shared.stop(old, id)
        })
        leave()
    }
    /// On to the exercises.
    func leave() {
        halt()
        log.notice("wall \(self.own.id, privacy: .public) left: \(self.wall.step.rawValue, privacy: .public)")
        isDone = true
    }

    private func go() {
        isResting = false
        guard isOn, [.trial, .ways, .place].contains(phase) else { return }
        task?.cancel()
        task = Task { try? await round() }
    }

    // MARK: The trial

    func test() {
        let groups = own.groups, both = groups.indices.filter { group in line.hands.count > 1 && line.moments.allSatisfy { $0.contains { groups[group].contains($0.tick) } } }
        (trial, phase) = (Wall.Trial(groups, both: Set(both), places: own.places, near: own.near), .trial)
        log.notice("wall trial: \(groups.count) groups at \(self.own.say(self.wall.top(self.rule)))")
        if trial?.next == nil { return answered() }
        go()
    }

    private func answered() {
        guard let trial else { return }
        wall.answered(trial, course.today())
        let groups = trial.groups, usual = line.hands.contains(wall.hand) ? wall.hand : line.hands.count > 1 ? 2 : line.hands[0]
        switch trial.answer {
        case .all:
            // One thing is changed in the whole of it.
            set(own.whole, at: own.tick(wall.place), line.hands.count > 1 ? 2 : line.hands[0], [])
        case .joining:
            // The seam nearest to where it broke up to now.
            let tick = own.tick(wall.place), second = groups.dropFirst().min { abs($0.lowerBound - tick) < abs($1.lowerBound - tick) }!
            set(own.joined(to: second, before: true), at: second.lowerBound, usual, [.joining])
        case .place:
            let failed = trial.failed[0], side = trial.hand(usual), faults = failed.flatMap { trial.faults[$0] ?? [] }.filter { side == 2 || $0.hand == side }.map(\.tick)
            let tick = Dictionary(grouping: faults) { $0 }.max { ($0.value.count, -$0.key) < ($1.value.count, -$1.key) }?.key ?? own.tick(wall.place)
            set(groups[failed[0]].lowerBound...groups[failed.last!].upperBound, at: tick, side, side == 2 ? [.together] : [])
        }
        save(wall)
        log.notice("wall answer \(trial.answer.rawValue, privacy: .public) ticks=\(self.wall.ticks ?? [], privacy: .public) at=\(self.wall.at ?? -1) hand=\(self.wall.side ?? 2) kinds=\(self.wall.kinds.map(\.rawValue).joined(separator: ","), privacy: .public)")
        phase = .answer
    }

    private func set(_ ticks: ClosedRange<Int>, at tick: Int, _ side: Int, _ kinds: [Wall.Kind]) {
        (wall.ticks, wall.side) = ([ticks.lowerBound, ticks.upperBound], side)
        let moments = line.moments[hand], first = moments.firstIndex { $0.tick >= ticks.lowerBound } ?? 0, last = moments.lastIndex { $0.tick <= ticks.upperBound } ?? first
        // The first note of a group has nothing before it; in a rhythm it is a place as any other.
        wall.at = min(max(own.bars == nil ? first + 1 : first, moments.lastIndex { $0.tick <= tick } ?? 0), max(first, last))
        wall.kinds = kinds
        find()
    }
    /// What stands at the place, or what more than half of the steps are where all of it is changed; and the changes that there are for it: what says most, other fingers, what else stands there,
    /// and then what can be tried anywhere, groups that go to the beat and the arm behind the finger.
    private func find() {
        let all = line.moments[hand], first = wall.kinds.filter { $0 == .joining || $0 == .together }, known = isKnown ? fingers[hand] : nil, isAll = wall.answer == .all
        func kinds(_ at: Int) -> [Wall.Kind] { own.kinds(all, at: at, hand) ?? Wall.kinds(all, at: at, hand, fingers: known) }
        if isAll {
            let steps = all.indices.dropFirst().map(kinds)
            wall.kinds = Wall.Kind.allCases.filter { kind in ![.direction, .fingers].contains(kind) && 2 * steps.filter { $0.contains(kind) }.count > steps.count }
        } else { wall.kinds = first + kinds(wall.at ?? 0) }
        if own.bars == nil, own.chords.isEmpty, !own.isLeap {
            let some = all[moments]
            if some.count > 3 { wall.kinds.append(.grouped) }
            if 2 * some.filter({ $0.keys.count == 1 }).count > some.count, !wall.kinds.contains(.fingers) { wall.kinds.append(.fingers) }
        }
        if wall.kinds.isEmpty { wall.kinds = [own.bars != nil ? .beat : own.chords.isEmpty ? .grouped : .chords] }
        wall.table = wall.kinds.map { .init(kind: $0) }
        guard !isAll else { return }
        let ways = others.map { Wall.Change(kind: wall.kinds[0], fingers: $0) }
        wall.table.insert(contentsOf: ways.prefix(1), at: 1)
        wall.table += ways.dropFirst()
    }

    // MARK: The place

    /// The hand that the drawing and the names are for.
    var hand: Int { wall.side.flatMap { line.hands.contains($0) ? $0 : nil } ?? line.hands[0] }
    /// It is played by one hand alone.
    private var side: Int? { wall.side.flatMap { $0 < 2 ? $0 : nil } }
    var place: ClosedRange<Int> { wall.ticks.flatMap { $0.count == 2 && $0[0] <= $0[1] ? $0[0]...$0[1] : nil } ?? 0...max(1, line.moments[hand].last?.tick ?? 1) }
    /// The moments of the hand there.
    var moments: Range<Int> { within(place) }
    /// Those that are drawn: of a change in all of it the group in which it broke most.
    var shown: Range<Int> {
        guard wall.answer == .all else { return moments }
        let tick = line.moments[hand].indices.contains(wall.at ?? 0) ? line.moments[hand][wall.at ?? 0].tick : 0
        return within(own.groups.last { $0.contains(tick) && $0.lowerBound < tick } ?? own.groups.first ?? place)
    }
    private func within(_ place: ClosedRange<Int>) -> Range<Int> {
        let all = line.moments[hand], first = all.firstIndex { place.contains($0.tick) } ?? 0
        return first..<max(first + 1, (all.lastIndex { place.contains($0.tick) } ?? first) + 1)
    }
    /// With the group after it, or the one before.
    private var joined: ClosedRange<Int> {
        let more = own.joined(to: place, before: false)
        return more == place ? own.joined(to: place, before: true) : more
    }
    var fingers: Fingering.Numbers { wall.fingers ?? own.fingers }
    private var isKnown: Bool { moments.allSatisfy { fingers[hand].indices.contains($0) && fingers[hand][$0].allSatisfy { $0 > 0 } } }

    /// Other fingers for the place than those that are known: the app's own ones, and those without stretching.
    private var others: [Fingering.Numbers] {
        guard isKnown else { return [] }
        return [false, true].reduce(into: []) { out, isLoose in
            let way = settings.fingering.solve(line, isLoose: isLoose)[hand]
            guard moments.contains(where: { way[$0] != fingers[hand][$0] }) else { return }
            var own = fingers
            for moment in moments { own[hand][moment] = way[moment] }
            if !out.contains(own) { out.append(own) }
        }
    }

    /// What is changed now.
    private(set) var change: Wall.Change?
    /// The new way in a few words.
    var words: String? { change.map(called) }
    private func called(_ change: Wall.Change) -> String {
        change.fingers.map { way in "\(line.moments[hand][moments.lowerBound].name(line.moments[hand][moments.lowerBound].keys[0], line.sharps)) with \(moments.map { way[hand][$0].map(String.init).joined(separator: "+") }.joined(separator: " "))" } ?? change.kind.short
    }

    /// From the answer to the change; of a passage the fingers of the place are asked for first, without them half of the changes cannot be named.
    func proceed() {
        guard wall.step == .ways else { return leave() }
        if !isKnown, wall.answer != .all, course.subject == .passages, side != nil || line.hands.count == 1 {
            (telling, phase) = (Fingering.Telling(Array(line.moments[hand][moments]), hand), .tell)
            return log.debug("fingering tell hand=\(self.hand) counts=\(self.line.moments[self.hand][self.moments].map { "\($0.keys.count)" }.joined(separator: ","), privacy: .public)")
        }
        show()
    }
    func mend(_ moment: Int) { telling?.mend(moment - moments.lowerBound) }
    func tell(finger: Int) { telling?.tell(finger) }
    func tellAgain() { telling?.clear() }
    func confirm() {
        guard phase == .tell, let telling, telling.isDone else { return }
        var numbers = own.fingers
        for (moment, own) in zip(moments, telling.fingers) { numbers[hand][moment] = own }
        (wall.fingers, self.telling) = (numbers, nil)
        find()
        save(wall)
        log.notice("wall fingers \(Fingering.text(numbers), privacy: .public)")
        show()
    }

    func show() {
        if wall.table.isEmpty { find() }
        change = wall.table[min(wall.change, wall.table.count - 1)]
        phase = .change
        log.notice("wall change \(self.wall.change): \(self.change!.kind.rawValue, privacy: .public)\(self.change!.fingers == nil ? "" : ", other fingers", privacy: .public)")
    }
    /// What else there is for it, each once: those that come later, and those that were tried.
    var choices: [(index: Int, name: String)] {
        guard phase == .change, let change else { return [] }
        return wall.table.indices.filter { index in wall.table[index] != change && !wall.table[(index + 1)...].contains(wall.table[index]) }.map { ($0, called(wall.table[$0])) }
    }
    /// Another one of them, chosen by hand: it comes now, and the one that stands there after it. One that was tried comes once more.
    func choose(_ index: Int) {
        guard choices.contains(where: { $0.index == index }) else { return }
        wall.table.insert(index > wall.change ? wall.table.remove(at: index) : wall.table[index], at: min(wall.change, wall.table.count))
        save(wall)
        show()
    }

    // MARK: Both ways

    func compare() {
        let tempos = [rule.slow, 100, rule.trial].flatMap { Array(repeating: max(least, wall.tempo * $0 / 100), count: max(1, rule.again)) }
        rounds.isLoose = false
        (both, phase, report) = (Fingering.Trial(tempos, ahead: max(2, rule.again)), .ways, nil)
        go()
    }

    private func decide() {
        guard let both, let words else { return }
        let isBetter = both.winner == 1, before = wall.change
        func times(_ way: Int) -> String { "\(both.rounds.filter { $0.way == way && $0.isClean == true }.count) of \(both.rounds.filter { $0.way == way }.count)" }
        let fingers = change?.fingers
        wall.compared(isBetter: isBetter, words: words, course.today())
        if isBetter, let fingers { wall.fingers = fingers }
        save(wall)
        log.notice("wall ways: new \(times(1), privacy: .public) clean, old \(times(0), privacy: .public): \(isBetter ? "kept \(words)" : "not kept", privacy: .public), \(self.wall.step.rawValue, privacy: .public)")
        say((both.isSkipped ? "Your way stays: without a beat the two are not compared." : isBetter ? "The new way stays: \(times(1)) clean, the old one \(times(0))." : both.winner == 0 ? "Your way stays: \(times(0)) clean, the new one \(times(1))." : "No difference: your way stays.")
            + (wall.change > before ? " There is one more thing to try." : wall.answer != .all ? " Tomorrow the place comes by itself, from slow to faster than before." : isBetter ? " It stands above the exercise from now on, and all of it goes on past \(tempo)." : " All of it goes on as before."))
    }

    // MARK: The place by itself

    /// Not below the slowest tempo of the training, in the notes that the limit is counted in, but no faster than the limit.
    private var least: Int { max(Climb.slowest, min(wall.tempo, Int((Double(course.least) * own.per).rounded()))) }
    private var isJoined: Bool { !wall.sure.isEmpty }
    private var name: String { own.id + "~place" }

    private func alone() {
        guard let climb = Speeds.shared.climb(name, [wall.key], start: wall.tempo * rule.slow / 100, most: wall.top(rule), limit: Climb.unlimited, least: course.least, per: own.per, reads: false, settings.push) else {
            wall.due = course.today() + wall.days
            save(wall)
            return isDone = true
        }
        rounds.isLoose = false
        (self.climb, phase) = (climb, .place)
    }

    /// Of the place by itself after a mistake: the rounds in free tempo before it is graded again.
    var free: String? { rounds.isLoose ? "in free tempo" : phase == .place ? climb?.free : nil }
    var asksDone: Bool { rounds.isFree }
    var awaitsNotes: Bool { rounds.awaitsNotes }
    func done() {
        guard asksDone else { return }
        rounds.done()
        rounds.isLoose ? leaveLoose() : climbed(.free)
    }

    // MARK: The tempo by hand

    @ObservationIgnored var onSetting: ((@escaping (inout Settings) -> Void) -> Void)?
    /// Of both ways, and of the place by itself. The trial measures at one tempo, and has none to change.
    var timing: Timing? {
        guard [.ways, .place].contains(phase), let next else { return nil }
        return Timing(tempo: metre.count(own.quarters(next.tempo)), isFree: rounds.isLoose)
    }
    private var metre: Metre { plate?.engraving.piece.metre ?? Metre([4], 4) }

    /// The round begins again at this tempo, and what was played of it counts for nothing.
    func set(tempo beats: Int) {
        let beats = min(Timing.range.upperBound, max(Timing.range.lowerBound, beats))
        guard let now = timing, !now.isFree, now.tempo != beats else { return }
        // In the notes that the limit is counted in.
        let tempo = max(1, Int((Double(beats) * metre.quarters * 10_000 / Double(own.quarters(10_000))).rounded()))
        if phase == .ways { both!.set(tempo) } else { climb!.set(tempo) }
        changed("at \(beats)", isRound: !asksDone)
    }
    /// Without a beat, until the player is done with it. And with it again.
    func set(free: Bool) {
        guard let now = timing, now.isFree != free else { return }
        rounds.isLoose = free
        if !free { climb?.beginBeat() }
        changed(free ? "in free tempo" : "with the metronome", isRound: true)
    }
    private func changed(_ why: String, isRound: Bool) {
        keepClimb()
        log.notice("by hand: wall \(self.own.id, privacy: .public) \(why, privacy: .public)")
        guard isRound else { return }
        halt()
        report = nil
        go()
    }
    private func keepClimb() { if phase == .place, let climb { _ = Speeds.shared.keep(climb, of: name, clean: nil) } }

    private func leaveLoose() {
        let (isOver, words) = rounds.loosely(course.hard, settings.tries)
        report = words
        guard isOver else { return go() }
        if phase == .ways {
            both!.skip()
            return both!.next == nil ? decide() : go()
        }
        climb!.skip()
        keepClimb()
        wall.due = course.today() + wall.days
        save(wall)
        say(words + ". The place comes again \(nextTime).")
    }

    private func climbed(_ turn: Climb.Turn) {
        guard var climb else { return }
        let before = climb.tempo
        report = climb.count(turn, settings.push).capitalizedFirst
        self.climb = climb
        _ = Speeds.shared.keep(climb, of: name, clean: turn == .clean ? before : nil)
        log.notice("push \(self.name, privacy: .public) \("\(turn)", privacy: .public): \(self.report!, privacy: .public)")
        guard climb.isOver else { return go() }
        let reached = climb.fastest ?? 0, days = wall.sure.count
        wall.played(reached, rule, course.today())
        save(wall)
        log.notice("wall place clean at \(reached) of \(self.wall.top(self.rule)), \(self.wall.sure.count) days: \(self.wall.step.rawValue, privacy: .public)")
        say(wall.step == .whole ? "Clean at \(own.say(reached)) on \(counted(wall.sure.count, "day")). Now all of it goes on, past \(own.say(wall.tempo))." : wall.sure.count > days ? "Clean at \(own.say(reached)). \(nextTime.capitalizedFirst) it comes with the notes after it." : "\(reached > 0 ? "Clean at \(own.say(reached))" : "Not clean") today. \(nextTime.capitalizedFirst) it goes on, up to \(own.say(wall.top(rule))).")
    }

    // MARK: At speed

    /// What is played now, by which hand, and how fast.
    var next: (ticks: ClosedRange<Int>, hand: Int?, tempo: Int)? {
        switch phase {
        case .trial: trial.flatMap { trial in trial.next.map { (trial.groups[$0.group], $0.hand, wall.top(rule)) } }
        case .ways: both?.next.map { (place, side, $0.tempo) }
        case .place: climb.map { (isJoined ? joined : place, isJoined ? nil : side, $0.tempo) }
        default: nil
        }
    }

    private func round() async throws {
        await loading?.value
        guard let plate, let next, !Task.isCancelled else { return }
        let (piece, notes, begins) = plate.engraving.piece.divided(line.moved).part(next.ticks, next.hand)
        part = (notes, begins)
        let (judged, strict) = own.judged(settings)
        let passage = Passage(piece, judged, tempo: own.quarters(next.tempo), hand: next.hand, extract: (own.id, course.subject.title, line.level), strict: strict, tapping: own.tapping(settings, begins, piece.ticks))
        if let free {
            log.notice("wall \(free, privacy: .public)")
            return try await rounds.wait(passage.practice(isFree: true, keepsSecret: true, round: free), settings, look: settings.countWait)
        }
        log.notice("wall round \("\(self.phase)", privacy: .public) from=\(next.ticks.lowerBound) to=\(next.ticks.upperBound) hand=\(next.hand ?? 2) tempo=\(passage.tempo) way=\(self.both?.next?.way ?? 0)")
        // A new way needs a moment to be thought of; the groups of the trial follow each other.
        try await rounds.play(passage, settings, look: phase == .ways ? max(settings.countWait, settings.fingering.look) : settings.countWait)
        finish(passage, begins)
    }

    private func finish(_ passage: Passage, _ begins: Int) {
        guard passage.isPlayed else {
            log.notice("wall round not played")
            (report, isResting) = ("Nothing was played. Any key goes on.", true)
            return
        }
        let isClean = passage.isClean, score = passage.score, share = score.count == 0 ? 1 : score.points / Double(score.count)
        statistics.notes.add(NoteLog.Exercise(kind: "wall", exercise: "\(phase):\(own.id):\(begins)", key: own.key ?? wall.key, tempo: passage.tempo, beat: Int((1 / passage.pace * 60 / Double(passage.tempo)).rounded()), hand: passage.hand, share: share,
                                              notes: passage.played, wrong: passage.extras.map { [Int($0.tick), $0.key, $0.staff] }, uneven: passage.evenly?.problems, even: passage.evenShare, automatic: true))
        log.notice("wall round \(isClean ? "clean" : "not clean", privacy: .public) at \(passage.tempo)")
        switch phase {
        case .trial:
            report = isClean ? "Clean." : "Not clean."
            // Nothing leads to the first note of a leap.
            trial!.count(isClean, passage.firstFaulty.first { own.drill == nil || $0.tick > 0 }.map { .init(tick: $0.tick + begins, hand: $0.staff) })
            if trial!.next == nil { answered() } else { go() }
        case .ways:
            report = [isClean ? "Clean." : "Not clean.", loudness(passage, begins)].compactMap { $0 }.joined(separator: " ")
            both!.count(isClean, share)
            if both!.next == nil { decide() } else { go() }
        case .place: climbed(isClean ? .clean : .mistake)
        default: break
        }
    }

    /// Of a change that can be heard at one note: how loud that one was, beside the others.
    private func loudness(_ passage: Passage, _ begins: Int) -> String? {
        guard let change, [.turn, .leap, .fingers, .shake, .direction].contains(change.kind), let note = marked else { return nil }
        // Of what was struck: when, by which hand, and how loud.
        let struck = passage.played.filter { $0[2] == hand && $0[6] > 0 && $0[4] > -9999 }, own = struck.filter { $0[0] + begins == note }.map { $0[6] }.max(), rest = struck.filter { $0[0] + begins != note }.map { $0[6] }.sorted()
        guard let own, rest.count > 1 else { return nil }
        let moment = line.moments[hand].first { $0.tick == note }!, name = moment.name(moment.keys[0], line.sharps)
        return "Loudness of the \(name): \(own), of the others \(rest[rest.count / 2])."
    }
    /// The one note at which something happens: where the line turns, the one that sends the hand off, or the one that is reached.
    var marked: Int? {
        guard wall.answer != .all, let at = wall.at, line.moments[hand].indices.contains(at) else { return nil }
        return line.moments[hand][[.direction, .leap].contains(change?.kind) ? max(0, at - 1) : at].tick
    }
    /// The new groups at the place.
    var groups: [ClosedRange<Int>] {
        guard let kind = change?.kind, let at = wall.at else { return [place] }
        let ticks = moments.map { line.moments[hand][$0].tick }, index = at - moments.lowerBound
        // Those of all of it, or the one at the place; from the note after the beat to the next beat where the groups themselves are what changes.
        if wall.answer == .all || kind == .grouped {
            let all = own.groups.filter { place.contains($0.lowerBound) && place.contains($0.upperBound) }
            return kind != .grouped ? all : all.map { group in (ticks.first { $0 > group.lowerBound && $0 < group.upperBound } ?? group.lowerBound)...group.upperBound }
        }
        func cut(_ last: Int, _ first: Int) -> [ClosedRange<Int>] { ticks.indices.contains(last) && ticks.indices.contains(first) && last > 0 && first < ticks.count - 1 ? [ticks[0]...ticks[last], ticks[first]...ticks.last!] : [place] }
        switch kind {
        case .direction: return cut(index - 1, index - 1)
        case .joining: return cut(index, index)
        case .wide: return cut(index - 1, index)
        case .leap: return cut(index - 1, index)
        default: return [place]
        }
    }

    // MARK: Keys

    func key(_ key: Int, _ down: Bool, at time: Double, velocity: Int = 0) {
        guard isOn else { return }
        if isResting {
            if down { go() }
            return
        }
        if phase == .tell, down { if telling?.isDone == true, Fingers.isBlack(key) { confirm() } else { telling?.press(key) } }
        if [.trial, .ways, .place].contains(phase) { rounds.key(key, down, at: time, velocity: velocity) }
    }
    func sustain(_ down: Bool, _ time: Double) { rounds.sustain(down, time) }
}

extension Waller: Engine {
    var usesRightPedal: Bool { true }
    func guide(_ settings: Settings) -> Guide? { .wall(settings.wall) }
}

// MARK: In words

extension Waller {
    private static let hands = ["right hand", "left hand"]

    private func name(_ moment: Fingering.Moment) -> String {
        let names = moment.keys.map { moment.name($0, line.sharps) }
        return names.count < 3 ? names.joined(separator: " and ") : "the chord with \(names.last!) on top"
    }
    var tempo: Int { own.say(wall.tempo) }

    var notice: String { "\(tempo) has been the limit in the last \(rule.turns) turns. Below it all is clean. A trial of about a minute shows where it stops." }
    /// Where it stops, and what stands there; nothing is said about why.
    var answer: String {
        let top = own.say(wall.top(rule)), moments = line.moments[hand], at = max(1, wall.at ?? 1)
        guard let answer = wall.answer, answer != .all, moments.indices.contains(at) else { return "No place is slower than the rest. So one thing is changed in all of it, and the piano decides whether it stays." }
        let step = own.place(moments[wall.at ?? 0].tick) ?? "from \(name(moments[at - 1])) to \(name(moments[at]))", kind = wall.kinds.first ?? .fingers
        if answer == .joining { return "Every group goes at \(top). It stops where one group goes over into the next, \(step)." }
        let more = trial.map { $0.failed.count > 1 && $0.places == nil } == true
        return (side == nil && line.hands.count > 1 ? "It stops \(step) in the right hand. \(kind.text)" : "It stops \(step)\(line.hands.count > 1 ? ", " + Self.hands[hand] : ""). \(kind.text)")
            + (own.drill?.form == .orders ? " The same step stops it in other orders, too." : "")
            + (more ? " Another place stops, too; this one comes first." : " Everything else goes at \(top).")
    }
}

extension Piece {
    /// Some of it by itself, for both hands or for one, begun at a beat: its notes, which ones of the whole they are, and the tick at which it begins there.
    func part(_ ticks: ClosedRange<Int>, _ hand: Int?) -> (piece: Piece, notes: [Int], begins: Int) {
        // Before the first note where the music begins off the beat.
        let pulses = Beats(self), first = pulses[pulses.number(at: Double(ticks.lowerBound))], (begins, pulse) = (first.tick, first.length), own = notes.indices.filter { notes[$0].key > 0 && ticks.contains(notes[$0].start) && (hand == nil || notes[$0].staff == hand) }
        let some = own.map { index -> Note in
            let note = notes[index], isLast = note.start == ticks.upperBound
            // The last note leads nowhere, and is not held for longer than a beat.
            return Note(key: note.key, start: note.start - begins, end: min(note.end, ticks.upperBound + pulse) - begins, staff: note.staff, voice: note.voice, touch: isLast && note.touch == .legato ? .plain : note.touch, row: note.row, ties: note.ties.map { min($0, ticks.upperBound) - begins }, marks: note.marks)
        }
        let length = max(pulse, Int((Double(some.map(\.end).max() ?? pulse) / Double(pulse)).rounded(.up)) * pulse), swing = swings.last { $0.tick <= begins }
        let bends = (swing.map { [Swing(tick: 0, unit: $0.unit, isMark: $0.isMark)] } ?? []) + swings.filter { $0.tick > begins && $0.tick < begins + length }.map { Swing(tick: $0.tick - begins, unit: $0.unit, isMark: $0.isMark) }
        // What is left of the bar in which it begins is its upbeat; the bars after that are counted as they were.
        let starts = self.begins.dropLast(), bar = starts.lastIndex { $0 <= begins } ?? 0, now = counted.isEmpty ? metre : counted[bar].metre, into = begins - (bar == 0 && upbeat > 0 ? upbeat - now.ticks : starts[bar])
        let bars = counted.isEmpty ? [] : [(start: 0, metre: now)] + counted.filter { $0.start > begins && $0.start < begins + length }.map { (start: $0.start - begins, metre: $0.metre) }
        let more = extras.filter { $0.end > begins && $0.start < begins + length }.map { Extra(keys: $0.keys, start: max(0, $0.start - begins), end: $0.end - begins) }
        return (Piece(exercise: exercise, key: key, beats: now.beats, unit: now.unit, upbeat: into % now.ticks == 0 ? 0 : now.ticks - into % now.ticks, ticks: length, notes: some, lines: [], swings: bends, extras: more, counted: bars), own, begins)
    }
}
