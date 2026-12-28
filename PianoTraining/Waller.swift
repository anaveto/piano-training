import Foundation
import Observation

/// What stands at a wall: its music, how many of its notes are a quarter where the tempo is that of the notes, and its fingers as far as they are known, 0 for the others.
struct Walled {
    let id: String, line: Fingering.Line, per: Double, fingers: Fingering.Numbers

    /// The tempo of the beat.
    func say(_ tempo: Int) -> Int { max(1, Int((Double(tempo) / per).rounded())) }
    /// Which moment of a hand one of the places in the record is.
    var starts: [Int]?
    func tick(_ place: Int) -> Int { starts.map { $0.isEmpty ? 0 : $0[min(max(0, place), $0.count - 1)] } ?? place * Wall.grid }
}

extension Course {
    /// The music of an exercise in the key of its wall. Nothing where it cannot be had any more.
    func walled(_ id: String, _ wall: Wall) -> Walled? {
        let key = MusicKey(rawValue: wall.key)
        switch subject {
        case .technique:
            guard Drill(id) != nil else { return nil }
            let drill = Drill(id, speed: Double(wall.tempo), hand: nil, variation: nil).fitted(in: key), hands = drill.hands(in: key), lengths = drill.lengths(in: key)
            let line = Fingering.Line(drill.sheet(in: key), .page, source: id, title: drill.title(in: key), level: 0, hand: nil)
            var fingers = line.moments.map { $0.map { Array(repeating: 0, count: $0.keys.count) } }
            for staff in 0...1 {
                let starts = Drill.starts(lengths[staff])
                for (index, own) in drill.numbers(staff, hands[staff], .all) {
                    if let moment = line.moments[staff].firstIndex(where: { $0.tick == starts[index] }), fingers[staff][moment].count == own.count { fingers[staff][moment] = own }
                }
            }
            return line.hands.isEmpty ? nil : Walled(id: id, line: line, per: Double(drill.figure), fingers: fingers, starts: Drill.starts(lengths[hands[0].isEmpty ? 1 : 0]))
        case .passages:
            guard let (piece, own, _) = Pieces.shared.find("\(id):\(wall.key)"), let sheet = try? Pieces.shared.sheet("\(id):\(wall.key)") else { return nil }
            let line = Fingering.Line(sheet, .page, source: id, title: piece.name(own), level: 0, hand: nil)
            return line.hands.isEmpty ? nil : Walled(id: id, line: line, per: 1, fingers: line.printed)
        case .fingers:
            let item = String(id.dropFirst(Self.id(fingers: "").count))
            guard let (stage, slot) = Fingering.split(item), let found = Fingering.Shelf.shared[item], let line = settings.fingering.line(stage, slot, item: item), line.source == found.source else { return nil }
            return Walled(id: id, line: line, per: 1, fingers: found.fingers)
        default: return nil
        }
    }

    /// Asked for on the page of an exercise: its fastest clean tempo is taken for the wall, and the place that went wrong most.
    func asked(_ id: String, _ key: Int, _ tempo: Int) -> Wall {
        let speeds = Speeds.shared, turns = speeds.turns["\(id):\(key)"] ?? [], missed = turns.flatMap(\.missed).flatMap { missed in stride(from: 1, to: missed.count - 1, by: 2).map { (place: missed[$0], hand: missed[$0 + 1]) } }
        let counts = Dictionary(grouping: missed, by: \.place).mapValues(\.count), place = counts.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key ?? speeds.spot(id, key)?.place ?? 0
        let hands = Set(missed.filter { abs($0.place - place) < 2 }.map(\.hand))
        return Wall(key: key, tempo: turns.flatMap(\.clean).max() ?? speeds.last["\(id):\(key)"]?.tempo ?? tempo, place: place, hand: hands.count == 1 ? hands.first! : 2, day: today())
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
    var isAttended: Bool { [.trial, .ways, .place].contains(phase) && (beat ?? 0) < 0 }

    func start(_ settings: Settings, waiting: Bool) {
        self.settings = settings
        if phase == .stopped { begin() }
        isOn = !waiting
        if isOn { go() }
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
        case .rest: say("Two changes did not help yet. Now it rests for \(counted(rule.rest, "day")): that often helps more than another try. Then it comes back.")
        default: say("Two changes and a rest did not help. This is one for a teacher who watches, or for a film of your hands. It goes on at the tempo that is clean, once a week.")
        }
        if !wall.isSaid {
            wall.isSaid = true
            save(wall)
        }
    }

    private func save(_ wall: Wall?) { Speeds.shared.stop(wall, own.id) }
    private func say(_ text: String) { (report, phase) = (text, .said) }

    /// Not now: tomorrow.
    func later() {
        if !isAsked || wall.step != .trial {
            wall.due = course.today() + 1
            save(wall)
        }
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
        let beat = Piece.isCompound(time.beats, time.unit) ? 3 * 1920 / time.unit : min(Piece.quarter, 1920 / time.unit), groups = Wall.groups(line.moments, beat: beat)
        let both = groups.indices.filter { group in line.hands.count > 1 && line.moments.allSatisfy { $0.contains { groups[group].contains($0.tick) } } }
        (trial, phase) = (Wall.Trial(groups, both: Set(both)), .trial)
        log.notice("wall trial: \(groups.count) groups at \(self.own.say(self.wall.top(self.rule)))")
        if trial?.next == nil { return answered() }
        go()
    }
    private var time: Sheet.Time { line.sheet.time(at: 0) }

    private func answered() {
        guard let trial else { return }
        wall.answered(trial, course.today())
        let groups = trial.groups, usual = line.hands.contains(wall.hand) ? wall.hand : line.hands.count > 1 ? 2 : line.hands[0]
        switch trial.answer {
        case .all: break
        case .joining:
            // The seam nearest to where it broke up to now.
            let tick = own.tick(wall.place), second = groups.indices.dropFirst().min { abs(groups[$0].lowerBound - tick) < abs(groups[$1].lowerBound - tick) }!
            set(groups[second - 1].lowerBound...groups[second].upperBound, at: groups[second].lowerBound, usual, [.joining])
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
        // The first note of a group has nothing before it.
        wall.at = min(max(first + 1, moments.lastIndex { $0.tick <= tick } ?? 0), max(first, last))
        wall.kinds = kinds
        find()
    }
    /// What stands at the place, and how many changes there are for it.
    private func find() {
        let first = wall.kinds.filter { $0 == .joining || $0 == .together }, known = isKnown ? fingers[hand] : nil
        wall.kinds = first + Wall.kinds(line.moments[hand], at: wall.at ?? 0, hand, fingers: known)
        wall.changes = wall.kinds.count > 1 || others != nil ? 2 : 1
    }

    // MARK: The place

    /// The hand that the drawing and the names are for.
    var hand: Int { wall.side.flatMap { line.hands.contains($0) ? $0 : nil } ?? line.hands[0] }
    /// It is played by one hand alone.
    private var side: Int? { wall.side.flatMap { $0 < 2 ? $0 : nil } }
    var place: ClosedRange<Int> { wall.ticks.flatMap { $0.count == 2 && $0[0] <= $0[1] ? $0[0]...$0[1] : nil } ?? 0...max(1, line.moments[hand].last?.tick ?? 1) }
    /// The moments of the hand there.
    var moments: Range<Int> {
        let all = line.moments[hand], first = all.firstIndex { place.contains($0.tick) } ?? 0
        return first..<max(first + 1, (all.lastIndex { place.contains($0.tick) } ?? first) + 1)
    }
    /// With the group after it, or the one before.
    private var joined: ClosedRange<Int> {
        let beat = Piece.isCompound(time.beats, time.unit) ? 3 * 1920 / time.unit : min(Piece.quarter, 1920 / time.unit), groups = Wall.groups(line.moments, beat: beat)
        if let next = groups.first(where: { $0.lowerBound >= place.upperBound }) { return place.lowerBound...next.upperBound }
        return (groups.last { $0.upperBound <= place.lowerBound }?.lowerBound ?? place.lowerBound)...place.upperBound
    }
    var fingers: Fingering.Numbers { wall.fingers ?? own.fingers }
    private var isKnown: Bool { moments.allSatisfy { fingers[hand].indices.contains($0) && fingers[hand][$0].allSatisfy { $0 > 0 } } }

    /// Other fingers for the place than those that are known: the app's own ones, or those without stretching.
    private var others: Fingering.Numbers? {
        guard isKnown else { return nil }
        for isLoose in [false, true] {
            let way = settings.fingering.solve(line, isLoose: isLoose)[hand]
            guard moments.contains(where: { way[$0] != fingers[hand][$0] }) else { continue }
            var out = fingers
            for moment in moments { out[hand][moment] = way[moment] }
            return out
        }
        return nil
    }

    /// What is changed now: a movement, or for the second time other fingers where there are any.
    struct Change: Equatable { let kind: Wall.Kind, fingers: Fingering.Numbers? }
    private(set) var change: Change?
    private func choose() {
        let kinds = wall.kinds.isEmpty ? [.fingers] : wall.kinds
        change = wall.change == 0 ? Change(kind: kinds[0], fingers: nil) : others.map { Change(kind: kinds[0], fingers: $0) } ?? Change(kind: kinds[min(wall.change, kinds.count - 1)], fingers: nil)
    }
    /// The new way in a few words.
    var words: String? {
        guard let change else { return nil }
        return change.fingers.map { way in "\(Fingering.name(line.moments[hand][moments.lowerBound].keys[0], line.sharps)) with \(moments.map { way[hand][$0].map(String.init).joined(separator: "+") }.joined(separator: " "))" } ?? change.kind.short
    }

    /// From the answer to the change; of a passage the fingers of the place are asked for first, without them half of the changes cannot be named.
    func proceed() {
        guard wall.step == .ways else { return leave() }
        if !isKnown, course.subject == .passages, side != nil || line.hands.count == 1 {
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
        choose()
        phase = .change
        log.notice("wall change \(self.wall.change): \(self.change!.kind.rawValue, privacy: .public)\(self.change!.fingers == nil ? "" : ", other fingers", privacy: .public)")
    }

    // MARK: Both ways

    func compare() {
        let tempos = [rule.slow, 100, rule.trial].flatMap { Array(repeating: max(Climb.slowest, wall.tempo * $0 / 100), count: max(1, rule.again)) }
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
        say((isBetter ? "The new way stays: \(times(1)) clean, the old one \(times(0))." : both.winner == 0 ? "Your way stays: \(times(0)) clean, the new one \(times(1))." : "No difference: your way stays.")
            + (wall.change > before ? " There is one more thing to try." : " Tomorrow the place comes by itself, from slow to faster than before."))
    }

    // MARK: The place by itself

    private var isJoined: Bool { !wall.sure.isEmpty }
    private var name: String { own.id + "~place" }

    private func alone() {
        guard let climb = Speeds.shared.climb(name, [wall.key], start: wall.tempo * rule.slow / 100, most: wall.top(rule), settings.push) else {
            wall.due = course.today() + 1
            save(wall)
            return isDone = true
        }
        (self.climb, phase) = (climb, .place)
        self.climb!.per = own.per
    }

    private func climbed(_ isClean: Bool) {
        guard var climb else { return }
        let before = climb.tempo
        report = climb.count(isClean ? .clean : .mistake, settings.push)
        self.climb = climb
        _ = Speeds.shared.keep(climb, of: name, clean: isClean ? (wall.key, before) : nil)
        log.notice("push \(self.name, privacy: .public) \(isClean ? "clean" : "mistake", privacy: .public): \(self.report!, privacy: .public)")
        guard climb.isOver else { return go() }
        let reached = climb.fastest?[wall.key] ?? climb.reached[wall.key] ?? 0, days = wall.sure.count
        wall.played(reached, rule, course.today())
        save(wall)
        log.notice("wall place clean at \(reached) of \(self.wall.top(self.rule)), \(self.wall.sure.count) days: \(self.wall.step.rawValue, privacy: .public)")
        say(wall.step == .whole ? "Clean at \(own.say(reached)) on \(counted(wall.sure.count, "day")). Now all of it goes on, past \(own.say(wall.tempo))." : wall.sure.count > days ? "Clean at \(own.say(reached)). Tomorrow it comes with the notes after it." : "Clean at \(own.say(reached)) today. Tomorrow it goes on, up to \(own.say(wall.top(rule))).")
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
        let (piece, notes, begins) = plate.engraving.piece.part(next.ticks, next.hand)
        part = (notes, begins)
        var judged = settings
        (judged.options.rhythmOnly, judged.options.accompanied, judged.options.transposes, judged.options.hidesPlayed, judged.options.sings, judged.options.hands) = (false, false, false, false, false, 2)
        let passage = Passage(piece, judged, tempo: own.say(next.tempo), hand: next.hand, extract: (own.id, course.subject.title, line.level), strict: settings.strict)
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
        statistics.notes.add(NoteLog.Exercise(kind: "wall", exercise: "\(phase):\(own.id):\(begins)", key: wall.key, tempo: passage.tempo, beat: Int((1 / passage.pace * 60 / Double(passage.tempo)).rounded()), hand: passage.hand, share: share,
                                              notes: passage.played, wrong: passage.extras.map { [Int($0.tick), $0.key, $0.staff] }, uneven: passage.evenly?.problems, even: passage.evenShare, automatic: true))
        log.notice("wall round \(isClean ? "clean" : "not clean", privacy: .public) at \(passage.tempo)")
        switch phase {
        case .trial:
            report = isClean ? "Clean." : "Not clean."
            trial!.count(isClean, passage.faulty.min { $0.tick < $1.tick }.map { .init(tick: $0.tick + begins, hand: $0.staff) })
            if trial!.next == nil { answered() } else { go() }
        case .ways:
            report = [isClean ? "Clean." : "Not clean.", loudness(passage, begins)].compactMap { $0 }.joined(separator: " ")
            both!.count(isClean, share)
            if both!.next == nil { decide() } else { go() }
        case .place: climbed(isClean)
        default: break
        }
    }

    /// Of a change that can be heard at one note: how loud that one was, beside the others.
    private func loudness(_ passage: Passage, _ begins: Int) -> String? {
        guard let change, [.turn, .leap, .fingers, .shake, .direction].contains(change.kind), let note = marked else { return nil }
        // Of what was struck: when, by which hand, and how loud.
        let struck = passage.played.filter { $0[2] == hand && $0[6] > 0 && $0[4] > -9999 }, own = struck.filter { $0[0] + begins == note }.map { $0[6] }.max(), rest = struck.filter { $0[0] + begins != note }.map { $0[6] }.sorted()
        guard let own, rest.count > 1 else { return nil }
        let name = Fingering.name(line.moments[hand].first { $0.tick == note }!.keys[0], line.sharps)
        return "Loudness of the \(name): \(own), of the others \(rest[rest.count / 2])."
    }
    /// The one note at which something happens: where the line turns, the one that sends the hand off, or the one that is reached.
    var marked: Int? {
        guard let at = wall.at, line.moments[hand].indices.contains(at) else { return nil }
        return line.moments[hand][[.direction, .leap].contains(change?.kind) ? max(0, at - 1) : at].tick
    }
    /// The new groups at the place.
    var groups: [ClosedRange<Int>] {
        guard let kind = change?.kind, let at = wall.at else { return [place] }
        let ticks = moments.map { line.moments[hand][$0].tick }, index = at - moments.lowerBound
        func cut(_ last: Int, _ first: Int) -> [ClosedRange<Int>] { ticks.indices.contains(last) && ticks.indices.contains(first) && last > 0 && first < ticks.count - 1 ? [ticks[0]...ticks[last], ticks[first]...ticks.last!] : [place] }
        switch kind {
        case .direction: return cut(index - 1, index - 1)
        case .joining: return cut(index, index)
        case .wide: return cut(index - 1, index)
        case .leap: return cut(index - 2, index - 1)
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
        let names = moment.keys.map { Fingering.name($0, line.sharps) }
        return names.count < 3 ? names.joined(separator: " and ") : "the chord with \(names.last!) on top"
    }
    var tempo: Int { own.say(wall.tempo) }

    var notice: String { "\(tempo) has been the limit in the last \(rule.turns) turns. Below it all is clean. A trial of about a minute shows where it stops." }
    /// Where it stops, and what stands there; nothing is said about why.
    var answer: String {
        let top = own.say(wall.top(rule)), moments = line.moments[hand], at = max(1, wall.at ?? 1)
        guard let answer = wall.answer, answer != .all, moments.indices.contains(at) else { return "No place is slower than the rest. It goes on as before." }
        let step = "from \(name(moments[at - 1])) to \(name(moments[at]))", kind = wall.kinds.first ?? .fingers
        if answer == .joining { return "Every group goes at \(top). It stops where one group goes over into the next, \(step)." }
        let more = trial.map { $0.failed.count > 1 } == true
        return (side == nil && line.hands.count > 1 ? "It stops \(step) in the right hand. \(kind.text)" : "It stops \(step)\(line.hands.count > 1 ? ", " + Self.hands[hand] : ""). \(kind.text)")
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
            return Note(key: note.key, start: note.start - begins, end: min(note.end, ticks.upperBound + pulse) - begins, staff: note.staff, voice: note.voice, touch: isLast && note.touch == .legato ? .plain : note.touch, row: note.row, last: note.last.map { min($0, ticks.upperBound) - begins })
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
