import Foundation
import Observation

/// Listens while a step on the way to a recital (Performing.swift) is played. Nobody counts it in, and nothing is said before the end; then one line tells what came of it, and it is kept (Takes.swift).
@MainActor @Observable
final class Performer {
    /// `waiting`: the app has not named the place yet, or it thinks about what it heard.
    enum Phase { case waiting, ready, playing, over }

    /// A piece as it is played here, or a short one that was put together from extracts.
    struct Music: Identifiable {
        let id: String, title: String, sheet: Sheet
        let work: Work?
        /// What is played of it.
        let bars: Range<Int>
        let isHeart: Bool
        let ground: Terrain

        @MainActor init(_ work: Work, isHeart: Bool) {
            let marks = Marks(work.sheet), bars = Takes.shared.bars(work)
            (id, title, sheet, self.work, self.bars, self.isHeart) = (work.id, work.title, work.sheet, work, bars, isHeart)
            ground = Terrain(work.sheet, of: bars, sections: Set(work.sections.map(\.lowerBound)).union(marks.doubles), jumps: marks.jumps, fine: marks.fine)
        }
        init(short id: String, _ title: String, _ sheet: Sheet) {
            (self.id, self.title, self.sheet, work, bars, isHeart) = (id, title, sheet, nil, 0..<sheet.bars.count, false)
            ground = Terrain(sheet)
        }
    }

    /// Something that happens in the middle of a piece, before a chord; and when and where it did.
    struct Event { enum Kind { case dark, cough }; let kind: Kind, chord: Int; var time: Double?, bar = 0, isPassed = false }
    /// A place that was named, and what came of it.
    struct Start { let bar: Int; var named = 0.0, begun: Double?, isGood = false, text = "" }

    /// Nothing: once more, for its own sake.
    let step: Performing.Step?
    let limits: Performing, listener: Performing.Listener?
    let list: [Music]
    private(set) var phase = Phase.waiting
    /// Which of them is played, and what came of those before.
    private(set) var number = 0
    private(set) var entries: [Takes.Entry] = []
    private(set) var isRight = false
    /// The bar that the page shows; it goes along quietly.
    private(set) var bar = 0
    private(set) var isDark = false
    private(set) var starts: [Start] = []
    /// The player asked where to go on.
    private(set) var landmark: String?

    private let course: Course, statistics: Statistics, player: Player
    @ObservationIgnored private var route: Route
    private let room = Takes.room()
    /// On few keys the page does not say in which octave it is played: so many half steps a key lies below the note that it stands for. All keys tell it together.
    @ObservationIgnored private var lift = 0
    /// The keys as they were struck, for each of the strokes, and those that the music has.
    @ObservationIgnored private var pressed: [Int] = []
    @ObservationIgnored private var tones: Set<Int> = []
    /// In which octave it lies on them, where that is not the one of the page.
    private(set) var octaves: String?
    @ObservationIgnored private var strokes: [Stroke] = []
    @ObservationIgnored private var down: [Int: Int] = [:]
    @ObservationIgnored private var pedal: [(time: Double, down: Bool)] = []
    @ObservationIgnored private var events: [Event] = []
    @ObservationIgnored private var helps = 0
    /// Of Starting anywhere: the strokes before the place at hand.
    @ObservationIgnored private var before = 0
    @ObservationIgnored private var isCold = false
    @ObservationIgnored private var last = 0.0
    @ObservationIgnored private var darkUntil = 0.0
    @ObservationIgnored private var nextCough = 0.0
    @ObservationIgnored private var watch: Task<Void, Never>?
    /// All was played and kept.
    @ObservationIgnored var isOver: (() -> Void)?

    var music: Music { list[number] }
    private static var now: Double { SightReader.now }

    /// `list`: at least one.
    init(_ step: Performing.Step?, _ list: [Music], _ limits: Performing, _ course: Course, _ statistics: Statistics, _ player: Player) {
        (self.step, self.list, self.limits, self.course, self.statistics, self.player) = (step, list, limits, course, statistics, player)
        listener = step == .listeners ? Takes.shared.listener : nil
        route = Route(list[0].ground)
        if step == .start, let work = list[0].work {
            // Not those with too few bars after them.
            let all = Takes.shared.places(work, limits), long = all.filter { list[0].bars.upperBound - $0 >= min(limits.bars, list[0].bars.count) }
            var turn: [Int] = []
            while turn.count < limits.starts { turn += long.count < 2 ? [long.first ?? list[0].bars.lowerBound] : Array(long.shuffled().drop { $0 == turn.last }) }
            starts = turn.prefix(limits.starts).map { Start(bar: $0) }
        }
    }

    // MARK: The page

    /// The page is there.
    func open() {
        guard watch == nil else { return }
        if listener == .hall { sound("Applause") }
        if step == .start { name() } else { stand() }
        watch = Task { [weak self] in while !Task.isCancelled { self?.tick(); try? await Task.sleep(for: .seconds(0.1)) } }
    }

    /// The page goes: what was begun ends here.
    func leave() {
        if phase == .playing { close() }
        watch?.cancel()
        player.stop()
    }

    /// The step is too easy or too hard: before the first key, or after the take, which has counted. `then`: the step that comes now.
    func say(_ level: Level, then: @escaping (Performing.Step) -> Void) {
        guard let step, phase != .playing else { return }
        let undo = course.wayBack(), said = course.say(level, of: step.rawValue)
        statistics.note(said, course)
        then(said.next.flatMap(Performing.Step.init) ?? step)
        course.tell(said) {
            undo()
            then(step)
        }
    }

    /// Which of the places is at hand.
    private(set) var turn = 0
    var place: Start? { step == .start && phase != .waiting && starts.indices.contains(turn) ? starts[turn] : nil }

    /// The next place, after a moment to take the hands away.
    private func name() {
        phase = .waiting
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, self.phase == .waiting, self.watch?.isCancelled != true else { return }
            self.starts[self.turn].named = Self.now
            self.stand()
        }
    }

    /// Everything is ready for the first key.
    private func stand() {
        route = Route(music.ground)
        if step != .start { (strokes, pressed, pedal, helps) = ([], [], [], 0) }
        if !room.isWhole, step != .start || turn == 0 {
            tones = Set((music.ground.start...music.ground.goal).flatMap(music.ground.keys))
            let far = tones.isEmpty ? 0 : room.lift(tones.min()!, tones.max()!)
            (lift, octaves) = (-far, Room.octaves(far))
        }
        (down, before, isDark, landmark) = ([:], strokes.count, false, nil)
        bar = place?.bar ?? music.bars.lowerBound
        events = []
        if step == .on {
            // Of a few bars no more often than there are chords for it.
            let first = music.ground.start, last = music.ground.goal, long = Double(last - first), most = max(1, min(limits.times, Int(0.55 * long)))
            let all: [Event.Kind] = (limits.darkens ? [.dark] : []) + (limits.coughs ? [.cough] : []), allowed = all.shuffled(), kinds = allowed.isEmpty ? [] : (0..<most).map { allowed[$0 % allowed.count] }.shuffled()
            // Not at the very beginning, where nothing goes on yet, nor at the end; and not two at once.
            let part = 0.55 * long / Double(max(1, kinds.count))
            events = kinds.enumerated().map { Event(kind: $1, chord: min(last, first + max(2, Int(0.2 * long + part * (Double($0) + .random(in: 0.1...0.8)))))) }
        }
        phase = .ready
        let first = place.map { own in music.ground.chords.indices.first { music.ground.bar($0) >= own.bar } ?? 0 } ?? music.ground.start, end = step == .start ? min(music.ground.goal, music.ground.chords.indices.last { music.ground.bar($0) < (place?.bar ?? 0) + limits.bars + 1 } ?? 0) : music.ground.goal
        // Long lines are cut in the log.
        if first <= end { for group in stride(from: first, through: end, by: 60) { log.debug("take \((group...min(end, group + 59)).map { chord in self.music.ground.keys(chord).map(String.init).joined(separator: "+") }.joined(separator: " "), privacy: .public)") } }
    }

    /// The player asked: the next place to go on from, and that counts as help.
    func help() {
        guard phase == .playing else { return }
        helps += 1
        let all = music.work.map { Takes.shared.starts($0, limits) } ?? Array(stride(from: 0, to: music.sheet.bars.count, by: 4)), now = route.place.map(music.ground.bar) ?? music.bars.lowerBound
        guard let next = all.first(where: { $0 > now && $0 < music.bars.upperBound }) else { return landmark = "To the end from \(music.sheet.name(now..<now + 1))" }
        landmark = music.sheet.name(next..<next + 1).capitalizedFirst + (music.sheet.landmark(next).map { ", \($0)" } ?? "")
        bar = next
        log.notice("take: help, \(self.landmark ?? "", privacy: .public)")
    }

    // MARK: What is heard

    func key(_ note: Int, _ isDown: Bool, at time: Double, velocity: Int) {
        guard phase == .ready || phase == .playing else { return }
        guard isDown else { if let index = down.removeValue(forKey: note) { strokes[index].off = max(strokes[index].off, time) }; last = time; return }
        if phase == .ready {
            phase = .playing
            isCold = step == .cold && Takes.shared.isFresh || step == .heart && music.work.map { Takes.shared.last($0) != Takes.shared.today() } == true
            if step == .start { starts[turn].begun = time - starts[turn].named }
            nextCough = time + pause
            log.notice("take of \(self.music.title, privacy: .public) begins\(self.isCold ? ", cold" : "", privacy: .public)")
        }
        if let index = down[note] { strokes[index].off = time }
        down[note] = strokes.count
        pressed.append(note)
        strokes.append(Stroke(key: note + lift, on: time, off: time + 0.05, velocity: velocity))
        last = time
        if !moves() { route.hear(note + lift, at: time) }
        follow(time)
    }

    /// More of the keys belong to the music in another octave: then all of them were played there, and are heard anew.
    private func moves() -> Bool {
        guard !room.isWhole else { return false }
        func count(_ by: Int) -> Int { pressed[before...].count { tones.contains($0 + by) } }
        let now = count(lift), best = [0, -12, 12, -24, 24, -36, 36].map { (lift: $0, count: count($0)) }.filter { $0.count > now }.max { ($0.count, -abs($0.lift - lift)) < ($1.count, -abs($1.lift - lift)) }
        guard let best else { return false }
        lift = best.lift
        route = Route(music.ground)
        for index in before..<strokes.count {
            strokes[index].key = pressed[index] + lift
            route.hear(strokes[index].key, at: strokes[index].on)
        }
        return true
    }

    func sustain(_ isDown: Bool, _ time: Double) { if phase == .playing { pedal.append((time, isDown)); last = time } }

    private var pause: Double { Double(limits.cough) * .random(in: 0.5...1.5) }

    private func follow(_ time: Double) {
        guard let place = route.place else { return }
        let now = music.ground.bar(place)
        // One chord that sounds like another place turns no page.
        if now == near { if now != bar, landmark == nil || now >= bar { (bar, landmark) = (now, nil) } }
        near = now
        if place >= music.ground.goal { isPast = true }
        for index in events.indices where events[index].time == nil && place >= events[index].chord {
            (events[index].time, events[index].bar) = (time, now)
            log.notice("take: \(self.events[index].kind == .dark ? "dark" : "cough", privacy: .public) in bar \(now + 1)")
            if events[index].kind == .dark { (isDark, darkUntil) = (true, time + limits.dark) } else { sound(Bool.random() ? "Cough1" : "Cough2") }
            break
        }
        if step == .start, now >= starts[turn].bar + limits.bars || place >= music.ground.goal { close() }
    }
    @ObservationIgnored private var near = -1
    /// The last chord was there once: a da capo ends at its own place.
    @ObservationIgnored private var isPast = false

    /// What time alone brings; the watch calls it ten times a second.
    func tick() {
        guard phase == .playing else { return }
        let now = Self.now
        for index in down.values { strokes[index].off = now }
        if isDark, now >= darkUntil { isDark = false }
        if listener == .hall, now >= nextCough { nextCough = now + pause; sound(Bool.random() ? "Cough1" : "Cough2") }
        let silence = now - last, place = route.place ?? 0, goal = music.ground.goal
        // The last chord may have been missed. A place that does not go on is given up after a while.
        let isEnd = place >= goal || isPast && place == music.ground.fine
        if down.isEmpty, silence >= (isEnd ? limits.silence : 3 * limits.silence), isEnd || place >= goal - 1 || step == .start && silence >= 2 * limits.pause { close() }
    }

    private func sound(_ name: String) {
        do { try player.play(sound: name, Float(limits.loud) / 100) } catch { log.error("\(name, privacy: .public) not played: \(error, privacy: .public)") }
    }

    // MARK: What came of it

    /// "Done", or the end was reached.
    func close() {
        guard phase == .playing else { return }
        phase = .waiting
        (isDark, landmark, near, isPast) = (false, nil, -1, false)
        let own = Array(strokes[before...]), ground = music.ground, limits = limits
        Task {
            let take = await Task.detached(priority: .userInitiated) { Judge(own, on: ground, limits) }.value
            if step == .start { judge(take) } else { keep(take) }
        }
    }

    /// A piece was played: the next one of the programme, or the end.
    private func keep(_ take: Judge) {
        let verdict = take.verdict
        var isRight = step.map { $0.isRight([verdict]) } ?? (verdict.isReached && !verdict.wentBack), more = music.sheet.more(verdict, limits)
        if step == .on {
            for index in events.indices { if let time = events[index].time { events[index].isPassed = take.goesOn(after: time, in: events[index].bar, limits) } }
            // With all of it off nothing happens: then it is right to reach the end.
            isRight = (events.isEmpty ? verdict.isReached : events.allSatisfy(\.isPassed)) && !verdict.wentBack
            let said = events.filter { $0.time != nil }.map { "\($0.kind == .dark ? "Dark" : "A cough") in bar \(music.sheet.number($0.bar)): \($0.isPassed ? "you played on" : "the next bar did not come in time")." }
            if !events.isEmpty { more = (said.isEmpty ? "It ended before anything happened." : said.joined(separator: " ")) + " " + more }
        }
        if helps > 0 { more += " Help asked for \(counted(helps, "time"))." }
        add(verdict, line: music.sheet.line(verdict), more: more, isRight: isRight)
        if let work = music.work { Repertoire.shared.worked(on: work.id, isWhole: verdict.isReached && music.bars.count == work.sheet.bars.count && 100 * verdict.share >= Double(limits.good)) }
        if number + 1 < list.count { number += 1; return stand() }
        end(step.map { $0 == .on ? isRight : $0.isRight(entries.map(\.verdict)) } ?? isRight)
    }

    private func add(_ verdict: Outcome, line: String, more: String, isRight: Bool) {
        let entry = Takes.Entry(day: Takes.shared.today(), isCold: isCold, step: step?.rawValue, work: music.work?.id, title: music.title, bars: music.bars, isHeart: music.isHeart, verdict: verdict, line: line, more: more, isRight: isRight, helps: helps == 0 ? nil : helps)
        entries.append(entry)
        Takes.shared.add(entry, strokes, pedal: pedal)
        if music.work == nil { Takes.shared.played(short: music.id) }
        statistics.notes.add(NoteLog.Take(step: step?.rawValue ?? "again", piece: music.title, work: music.work?.id, bars: [music.bars.lowerBound, music.bars.upperBound], cold: isCold, right: isRight, helps: helps, verdict: verdict, line: line,
                                          keys: strokes.map { [$0.key, Int((($0.on - strokes[0].on) * 1000).rounded()), Int((($0.off - strokes[0].on) * 1000).rounded()), $0.velocity] }))
        log.notice("take ends: \(line, privacy: .public) \(more, privacy: .public) right=\(isRight)")
    }

    private func end(_ isRight: Bool) {
        self.isRight = isRight
        if let step {
            course.answer(step: step.rawValue, right: isRight)
            statistics.add(.performing, [(item: step.rawValue, right: isRight)])
        }
        if listener == .hall { sound("Applause") }
        // From the hall to the camera, then to somebody in the room.
        if isRight, let next = Performing.Listener.allCases.drop(while: { $0 != listener }).dropFirst().first { Takes.shared.listener = next }
        phase = .over
        isOver?()
    }

    /// One place of Starting anywhere: begun there and in time, and the bars after it without a stop.
    private func judge(_ take: Judge) {
        var own = starts[turn]
        let verdict = take.verdict, wrong = take.start(in: own.bar, after: own.begun ?? 0, to: music.bars.upperBound, limits)
        (own.isGood, own.text) = (wrong == nil, wrong ?? "")
        starts[turn] = own
        log.notice("take: from bar \(own.bar + 1), \(own.isGood ? "good" : own.text, privacy: .public)")
        slips += verdict.slips
        shares.append(verdict.share)
        if turn + 1 < starts.count { turn += 1; return name() }
        let good = starts.count(where: \.isGood), bad = starts.filter { !$0.isGood }, isRight = good >= min(limits.startsGood, starts.count)
        var all = verdict
        (all.slips, all.share, all.isReached, all.first) = (slips, shares.reduce(0, +) / Double(shares.count), good == starts.count, starts.map(\.bar).min() ?? 0)
        add(all, line: "\(good) of \(starts.count) places went well.", more: bad.map { "\(music.sheet.name($0.bar..<$0.bar + 1).capitalizedFirst): \($0.text)." }.joined(separator: " "), isRight: isRight)
        end(isRight)
    }
    @ObservationIgnored private var slips: [Outcome.Slip] = []
    @ObservationIgnored private var shares: [Double] = []
}

extension Terrain {
    /// The keys of a chord.
    func keys(_ chord: Int) -> [Int] { Array(Set(notes[firsts[chord]..<firsts[chord + 1]].map(\.key))).sorted() }
}

extension NoteLog {
    /// A take of Performing (Performer.swift). `keys`: number, milliseconds of its beginning and end, how hard.
    struct Take: Encodable {
        var at = Date.now.timeIntervalSince1970
        var kind = "take"
        let step: String, piece: String, work: String?, bars: [Int], cold: Bool, right: Bool, helps: Int, verdict: Outcome, line: String, keys: [[Int]]
    }
}

extension Takes {
    /// What a step is played with now: `own`, the piece that was chosen by hand, else the one that suits it. `level`: that of the music that is read; `days`: on so many the step went well.
    /// Nothing where the chosen one has no notes, or does not lie on the keys: the page says so before.
    func music(_ step: Performing.Step?, _ limits: Performing, own: String? = nil, level: Double, days: Int) -> [Performer.Music] {
        let own = own.flatMap { Pieces.shared[$0] }
        if let own, !lies(own) { return [] }
        func one(_ work: Work?) -> [Performer.Music] { work.map { [Performer.Music($0, isHeart: step == .heart || isHeart($0.id))] } ?? [] }
        switch step {
        case .take:
            let shorts = Shorts.shared
            if own == nil, let short = shorts.next(level: level - limits.below, bars: limits.lengths, not: self.shorts, on: Self.room()), let sheet = shorts.sheet(short) { return [.init(short: shorts.id(short), shorts.title(short), sheet)] }
            return one(own ?? Pieces.shared.listed.filter(lies).min { $0.sheet.bars.count < $1.sheet.bars.count })
        case .cold, nil: return one(own ?? piece(limits))
        // A safe one: what can be played already comes before what is learned.
        case .on: return one(own ?? ready.max { (last($0) ?? -1) < (last($1) ?? -1) } ?? inWork(limits).first { bars($0).count > limits.bars })
        case .start: return one(own ?? inWork(limits).first { bars($0).count > limits.bars } ?? ready.first)
        case .heart: return one(own ?? heart ?? ready.first)
        case .row, .listeners, .recital:
            let isMore = step != .row || days > 0
            return programme(pieces: step == .recital || !isMore ? limits.few : limits.many, minutes: step == .recital ? limits.recital : isMore ? limits.minutesMany : limits.minutesFew).map { Performer.Music($0, isHeart: step == .recital || isHeart($0.id)) }
        }
    }
}
