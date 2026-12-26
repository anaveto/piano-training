import AVFoundation
import Observation

/// Sight reading and Technique: exercises follow each other without end at a steady beat, and each key is judged against them.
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

    /// A piece, or bars of it, by itself: at this tempo in the key with this signature, by one hand or both.
    struct Part: Hashable {
        let id: String, bars: Range<Int>, tempo: Int
        var sharps: Int?, hand: Int?
        /// No beat, the music waits for the notes; again and again.
        var isFree = false, repeats = false
    }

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
    /// What was chosen to read, the book among it.
    @ObservationIgnored private var shelf: Shelf?
    /// Technique without the automatic mode: what is still to come before all begins again. What each passage is of it.
    @ObservationIgnored private var drills: [(drill: Drill, key: MusicKey)] = []
    @ObservationIgnored private var played: [Int: (drill: Drill, item: String, variation: String?)] = [:]
    /// The same of passages and pieces: the passage as the course names it, or nothing; the piece, its first bar here, and where the bars begin.
    @ObservationIgnored private var parts: [Int: (item: String?, excerpt: String, name: String, piece: String, first: Int, bars: [Int], isOwn: Bool)] = [:]
    @ObservationIgnored private var part: Part?
    /// Technique, and a piece by itself: how the last exercise went.
    private(set) var report: String?
    /// Up to this tick of the row `current` the bars have disappeared.
    private(set) var hidden = 0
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
    func start(_ settings: Settings, waiting: Bool, part: Part? = nil) {
        guard phase == .stopped else { return }
        self.settings = settings
        self.part = part
        if course.subject != .keys {
            // What is set for reading alone does not hold here.
            let first = Settings()
            (self.settings.hidesPlayed, self.settings.look, self.settings.silentBars, self.settings.hands, self.settings.rhythmOnly) = (false, 0, 0, first.hands, false)
            width = Double(Engraver.width * Engraver.space)
        } else { do {
            shelf = Shelf(settings.reading, .shared, hasBook: Bank.isThere, seen: course.seen)
            if settings.reading.hasBook {
                for grade in settings.autoKeys ? Course.grades : [settings.grade] where banks[grade] == nil {
                    guard let file = Bank.file(grade) else { throw CocoaError(.fileNoSuchFile) }
                    banks[grade] = try Bank(file)
                }
            }
            stack = settings.autoKeys || !settings.reading.hasBook ? nil : Stack(banks[settings.grade]!, keys: settings.sightKeys, perKey: settings.perKey)
            width = Double(Engraver.width * Engraver.space)
            guard !shelf!.isEmpty else { throw CocoaError(.fileNoSuchFile) }
        } catch {
            log.error("no exercises: \(error, privacy: .public)")
            return
        } }
        // SwiftUI may hand the reader of the session before to a new one.
        rows = []
        passages = []
        (playing, from, current, isLast) = (0, 0, 0, false)
        settled = (0, 0, 0)
        accuracy = nil
        tallies = [:]
        statistics.begin(course.subject)
        course.begin()
        (answered, shown, series.left, hidden) = (0, [], 0, 0)
        (drills, played, parts, report) = ([], [:], [:], nil)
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
        guard phase == .playing else { return }
        phase = .paused
        end()
        if part?.isFree == true { return }
        near.forEach { $0.leave() }
        // The last note of an exercise may still be due when the next one has begun.
        guard let left = near.indices.first(where: { passages[$0].next != nil }) else { return }
        let next = passages[left].next!
        playing = left
        from = next - next % passages[left].beat
        current = row(at: from)
        hidden = 0
        log.notice("paused; next \(self.passages[left].id, privacy: .public) at \(next), from \(self.from)")
    }

    /// What the pedal does.
    func toggle() { phase == .playing ? pause() : resume() }

    func stop() {
        guard phase != .stopped else { return }
        record()
        while answered < playing { answer() }
        // Of a piece also the bars that were reached count.
        if part != nil, answered < passages.count { answer() }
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
        if part?.isFree == true {
            if down {
                passages[playing].follow(key, at: time, velocity: statistics.notes.velocities([key])[0])
                advance(to: time)
            }
            return
        }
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
        if part?.isFree == true {
            guard row.passage === passages[playing], let tick = row.passage.waiting, tick >= row.line.start, tick < row.line.end else { return nil }
            return row.line.x(Double(tick))
        }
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
        if course.subject == .technique {
            guard let next = exercise() else { return false }
            passage = next
        } else if course.subject == .passages {
            guard let next = part.map(whole) ?? excerpt() else { return false }
            passage = next
        } else if settings.autoKeys {
            passage = choose()
        } else {
            guard let next = pick() else { return false }
            passage = next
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

    /// Whether what is played decides what comes.
    private var isAutomatic: Bool { course.subject == .technique ? settings.autoTechnique : course.subject == .passages ? part == nil : settings.autoKeys }

    /// The next exercise of Technique. One that cannot be engraved is left out.
    private func exercise() -> Passage? {
        for _ in 0..<5 {
            let drill: Drill, key: MusicKey, item: String, tempo: Int, variation: String?
            if settings.autoTechnique {
                item = course.next()
                let (group, own) = Drill.split(item)!, hand = course.takeHand(item)
                variation = hand == nil && course.isFirm(item) && Int.random(in: 0..<100) < settings.technique.varied ? Drill.variation(group) : nil
                let speed = course.speed(group, variation)
                drill = Drill(group, speed: speed, hand: hand, variation: variation)
                (key, tempo) = (own, max(1, Int((speed / Double(drill.figure)).rounded())))
            } else {
                if drills.isEmpty { drills = settings.technique.list.reversed() }
                guard let next = drills.popLast() else { return nil }
                (drill, key, tempo, variation) = (next.drill, next.key, settings.technique.tempo, nil)
                item = "\(drill.material):\(drill.form.short):\(key.rawValue)"
            }
            do {
                guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
                let piece = try drill.piece(in: key, engraver, fingers: settings.technique.fingers)
                let parts = drill.details + ["\(tempo) quarter notes a minute", settings.autoTechnique && course.isNew(item) ? "new" : ""].filter { !$0.isEmpty }
                played[passages.count] = (drill, item, variation)
                return Passage(piece, settings, tempo: tempo, hand: drill.hands < 2 ? drill.hands : nil, caption: "\(drill.title(in: key))\n" + parts.joined(separator: " · "), item: item,
                               extract: (drill.id, course.subject.title, drill.source.level))
            } catch {
                log.error("exercise \(drill.id, privacy: .public) in \(key.name, privacy: .public): \(error, privacy: .public)")
            }
        }
        return nil
    }

    /// The next passage of a piece: the course names it and its key. One that cannot be engraved is left out.
    private func excerpt() -> Passage? {
        for _ in 0..<5 where !course.path.isEmpty {
            let item = course.next()
            guard let (piece, own, key) = Pieces.shared.find(item) else { continue }
            do {
                guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
                let staves = piece.staves(own.bars), hand = key == nil || staves.count < 2 ? nil : course.hand(passage: item, of: own.id)
                let rhythm = hand == nil && key != nil && course.isFirm(item) && Int.random(in: 0..<100) < settings.playing.varied ? Sheet.Rhythm.allCases.randomElement() : nil
                let sheet = try Pieces.shared.sheet(item, rhythm: rhythm), engraving = try sheet.engraved(engraver)
                let share = course.pace(of: own.id), tempo = max(20, Int((share * Double(piece.sheet.tempo)).rounded()))
                let first = key == nil ? max(0, own.bars.lowerBound - 2) : own.bars.lowerBound
                parts[passages.count] = (item, own.id, piece.name(own), piece.id, first, sheet.begins, rhythm == nil && hand == nil && (key == nil || key?.sharps == piece.sheet.sharps(at: own.bars.lowerBound)))
                let words = [key?.name ?? "within the piece", hand.map { $0 == 0 ? "right hand alone" : "left hand alone" }, rhythm.map { $0.rawValue.lowercased() },
                             "\(tempo) quarter notes a minute" + (share < 0.995 ? ", \(Int((share * 100).rounded())) % of the piece's" : ""), course.isNew(item) ? "new" : nil]
                return Passage(engraving.piece, settings, tempo: tempo, hand: hand, caption: piece.name(own) + "\n" + words.compactMap { $0 }.joined(separator: " · "), item: item, extract: (own.id, course.subject.title, 0))
            } catch {
                log.error("passage \(item, privacy: .public): \(error, privacy: .public)")
            }
        }
        return nil
    }

    /// A piece by itself: once, or again and again.
    private func whole(_ part: Part) -> Passage? {
        guard passages.isEmpty || part.repeats, let piece = Pieces.shared[part.id] else { return nil }
        let name = part.bars == 0..<piece.sheet.bars.count ? piece.title : "\(piece.title), \(piece.name(part.bars))"
        parts[passages.count] = (nil, "\(part.id)/", name, part.id, part.bars.lowerBound, [], part.hand == nil)
        do {
            guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
            var sheet = piece.sheet.excerpt(part.bars)
            if let sharps = part.sharps { sheet = try sheet.transposed(to: sharps) }
            parts[passages.count]!.bars = sheet.begins
            let words = [sheet.key(at: 0).name, part.hand.map { $0 == 0 ? "right hand alone" : "left hand alone" }, part.isFree ? "in free tempo" : "\(part.tempo) quarter notes a minute"]
            return Passage(try sheet.engraved(engraver, tolerant: true).piece, settings, tempo: part.tempo, hand: part.hand, caption: name + "\n" + words.compactMap { $0 }.joined(separator: " · "), extract: (part.id, course.subject.title, 0))
        } catch {
            log.error("piece \(part.id, privacy: .public): \(error, privacy: .public)")
            report = "\(error)"
            return nil
        }
    }

    /// What is said of an exercise of Technique when it is over.
    private func reported(_ passage: Passage, _ drill: Drill, _ share: Double) -> String {
        let even = passage.evenness(accent: drill.accent)
        return ["\(drill.title(in: passage.piece.key)): \(share.formatted(.percent.precision(.fractionLength(0)))) right", even.time.map { "time ± \(Int($0.rounded())) ms" },
                even.loudness.map { "loudness ± \(Int($0.rounded()))" }, even.hands.map { "hands \(Int($0.rounded())) ms apart" }].compactMap { $0 }.joined(separator: " · ")
    }

    /// An exercise in one of the chosen keys, some in a row in the same one: of the grade that is set, or an extract of the levels.
    private func pick() -> Passage? {
        guard var shelf else { return nil }
        defer { self.shelf = shelf }
        if shelf.hasOnlyBook { return stack?.pop().map { Passage(banks[settings.grade]!.piece($0), settings) } }
        if series.left == 0 {
            guard let key = settings.sightKeys.filter({ "\($0.rawValue)" != series.item }).randomElement() ?? settings.sightKeys.first else { return nil }
            series = ("\(key.rawValue)", settings.perKey)
        }
        let key = MusicKey(rawValue: Int(series.item)!), low = Double(settings.levelLow) / 10, high = max(low, Double(settings.levelHigh) / 10)
        let next = find(&shelf, [key] + settings.sightKeys.subtracting([key]).shuffled(), slack: 0, { _ in low...high }) { [self] in
            stack?.pop(in: $0).map { Passage(banks[settings.grade]!.piece($0), settings) }
        }
        if let next, next.piece.key != key { series = ("\(next.piece.key.rawValue)", settings.perKey) }
        series.left -= 1
        return next
    }

    /// The styles take turns. One that has nothing fitting leaves its turn to another, and the key to the next one of `keys`,
    /// or at last to the key with the same signature in the other mode.
    private func find(_ shelf: inout Shelf, _ keys: [MusicKey], slack: Double, _ level: (String) -> ClosedRange<Double>, hand: Int? = nil, item: String? = nil, book: (MusicKey) -> Passage?) -> Passage? {
        let first = shelf.style(), styles = [first] + shelf.styles.filter { $0 != first }.shuffled()
        for keys in [keys, keys.map(\.relative)] {
            for search in Shelf.Search.allCases {
                for key in keys {
                    for style in styles {
                        if let next = style == Shelf.book ? book(key) : extract(&shelf, style, key, level(style), slack, search, hand: hand, item: item) { return next }
                    }
                }
            }
        }
        return nil
    }

    /// An extract as an exercise, with what it is from above it.
    private func extract(_ shelf: inout Shelf, _ style: String, _ key: MusicKey, _ level: ClosedRange<Double>, _ slack: Double, _ search: Shelf.Search, hand: Int?, item: String?) -> Passage? {
        for _ in 0..<5 {
            guard let index = shelf.pop(style, key: key, level: level, slack: slack, search) else { return nil }
            do {
                let piece = try shelf.library.piece(index, in: key), own = shelf.library.level(index, sharps: key.sharps)
                let parts = [key.name, "level \(own.formatted(.number.precision(.fractionLength(1))))", "\(settings.tempo) quarter notes a minute",
                             hand.map { $0 == 0 ? "right hand alone" : "left hand alone" }]
                return Passage(piece, settings, tempo: settings.tempo, hand: hand, caption: shelf.library.title(index) + "\n" + parts.compactMap { $0 }.joined(separator: " · "), item: item,
                               extract: (shelf.library.id(index), style, own))
            } catch {
                let id = shelf.library.id(index)
                log.error("extract \(id, privacy: .public) in \(key.name, privacy: .public): \(error, privacy: .public)")
            }
        }
        return nil
    }

    /// The course names the key and the grade. An extract comes in that key at the level of its style; the book has its turn
    /// while its grade is about as hard as the extracts.
    private func choose() -> Passage {
        if series.left == 0 { series = (course.next(), settings.perKey) }
        series.left -= 1
        let item = series.item, (grade, key) = Course.key(item)!
        if shelf!.hasOnlyBook { return fromBook(item) }
        let hand = course[item].hand, near = course.isNear(grade: grade)
        guard let next = find(&shelf!, [key], slack: 0.5, { [course] in course.level($0) - 0.5...course.level($0) + 0.5 }, hand: hand, item: item, book: { $0 == key && near ? self.fromBook(item) : nil })
        else { return fromBook(item) }
        if next.style != nil { _ = course.takeHand(item) }
        return next
    }

    /// Of the book's exercises comes one that was not played yet, in whichever key, and if so set the one with the fewest
    /// notes to a beat.
    private func fromBook(_ item: String) -> Passage {
        let (grade, key) = Course.key(item)!
        let bank = banks[grade] ?? (try! Bank(Bank.file(grade)!)), hand = course.takeHand(item), tempo = course.tempo(settings.tempo)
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
        let passage = passages[answered], score = passage.score, own = played[answered], part = parts[answered]
        answered += 1
        guard passage.isPlayed || part != nil && part!.item == nil && score.points > 0 else { return }
        func share(_ score: (points: Double, count: Int)) -> Double { score.count == 0 ? 1 : score.points / Double(score.count) }
        let staves = (0..<2).map { share(passage.score(of: $0)) }
        log.notice("exercise \(passage.id, privacy: .public) in \(passage.piece.key.name, privacy: .public) right \(share(score)) staves \(staves, privacy: .public) tempo \(passage.tempo)")
        statistics.notes.add(NoteLog.Exercise(kind: own != nil ? "technique" : part == nil ? "reading" : part!.item == nil ? "piece" : "passage", exercise: passage.id, key: passage.piece.key.rawValue, tempo: passage.tempo,
                                              beat: Int((1 / passage.pace * 60 / Double(passage.tempo)).rounded()), hand: passage.hand, share: share(score), notes: passage.played,
                                              wrong: passage.extras.map { [Int($0.tick), $0.key, $0.staff] }, automatic: isAutomatic))
        if let part {
            let shares = passage.shares(part.bars), slow = self.part?.isFree == true ? passage.hesitations(part.bars) : shares.map { _ in false }
            // In its own key each bar's result is kept with the piece; bars that were not reached say nothing.
            if part.isOwn {
                Pieces.shared.played(part.piece, Dictionary(uniqueKeysWithValues: shares.indices.compactMap { bar in shares[bar].map { (part.first + bar, Work.Play(share: $0, isSlow: slow[bar])) } }))
            }
            if let item = part.item { return course.played(passage: item, of: part.excerpt, share: share(score), staves: staves, hand: passage.hand) }
            let weak = shares.indices.filter { shares[$0].map { $0 < 0.9 } ?? false || slow[$0] }.map { "\(part.first + $0 + 1)" }
            report = ["\(share(score).formatted(.percent.precision(.fractionLength(0)))) right", self.part?.isFree == true ? passage.ownTempo.map { "\($0) quarter notes a minute" } : nil,
                      weak.isEmpty ? nil : "bar\(weak.count == 1 ? "" : "s") \(weak.prefix(12).joined(separator: ", ")) again"].compactMap { $0 }.joined(separator: " · ")
            log.notice("report \(self.report!, privacy: .public)")
            return
        }
        if let own {
            report = reported(passage, own.drill, share(score))
            log.notice("report \(self.report!, privacy: .public)")
            if settings.autoTechnique { course.played(drill: own.item, own.variation, share: share(score), staves: staves, alone: passage.hand != nil) }
            return
        }
        if let style = passage.style, let level = passage.level {
            if settings.autoKeys { course.played(extract: passage.id, style: style, level: level, passage.item ?? "", share: share(score), staves: staves, alone: passage.hand != nil) } else { course.see(passage.id) }
            return
        }
        course.played("\(passage.grade!):\(passage.piece.key.rawValue)", passage.id, share: share(score), staves: staves,
                      alone: passage.hand != nil, tempo: passage.tempo, goal: settings.tempo, automatic: settings.autoKeys)
    }

    /// How many exercises there are from the one that is played on. In the automatic mode what is played decides soon.
    private var ahead: Int { isAutomatic ? settings.autoAhead : settings.ahead }

    /// When an exercise begins that follows another; the beats between them are its own.
    private func beginning(of passage: Passage, after last: Passage) -> Double {
        last.end + Double(gap(before: passage, after: last) + looks(passage)) * passage.pace * Double(passage.beat)
    }

    /// The beats counted off between two exercises.
    private func gap(before passage: Passage, after last: Passage) -> Int {
        passage.piece.key != last.piece.key || settings.gapInKey || settings.look > 0 ? settings.gap : 0
    }

    /// The silent beats before those, to look at the exercise.
    private func looks(_ passage: Passage) -> Int { Int((Double(settings.look) / passage.pace / Double(passage.beat)).rounded(.up)) }

    private func schedule(_ passage: Passage, at start: Double) {
        passage.schedule(start: start, tick: passage.pace)
        report(passage, from: 0)
    }

    private func report(_ passage: Passage, from next: Int) {
        let piece = passage.piece, notes = piece.notes.indices.filter { piece.notes[$0].start >= next && passage.isPlayed($0) && piece.notes[$0].touch != .grace }.map { piece.notes[$0] }
        log.notice("exercise \(passage.id, privacy: .public) in \(piece.key.name, privacy: .public) at \(passage.start) from \(next)\(passage.caption.map { ": \($0)" } ?? "", privacy: .public)")
        if part?.isFree == true {
            let moments = Dictionary(grouping: notes.filter { $0.key > 0 && $0.end > $0.start }, by: \.start).sorted { $0.key < $1.key }
            for first in stride(from: 0, to: moments.count, by: 100) { log.debug("free \(moments[first..<min(first + 100, moments.count)].map { $0.value.map { "\($0.key)" }.joined(separator: "+") }.joined(separator: " "), privacy: .public)") }
            return
        }
        // For the test keyboard; a log line holds about 1,000 characters.
        for first in stride(from: 0, to: notes.count, by: 50) {
            let part = notes[first..<min(first + 50, notes.count)].map { "\($0.key):\($0.start):\($0.touch == .staccato ? ($0.start + $0.end) / 2 : $0.end):\($0.staff)" }.joined(separator: " ")
            log.debug("notes start=\(passage.start) tick=\(passage.tick) \(part, privacy: .public)")
        }
    }

    /// Counts the beats down, then the music begins or goes on.
    private func run() {
        if part?.isFree == true {
            // Goes on where it stood.
            if phase != .paused {
                passages[playing].free()
                report(passages[playing], from: 0)
            }
            phase = .playing
            return
        }
        let first = passages[playing], beat = first.beat, tick = first.pace
        let start = Self.now + settings.countWait + (phase == .paused ? 0 : Double(settings.look)) + Double(settings.countdown * beat - from) * tick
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
        if part?.isFree == true {
            let row = self.row(at: passages[playing].waiting ?? 0)
            if passages[playing].waiting != nil {
                if row != current { current = row }
                return reckon()
            }
            reckon()
            record()
            guard append() else { return finish() }
            answer()
            playing += 1
            passages[playing].free()
            report(passages[playing], from: 0)
            current = self.row(at: 0)
            return
        }
        // The next line comes to the top at the end of the last bar; the wait before it follows.
        while playing + 1 < passages.count, time >= passages[playing].end {
            playing += 1
            from = 0
        }
        near.forEach { $0.advance(to: time) }
        while answered < playing, time > passages[answered].end + Self.settling { answer() }
        if isLast, playing == passages.count - 1, time > passages[playing].end + Self.settling {
            return finish()
        }
        while !isLast, passages.count < playing + ahead, !isAutomatic || answered == playing {
            if isOver?() == true || !append() { isLast = true }
        }
        let row = self.row(at: max(from, Int((time - passages[playing].start) / passages[playing].tick)))
        if row != current { current = row }
        let left = Int(((begin - time) / passages[playing].pace / Double(passages[playing].beat)).rounded(.up))
        let beat = left > 0 && left <= settings.countdown ? left : nil
        if beat != count { count = beat }
        hide(time)
        reckon()
        sound(until: time + 0.5)
    }

    /// The last exercise is over.
    private func finish() {
        record()
        answer()
        phase = .stopped
        end()
        onEnd?()
    }

    /// Each bar disappears as it begins, or some beats before.
    private func hide(_ time: Double) {
        guard settings.hidesPlayed else { return }
        let passage = passages[playing], piece = passage.piece, tick = (time - passage.start) / passage.tick + Double(settings.hideBeats * passage.beat)
        let into = Int(tick.rounded(.down)) - piece.upbeat, now = tick < 0 ? 0 : into < 0 ? piece.upbeat : min(piece.ticks, piece.upbeat + (into / piece.bar + 1) * piece.bar)
        if now != hidden { hidden = now }
    }

    private func reckon() {
        while settled.passages < playing - 1 {
            let score = passages[settled.passages].score
            count(settled.passages, in: &tallies)
            settled = (settled.passages + 1, settled.points + score.points, settled.count + score.count)
            record()
        }
        let open = passages[settled.passages...min(playing + 1, passages.count - 1)].map(\.score)
        let count = open.reduce(settled.count) { $0 + $1.count }
        let share = count == 0 ? nil : open.reduce(settled.points) { $0 + $1.points } / Double(count)
        if share != accuracy { accuracy = share }
    }

    /// By key, in Technique and for passages by what is played.
    private func count(_ number: Int, in tallies: inout [String: Tally]) {
        let passage = passages[number], score = passage.score, item = played[number].map { "\($0.drill.material):\($0.drill.form.short)" } ?? parts[number]?.name ?? "\(passage.piece.key.rawValue)"
        if score.count > 0 { tallies[item] = tallies[item, default: Tally()] + Tally(points: score.points, count: score.count) }
    }

    /// The statistics as they stand; what is still open replaces what it counted before.
    private func record() {
        var all = tallies
        for number in min(settled.passages, playing)...min(playing + 1, passages.count - 1) { count(number, in: &all) }
        statistics.set(course.subject, all)
    }

    /// Hands the beats up to a time to the player. Those before an exercise always sound.
    private func sound(until time: Double) {
        while click.passage < passages.count {
            let passage = passages[click.passage], piece = passage.piece, tick = click.beat * passage.beat
            guard tick < piece.ticks else {
                guard click.passage + 1 < passages.count else { return }
                click = (click.passage + 1, -gap(before: passages[click.passage + 1], after: passage))
                continue
            }
            let at = passage.start + Double(tick) * passage.tick
            guard at < time else { return }
            let before = tick < (click.passage == playing ? from : 0), bars = settings.clickBars + settings.silentBars
            let silent = settings.silentBars > 0 && tick >= piece.upbeat && (tick - piece.upbeat) / piece.bar % bars >= settings.clickBars
            // A piece may change its metre.
            let strong = tick >= 0 ? parts[click.passage].map { $0.bars.contains(tick) } ?? ((tick - piece.upbeat) % piece.bar == 0) : (tick - piece.upbeat) % piece.bar == 0
            if before || settings.metronome && !silent { player.click(at: at, strong: strong) }
            click.beat += 1
        }
    }
}
