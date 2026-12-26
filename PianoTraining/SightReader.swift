import AVFoundation
import Observation

/// Sight reading: exercises follow each other without end at a steady beat, and each key is judged against them.
@MainActor @Observable
final class SightReader {
    /// One line of the sheet music.
    struct Row: Identifiable {
        let id: Int
        let passage: Passage
        let line: Piece.Line
        let drawing: Drawing
    }

    /// `ready`: the sheet music stands, and the countdown waits for the pedal.
    enum Phase { case stopped, ready, playing, paused }

    private(set) var phase = Phase.stopped
    private(set) var rows: [Row] = []
    /// The number of the row that is played now.
    private(set) var current = 0
    /// The beats left of the countdown.
    private(set) var count: Int?
    /// The share of what was judged since the start that was right: green 1, yellow a half, red 0.
    private(set) var accuracy: Double?
    @ObservationIgnored private(set) var width = 1.0
    @ObservationIgnored private var passages: [Passage] = []
    @ObservationIgnored private var playing = 0
    /// What each key that is down is held for; nothing for a wrong key.
    @ObservationIgnored private var held: [Int: (passage: Passage, due: Int?)] = [:]
    @ObservationIgnored private var banks: [Int: Bank] = [:]
    /// The exercises of a session with chosen keys; the automatic mode takes each one from the course.
    @ObservationIgnored private var stack: Stack?
    /// What the course chose last, and how many exercises are still to come of it.
    @ObservationIgnored private var series = (item: "", left: 0)
    /// How many passages the course has got its answer of, and the exercises that this session has shown.
    @ObservationIgnored private var answered = 0
    @ObservationIgnored private var shown: Set<String> = []
    /// After the end of an exercise its last notes may still be held or late.
    private static let settling = 1.0
    @ObservationIgnored private var settings = Settings()
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Where the music began or goes on in the passage `playing`, in ticks; the countdown comes before it.
    @ObservationIgnored private var from = 0
    /// The next beat to sound: its passage, and its number from that passage's first beat (negative before it).
    @ObservationIgnored private var click = (passage: 0, beat: 0)
    /// The points of the first passages, which nothing can change any more.
    @ObservationIgnored private var settled = (passages: 0, points: 0.0, count: 0)
    @ObservationIgnored private let player: Player

    @ObservationIgnored private let statistics: Statistics
    /// What the settled passages count for the statistics, by key.
    @ObservationIgnored private var tallies: [String: Tally] = [:]

    let course: Course
    /// Asked when an exercise is over: automatic practice goes on to another training. What is on the page is still played.
    @ObservationIgnored var isOver: (() -> Bool)?
    @ObservationIgnored var onEnd: (() -> Void)?
    @ObservationIgnored private var isLast = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    static var now: Double { AVAudioTime.seconds(forHostTime: mach_absolute_time()) }

    /// Begins a session with the first exercises ahead.
    func start(_ settings: Settings, waiting: Bool) {
        guard phase == .stopped else { return }
        self.settings = settings
        do {
            for grade in settings.autoKeys ? Course.grades : [settings.grade] where banks[grade] == nil {
                guard let file = Bank.file(grade) else { throw CocoaError(.fileNoSuchFile) }
                banks[grade] = try Bank(file)
            }
            stack = settings.autoKeys ? nil : Stack(banks[settings.grade]!, keys: settings.sightKeys, perKey: settings.perKey)
            width = banks.values.first!.width
        } catch {
            log.error("no exercises: \(error, privacy: .public)")
            return
        }
        // SwiftUI may hand the reader of the session before to a new one.
        rows = []
        passages = []
        (playing, from, current, isLast) = (0, 0, 0, false)
        settled = (0, 0, 0)
        accuracy = nil
        tallies = [:]
        statistics.begin(.keys)
        course.begin()
        (answered, shown, series.left) = (0, [], 0)
        while passages.count < ahead, append() {}
        guard !passages.isEmpty else { return }
        if waiting { phase = .ready } else { run() }
    }

    /// Begins, or goes on at the next note not played.
    func resume() {
        guard phase == .ready || phase == .paused else { return }
        run()
    }

    func pause() {
        guard phase == .playing else { return }
        advance(to: Self.now)
        record()
        phase = .paused
        end()
        near.forEach { $0.leave() }
        // The last note of an exercise may still be due when the next one has begun.
        guard let left = near.indices.first(where: { passages[$0].next != nil }) else { return }
        let piece = passages[left].piece, next = passages[left].next!
        playing = left
        from = next - next % piece.beat
        current = row(at: from)
        log.notice("paused; next \(piece.exercise) at \(next), from \(self.from)")
    }

    /// What the pedal does.
    func toggle() { phase == .playing ? pause() : resume() }

    func stop() {
        guard phase != .stopped else { return }
        record()
        while answered < playing { answer() }
        phase = .stopped
        end()
    }

    private func end() {
        task?.cancel()
        count = nil
        held = [:]
        player.stopClicks()
    }

    func key(_ key: Int, _ down: Bool, _ time: Double) {
        guard phase == .playing else { return }
        advance(to: time)
        guard down else {
            guard let hold = held.removeValue(forKey: key) else { return }
            if let due = hold.due { hold.passage.release(due, at: time) }
            return
        }
        let matches = near.compactMap { passage in passage.match(key, at: time).map { (passage: passage, due: $0.due, late: $0.late) } }
        if let best = matches.min(by: { abs($0.late) < abs($1.late) }) {
            best.passage.press(best.due, late: best.late, velocity: statistics.notes.velocities([key])[0])
            held[key] = (best.passage, best.due)
        } else if time > begin - passages[playing].reach {
            passages[playing].pressWrong(key, at: time)
            held[key] = (passages[playing], nil)
        }
    }

    /// Where the beat stands now in a row, from its left end; in the countdown and in a break, where the music goes on.
    func position(in row: Row) -> Double? {
        guard phase != .stopped else { return nil }
        let first = row.passage === passages[playing] ? Double(from) : 0
        let tick = phase != .playing ? first : max(first, (Self.now - row.passage.start) / row.passage.tick)
        guard tick >= Double(row.line.start), tick < Double(row.line.end) else { return nil }
        return row.line.x(tick)
    }

    /// When the music begins or goes on.
    private var begin: Double { passages[playing].start + Double(from) * passages[playing].tick }

    private func row(at tick: Int) -> Int {
        rows.last { $0.passage === passages[playing] && Int($0.line.start) <= tick }!.id
    }

    private var near: ArraySlice<Passage> { passages[max(0, playing - 1)...min(playing + 1, passages.count - 1)] }

    private func append() -> Bool {
        let began = Self.now
        let passage: Passage
        if settings.autoKeys {
            passage = choose()
        } else {
            guard let entry = stack?.pop() else { return false }
            passage = Passage(banks[settings.grade]!.piece(entry), settings)
        }
        let piece = passage.piece
        if phase == .playing, let last = passages.last { schedule(passage, at: beginning(of: passage, after: last)) }
        passages.append(passage)
        for line in piece.lines {
            rows.append(Row(id: rows.count, passage: passage, line: line, drawing: Drawing(line, of: piece)))
        }
        log.notice("line \(self.rows.count) ready in \((Self.now - began) * 1000) ms")
        return true
    }

    /// The course names the key and the grade; of their exercises comes one that was not played yet, in whichever key, and
    /// if so set the one with the fewest notes to a beat.
    private func choose() -> Passage {
        if series.left == 0 { series = (course.next(), settings.perKey) }
        series.left -= 1
        let item = series.item, (grade, key) = Course.key(item)!, bank = banks[grade]!
        let hand = course.takeHand(item), tempo = course.tempo(settings.tempo)
        func left() -> [Bank.Entry] {
            bank.entries.filter { $0.key == key && !shown.contains("\(grade)-\($0.exercise)") && !course.isSeen("\(grade)-\($0.exercise)") }
        }
        var entries = left()
        if entries.isEmpty {
            course.forget(grade: grade)
            shown = shown.filter { !$0.hasPrefix("\(grade)-") }
            entries = left()
        }
        let entry = settings.easyFirst ? entries.min { (bank.density($0), $0.exercise) < (bank.density($1), $1.exercise) }! : entries.randomElement()!
        shown.insert("\(grade)-\(entry.exercise)")
        let parts = [key.name, "grade \(grade)", "\(tempo) beats a minute", hand.map { $0 == 0 ? "right hand alone" : "left hand alone" },
                     course.isNew(item) ? "new" : nil]
        return Passage(bank.piece(entry), settings, grade: grade, tempo: tempo, hand: hand, caption: parts.compactMap { $0 }.joined(separator: " · "))
    }

    /// Hands the next exercise that is over to the course. One that was left alone is not counted.
    private func answer() {
        let passage = passages[answered], score = passage.score
        answered += 1
        guard passage.isPlayed else { return }
        func share(_ score: (points: Double, count: Int)) -> Double { score.count == 0 ? 1 : score.points / Double(score.count) }
        let staves = (0..<2).map { share(passage.score(of: $0)) }
        log.notice("exercise \(passage.grade)-\(passage.piece.exercise) in \(passage.piece.key.name, privacy: .public) right \(share(score)) staves \(staves, privacy: .public) tempo \(passage.tempo)")
        statistics.notes.add(NoteLog.Exercise(exercise: "\(passage.grade)-\(passage.piece.exercise)", key: passage.piece.key.rawValue, tempo: passage.tempo,
                                              beat: passage.piece.beat, hand: passage.hand, share: share(score), notes: passage.played,
                                              wrong: passage.extras.map { [Int($0.tick), $0.key, $0.staff] }, automatic: settings.autoKeys))
        course.played("\(passage.grade):\(passage.piece.key.rawValue)", "\(passage.grade)-\(passage.piece.exercise)", share: share(score), staves: staves,
                      alone: passage.hand != nil, tempo: passage.tempo, goal: settings.tempo, automatic: settings.autoKeys)
    }

    /// How many exercises there are from the one that is played on. In the automatic mode what is played decides soon.
    private var ahead: Int { settings.autoKeys ? settings.autoAhead : settings.ahead }

    /// When an exercise begins that follows another; the beats between them are its own.
    private func beginning(of passage: Passage, after last: Passage) -> Double {
        last.end + Double(gap(before: passage, after: last)) * 60 / Double(passage.tempo)
    }

    /// The beats counted off between two exercises.
    private func gap(before passage: Passage, after last: Passage) -> Int {
        passage.piece.key != last.piece.key || settings.gapInKey ? settings.gap : 0
    }

    private func schedule(_ passage: Passage, at start: Double) {
        let piece = passage.piece
        passage.schedule(start: start, tick: 60 / Double(passage.tempo) / Double(piece.beat))
        report(passage, from: 0)
    }

    private func report(_ passage: Passage, from next: Int) {
        let piece = passage.piece, notes = piece.notes.indices.filter { piece.notes[$0].start >= next && passage.isPlayed($0) }.map { piece.notes[$0] }
        log.notice("exercise \(passage.grade)-\(piece.exercise) in \(piece.key.name, privacy: .public) at \(passage.start) from \(next)\(passage.caption.map { ": \($0)" } ?? "", privacy: .public)")
        // For the test keyboard; a log line holds about 1,000 characters.
        for first in stride(from: 0, to: notes.count, by: 50) {
            let part = notes[first..<min(first + 50, notes.count)].map { "\($0.key):\($0.start):\($0.end):\($0.staff)" }.joined(separator: " ")
            log.debug("notes start=\(passage.start) tick=\(passage.tick) \(part, privacy: .public)")
        }
    }

    /// Counts the beats down, then the music begins or goes on.
    private func run() {
        let first = passages[playing], beat = first.piece.beat, tick = 60 / Double(first.tempo) / Double(beat)
        let start = Self.now + settings.countWait + Double(settings.countdown * beat - from) * tick
        if phase == .paused {
            let next = first.next ?? from
            first.resume(at: next, from: from, start: start)
            report(first, from: next)
        } else {
            schedule(first, at: start)
        }
        for index in passages.indices.dropFirst(playing + 1) { schedule(passages[index], at: beginning(of: passages[index], after: passages[index - 1])) }
        click = (playing, from / beat - settings.countdown)
        phase = .playing
        current = row(at: from)
        player.startClicks(Float(settings.clickLevel) / 100, weak: Float(settings.weakBeat) / 100)
        task = Task {
            while !Task.isCancelled {
                advance(to: Self.now)
                try? await Task.sleep(for: .milliseconds(8), tolerance: .zero)
            }
        }
    }

    private func advance(to time: Double) {
        // The next line comes to the top at the end of the last bar; the wait before it follows.
        while playing + 1 < passages.count, time >= passages[playing].end {
            playing += 1
            from = 0
        }
        near.forEach { $0.advance(to: time) }
        while answered < playing, time > passages[answered].end + Self.settling { answer() }
        if isLast, playing == passages.count - 1, time > passages[playing].end + Self.settling {
            record()
            answer()
            phase = .stopped
            end()
            onEnd?()
            return
        }
        while !isLast, passages.count < playing + ahead, !settings.autoKeys || answered == playing {
            if isOver?() == true { isLast = true } else if !append() { break }
        }
        let row = self.row(at: max(from, Int((time - passages[playing].start) / passages[playing].tick)))
        if row != current { current = row }
        let left = Int(((begin - time) * Double(passages[playing].tempo) / 60).rounded(.up))
        let beat = left > 0 && left <= settings.countdown ? left : nil
        if beat != count { count = beat }
        reckon()
        sound(until: time + 0.5)
    }

    private func reckon() {
        while settled.passages < playing - 1 {
            let score = passages[settled.passages].score
            count(passages[settled.passages], in: &tallies)
            settled = (settled.passages + 1, settled.points + score.points, settled.count + score.count)
            record()
        }
        let open = passages[settled.passages...min(playing + 1, passages.count - 1)].map(\.score)
        let count = open.reduce(settled.count) { $0 + $1.count }
        let share = count == 0 ? nil : open.reduce(settled.points) { $0 + $1.points } / Double(count)
        if share != accuracy { accuracy = share }
    }

    private func count(_ passage: Passage, in tallies: inout [String: Tally]) {
        let score = passage.score, item = "\(passage.piece.key.rawValue)"
        if score.count > 0 { tallies[item] = tallies[item, default: Tally()] + Tally(points: score.points, count: score.count) }
    }

    /// The statistics as they stand; what is still open replaces what it counted before.
    private func record() {
        var all = tallies
        for passage in passages[min(settled.passages, playing)...min(playing + 1, passages.count - 1)] { count(passage, in: &all) }
        statistics.set(.keys, all)
    }

    /// Hands the beats up to a time to the player. Those before an exercise always sound.
    private func sound(until time: Double) {
        while click.passage < passages.count {
            let passage = passages[click.passage], piece = passage.piece, tick = click.beat * piece.beat
            guard tick < piece.ticks else {
                guard click.passage + 1 < passages.count else { return }
                click = (click.passage + 1, -gap(before: passages[click.passage + 1], after: passage))
                continue
            }
            let at = passage.start + Double(tick) * passage.tick
            guard at < time else { return }
            let bar = piece.beats * piece.beat
            if settings.metronome || tick < (click.passage == playing ? from : 0) { player.click(at: at, strong: (tick - piece.upbeat) % bar == 0) }
            click.beat += 1
        }
    }
}
