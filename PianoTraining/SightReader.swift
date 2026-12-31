import AVFoundation
import Observation

/// Sight reading, Technique and all else that is played from the page: exercises follow each other without end at a steady beat, and each key is judged against them.
@MainActor @Observable
final class SightReader {
    let verdict = OwnVerdict()
    /// One line of the sheet music.
    struct Row: Identifiable {
        let id: Int
        let passage: Passage
        let line: Piece.Line
        let drawing: Drawing
        /// Its bar lines.
        let edges: [Double]
    }

    /// `ready`: the sheet music stands, and the countdown waits for the pedal.
    enum Phase { case stopped, ready, playing, paused }

    /// A piece, or bars of it, by itself: at this tempo in the key with this signature, by one hand or both.
    struct Part: Hashable {
        let id: String, bars: Range<Int>, tempo: Int
        var sharps: Int?, hand: Int?
        /// No beat, the music waits for the notes; again and again.
        var isFree = false, repeats = false
        /// Again and again, faster when it is clean.
        var pushes = false
        /// With the repeats, endings and jumps of the page.
        var asPrinted = false
        /// The passage in the record of the fastest tempos.
        var speed: String { "\(id)/\(bars.lowerBound)-\(bars.upperBound):\(sharps.map(String.init) ?? "own"):\(hand ?? 2)" }
    }

    private(set) var phase = Phase.stopped
    private(set) var rows: [Row] = []
    /// The number of the row that is played now.
    private(set) var current = 0
    /// The row at the top of the page: the one before the present one until its last bar is scored, and between two exercises until the last two beats.
    private(set) var top = 0
    @ObservationIgnored private var turned = 0.0
    /// The count-off to the next exercise has begun, and no message had its turn there yet.
    @ObservationIgnored private var isBetween = false
    /// When the page began to scroll last.
    @ObservationIgnored private var moved = 0.0
    private static let look = 1.0
    /// The beats left of the countdown, and from how many it counts.
    private(set) var count: Int?
    @ObservationIgnored private var counted = 0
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
    /// Of Rhythm: the chosen ones still to come, the one that was heard and is played next, what each exercise is, which of them the app has begun
    /// to play, and when each hand struck last.
    @ObservationIgnored private var skills: [Skill] = []
    /// The chosen rhythms that are still to come in real pieces.
    @ObservationIgnored private var things: [String] = []
    @ObservationIgnored private var heard: Passage?
    /// Of Scales and exercises: the pattern for which a real piece came, by the number of the passage.
    @ObservationIgnored private var pieced: [Int: String] = [:]
    /// The extract that Rhythm took last.
    @ObservationIgnored private var lastPiece: String?
    @ObservationIgnored private var beaten: [Int: (exercise: RhythmExercise, variation: String?, isPushed: Bool)] = [:]
    /// Of Progressions: the chosen ones still to come, and what each exercise is.
    @ObservationIgnored private var chords: [(progression: Progression, voicing: Voicing, style: Style?, key: MusicKey)] = []
    /// Whose left hand an exercise has under its chords.
    @ObservationIgnored private var facts: [Int: Guide.Facts] = [:]
    @ObservationIgnored private var voiced: [Int: (exercise: HarmonyExercise, item: String, variation: String?)] = [:]
    /// Of Lead sheets: the same, the tunes that came last, and with chosen ones which comes next.
    @ObservationIgnored private var sheets: [(way: LeadWay, style: Style?, sharps: Int, tune: LeadBook.Place?, turn: Together.Turn?)] = []
    /// The progressions that the tunes are for: "In a song" on the page of Progressions.
    @ObservationIgnored private let sequences: [Together.Sequence]
    @ObservationIgnored private var sung = 0
    @ObservationIgnored private var led: [Int: (exercise: LeadExercise, item: String, turn: Together.Turn?)] = [:]
    @ObservationIgnored private var recent: [LeadBook.Place] = []
    /// Of Leaving notes out: what each exercise is, `item` the step that it counts for; what still follows of a page, `shift` half steps from what is written; the lines of it
    /// that were heard and are played next; how its first lines went; and the music of each step.
    private struct Page { let item: String, isLow: Bool, begins: Bool }
    @ObservationIgnored private var pages: [Int: Page] = [:]
    @ObservationIgnored private var following: [(index: Int, key: MusicKey, step: SpareStep, shift: Int)] = []
    @ObservationIgnored private var toPlay: [(passage: Passage, page: Page)] = []
    @ObservationIgnored private var went: (ids: [String], result: Spare.Result, tempos: [Int]) = ([], .init(), [])
    @ObservationIgnored private var shelves: [SpareStep: Shelf] = [:]
    /// The page on which the next tap names the tune.
    var choosing: Passage?
    /// Of Transposing at sight: the music of each step, and what the exercises in a row have in common.
    @ObservationIgnored private var moves: [String: Shelf] = [:]
    @ObservationIgnored private var move: (item: String, step: Transposing.Step, sharps: Int, by: Int, there: Int, isMinor: Bool, modes: Set<Bool>)?
    @ObservationIgnored private var sounding: Set<Int> = []
    @ObservationIgnored private var struck: [Int: Double] = [:]
    /// The same of passages and pieces: the passage as the course names it, or nothing; the piece, its first bar here, and where the bars begin.
    @ObservationIgnored private var parts: [Int: (item: String?, excerpt: String, name: String, piece: String, first: Int, bars: [Int], isOwn: Bool)] = [:]
    /// Of a piece that is played as printed: which bar of the page each bar is.
    @ObservationIgnored private var order: [Int]?
    @ObservationIgnored private var part: Part?
    /// No beat: the music waits for the notes. In Sight reading the bars that went wrong come once more, and what goes wrong again becomes an exercise.
    @ObservationIgnored private var isFree = false
    /// These come after what stands on the page already; `seconds`: the exercises that they became.
    @ObservationIgnored private var again: [(passage: Passage, bars: Range<Int>)] = []
    @ObservationIgnored private var seconds: Set<ObjectIdentifier> = []
    /// An exercise whose speed is pushed: how far it is by what was played, and how far when all that stands on the page is clean.
    private struct Run {
        var climb: Climb, way: Climb
        let id: String
        var pushed: Technique.Exercise?, climbing: Course.Exercise?, beating = "", altered: Sheet.Rhythm?
        /// It begins faster than what is expected of the player: its first key does not go, as likely as not.
        var isDoubtful = false

        /// How the one that stands there will go, as likely as not: the row after it is written by that.
        func likely(_ key: Int, _ way: Climb) -> Climb.Turn { isDoubtful && way.unsure == key ? .mistake : .clean }
    }
    @ObservationIgnored private var runs: [Run] = []
    /// By the number on the page: which of them it belongs to, in which key, and at which tempo of the climb.
    @ObservationIgnored private var turns: [Int: (run: Int, key: Int, tempo: Int)] = [:]
    /// The one that the next exercise belongs to, as it will be by then, and which one it is in the record.
    @ObservationIgnored private var going: Int?
    @ObservationIgnored private var pace: (climb: Climb, id: String)?
    /// Of a check-up: what each exercise asks.
    @ObservationIgnored private var questions: [Int: Placement.Question] = [:]
    /// Whether another one comes, or which, only the answers tell that are still to come.
    private var isWaiting = false
    /// The rhythm that is pushed.
    @ObservationIgnored private var beating = ""
    @ObservationIgnored private var pushed: Technique.Exercise?
    /// In the automatic mode of Technique and Pieces: the exercise that is at work.
    @ObservationIgnored private var climbing: Course.Exercise?
    /// By the number on the page: the practice rounds, and what each of them is for.
    @ObservationIgnored private var practices: [Int: String] = [:]
    /// The bars of a new rhythm come again in its first tries, `left` of them still, and so do the leaps of each key: these are to be played, not read anew.
    @ObservationIgnored private var opening: (id: String, exercise: RhythmExercise, left: Int)?
    @ObservationIgnored private var seeds: [String: Int] = [:]
    /// The rhythm in which a passage comes that is done.
    @ObservationIgnored private var altered: Sheet.Rhythm?
    @ObservationIgnored private var exercises: [Technique.Exercise] = []
    /// Technique, and a piece by itself: how the last exercise went.
    private(set) var report: String?
    /// Its figures: said only while the music rests.
    private(set) var figures: String?
    @ObservationIgnored private var turn: String?
    /// Up to this tick of the row `current` the bars have disappeared.
    private(set) var hidden = 0
    /// What the course chose last, and how many exercises are still to come of it.
    @ObservationIgnored private var series = (item: "", left: 0)
    /// The metre, the seconds of a tick and the swing that the exercises in a row in one key have in common, so that they can be played through; and while such a one is looked for.
    @ObservationIgnored private var common: Common?
    private var perKey: Int { course.subject == .transposing ? max(1, settings.transposing.perKey) : settings.perKey }
    @ObservationIgnored private var wanted: Common?
    private struct Common { let metre: String, pace: Double, isBook: Bool, swing: Int }
    /// How many passages the course has got its answer of, and the exercises that this session has shown.
    @ObservationIgnored private var answered = 0
    @ObservationIgnored private var shown: Set<String> = []
    /// After the end of an exercise its last notes may still be held or late.
    private static let settling = 1.0
    /// Seconds at least between two exercises where the second one waits for the first one to be judged, and until it is.
    private static let breath = 2.0, judging = 0.6, reading = 3.1
    @ObservationIgnored private var settings = Settings()
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Where the music began or goes on in the passage `playing`, in ticks; the countdown comes before it.
    @ObservationIgnored private var from = 0
    /// The right pedal is down. What the app plays again of an exercise that is over, and in which way.
    @ObservationIgnored private var isPedalDown = false
    private(set) var hearing: (passage: Passage, asWritten: Bool)?
    @ObservationIgnored private var ending: Task<Void, Never>?
    /// How much harder than usual this player strikes this keyboard, for the dynamics.
    @ObservationIgnored private var touch = UserDefaults.standard.double(forKey: "touch")
    /// The next beat to sound: its passage, and its number from that passage's first beat (negative before it).
    @ObservationIgnored private var click = (passage: 0, beat: 0)
    /// The points of the first passages, which nothing can change any more.
    @ObservationIgnored private var settled = (passages: 0, points: 0.0, count: 0)
    @ObservationIgnored private let player: Player

    @ObservationIgnored private let statistics: Statistics
    /// What the settled passages count for the statistics, by key.
    @ObservationIgnored private var tallies: [String: Tally] = [:]

    let course: Course
    /// Under which training its errors are counted.
    @ObservationIgnored private var home = Subject.keys
    /// The beat runs, and no note was missed since the last key: with nobody at the piano the time ends with the first one.
    var isAttended: Bool { phase == .playing && !isFree && passages.indices.contains(playing) && !passages[playing].isFree && !passages.prefix(playing + 1).suffix(2).contains { $0.wasMissed(after: touched) } }
    @ObservationIgnored private var touched = 0.0
    /// Asked when an exercise is over: automatic practice goes on to another training. What is on the page is still played.
    /// `after`: when what stands on the page is played, so many seconds more.
    @ObservationIgnored var isOver: ((_ after: Double) -> Bool)?
    /// So many exercises the page has room for, and one more: none is seen to come.
    @ObservationIgnored var room = 0 {
        didSet { if room > oldValue, phase == .ready || phase == .paused || phase == .playing && isStill(Self.now) { fill() } }
    }
    /// The page of the music, once it is laid out.
    @ObservationIgnored var page = CGSize.zero
    @ObservationIgnored var onEnd: (() -> Void)?
    /// Told how far an exercise is that is pushed: which key of how many, at which tempo.
    @ObservationIgnored var onClimb: ((Practice.Left) -> Void)?
    @ObservationIgnored private var isLast = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course, for sequences: [Together.Sequence] = []) {
        self.sequences = sequences
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    static var now: Double { AVAudioTime.seconds(forHostTime: mach_absolute_time()) }

    /// The player says first how an exercise went: each stops at its end, and the next one is counted off once both verdicts were seen.
    private var asksOwn: Bool { settings.asksVerdict(course.subject) }
    private func stops(_ passage: Passage) -> Bool { asksOwn && !passage.isPractice && passage.tapping?.isHeard != true }
    /// The exercise whose verdicts are given.
    private(set) var asked: Passage?

    /// Begins a session with the first exercises ahead.
    func start(_ settings: Settings, waiting: Bool, part: Part? = nil) {
        guard phase == .stopped else { return }
        log.notice("\(self.course.subject.rawValue) starts\(waiting ? ", waits for the pedal" : "")\(part.map { ": \($0.id)" } ?? "")")
        self.settings = settings
        Library.shared.reach = settings.handReach
        self.part = part
        Expression.usual = settings.levels.map(Double.init)
        if course.subject != .keys {
            // What is set for reading alone does not hold here; Pieces have options of their own.
            self.settings.options = course.subject == .passages ? settings.playing.options : course.subject == .spare ? settings.spare.options : Options()
            if course.subject == .transposing { (self.settings.options.transposes, self.settings.options.dynamics) = (true, .no) }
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
            log.error("no exercises: \(error, privacy: .public); \(settings.autoKeys ? "automatic" : "grade \(settings.grade)", privacy: .public), \(self.shelf?.library.extracts.count ?? 0) extracts, the book \(settings.reading.hasBook ? "on" : "off", privacy: .public)")
            return
        } }
        // SwiftUI may hand the reader of the session before to a new one.
        rows = []
        passages = []
        (playing, from, current, top, isLast, asked) = (0, 0, 0, 0, false, nil)
        settled = (0, 0, 0)
        accuracy = nil
        tallies = [:]
        home = Area(subject: course.subject, part: part?.id ?? course.focus ?? "").home
        statistics.begin(home)
        course.begin(SkillMap.shared.gaps(course.subject))
        shelf?.favour(course.gaps)
        (isFree, again, seconds) = (part?.isFree == true || course.subject == .keys && !course.isPlacing && (settings.readsFree || course.readsFree) || course.subject == .technique && !settings.autoTechnique && settings.technique.isFree, [], [])
        if isFree, part == nil { (self.settings.options.rhythmOnly, self.settings.options.accompanied, self.settings.options.transposes, self.settings.options.hidesPlayed, self.settings.options.sings, self.settings.options.look) = (false, false, false, false, false, 0) }
        (answered, shown, series.left, hidden) = (0, [], 0, 0)
        (drills, played, parts, report, figures) = ([], [:], [:], nil, nil)
        (runs, turns, questions, isWaiting) = ([], [:], [:], false)
        (practices, opening, seeds) = ([:], nil, [:])
        if let part, part.pushes, !part.isFree {
            guard let climb = Speeds.shared.climb(part.speed, [0], start: part.tempo, settings.push) else { return log.notice("\(part.speed, privacy: .public) does not begin: it had its turn today") }
            runs = [Run(climb: climb, way: climb, id: part.speed)]
        }
        exercises = pushesTechnique ? settings.technique.exercises.reversed() : []
        (skills, things, heard, beaten, sounding, struck) = ([], [], nil, [:], [], [:])
        (chords, voiced, facts) = ([], [:], [:])
        (pages, following, toPlay, went, shelves, choosing, moves, move) = ([:], [], [], ([], .init(), []), [:], nil, [:], nil)
        while passages.count < ahead, more() {}
        guard !passages.isEmpty else { return log.notice("\(self.course.subject.rawValue, privacy: .public) does not begin: no exercise") }
        tellClimb()
        if waiting { phase = .ready } else { run() }
    }

    /// Begins, or goes on at the next note not played.
    func resume() {
        guard phase == .ready || phase == .paused else { return }
        log.notice("goes on")
        run()
    }

    /// What is asked for in the exercise at hand.
    var guide: Guide? {
        // It changes with the row.
        _ = current
        guard phase != .stopped, passages.indices.contains(playing) else { return nil }
        let passage = passages[playing]
        var facts = facts[playing] ?? .init()
        (facts.isCheckUp, facts.isPractice) = (isAutomatic && course.isPlacing, passage.isPractice)
        (facts.waits, facts.pushes, facts.isPiece) = (isFree || passage.isFree, isAutomatic || !runs.isEmpty, part != nil || pieced[playing] != nil)
        (facts.hasKeys, facts.loudness, facts.key) = (passage.tapping?.split == nil, passage.shade?.name, passage.target?.name)
        (facts.isSwung, facts.isEither) = (!isFree && passage.piece.swings.contains { $0.unit > 0 }, !isFree && passage.isEither)
        return Guide.of(course.subject, passage.item ?? "", settings, facts)
    }

    /// The exercise at hand whose speed is pushed, for the trial of a wall: not one hand alone, another touch, or music that is another one each time.
    var stands: (id: String, key: Int, tempo: Int)? {
        _ = current
        guard phase != .stopped, settings.wall.isOn, !course.isPlacing else { return nil }
        if let chords = voiced[playing], settings.autoHarmony, chords.variation == nil, chords.exercise.progression.chords.count > 1 { return (Course.id(harmony: Harmony.group(chords.item)), 0, passages[playing].tempo) }
        guard let stood = turns[playing], runs.indices.contains(stood.run) else { return nil }
        if course.subject == .rhythm { return settings.autoRhythm ? (runs[stood.run].id, 0, stood.tempo) : nil }
        guard let own = runs[stood.run].climbing, own.variation == nil || own.variation == "part" else { return nil }
        return (own.group, course.subject == .technique && Drill(own.group)?.isDrawn == true ? Drill.marked : stood.key, stood.tempo)
    }

    func pause(judging: Bool = true) {
        guard phase == .playing else { return }
        advance(to: Self.now)
        guard phase == .playing else { return }
        if judging, stops(passages[playing]), !isFree, Self.now > passages[playing].end { return halt(goesOn: false) }
        // One that is over is judged at once: during the pause the next one stands there, and its tempo.
        if judging, phase == .playing, !isFree, passages[answered].next == nil, Self.now > passages[answered].end, answered < playing ? !passages[answered + 1].hasTempo : isWaiting {
            log.notice("judged now, as it was over before the pause: \(self.passages[self.answered].id, privacy: .public)")
            passages[answered].leave()
            answer()
            fill()
        }
        record()
        guard phase == .playing else { return }
        phase = .paused
        end()
        near.forEach { $0.letGo(at: Self.now) }
        if isFree { return }
        near.forEach { $0.leave() }
        // What the app plays goes on from there as well.
        sounding = sounding.filter { $0 < playing }
        // The last note of an exercise may still be due when the next one has begun. After the very last one its last beat comes again.
        // One that is to be heard first is heard from its beginning.
        func isHeard(_ number: Int) -> Bool { passages[number].tapping?.isHeard == true && Self.now < passages[number].end }
        let left = near.indices.first(where: { passages[$0].next != nil || isHeard($0) }) ?? playing, beats = passages[left].beats
        // One in free tempo goes on where it stood.
        if passages[left].isFree {
            (playing, from) = (left, 0)
            log.notice("paused in \(self.passages[left].id, privacy: .public)")
            return
        }
        let next = passages[left].next ?? (isHeard(left) ? 0 : passages[left].piece.ticks - 1)
        playing = left
        from = max(0, beats[beats.number(at: Double(next))].tick)
        (current, hidden) = (row(at: from), 0)
        top = current
        passages[..<playing].suffix(2).forEach { $0.open(to: $0.piece.ticks) }
        passages[playing].open(to: next)
        log.notice("paused; next \(self.passages[left].id, privacy: .public) at \(next), from \(self.from)")
    }

    /// What an exercise is in the path of its training.
    private func item(of number: Int) -> String? {
        beaten[number]?.exercise.item ?? voiced[number]?.item ?? led[number]?.item ?? played[number]?.item ?? passages[number].item ?? passages[number].grade.map { "\($0):\(passages[number].piece.key.rawValue)" }
    }

    /// "I can't play this", in a check-up: it is broken off, and the next one is counted off.
    func pass() {
        guard course.isPlacing, phase != .stopped, passages.indices.contains(playing) else { return }
        // Just after the end it means the one before, if that was left alone.
        let number = phase == .playing && answered < playing && !passages[answered].isPlayed ? answered : playing, own = item(of: number), waits = phase != .playing
        passages[number].isWithheld = false
        if phase == .playing { pause(judging: false) }
        while answered < number { answer() }
        // What was to be heard or read first goes with what was to be played then.
        var next = number + 1
        while passages[next - 1].isBefore, next < passages.count { next += 1 }
        if passages[next - 1].tapping?.isHeard == true { (heard, following, toPlay) = (nil, [], []) }
        var stays: [Int] = []
        if let own {
            let question = questions[number] ?? .init(item: own)
            stays = (next..<passages.count).filter { number in questions[number].map { !course.takes(question, $0) } ?? false }
            (course.answers, course.waiting) = (question, stays.filter { !passages[$0].isBefore }.compactMap { questions[$0] })
            course.pass(own, level: passages[number].level ?? Course.key(own).flatMap { Course.bookLevels[$0.grade] })
            // Nothing more is asked: what stands there is not either.
            if course.isDecided { stays = [] }
            course.answers = nil
        }
        // What is of the same kind, or no easier, goes too; the others move up.
        if let last = passages.indices.last, !stays.contains(last) { (heard, following, toPlay) = (nil, [], []) }
        let left = stays.map { passages[$0] }
        func move<Value>(_ all: inout [Int: Value]) {
            let old = all
            all = all.filter { $0.key < next }
            for (index, number) in stays.enumerated() { all[next + index] = old[number] }
        }
        move(&beaten); move(&voiced); move(&led); move(&pages); move(&played); move(&facts); move(&questions); move(&practices)
        rows.removeAll { row in passages[next...].contains { $0 === row.passage } }
        log.notice("off the page: \(self.passages[next...].filter { passage in !left.contains { $0 === passage } }.map(\.id), privacy: .public); it stays: \(left.map(\.id), privacy: .public)")
        passages.removeSubrange(next...)
        left.forEach(write)
        (answered, isWaiting, isLast) = (next, false, false)
        ask()
        course.closeCheckUp()
        record()
        while passages.count < next + ahead, more() {}
        if passages.count == next {
            log.notice("\(self.course.subject.rawValue) stops after \(self.answered) exercises: the check-up is over")
            phase = .stopped
            end()
            onEnd?()
            return
        }
        (playing, from) = (next, 0)
        sounding = sounding.filter { $0 < next }
        phase = .ready
        (current, top) = (row(at: 0), row(at: 0))
        if !waits { run() }
    }

    func stop() {
        guard phase != .stopped else { return }
        record()
        // Left before the player's verdict: the exercise counts all the same.
        while answered < playing + (asked == nil ? 0 : 1), answered < passages.count { answer() }
        asked = nil
        // A practice round that was played to its end was the first look.
        if answered < passages.count, passages[answered].isPractice, passages[answered].isThrough { answer() }
        // Of a piece also the bars that were reached count.
        if part != nil, answered < passages.count { answer() }
        log.notice("\(self.course.subject.rawValue) stops after \(self.answered) exercises")
        course.waiting = []
        if isAutomatic { course.closeCheckUp() }
        phase = .stopped
        end()
    }

    /// Plays an exercise again: as it was played, or as it is written. Once more ends it.
    func hear(_ passage: Passage, asWritten: Bool) {
        guard phase != .playing else { return }
        let again = hearing.map { $0.passage === passage && $0.asWritten == asWritten } ?? false
        silence()
        if again { return }
        let notes = asWritten ? passage.written : passage.recording
        log.notice("to hear again: \(notes.count) notes of \(passage.id, privacy: .public), \(asWritten ? "as written" : "as played", privacy: .public)")
        do {
            try player.perform(notes)
            hearing = (passage, asWritten)
            ending = Task {
                try? await Task.sleep(for: .seconds((notes.map(\.off).max() ?? 0) + 0.5))
                if !Task.isCancelled { hearing = nil }
            }
        } catch { log.error("sound failed: \(error, privacy: .public)") }
    }

    func silence() {
        guard hearing != nil else { return }
        ending?.cancel()
        hearing = nil
        player.stop()
    }

    private func end() {
        task?.cancel()
        count = nil
        held = [:]
        silence()
        if [.rhythm, .harmony, .leads, .transposing].contains(course.subject) || !sounding.isEmpty { player.stop() }
        player.stopClicks()
    }

    /// The right pedal, for what is judged of it and to hear it again.
    func pedal(_ down: Bool, _ time: Double) {
        isPedalDown = down
        if phase == .playing { near.forEach { $0.keep(pedal: down, at: time) } }
    }

    func key(_ key: Int, _ down: Bool, _ time: Double) {
        guard phase == .playing else {
            if down { log.notice("no effect \(key): \(self.course.subject.rawValue, privacy: .public) is \("\(self.phase)", privacy: .public)") }
            return
        }
        touched = time
        // For the recording it belongs to the exercise that has begun, or is about to.
        if down { (near.last { $0.isScheduled && time > $0.start - 0.25 } ?? passages[playing]).keep(key, true, statistics.notes.velocities([key])[0], at: time) } else { near.forEach { $0.keep(key, false, 0, at: time) } }
        if isFree {
            if down {
                passages[playing].follow(passages[playing].own(key, at: time), at: time, velocity: statistics.notes.velocities([key])[0])
                advance(to: time)
            }
            return
        }
        if down { stand(time, isStruck: true) }
        advance(to: time)
        if passages[playing].isFree {
            let own = passages[playing], before = playing > 0 && !passages[playing - 1].isFree ? passages[playing - 1] : nil
            guard down else { return release(key, time) }
            // A last note of the exercise before may still come late.
            if let before, let late = before.match(before.own(key, at: time), at: time) {
                before.press(late.due, late: late.late, velocity: statistics.notes.velocities([key])[0])
                held[key] = (before, late.due)
            } else {
                own.follow(own.own(key, at: time), at: time, velocity: statistics.notes.velocities([key])[0])
                close(own, time)
            }
            return
        }
        // Two keys struck by one hand at once are one stroke, where any key counts.
        if down, passages[playing].tapping?.split != nil {
            let tone = passages[playing].own(key, at: time)
            if let last = struck[tone], time - last < 0.03 { return log.notice("no mistake \(key): one stroke with the key \(Int((time - last) * 1000)) ms before") }
            struck[tone] = time
        }
        guard down else { return release(key, time) }
        let matches = near.compactMap { passage in passage.match(passage.own(key, at: time), at: time).map { (passage: passage, due: $0.due, late: $0.late) } }
        if let best = matches.min(by: { abs($0.late) < abs($1.late) }) {
            best.passage.press(best.due, late: best.late, velocity: statistics.notes.velocities([key])[0])
            held[key] = (best.passage, best.due)
        } else if stops(passages[playing]), time > passages[playing].end {
            log.notice("no effect \(key): the exercise is over")
        } else if time > begin - passages[playing].reach {
            // For the exercise whose open note is the nearest: a first note may come before the last bar is over.
            let own = near.filter { $0 === passages[playing] || $0.isScheduled && !$0.isFree && time > $0.start - $0.reach }.min { $0.distance(at: time) < $1.distance(at: time) } ?? passages[playing]
            own.pressWrong(own.own(key, at: time), at: time)
            held[key] = (own, nil)
        } else { log.notice("no effect \(key): \(Int((self.begin - time) * 1000)) ms before the music begins") }
    }

    private func release(_ key: Int, _ time: Double) {
        guard let hold = held.removeValue(forKey: key) else { return }
        if let due = hold.due { hold.passage.release(due, at: time, pedal: isPedalDown) } else { hold.passage.lift(key, at: time) }
    }

    /// The last note of a practice round in free tempo tells when what comes after it begins.
    private func close(_ passage: Passage, _ time: Double) {
        guard passage.waiting == nil, passage.end == .infinity else { return }
        passage.close(at: time)
        guard playing + 1 < passages.count else { return }
        click = (playing + 1, -gap(before: passages[playing + 1], after: passage))
        for number in passages.indices.dropFirst(playing + 1) { schedule(passages[number], at: beginning(of: passages[number], after: passages[number - 1])) }
    }

    /// Where the beat stands now in a row, from its left end; in the countdown and in a break, where the music goes on.
    func position(in row: Row) -> Double? {
        guard phase != .stopped, asked == nil else { return nil }
        if isFree || row.passage.isFree {
            // It would stand still at a wrong key.
            if row.passage.isWithheld { return nil }
            guard row.passage === passages[playing], let tick = row.passage.waiting, tick >= row.line.start, tick < row.line.end else { return nil }
            return row.line.cursor(Double(tick), .notes, beat: tick, bars: [], edges: row.edges)
        }
        // What comes after one in free tempo has no time yet.
        guard phase != .playing || row.passage.isScheduled else { return nil }
        let first = row.passage === passages[playing] ? Double(from) : 0
        let tick = phase != .playing ? first : max(first, row.passage.written((Self.now - row.passage.start) / row.passage.tick))
        guard tick >= Double(row.line.start), tick < Double(row.line.end) else { return nil }
        let beats = row.passage.beats
        return row.line.cursor(tick, settings.cursor, beat: beats[beats.number(at: tick)].tick, bars: row.passage.bars, edges: row.edges)
    }

    /// What comes after a row: the music goes on in the next one, or another exercise follows after so many beats, as soon as these are known.
    enum Ending: Equatable { case goesOn, counted(Int?) }
    func ending(of row: Row) -> Ending? {
        if Int(row.line.end) < row.passage.piece.ticks { return .goesOn }
        guard !isFree, let number = passages.firstIndex(where: { $0 === row.passage }) else { return nil }
        guard number + 1 < passages.count else { return isWaiting ? .counted(nil) : nil }
        // A round in free tempo begins with its first key.
        if passages[number + 1].isFree { return nil }
        // How long it is counted off is known with its tempo.
        if !passages[number + 1].hasTempo, number > playing { return .counted(nil) }
        return passages[number + 1].goesOn ? .goesOn : .counted(gap(before: passages[number + 1], after: row.passage))
    }

    /// The tick of an exercise that is played now; nothing before it and after it.
    func tick(of passage: Passage) -> Double? {
        guard phase == .playing else { return nil }
        if isFree || passage.isFree { return passage === passages[playing] && !passage.isWithheld ? passage.waiting.map(Double.init) : nil }
        guard passage.isScheduled else { return nil }
        let tick = passage.written((Self.now - passage.start) / passage.tick)
        return tick >= 0 && tick < Double(passage.piece.ticks) ? tick : nil
    }

    /// How many of the beats before the next exercise have begun.
    func counted(after row: Row) -> Int {
        guard phase == .playing, let next = passages.firstIndex(where: { $0 === row.passage }).map({ $0 + 1 }), next < passages.count, next <= playing + 1 else { return 0 }
        let passage = passages[next]
        guard passage.isScheduled, !passage.isFree else { return 0 }
        let all = gap(before: passage, after: row.passage)
        return min(all, max(0, passage.beats.number(at: (Self.now - passage.start) / passage.tick + Double(passage.beats[0].tick)) + 1 + all))
    }

    /// When the music begins or goes on.
    private var begin: Double { passages[playing].start + passages[playing].sounds(from) * passages[playing].tick }

    private func row(at tick: Int) -> Int {
        rows.last { $0.passage === passages[playing] && Int($0.line.start) <= tick }!.id
    }

    private var near: ArraySlice<Passage> { passages[max(0, playing - 1)...min(playing + 1, passages.count - 1)] }

    /// What stands on the page and is still to be answered in a check-up.
    private func ask() {
        course.waiting = !isAutomatic || !course.isPlacing ? [] : (min(answered, passages.count)..<passages.count).filter { !passages[$0].isBefore }.compactMap { questions[$0] }
    }

    /// Puts the next exercise on the page; what is played decides on the first that is not there yet. None where it is over, and none for now where only
    /// the answers to what stands there tell whether another one comes, or which.
    private func more() -> Bool {
        if heard != nil || !following.isEmpty || !toPlay.isEmpty { return append() }
        guard !isLast, !isWaiting else { return false }
        // The first that is not put away when all on the page is clean; else another one begins.
        going = runs.indices.first { !runs[$0].way.isOver } ?? (part?.repeats == true ? runs.indices.last : nil)
        let own = going.map { runs[$0] }
        (pace, pushed, climbing, beating, altered) = (own.map { ($0.way, $0.id) }, own?.pushed, own?.climbing, own?.beating ?? "", own?.altered)
        ask()
        let isPlacing = isAutomatic && course.isPlacing, open = runs.filter { !$0.climb.isOver }
        course.leaving = Dictionary(open.map { run in (run.id, run.climbing.map { course.part(of: $0.item($0.keys[0])) } ?? "") }) { $1 }
        defer { course.leaving = [:] }
        // Asked only between two that are pushed: each takes as long as it takes.
        let asks = !isPlacing || course.asksMore, hasTime = asks && (own != nil || passages.isEmpty || isOver?(self.open) != true)
        if hasTime, append() { return true }
        if answered < passages.count, isPlacing || !open.isEmpty { isWaiting = true } else { isLast = true }
        log.notice("no exercise after the \(self.passages.count) on the page: \(!asks ? "the check-up asks no more for now" : !hasTime ? "the time is over" : "nothing was found", privacy: .public); \(self.isWaiting ? "an answer decides" : "the last one stands there", privacy: .public)")
        return false
    }

    /// To engrave an exercise takes a moment in which nothing moves: not while the page scrolls.
    private func isStill(_ time: Double) -> Bool { time > moved + settings.scroll + 0.1 }

    /// Engraves what is missing of the exercises that are to stand ready.
    private func fill() {
        while passages.count < playing + ahead, more() {}
    }

    private func append() -> Bool {
        let began = Self.now
        let passage: Passage
        course.pending = Set(passages[min(answered, passages.count)...].compactMap(\.item))
        if course.subject == .rhythm {
            guard let next = rhythm() else { return false }
            passage = next
        } else if course.subject == .harmony {
            guard let next = progression() else { return false }
            passage = next
        } else if course.subject == .leads {
            guard let next = lead() else { return false }
            passage = next
        } else if course.subject == .spare {
            guard let next = nextPage() else { return false }
            passage = next
        } else if course.subject == .technique {
            guard let next = exercise() else { return false }
            passage = next
        } else if course.subject == .passages {
            guard let next = part.map(whole) ?? excerpt() else { return false }
            passage = next
        } else if course.subject == .transposing {
            guard let next = transposed() else { return false }
            passage = next
        } else if let next = second() {
            passage = next
        } else if settings.autoKeys {
            passage = choose()
        } else {
            guard let next = pick() else { return false }
            passage = next
        }
        passage.comesLate = phase == .playing && passages.last.map { Self.now > $0.end } == true
        passage.cameIn = phase == .playing && (passages.count <= playing + 1 || passages.last?.comesIn == true) ? ProcessInfo.processInfo.systemUptime : nil
        if let part = parts[passages.count] { passage.bars = part.bars }
        if isAutomatic, course.isPlacing, var own = course.asks {
            if course.subject == .keys { own = .init(item: passage.item ?? own.item, level: course.placedLevel) }
            questions[passages.count] = own
        }
        let id = unread(passage), late = passage.comesLate, stands = passages.count - playing, seconds = passages.isEmpty ? 0 : open
        if passage.told != nil, let pace {
            if let going, runs[going].id == pace.id { (runs[going].climb.per, runs[going].pushed) = (pace.climb.per, pushed) } else {
                runs.append(Run(climb: pace.climb, way: pace.climb, id: pace.id, pushed: pushed, climbing: climbing, beating: beating, altered: altered,
                                isDoubtful: pace.climb.opens == true && climbing.map { course.subject == .technique && course.speed($0.group) < Double(pace.climb.tempo) } == true))
                going = runs.count - 1
            }
        }
        if let id {
            // Both stand there at once: what is graded after it is the same.
            let first = passage.practice(isFree: settings[practice: course.subject] == .free, keepsSecret: course.isPlacing), number = passages.count
            (first.comesLate, passage.comesLate, first.cameIn) = (passage.comesLate, false, passage.cameIn)
            practices[number] = id
            write(first)
            if phase == .playing, number > 0 { schedule(first, at: beginning(of: first, after: passages[number - 1])) }
            func same<Value>(_ all: inout [Int: Value]) { all[number + 1] = all[number] }
            same(&beaten); same(&voiced); same(&played); same(&facts); same(&parts); same(&questions)
        }
        if passage.told != nil, let pace { turns[passages.count] = (going!, pace.climb.key, pace.climb.tempo) }
        write(passage)
        settle()
        if phase == .playing, passages.count > 1 {
            schedule(passage, at: beginning(of: passage, after: passages[passages.count - 2]))
            // The one before waited for the notes and is over already: this one is counted off.
            if passages.count == playing + 2, passages[playing].isFree, passage.isScheduled { click = (playing + 1, -gap(before: passage, after: passages[playing])) }
        }
        log.notice("line \(self.rows.count) ready in \((Self.now - began) * 1000) ms, \(late ? "late: the one before was over" : "in time", privacy: .public); \(stands) exercises stood there, \(Int(seconds)) s to play")
        return true
    }

    /// An exercise that was never seen, as the course names it: a practice round comes before the first one that is graded.
    private func unread(_ passage: Passage) -> String? {
        guard isAutomatic, passage.tapping?.isHeard != true else { return nil }
        let number = passages.count, id: String? = switch course.subject {
        case .rhythm: beaten[number].flatMap { $0.variation == nil ? $0.exercise.item : nil }
        case .harmony: voiced[number].flatMap { $0.variation == nil ? Harmony.group($0.item) : nil }
        case .technique where course.isPlacing: played[number].flatMap { Drill.split($0.item)?.group }
        case .technique, .passages: climbing.flatMap { course.isNew($0) ? $0.id : nil }
        default: nil
        }
        guard let id, course.wantsPractice(id), !practices.contains(where: { $0.key >= answered && $0.value == id }) else { return nil }
        // Not between two that are graded.
        if passage.told != nil, let going, let pace, runs[going].id == pace.id, turns.contains(where: { $0.value.run == going && !passages[$0.key].isBefore }) { return nil }
        return id
    }

    private func write(_ passage: Passage) {
        passage.goesOn = passages.last.map { isOnePiece(passage, after: $0) } ?? false
        if passage.goesOn, let last = rows.last {
            let line = last.line.goingOn
            rows[rows.count - 1] = Row(id: last.id, passage: last.passage, line: line, drawing: Drawing(line, of: last.passage.piece, secret: last.passage.secret), edges: line.edges)
        }
        passage.isWithheld = stops(passage)
        passages.append(passage)
        for line in passage.piece.lines {
            rows.append(Row(id: rows.count, passage: passage, line: line, drawing: Drawing(line, of: passage.piece, secret: passage.secret), edges: line.edges))
        }
    }

    /// Gives what stands on the page its tempo as soon as nothing that is played before it can change it. The notes stay in any case: a key that has its turn
    /// later than was thought goes on after them.
    private func settle() {
        let push = settings.push, last = playing
        for index in runs.indices {
            // What stands after a new key that may not go is known when that one is over.
            var way = runs[index].climb, ways = [way], hangs = false
            for number in min(answered, passages.count)..<passages.count {
                guard let own = turns[number], own.run == index else { continue }
                let passage = passages[number], next = way.standing(own.key, push)
                // The one that is played, or counted off, stays as it is.
                if phase == .ready || phase == .stopped || number > last || !passage.hasTempo {
                    let isKnown = !hangs && Set(ways.map { $0.standing(own.key, push).tempo }).count == 1 && ways.count <= 64, isNow = number == last && !passage.hasTempo
                    turns[number]!.tempo = next.tempo
                    passage.tell(next.tempo, next.isNext ? pushing(next.climb) : "once more", isKnown)
                    if isNow {
                        schedule(passage, at: beginning(of: passage, after: passages[number - 1]))
                        counted = gap(before: passage, after: passages[number - 1])
                        tellGap()
                    } else { passage.waits = !isKnown }
                }
                if passage.tapping?.isHeard == true { continue }
                func count(_ climb: inout Climb, _ turn: Climb.Turn, at tempo: Int) { _ = climb.count(turn, of: own.key, at: tempo, push) }
                hangs = hangs || way.unsure == own.key
                count(&way, runs[index].likely(own.key, way), at: turns[number]!.tempo)
                if ways.count <= 64 {
                    ways = ways.flatMap { climb in [Climb.Turn.clean, .mistake].map { turn in var own = climb; count(&own, turn, at: climb.standing(turns[number]!.key, push).tempo); return own } }
                }
            }
            runs[index].way = way
        }
        guard phase == .playing, !runs.isEmpty else { return }
        // With another tempo what comes after it begins at another time.
        for number in passages.indices.dropFirst(playing + 1) where passages[number].start > 0 {
            let start = beginning(of: passages[number], after: passages[number - 1])
            if start != passages[number].start || passages[number].tick != passages[number].pace { schedule(passages[number], at: start) }
        }
    }

    /// A new key was played: where another row stands than the one that comes now, that one takes its place while the beats before it are counted, with time to read it.
    private func relay() {
        let next = answered
        guard phase == .playing, next > 0, next >= playing, next < passages.count, let own = turns[next], case let climb = runs[own.run].climb, climb.opens == true, !climb.isOver, climb.key != own.key, Self.now < passages[next].start else { return }
        let old = (passages, rows, runs, turns, played, facts, parts, practices)
        func cut<Value>(_ all: inout [Int: Value]) { all = all.filter { $0.key < next } }
        cut(&turns); cut(&played); cut(&facts); cut(&parts); cut(&practices)
        rows.removeAll { row in passages[next...].contains { $0 === row.passage } }
        passages.removeSubrange(next...)
        runs.removeSubrange((own.run + 1)...)
        (isWaiting, isLast) = (false, false)
        // As it will go from here on.
        settle()
        guard more() else {
            (passages, rows, runs, turns, played, facts, parts, practices) = old
            return log.error("no row in place of \(next)")
        }
        let passage = passages[next], last = passages[next - 1]
        passage.breath = Self.now - last.end + Self.reading
        schedule(passage, at: beginning(of: passage, after: last))
        if playing == next {
            (from, counted) = (0, gap(before: passage, after: last))
            isBetween = counted > 0
            tellGap()
        }
        while passages.count < next + ahead, more() {}
        log.notice("row \(next) is \(passage.id, privacy: .public) now, in place of \(old.0[next].id, privacy: .public): \(passage.start - Self.now) s to read it")
    }

    private var pushesTechnique: Bool { course.subject == .technique && !settings.autoTechnique && settings.technique.pushes && !settings.technique.isFree }

    /// Whether what is played decides what comes.
    private var isAutomatic: Bool { course.subject == .rhythm ? settings.autoRhythm : course.subject == .harmony ? settings.autoHarmony : course.subject == .leads ? settings.autoLeads : course.subject == .spare ? settings.autoSpare : course.subject == .transposing ? settings.autoTransposing : course.subject == .technique ? settings.autoTechnique : course.subject == .passages ? part == nil : settings.autoKeys }

    /// The next exercise of Technique. One that cannot be engraved is left out.
    private func exercise() -> Passage? {
        for _ in 0..<5 {
            let drill: Drill, key: MusicKey, item: String, tempo: Int
            var variation: String?, speed = 0.0
            if settings.autoTechnique {
                if course.isPlacing {
                    item = course.next()
                    let (group, own) = Drill.split(item)!
                    (speed, key) = (course.asks?.speed ?? course.placingSpeed(group), own)
                    drill = Drill(group, speed: speed, hand: nil, variation: nil)
                } else {
                    if pace?.climb.isOver != false {
                        (pace, pushed, climbing) = (nil, nil, nil)
                        switch course.nextTurn(settings.push) {
                        case .climb(let own, var climb):
                            // One shape of it on a day, that of the tempo that is expected.
                            var drill = course.drill(own, climb)
                            if own.variation == "part" { drill.hands = Speeds.shared.spot(own.group)?.hand ?? 2 }
                            climb.per = Double(drill.figure)
                            (pushed, climbing, pace) = (Technique.Exercise(drill: drill, keys: own.keys.map(MusicKey.init)), own, (climb, own.id))
                        case .loudness: variation = "loudness"
                        case .piece(let group):
                            if let next = piece(with: group) { return next }
                            continue
                        case nil: return nil
                        }
                    }
                    if let climb = pace?.climb {
                        (drill, key, speed) = (pushed!.drill, MusicKey(rawValue: climb.key), Double(climb.tempo))
                        variation = climbing!.variation
                    } else {
                        let (group, own) = course.simple()
                        (speed, key) = (max(60, min(240, 0.6 * course.speed(group))), MusicKey(rawValue: own))
                        drill = Drill(group, speed: speed, hand: nil, variation: nil)
                    }
                    item = "\(drill.group):\(key.rawValue)"
                }
                tempo = max(1, Int((speed / Double(drill.figure)).rounded()))
            } else {
                if pushesTechnique {
                    // One that is pushed comes until it is put away for the day.
                    while pace?.climb.isOver != false {
                        guard let next = exercises.popLast() else { return nil }
                        guard let climb = next.climb(settings.technique.tempo, settings.push) else {
                            log.notice("\(next.id, privacy: .public) is left out: it had its turn today")
                            continue
                        }
                        log.notice("climb \(next.id, privacy: .public) \(climb.account, privacy: .public)")
                        (pace, pushed) = ((climb, next.id), next)
                        if settings.technique.changes { pushed!.drill.shade = nil }
                    }
                    (drill, key, tempo) = (pushed!.drill, MusicKey(rawValue: pace!.climb.key), pace!.climb.tempo)
                } else {
                    if drills.isEmpty { drills = settings.technique.list.reversed() }
                    guard let next = drills.popLast() else { return nil }
                    if settings.technique.inPieces {
                        // One for each pattern, not for each key: a piece has its own.
                        while drills.last?.drill.group == next.drill.group { drills.removeLast() }
                        if let own = piece(with: next.drill.group) { return own }
                        continue
                    }
                    (drill, key, tempo) = (next.drill, next.key, settings.technique.tempo)
                }
                item = "\(drill.group):\(key.rawValue)"
            }
            do {
                guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
                // Other leaps each time, so that nobody knows them by heart.
                var drill = drill
                if drill.form == .reach {
                    // In its first tries a key keeps them.
                    let isNew = pace.map { $0.climb.attempt != nil } ?? false
                    drill.seed = isNew ? seeds[item] ?? Int.random(in: 0..<1_000_000) : Int.random(in: 0..<1_000_000)
                    if isNew { seeds[item] = drill.seed }
                }
                // Four notes have another order in each new key, and keep it there for the day.
                if drill.form == .orders, settings.autoTechnique, pace != nil {
                    let number = seeds[item] ?? Int.random(in: 0..<48)
                    seeds[item] = number
                    (drill.order, drill.four) = (number % 24, number < 24 || drill.source.isChord ? [1, 2, 3, 4] : [1, 2, 3, 5])
                }
                drill = drill.fitted(in: key)
                if variation == "part" { drill.cut = drill.around(Speeds.shared.spot(drill.group, key.rawValue)?.place ?? 0, in: key) }
                if settings.autoTechnique ? variation == "loudness" : settings.technique.changes && (pushed?.drill.shade == nil || pace == nil) {
                    let plain = try drill.piece(in: key, engraver), hands = drill.hands == 2 ? 2 : 1
                    if let shade = Shades.shared.next({ $0.fits(plain.ticks, notesPerBeat: Double(drill.figure), hands: hands, chords: plain.hasChords) }) { drill.shade = shade }
                    // While its speed is pushed it keeps the same one.
                    pushed?.drill.shade = drill.shade
                }
                let page = settings.autoTechnique ? variation == "symbol" ? .symbol : .notes : settings.technique.page
                let piece = try drill.piece(in: key, engraver, fingers: page == .notes ? settings.technique.fingers : .none)
                let next = settings.technique.order == .random ? "the next key" : "the next key by \(settings.technique.order.rawValue.lowercased())"
                let title = page == .notes ? drill.title(in: key) : page == .symbol ? drill.symbol(in: key) : "\(drill.name): \(next)"
                let figure = settings.autoTechnique ? Double(drill.figure) : 1, details = drill.details, remark = course.isPlacing ? course.remark(item) : nil, free = isFree
                func heading(_ tempo: Int, _ more: String?, _ isKnown: Bool) -> String {
                    "\(title)\n" + (details + [climbing.flatMap { course.advice($0.group) } ?? "", free ? "in free tempo" : Passage.blank("\(tempo) quarter notes a minute", unless: isKnown), remark ?? more ?? ""].filter { !$0.isEmpty }).joined(separator: " · ")
                }
                played[passages.count] = (drill, item, variation)
                var settings = settings
                // The pedal is what it is about.
                if drill.form.isPedalled { settings.options.pedal = .counted }
                if drill.loudness.isVoice { settings.strict.hands = max(settings.strict.hands, Strict.lead) }
                let isStepwise = drill.form == .reach && (settings.technique.oneByOne || variation == "next")
                let passage = Passage(piece, settings, tempo: tempo, hand: drill.hands < 2 ? drill.hands : nil, caption: heading(tempo, pushing(pace?.climb), true), item: item,
                               extract: (drill.id, course.subject.title, drill.source.level), strict: settings.strict, accent: drill.accent, shade: drill.shade, heart: page == .notes && !isStepwise ? 0 : 1, isStepwise: isStepwise, isByHand: !drill.form.isPedalled, swing: Double(drill.swing) / 100)
                if pace != nil { passage.told = { speed, more, isKnown in let tempo = max(1, Int((Double(speed) / figure).rounded())); return (tempo, heading(tempo, more, isKnown), []) } }
                return passage
            } catch {
                log.error("exercise \(drill.id, privacy: .public) in \(key.name, privacy: .public): \(error, privacy: .public)")
            }
        }
        return nil
    }

    /// An extract of a real piece with the pattern of a group, about as hard as what went well with it before; judged as what is read, not as an exercise.
    private func piece(with group: String) -> Passage? {
        guard let figure = Figures.name(group), let row = Figures.row(group, course.pieceLevel(figure: figure), in: course.fast(group), not: lastPiece), let drill = Drill(group) else { return nil }
        do {
            let library = Library.shared, piece = try library.piece(row.extract, in: row.key), tempo = settings.autoTechnique ? Figures.tempo(course.speed(group), row) : settings.technique.tempo, free = isFree
            var own = settings
            (own.options.rhythmOnly, own.options.hands, own.options.transposes, own.options.sings) = (false, 2, false, false)
            (lastPiece, pieced[passages.count]) = (row.id, group)
            let caption = "\(drill.name.capitalizedFirst) in a real piece\n\(library.title(row.extract)) · \(free ? "in free tempo" : "\(tempo) quarter notes a minute")"
            return Passage(piece, own, tempo: tempo, caption: caption, item: "\(group):\(row.key.rawValue)", extract: (row.id, library.work(row.extract).style, row.level))
        } catch {
            log.error("piece \(row.id, privacy: .public): \(error, privacy: .public)")
            return nil
        }
    }

    // MARK: Rhythm

    /// The next exercise of Rhythm. One that is to be heard first comes twice: the app plays it, then the user.
    private func rhythm() -> Passage? {
        if let next = heard {
            beaten[passages.count] = beaten[passages.count - 1]
            heard = nil
            return next
        }
        for _ in 0..<5 {
            guard let (chosen, variation, listens) = settings.autoRhythm ? chooseRhythm() : pickRhythm() else { return nil }
            do {
                guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
                let own = settings.rhythm, (exercise, piece) = try chosen.engraved(engraver)
                pace?.climb.per = exercise.metre.quarters / exercise.share
                let isEcho = !settings.autoRhythm && own.kind == .echo, remark = settings.autoRhythm ? course.remark(exercise.item) : nil
                var tapping = Passage.Tapping(split: exercise.on == .tap ? own.split : nil, share: own.share)
                (tapping.isAccompanied, tapping.secret) = (exercise.isAccompanied, isEcho ? Set(piece.notes.indices) : [])
                if exercise.swings { tapping.swing = Double(own.swing) / 100 }
                (tapping.bends, tapping.isSparse) = (exercise.bends, exercise.item.hasPrefix("alone:"))
                var judged = settings
                (judged.timing, judged.judgeTiming, judged.judgeRests, judged.judgeWrongKeys) = (own.timing, true, false, true)
                (judged.options.rhythmOnly, judged.options.hands) = (false, 2)
                // As in Technique each stroke is compared with those around it: long and short in turns is not even, though each one alone may pass.
                var strict: Strict?
                if own.judgesEvenness, exercise.piece == nil { strict = settings.strict; strict!.judgesLoudness = false }
                func passage(_ tapping: Passage.Tapping, _ first: String?) -> Passage {
                    let words = [first, isEcho ? nil : exercise.title].compactMap { $0 }.joined(separator: ": ")
                    let hands = exercise.hand.map { ["right hand", "left hand"][$0] }
                    // `tempo`: of the climb, else the exercise's own.
                    func told(_ tempo: Int?, _ more: String?, _ isKnown: Bool) -> (tempo: Int, caption: String, symbols: [(tick: Int, name: String, more: String)]) {
                        let beats = tempo.map(Double.init) ?? Double(exercise.sheet.tempo) / exercise.share
                        let texts = exercise.details.map { text in tempo.map { text.hasSuffix(" a minute") ? Passage.blank(exercise.metre.tempo(Int((exercise.share * Double($0)).rounded())), unless: isKnown) : text } ?? text }
                        let details = [exercise.on == .tap ? "any key" : piece.key.name, hands] + texts + [more ?? remark]
                        let symbols = exercise.words.map { word in (word.tick, word.name + (word.part.map { " to " + Passage.blank("\(exercise.metre.count(Int(($0 * exercise.share * beats).rounded())))", unless: isKnown) } ?? ""), "") }
                        return (max(10, Int((exercise.share * beats).rounded())), words + "\n" + details.compactMap { $0 }.joined(separator: " · "), symbols)
                    }
                    var tapping = tapping
                    let now = told(pace?.climb.tempo, pushing(pace?.climb), true)
                    tapping.symbols = now.symbols
                    let next = Passage(piece, judged, tempo: exercise.sheet.tempo, hand: exercise.hand, caption: now.caption, item: exercise.item,
                                       extract: (exercise.item, course.subject.title, exercise.level), strict: strict, tapping: tapping)
                    if exercise.piece == nil { next.bars = exercise.sheet.begins }
                    if pace != nil { next.told = { told($0, $1, $2) } }
                    return next
                }
                beaten[passages.count] = (exercise, variation, pace != nil)
                guard listens || isEcho else { return passage(tapping, nil) }
                heard = passage(tapping, "Your turn")
                (tapping.isHeard, tapping.isAccompanied) = (true, false)
                return passage(tapping, "Listen")
            } catch {
                log.error("rhythm \(chosen.item, privacy: .public): \(error, privacy: .public)")
            }
        }
        return nil
    }

    // MARK: Progressions

    /// The next progression. One that is to be heard first comes twice, as in Rhythm.
    private func progression() -> Passage? {
        if let next = heard {
            voiced[passages.count] = voiced[passages.count - 1]
            facts[passages.count] = facts[passages.count - 1]
            heard = nil
            return next
        }
        let own = settings.harmony
        for _ in 0..<5 {
            let progression: Progression, voicing: Voicing, key: MusicKey, item: String, tempo: Int, variation: String?, shown: Harmony.Shown, pattern: Harmony.Pattern, listens: Bool, under: Accompaniment?, style: Style?
            if settings.autoHarmony {
                item = course.next()
                guard let next = Harmony.split(item), let home = Harmony.key(item) else { return nil }
                (progression, voicing, key, style) = (next.progression, next.voicing, home, Harmony.style(item))
                // A style has a rhythm already.
                variation = style != nil ? course.isFirm(item) && Int.random(in: 0..<100) < own.varied ? "numerals" : nil : course.isFirm(item) && Int.random(in: 0..<100) < own.varied ? (["numerals", "numerals", "quarters", "charleston", "broken"] + (voicing == .close ? own.fitting.map { _ in "own" } : [])).randomElement() : nil
                under = variation == "own" ? own.fitting.randomElement() : nil
                tempo = Int(course.tempo(harmony: Harmony.group(item), variation).rounded())
                // The notes stand there until it was right once.
                (shown, pattern) = (variation == "numerals" ? .numerals : settings.showsNew && course[item].steps == 0 && !course.isPlacing ? .notes : .symbols, Harmony.Pattern.allCases.first { "\($0)" == variation } ?? .held)
                listens = settings.listens
            } else {
                if chords.isEmpty { chords = own.list.reversed() }
                guard let next = chords.popLast() else { return nil }
                (progression, voicing, style, key) = next
                (item, tempo, variation, shown, pattern, listens) = ("\(progression.id):\(style?.id ?? voicing.rawValue):\(key.rawValue)", own.tempo, nil, own.shown, style == nil ? own.pattern : .held, settings.listens)
                under = voicing == .close && style == nil ? own.fitting.first { $0.id == own.chosenOwn } : nil
            }
            do {
                guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
                let start = Int.random(in: 0..<4)
                guard let exercise = style.map({ HarmonyExercise(progression, $0, in: key, tempo: tempo, rounds: own.rounds, start: start) }) ?? HarmonyExercise(progression, voicing, in: key, tempo: tempo, rounds: own.rounds, pattern: pattern, own: under, start: start) else { throw Music.Unfit("no voicing in \(key.name)") }
                // The rhythm of a style is written out once.
                let piece = try exercise.sheet.engraved(engraver, flows: true).piece, whole = style?.ticks ?? 1920, first = max(exercise.symbols.dropFirst().first?.tick ?? 0, whole * (style?.bars ?? 0))
                var tapping = Passage.Tapping(share: 100)
                (tapping.secret, tapping.isAnywhere, tapping.shown) = (shown == .notes ? [] : Set(piece.notes.indices), shown != .notes && !settings.exact, first)
                tapping.symbols = exercise.symbols.map {
                    let numeral = own.numbers && !$0.numeral.isEmpty ? Numeral($0.numeral).number(isMinor: key.isMinor) : $0.numeral
                    return shown == .numerals ? ($0.tick, numeral, $0.form) : ($0.tick, $0.name, [numeral, $0.form].filter { !$0.isEmpty }.joined(separator: " · "))
                }
                tapping.tensions = exercise.tensions
                if settings.playsBass, voicing.needsBass, style == nil { (tapping.bass, tapping.plays) = (exercise.bass, "the root") }
                if let style { accompany(style, exercise.bass, exercise.drums, &tapping) }
                var judged = settings
                (judged.timing, judged.judgeTiming, judged.judgeRests, judged.judgeWrongKeys) = (own.timing, true, false, true)
                if style?.isDry == false { judged.judgeLength = false }
                func passage(_ tapping: Passage.Tapping, _ word: String?) -> Passage {
                    let words = [word, progression.label].compactMap { $0 }.joined(separator: ": ")
                    let details = [key.name, (style?.name ?? voicing.name).lowercased(), under.map { "left hand as in \($0.name)" } ?? (pattern == .held ? nil : pattern.rawValue.lowercased()), "\(tempo) quarter notes a minute",
                                   settings.autoHarmony ? course.remark(item) : nil]
                    return Passage(piece, judged, tempo: tempo, caption: words + "\n" + details.compactMap { $0 }.joined(separator: " · "), item: item,
                                   extract: ("\(progression.id):\(style?.id ?? voicing.rawValue):\(shown):\(under == nil ? "\(pattern)" : "own")", course.subject.title, style?.level ?? voicing.level), tapping: tapping)
                }
                voiced[passages.count] = (exercise, item, variation)
                facts[passages.count] = .init(under: under?.name, shown: shown, pattern: pattern, isSwung: style?.isSwung == true)
                guard listens else { return passage(tapping, nil) }
                heard = passage(tapping, "Your turn")
                (tapping.isHeard, tapping.secret) = (true, [])
                return passage(tapping, "Listen")
            } catch {
                log.error("progression \(item, privacy: .public): \(error, privacy: .public)")
            }
        }
        return nil
    }

    /// What the app plays in a style: the bass where the left hand has none, and the drums.
    private func accompany(_ style: Style, _ bass: [(key: Int, start: Int, end: Int)], _ drums: [Style.Beat], _ tapping: inout Passage.Tapping) {
        let hasBass = settings.playsBass
        tapping.isRhythm = true
        if !style.hasBass { tapping.low = 48 }
        if hasBass, !style.hasBass { tapping.bassist = bass }
        if settings.harmony.drums { (tapping.drums, tapping.drumming) = (drums, settings.harmony.drumming) }
        let all = [tapping.plays, hasBass && !style.hasBass ? "the bass" : nil, tapping.drums.isEmpty ? nil : "the drums"].compactMap { $0 }
        tapping.plays = all.isEmpty ? nil : all.count < 3 ? all.joined(separator: " and ") : all.dropLast().joined(separator: ", ") + " and " + all.last!
    }

    // MARK: Lead sheets

    /// The next tune. A way of playing that is new is heard first. Of Transposition the key is given, and its symbols are for the other one.
    private func lead(_ move: (item: String, sharps: Int, step: Transposing.Step)? = nil) -> Passage? {
        if let next = heard {
            led[passages.count] = led[passages.count - 1]
            facts[passages.count] = facts[passages.count - 1]
            heard = nil
            return next
        }
        let own = settings.leads, book = LeadBook.shared
        for attempt in 0..<8 {
            let way: LeadWay, sharps: Int, item: String, tempo: Int, place: LeadBook.Place, listens: Bool, showsNotes: Bool, style: Style?, turn: Together.Turn?
            /// None of the last ones. In the automatic mode one near to the level, and of those one whose chords occur most; in Automatic practice only of those
            /// whose chords are firm in Chord notation. A whole tune in a new key is no longer than two pages.
            func any(_ way: LeadWay, _ sharps: Int, _ item: String?, _ style: Style?) -> LeadBook.Place? {
                // A check-up asks for a few bars.
                let isWhole = own.isWhole(way, automatic: settings.autoLeads) && (way.isWhole || !course.isPlacing)
                var all = book.takes(own, way, style, whole: isWhole)
                // Tunes that the user chose come as they are.
                if own.tunes.isEmpty {
                    if let style { all = style.tunes(all, of: book) }
                    if way.group == .styles {
                        // In four, where most styles are; and three of them in one that was met before.
                        let four = all.filter { book.metre($0) == .four }
                        if !four.isEmpty { all = four }
                        let met = way == .named ? all.filter { course.seen.contains(Songs.mark(book.tunes[$0.tune].id)) } : []
                        if met.count > 3 { all = met }
                    }
                }
                guard let item else { return all.filter { !recent.contains($0) }.randomElement() ?? all.randomElement() }
                let known = course.knows.map { book.known(all, sharps: sharps, $0) } ?? all, open = known.isEmpty ? all : known, level = course.tuneLevel(for: item)
                if way == .heart, let id = course.tuneByHeart(sharps, among: Set(open.map { book.tunes[$0.tune].id })) { return open.first { book.tunes[$0.tune].id == id } }
                let short = isWhole && !course.isFirm(item) ? open.filter { book.tunes[$0.tune].song!.count <= 36 } : open
                return book.pick(short.isEmpty ? open : short, near: level, not: recent, sharps: sharps, settings.chordSource)
            }
            if let move {
                guard let tune = tune(of: book.takes(move.step), { $0 }, book.id) else { return nil }
                (item, sharps, way, place) = (move.item, move.sharps, move.step.way ?? settings.transposing.chords, tune)
                (tempo, listens, showsNotes, style, turn) = (settings.tempo, false, move.step.way != nil, nil, nil)
            } else if settings.autoLeads {
                // A tune for a firm progression comes in turns with the others: what follows it goes by how it went.
                turn = attempt > 0 || led.contains { $0.key >= min(answered, passages.count - 1) && $0.value.turn != nil } ? nil : Together.turn(course, not: recent)
                item = turn?.item ?? course.next()
                guard var next = Leads.split(item) else { return nil }
                if next.way == .chart, turn == nil {
                    let all = book.takes(own, whole: true)
                    next.sharps = course.chartKey { sharps in course.knows.map { !book.known(all, sharps: sharps, $0).isEmpty } ?? true }
                }
                guard let tune = turn?.place ?? any(next.way, next.sharps, item, Leads.style(item)) else { return nil }
                (way, sharps, place, style) = (next.way, next.sharps, tune, Leads.style(item))
                tempo = Int(course.tempo(harmony: Leads.group(item)).rounded())
                listens = settings.listens
                showsNotes = settings.showsNew && course[item].steps == 0 && !course.isPlacing && !way.isFree && way != .chart
            } else {
                // Chosen tunes come from their beginning to their end, all others by chance.
                if sheets.isEmpty, !sequences.isEmpty {
                    sheets = Together.songs(for: sequences[sung % sequences.count], course, not: recent).map { ($0.sequence.way, nil, $0.sharps, $0.place, $0) }.reversed()
                    sung += 1
                } else if sheets.isEmpty { sheets = own.list.flatMap { next in own.tunes.isEmpty ? [(next.way, next.style, next.sharps, nil, nil)] : book.takes(own, next.way, next.style, whole: own.isWhole(next.way, automatic: false)).map { (next.way, next.style, next.sharps, $0, nil) } }.reversed() }
                guard let next = sheets.popLast() else { return nil }
                guard let tune = next.tune ?? any(next.way, next.sharps, nil, next.style) else { continue }
                (way, sharps, place, style) = (next.way, next.sharps, tune, next.style)
                (item, tempo, listens, turn) = ("\(style?.id ?? way.rawValue):\(sharps)", own.tempo, settings.listens, next.turn)
                showsNotes = !way.isFree && way != .chart && (own.showsNotes || turn != nil && settings.showsNew && course[item].steps == 0)
            }
            recent = (recent + [place]).suffix(60)
            let tune = book.tunes[place.tune], alone = style != nil || way.group == .styles ? book.music(place).counted : book.music(place), styles = way == .named ? self.styles(for: alone.time) : [], music = way == .named ? alone.rounds(styles.map(\.isSwung)) : alone, metre = Style.Metre(alone.time) ?? .four
            guard way != .named || !styles.isEmpty else { continue }
            log.notice("tune \(book.id(place), privacy: .public) for \(item, privacy: .public): level \(book.level(place))\(self.settings.autoLeads ? ", \(self.course.tuneLevel(for: item)) asked" : ", one of those chosen", privacy: .public)")
            do {
                guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
                let bar = Sheet.Time(beats: music.time[0], unit: music.time[1]).ticks, fits = settings.harmony.own.filter { $0.ticks == bar }
                let under = way != .left || move != nil ? nil : settings.autoLeads ? course.isFirm(item) && Int.random(in: 0..<100) < settings.harmony.varied ? fits.randomElement() : nil : fits.first { $0.id == own.accompaniment }
                guard let exercise = LeadExercise(tune, music, way, sharps: sharps, tempo: tempo, swings: way == .named ? nil : own.swings[tune.id], own: under, start: Int.random(in: 0..<4), style: style) else { throw Music.Unfit("no voicing in \(sharps) signs") }
                let piece = try exercise.sheet.engraved(engraver, flows: true).piece, time = exercise.sheet.bars[0].time!, first = max(exercise.symbols.dropFirst().first?.tick ?? 0, (style?.ticks ?? 0) * (style?.bars ?? 0))
                var tapping = Passage.Tapping(share: 100)
                (tapping.symbols, tapping.tensions) = (exercise.symbols.map { ($0.tick, $0.name, $0.form) }, exercise.tensions)
                let line = own.tune ? exercise.line : [], bass = settings.playsBass ? exercise.bass : []
                tapping.bass = style == nil ? line + bass : line
                tapping.plays = line.isEmpty ? bass.isEmpty ? nil : "the bass" : bass.isEmpty ? "the tune" : "the tune and the bass"
                if let style {
                    tapping.plays = line.isEmpty ? nil : "the tune"
                    accompany(style, bass, exercise.drums, &tapping)
                }
                if way == .chart { (tapping.chart, tapping.symbols) = (exercise.chart, []) }
                let chords = piece.notes.indices.filter { exercise.isChord(staff: piece.notes[$0].staff, start: piece.notes[$0].start, key: piece.notes[$0].key) }
                if !showsNotes { (tapping.secret, tapping.shown, tapping.isAnywhere) = (Set(chords), way == .chart ? 0 : first, !settings.exact) }
                var hidden = 0.0
                if way.isFree {
                    // Nothing of the chords stands there before they were due. From memory more of the tune and of the symbols is hidden each time.
                    (tapping.unders, tapping.shown, tapping.isAnywhere) = (exercise.unders, 0, false)
                    if way == .heart {
                        hidden = course.hidden(tune: tune.id, sharps, ahead: led.filter { $0.key >= answered && $0.value.item == item && $0.value.exercise.tune.id == tune.id }.count)
                        tapping.secret.formUnion(piece.secret(hidden, 0, rests: true))
                        tapping.hidden = Piece.secret(hidden, of: exercise.symbols.map(\.tick))
                    }
                }
                if way == .named {
                    // Two bars of drums, then the tune, in one style after the other.
                    let round = (alone.bars.count + 2) * time.ticks
                    for (number, style) in styles.enumerated() {
                        let from = number * round, begin = from + 2 * time.ticks
                        tapping.feels.append(.init(from: begin, to: from + round, kind: style.kind, metre: metre))
                        if settings.harmony.drums { tapping.drums += style.drums.isEmpty ? style.count(settings.metronome ? alone.bars.count + 2 : 2, from: from) : style.beats(alone.bars.count + 2, from: from) }
                        tapping.symbols.append((from, style.kind.rawValue, ""))
                    }
                    tapping.symbols.sort { $0.tick < $1.tick }
                    (tapping.drumming, tapping.plays) = (settings.harmony.drumming, tapping.drums.isEmpty ? "the tune" : "the tune and the drums")
                } else if way == .choice {
                    // In 6/8 there is one style only.
                    let turns = Style.Kind.heard(in: metre).count > 1 ? alone.turns.map { $0 * time.ticks } : [], edges = [0] + turns + [alone.bars.count * time.ticks]
                    tapping.feels = zip(edges, edges.dropFirst()).enumerated().map { .init(from: $1.0, to: $1.1, isOther: $0 % 2 == 1, metre: metre) }
                    for (number, turn) in turns.enumerated() {
                        let word = number == 0 ? "another style from here" : number % 2 == 1 ? "your first style again" : "the other style again"
                        if let first = tapping.symbols.firstIndex(where: { $0.tick >= turn && $0.tick < turn + time.ticks }) { tapping.symbols[first].more = word } else {
                            tapping.symbols.insert((turn, "–", word), at: tapping.symbols.firstIndex { $0.tick > turn } ?? tapping.symbols.count)
                        }
                    }
                    tapping.plays = "the tune"
                }
                var judged = settings
                // What a pedal holds is as long as it likes: only short notes have to be short.
                // Transposition has its own limits on its page.
                if move == nil { (judged.timing, judged.judgeTiming, judged.judgeWrongKeys) = (own.timing, true, true) }
                if way == .chart || style?.isDry == false { judged.judgeLength = false }
                judged.judgeRests = false
                func passage(_ tapping: Passage.Tapping, _ word: String?) -> Passage {
                    let words = [word, tune.title + (tune.by.isEmpty ? "" : ", \(tune.by)")].compactMap { $0 }.joined(separator: ": ")
                    let sequence = turn?.sequence.name(numbers: settings.harmony.numbers), key: String? = turn?.sequence.key == exercise.key ? nil : exercise.key.name
                    let name = style?.name ?? way.name, details = [sequence, way == .chart ? nil : key, name.prefix(1).lowercased() + name.dropFirst(), under.map { "left hand as in \($0.name)" }, piece.tempo(tempo), Scale.lead.words(book.level(place)), hidden == 0 ? nil : hidden < 1 ? "\(Int((100 * hidden).rounded()))% hidden" : "all of it hidden",
                                   isAutomatic && turn == nil ? course.remark(item) : nil]
                    let next = Passage(piece, judged, tempo: tempo, hand: way.group == .styles ? 1 : nil, caption: words + "\n" + details.compactMap { $0 }.joined(separator: " · "), item: item,
                                       extract: (named("\(style?.id ?? way.rawValue):\(showsNotes ? "notes" : "symbols"):\(book.id(place))"), course.subject.title, book.level(place)), tapping: tapping)
                    next.source = {
                        var sheet = exercise.sheet
                        (sheet.title, sheet.composer) = (tune.title, tune.by)
                        return Passage.Score(sheet: sheet, chords: music.bars.map { $0.c.map(\.type) })
                    }
                    return next
                }
                led[passages.count] = (exercise, item, turn)
                facts[passages.count] = .init(under: under?.name, shown: showsNotes ? .notes : .symbols, isSwung: exercise.sheet.swings.contains { $0.unit > 0 })
                // A rhythm of one's own cannot be heard before.
                guard listens, way.group != .styles else { return passage(tapping, nil) }
                heard = passage(tapping, "Your turn")
                // What the left hand has to find is not told before.
                (tapping.isHeard, tapping.secret) = (true, way.isFree ? tapping.secret : [])
                return passage(tapping, "Listen")
            } catch {
                log.error("lead sheet \(book.id(place), privacy: .public) \(item, privacy: .public): \(error, privacy: .public)")
            }
        }
        return nil
    }

    /// The styles of "One song, three styles". Those that are ticked count where the page shows them.
    private func styles(for time: [Int]) -> [Style] {
        Style.three(for: time, ticked: settings.autoLeads && !settings.leads.chosen ? [] : settings.leads.rhythms, firm: Set(course.path.filter(course.isFirm).compactMap { Leads.style($0)?.id }))
    }

    // MARK: Leaving notes out

    /// The next page, or the next line of the one that was begun. The course names the step. After a stop only the strong beats count, on an easier page.
    private func nextPage() -> Passage? {
        if !following.isEmpty {
            let own = following.removeFirst()
            if let next = page(own.index, in: own.key, own.step, shift: own.shift) { return put(next, Page(item: own.step.rawValue, isLow: false, begins: false)) }
            following = []
        }
        if !toPlay.isEmpty {
            let next = toPlay.removeFirst()
            pages[passages.count] = next.page
            return next.passage
        }
        for _ in 0..<5 {
            let item = settings.autoSpare ? course.next() : settings.spare.step.rawValue
            guard let asked = SpareStep(rawValue: item) else { return nil }
            let isLow = settings.autoSpare && !course.isPlacing && asked.hasTune && course.takeStop(), step = isLow ? .strong : asked
            let own = course.pageLevel(asked), low = Double(settings.spare.levelLow) / 10
            let level = settings.autoSpare ? own - 0.5...own + 0.5 : low...max(low, Double(settings.spare.levelHigh) / 10)
            var shelf = shelves[step] ?? Shelf(step, .shared, settings.spare.reading, settings.spare.keys, settings.spare.music, seen: course.seen.union(course.reading?.seen ?? []))
            defer { shelves[step] = shelf }
            guard !shelf.isEmpty else { return nil }
            shelf.fit = settings.autoSpare ? course.reading?.fit : nil
            // One of the chosen keys, in a mode in which there is music.
            let keys = settings.spare.keys.isEmpty ? MusicKey.major.union(MusicKey.minor) : settings.spare.keys, modes = [false, true].filter { shelf.has(isMinor: $0) }
            guard let key = keys.filter({ modes.contains($0.isMinor) }).randomElement(), let next = page(&shelf, step, key, level) else { continue }
            return put(next, Page(item: item, isLow: isLow, begins: true))
        }
        return nil
    }

    /// A line of a page. Where it is to be heard first, the app plays all lines of it, and then they come to be played.
    private func put(_ next: Passage, _ page: Page) -> Passage {
        next.follows = !page.begins
        pages[passages.count] = page
        guard settings.spare.listens else { return next }
        toPlay.append((next, page))
        let first = next.example(sings: settings.options.sings && next.spare?.step.sings == true)
        first.follows = next.follows
        return first
    }

    // MARK: Transposition

    /// One of the tunes: none that was read before while there are others, none of the last ones. In the automatic mode it is near to the level, by hand between the levels that are set, or
    /// the nearest to them.
    private func tune<Own>(of all: [Own], _ place: (Own) -> LeadBook.Place, _ id: (Own) -> String) -> Own? {
        let all = all.filter { isInMode(place($0)) }, book = LeadBook.shared, own = settings.transposing, lead = Scale.lead, low = Scale.reading.half(own.levelLow), high = max(low, Scale.reading.half(own.levelHigh)), wanted = lead.own(Scale.reading.level(course.tuneLevel))
        /// How far it is from there.
        func off(_ one: Own) -> Double { let level = book.level(place(one)); return isAutomatic ? abs(level - wanted) : max(0, low - lead.level(level), lead.level(level) - high) }
        let inside = isAutomatic ? all : all.filter { off($0) == 0 }, some = inside.isEmpty ? all : inside, late = some.filter { !recent.contains(place($0)) }, new = late.filter { !course.isSeen(id($0)) }
        let open = [new, late, some].first { !$0.isEmpty } ?? [], sorted = open.map { ($0, off($0)) }.sorted { $0.1 < $1.1 }
        return sorted.prefix(max(12, sorted.prefix { $0.1 < (isAutomatic ? 0.6 : 0.01) }.count)).randomElement()?.0
    }

    /// A tune in major, or in minor, as the keys are that were chosen.
    private func isInMode(_ place: LeadBook.Place) -> Bool { move?.modes.contains(LeadBook.shared.tunes[place.tune].minor) != false }

    /// A tune with the chords that the player found for it, written in the key of the step.
    private func harmonised(_ item: String, _ sharps: Int) -> Passage? {
        let book = LeadBook.shared, all = Harmonised.there
        func place(_ one: (own: Harmonised, place: Harmonising.Place)) -> LeadBook.Place { .init(tune: one.place.tune, extract: one.place.extract) }
        for _ in 0..<8 {
            guard let next = tune(of: all, place, { $0.own.id }) else { return nil }
            recent = (recent + [place(next)]).suffix(60)
            // The only one does not come twice in one key.
            if all.count == 1 { series.left = 1 }
            guard let page = next.own.page(next.place, sharps: sharps) else { continue }
            let tune = book.tunes[next.place.tune], level = book.level(place(next))
            var tapping = Passage.Tapping(share: 100)
            tapping.symbols = page.symbols.map { ($0.tick, $0.name, "") }
            if let made = passage(page.sheet, named(next.own.id), tune.title + (tune.by.isEmpty ? "" : ", \(tune.by)"), "with your own chords", level: level, says: Scale.lead.words(level), item: item, tapping: tapping) { return made }
        }
        return nil
    }

    /// The next exercise: the course names the step; by hand all of the chosen music has its turn. Some in a row keep the key and the distance.
    private func transposed() -> Passage? {
        if let next = heard {
            heard = nil
            // After its first time as it is written the other key has its turn.
            guard passages.last?.tapping?.isHeard == true else { return asSet(inRow(next)) }
            (led[passages.count], facts[passages.count]) = (led[passages.count - 1], facts[passages.count - 1])
            return next
        }
        let own = settings.transposing
        for _ in 0..<8 {
            if series.left == 0 || isAutomatic && course.isPlacing {
                let list = own.list
                guard let item = isAutomatic ? course.next() : list.filter({ $0 != series.item }).randomElement() ?? list.first, let step = own.step(item) else { return nil }
                // Of a new step the keys come in one after the other, those first that are used most.
                let share = isAutomatic && !course.isPlacing && course[item].stage == .learning ? Double(course[item].steps + 1) / Double(max(1, settings.transposingRule.known)) : 1
                let isLimited = !isAutomatic || own.chosen
                guard let next = own.move(step, isLimited: isLimited, in: step.modes, share: share) else { return nil }
                let modes = isLimited ? own.modes(next.sharps, next.there) : [false, true], isMinor = modes.count == 1 ? modes.contains(true) : !step.isMade && Int.random(in: 0..<3) == 0
                (move, series) = ((item, step, next.sharps, next.by, next.there, isMinor, modes), (item, perKey))
            }
            guard let (item, step, sharps, by, there, isMinor, _) = move else { return nil }
            (settings.options.shift, settings.options.into, settings.tempo) = (by, there, !isAutomatic ? own.tempo : own.fixed > 0 ? own.fixed : Int(course.tempo(harmony: item).rounded()))
            if step.isKnown, !course.isPlacing, let next = known(step, item, sharps, by) { return heard == nil ? asSet(next) : inTime(next) }
            if let next = step.kind == .own ? harmonised(item, sharps) : [.leads, .chords].contains(step.kind) ? lead((item, sharps, step)) : music(of: step, item, MusicKey(rawValue: sharps + (isMinor ? 22 : 7))) { return asSet(inRow(next)) }
            series.left = 0
        }
        return nil
    }

    /// With the beat, or in free tempo as it is set; a check-up always with the beat.
    private func inTime(_ next: Passage) -> Passage { settings.transposing.isFree && !(isAutomatic && course.isPlacing) ? next.again(isFree: true) : next }

    /// The same, and heard before where that is set. A tune that comes as it is written first is not: the player plays it then.
    private func asSet(_ next: Passage) -> Passage {
        let mine = inTime(next)
        guard settings.transposing.listens else { return mine }
        let model = next.again(isHeard: true)
        model.head("Listen"); mine.head("Your turn")
        heard = mine
        return model
    }

    /// So many are looked at where the music has to have something: much of what is left out, a singer, or more bars after it.
    private static let looks = [SpareStep.singer: 40, .stage: 12, .octaves: 4, .repeats: 4, .figures: 4, .inner: 4]

    private func page(_ shelf: inout Shelf, _ step: SpareStep, _ key: MusicKey, _ level: ClosedRange<Double>) -> Passage? {
        let library = shelf.library, first = shelf.style(), styles = [first] + shelf.styles.filter { $0 != first }.shuffled()
        func find() -> Int? {
            for search in Shelf.Search.allCases {
                for style in styles { if let index = shelf.pop(style, key: key, level: level, slack: 0.5, search) { return index } }
            }
            return nil
        }
        var best: (passage: Passage, share: Double)?, longest: (index: Int, more: [Int])?
        for _ in 0..<(Self.looks[step] ?? 3) {
            guard let index = find() else { break }
            if step == .stage {
                // A whole page: the longest that goes on, up to sixteen bars; every line of it is of about the same level.
                let more = library.following(index, most: 3).prefix { library.extracts[$0].isMinor == key.isMinor && library.extracts[$0].metre == library.extracts[index].metre && library.level($0, sharps: key.sharps) < level.upperBound + 1 }
                if longest == nil || more.count > longest!.more.count { longest = (index, Array(more)) }
                if more.count == 3 { break }
                continue
            }
            if step == .singer, (try? library.music(index)).map({ Music.sung($0.root).isEmpty }) != false { continue }
            guard let next = page(index, in: key, step, shift: 0) else { continue }
            guard let kind = step.kind else { return next }
            // As much of it as such music has on average is enough.
            let share = next.spare!.share(of: kind)
            if best == nil || share > best!.share { best = (next, share) }
            if share >= [.octave: 0.19, .repeated: 0.14][kind] ?? 0.08 { break }
        }
        if let longest {
            guard let next = page(longest.index, in: key, step, shift: 0) else { return nil }
            following = longest.more.map { ($0, key, step, next.shift) }
            return next
        }
        return best?.passage
    }

    /// An extract as a page: one that has a bass, something to leave out, and something that counts in the hand that plays. `shift`: as the line before it, where it is transposed.
    private func page(_ index: Int, in key: MusicKey, _ step: SpareStep, shift: Int) -> Passage? {
        let library = Library.shared, id = library.id(index)
        do {
            // The bass alone is of the left hand.
            let hand = step.hasTune && settings.options.hands < 2 ? settings.options.hands : nil, isFree = settings.spare.isFree && !course.isPlacing
            let (piece, shade) = shaded(try library.piece(index, in: key), hand), spare = Spare(piece, step, line: TuneLine.all[id]), level = library.level(index, sharps: key.sharps)
            guard spare.parts.values.contains(.bass), !spare.kinds.isEmpty || step == .stage, spare.parts.keys.contains(where: { hand == nil || piece.notes[$0].staff == hand }) else { return nil }
            var judged = settings
            // How long a note lasts comes after the beat.
            (judged.judgeTiming, judged.judgeLength, judged.judgeRests, judged.judgeWrongKeys) = (true, false, false, true)
            (judged.options.hands, judged.options.sings) = (hand ?? 2, settings.options.sings && step.sings)
            if shift != 0 { judged.options.shift = shift }
            if isFree { (judged.options.accompanied, judged.options.sings, judged.options.rhythmOnly) = (false, false, false) }
            let parts: [String?] = [step.name, key.name, Scale.reading.words(level), isFree ? "in free tempo" : piece.tempo(settings.tempo), hand.map { $0 == 0 ? "right hand alone" : "left hand alone" },
                         isAutomatic && course.isPlacing ? "check-up" : nil, settings.spare.listens ? Passage.turn : nil]
            let next = Passage(piece, judged, tempo: settings.tempo, caption: library.title(index) + "\n" + parts.compactMap { $0 }.joined(separator: " · "), item: step.rawValue,
                               extract: ("\(step.rawValue):\(id)", library.work(index).style, level), shade: shade, spare: spare)
            next.isFree = isFree
            next.source = { Self.score(of: index, in: key, library) }
            return next
        } catch {
            log.error("page \(id, privacy: .public) in \(key.name, privacy: .public): \(error, privacy: .public)")
            return nil
        }
    }

    /// A page counts as a whole, once its last line is over; without a beat not for its step. `isAgain`: its tune is another line than was thought. `text`: how loud it was.
    private func count(_ passage: Passage, _ number: Int, _ page: Page, isAgain: Bool = false, _ text: String?) {
        guard let result = passage.spared else { return }
        if page.begins { went = ([], .init(), []) }
        went = (went.ids + [String(passage.id.drop { $0 != ":" }.dropFirst())], went.result + result, went.tempos + [passage.ownTempo].compactMap { $0 })
        if result.keys > 0, !isAgain {
            let score = passage.score
            statistics.notes.add(NoteLog.Exercise(kind: passage.isFree ? "spare, no beat" : "spare", exercise: passage.id, key: passage.piece.key.rawValue, tempo: passage.tempo, beat: Int((1 / passage.pace * 60 / Double(passage.tempo)).rounded()), hand: passage.hand,
                                                  share: score.count == 0 ? 1 : score.points / Double(score.count), notes: passage.played, wrong: passage.extras.map { [Int($0.tick), $0.key, $0.staff] }, automatic: isAutomatic))
        }
        guard pages[number + 1]?.begins ?? (following.isEmpty && toPlay.isEmpty), went.result.keys > 0, 100 * went.result.keys >= settings.leastPlayed * went.result.count else { return }
        let tempo = passage.isFree && !went.tempos.isEmpty ? passage.piece.tempo(went.tempos.reduce(0, +) / went.tempos.count) : nil, said = text.map { went.ids.count > 1 ? "last line: \($0)" : $0 }
        report = (passage.isFree ? "" : course.isGood(went.result) ? "Good page: " : went.result.isStopped ? "The beat stopped: " : "") + [went.result.words, tempo, said].compactMap { $0 }.joined(separator: " · ")
        log.notice("report \(self.report!, privacy: .public)")
        if settings.autoSpare, !passage.isFree { course.played(spare: page.item, ids: went.ids, went.result, isLow: page.isLow) } else { course.see(pages: went.ids) }
    }

    /// The tune can be named on a page that is not played now.
    func canChoose(_ passage: Passage) -> Bool { phase != .playing && passage.tapping == nil && passage.spare?.step.hasTune == true && passage.spare?.step != .choir }

    /// A note of the tune was tapped, where the rule took another line: that stays with the music, and what was played is judged by it.
    func choose(_ note: Int, of passage: Passage) {
        choosing = nil
        let line = TuneLine(note, of: passage.piece)
        TuneLine.keep(line, for: String(passage.id.drop { $0 != ":" }.dropFirst()))
        passage.take(line)
        log.notice("the tune of \(passage.id, privacy: .public) is staff \(line.staff) voice \(line.voice) place \(line.place)")
        guard let number = passages.firstIndex(where: { $0 === passage }) else { return }
        if number == answered - 1, let page = pages[number], page.begins { count(passage, number, page, isAgain: true, passage.express(touch: touch).text) }
        if phase == .paused, number == playing {
            let off = passage.piece.upbeat % passage.beat, next = passage.next ?? passage.piece.ticks - 1
            from = next < off ? 0 : next - (next - off) % passage.beat
            current = row(at: from)
        }
        reckon()
        record()
    }

    /// A tune that was played right before. One that never was comes as it is written, and after it the same in the other key. Without tunes in the app it makes them.
    private func known(_ step: Transposing.Step, _ item: String, _ sharps: Int, _ by: Int) -> Passage? {
        let book = LeadBook.shared, all = book.takes(step).filter { !recent.contains($0) && isInMode($0) }, old = LeadBook.known, index = all.filter { old.contains(book.id($0)) }.randomElement()
        guard let any = index ?? all.randomElement() else {
            let own = FirstSteps(level: .random(in: 0..<0.4), key: MusicKey(rawValue: sharps + (move?.isMinor == true ? 22 : 7)), seed: Int.random(in: 0..<1_000_000))
            return twice(own.sheet, own.id, FirstSteps.style, isKnown: false, level: own.level, item, by)
        }
        recent = (recent + [any]).suffix(60)
        let tune = book.tunes[any.tune]
        guard var sheet = try? tune.line(book.music(any), tempo: settings.tempo).transposed(to: sharps) else { return nil }
        for bar in sheet.bars.indices { sheet.bars[bar].voices.append(Sheet.Voice(staff: 1)) }
        return twice(sheet, book.id(any), tune.title + (tune.by.isEmpty ? "" : ", \(tune.by)"), isKnown: index != nil, level: book.level(any), item, by)
    }

    private func twice(_ sheet: Sheet, _ id: String, _ title: String, isKnown: Bool, level: Double, _ item: String, _ by: Int) -> Passage? {
        let moved = passage(sheet, named(id), title, isKnown ? "a tune that you know" : "the same in another key", level: level, item: item)
        guard !isKnown, let moved else { return moved.map(inRow) }
        settings.options.transposes = false
        defer { settings.options.transposes = true }
        guard let first = passage(sheet, named(id, by: 0), title, "first as it is written", level: level, item: item) else { return nil }
        heard = moved
        return first
    }

    /// An extract for a step, or a tune that the app makes. One hand alone is the right and the left one in turns.
    private func music(of step: Transposing.Step, _ item: String, _ key: MusicKey) -> Passage? {
        let hands = isAutomatic ? .both : settings.transposing.hands, hand = step.isAlone ? step.kind == .parts || hands == .right || hands == .both && passages.count % 2 == 0 ? 0 : 1 : hands == .both ? nil : hands == .right ? 0 : 1
        // The first steps of reading, by their stages: one hand on three and on five notes, both hands in turns with skips, both together.
        func made() -> Passage? { firstSteps(step.isMade ? .random(in: 0..<0.4) : hand != nil ? .random(in: 0.6..<0.8) : .random(in: 0.8..<1), key, item: item) }
        guard !step.isMade, Library.isThere else { return made() }
        if moves[item] == nil { moves[item] = Shelf(step, .shared, seen: course.seen) }
        guard !moves[item]!.isEmpty else { return nil }
        guard isAutomatic else {
            // The levels that are set are those of the key that is played. Of a range that begins below the extracts a share by its length.
            let own = settings.transposing, low = Double(own.levelLow) / 10, high = max(low, Double(own.levelHigh) / 10)
            if step.kind == .five, low < FirstSteps.end, let level = [Double.random(in: low...high)].first(where: { $0 < FirstSteps.end || high < FirstSteps.end }) { return firstSteps(min(level, hand == nil ? 0.99 : 0.79), key, item: item) }
            moves[item]!.signs = move?.there
            return find(&moves[item]!, [key], slack: 0, { _ in low...high }, hand: hand, item: item, book: { _ in nil }) ?? (step.kind == .five ? made() : nil)
        }
        let level = min(max(course.tuneLevel, step.levels.lowerBound), step.levels.upperBound)
        return find(&moves[item]!, [key], slack: 0.5, { _ in level - 0.5...level + 0.5 }, hand: hand, item: item, book: { _ in nil }) ?? (step.kind == .five ? made() : nil)
    }

    /// The name of an exercise in the record: in Transposition with the kind of music and the distance before it.
    private func named(_ id: String, by: Int? = nil) -> String { move.map { "\($0.step.kind.rawValue):\(by ?? $0.by):\(id)" } ?? id }

    /// The course names it. A firm one comes on notes as well, in any key, and a ratio in turns with another one.
    private func chooseRhythm() -> (RhythmExercise, String?, Bool)? {
        let own = settings.rhythm
        // One that is pushed comes, in other bars, until it is put away.
        let item = pace?.climb.isOver == false ? beating : course.next()
        guard let (skill, ratio, way) = Rhythm.split(item) else { return nil }
        let isFirm = course.isFirm(item), isReal = way == Rhythm.piece, isSimple = way == (ratio == nil ? Rhythm.notes : 1), isVaried = pace?.climb.isOver != false && !course.isPlacing && !isReal && !isSimple && isFirm && Int.random(in: 0..<100) < own.varied
        // Each real piece is another one: there is nothing to push.
        if isVaried || isReal || course.isPlacing { pace = nil } else if pace?.climb.isOver != false {
            // Whether that one is put away the answers tell first.
            guard course.leaving[Course.id(rhythm: item)] == nil, let climb = course.climb(rhythm: item) else { return nil }
            (pace, beating) = ((climb, Course.id(rhythm: item)), item)
        }
        if isReal, var next = Rhythm.exercise(item, level: course.pieceLevel(for: item), in: own.keys, not: lastPiece, tempo: course.tempo(rhythm: item), bending: own.bending) {
            lastPiece = next.piece?.id
            // Where even the easiest are hard, the hand that has the rhythm begins, and the app plays the other one; once that was right, both play.
            if !course.isPlacing, course[item].steps == 0, next.level >= course.pieceLevel(for: item) + 1, let single = next.single { (next.hand, next.isAccompanied) = (single, true) }
            return (next, nil, settings.listens)
        }
        let alone = way == 1 ? Int.random(in: 0...1) : nil, every = own.keys.isEmpty ? MusicKey.major.union(MusicKey.minor) : own.keys
        // Simple notes begin in the keys that occur most, and as one kind of them; each day another kind joins.
        let known = Set(course.path.filter { $0 != item && course.isFirm($0) }), few = isSimple ? every.filter { $0.place <= Double(course[item].steps) } : every, key = (few.isEmpty ? every : few).randomElement()!
        let others = known.compactMap { Rhythm.split($0)?.ratio }.filter { $0.right != ratio?.right || $0.left != ratio?.left }
        let turns = isVaried && !others.isEmpty && Bool.random() ? others.randomElement() : nil
        let on: Rhythm.On = isVaried && turns == nil ? [.one, .five, .scale].randomElement()! : isSimple ? Rhythm.simple(ratio != nil).prefix(course[item].steps + 1).randomElement()! : .tap, variation = turns != nil ? "turns" : on == .tap || isSimple ? nil : "\(on)"
        let tempo = pace.map { Double($0.climb.tempo) } ?? course.tempo(rhythm: item, variation)
        var next: RhythmExercise
        if let skill {
            // The first rhythms are mixed into the others from the beginning.
            let mixed = Skill.all.filter { other in ["quarters", "eighths", "compound"].contains(other.id) || (1...3).contains { known.contains("\(other.id):\($0)") } }
            let hands: Rhythm.Hands = alone == 0 && way == 1 ? .right : alone == 1 && way == 1 ? .left : way == 3 ? .both : Bool.random() ? .beatLeft : .beatRight
            next = Rhythm.exercise(skill, with: mixed, in: skill.metres, bars: own.bars, hands, on: on, key: key, tempo: tempo, bending: own.bending)
        } else {
            next = Rhythm.exercise(ratio!, turns, bars: own.bars, alone: nil, on: on, key: key, tempo: tempo)
        }
        next.item = item
        if let pace, pace.climb.tries != nil {
            if let own = opening, own.id == pace.id, own.left > 0 { (next, opening!.left) = (own.exercise, own.left - 1) } else if opening?.id != pace.id, pace.climb.attempt != nil { opening = (pace.id, next, settings.push.tries - 1) }
        }
        return (next, variation, settings.listens)
    }

    /// One of the chosen rhythms after the other in random order, with the others among it; or the ratio that is set.
    private func pickRhythm() -> (RhythmExercise, String?, Bool)? {
        let own = settings.rhythm, tempo = Double(own.tempo), chosen = Skill.all.filter { own.skills.contains($0.id) }
        guard let key = (own.on == .tap ? [MusicKey(rawValue: 7)] : own.keys).randomElement() else { return nil }
        if own.on == .pieces { return pickPiece() }
        if own.kind == .against {
            // The app plays the other hand, so both are written.
            var next = Rhythm.exercise(own.ratio, own.switches ? Ratio(right: own.other.right, left: own.other.left, beats: own.ratio.beats) : nil, bars: own.bars, alone: own.accompanied ? nil : own.pair.alone,
                                       on: own.on, key: key, tempo: tempo)
            if own.accompanied, let alone = own.pair.alone { (next.hand, next.isAccompanied) = (alone, true) }
            return (next, nil, settings.listens)
        }
        if skills.isEmpty { skills = chosen.shuffled() }
        guard let skill = skills.popLast() else { return nil }
        var hands = own.hands
        if own.accompanied, let alone = hands.alone { hands = alone == 0 ? .beatLeft : .beatRight }
        var next = Rhythm.exercise(skill, with: chosen, in: own.metres.isEmpty ? skill.metres : Array(own.metres), bars: own.bars, hands, on: own.on, key: key, tempo: tempo, bending: own.bending)
        if own.accompanied, let alone = own.hands.alone { (next.hand, next.isAccompanied) = (alone, true) }
        return (next, nil, settings.listens)
    }

    /// A real piece with one of the chosen rhythms, or with the ratio: for both hands, or for one while the app plays the other. In one of the chosen keys, also where it was written in none of them.
    private func pickPiece() -> (RhythmExercise, String?, Bool)? {
        let own = settings.rhythm
        if things.isEmpty { things = own.inPieces.there.shuffled() }
        guard let thing = things.popLast(), var next = Rhythm.exercise("\(thing):\(Rhythm.piece)", level: own.level == 0 ? course.pieceLevel : Double(own.level), in: own.keys, hand: own.chosenHands.alone, metres: own.kind == .against ? [] : own.metres, not: lastPiece, tempo: Double(own.tempo), isExact: true, bending: own.bending) else { return nil }
        lastPiece = next.piece?.id
        if let key = next.piece?.key, !own.keys.contains(key), let near = own.keys.filter({ $0.isMinor == key.isMinor }).min(by: { abs($0.sharps - key.sharps) < abs($1.sharps - key.sharps) }) { next.piece!.key = near }
        return (next, nil, settings.listens)
    }

    /// Plays what the app has to play in an exercise from a tick on: all of it, or the other hand's part.
    private func perform(_ number: Int, from tick: Int) {
        let passage = passages[number], notes = passage.piece.notes
        let isOther = passage.tapping != nil || passage.settings.options.accompanied
        let own = notes.indices.filter { passage.spare?.step.sounds == true && !passage.spare!.counts($0) && notes[$0].key > 0 && notes[$0].end > notes[$0].start && notes[$0].touch != .grace && notes[$0].start >= tick || isOther && notes[$0].key > 0 && notes[$0].end > notes[$0].start && notes[$0].start >= tick && (passage.tapping?.isHeard == true ? passage.isPlayed($0) : !passage.isPlayed($0)) }
        let bass = (passage.tapping?.bass ?? passage.sung).filter { $0.start >= tick }, bassist = passage.tapping?.bassist.filter { $0.start >= tick } ?? []
        // What sounds of the exercise before it may last until its end.
        let follows = sounding.contains(number - 1)
        sounding.insert(number)
        log.notice("the app plays \(own.count + bass.count + bassist.count) notes of \(passage.id, privacy: .public) at \(passage.start)")
        do {
            let from = passage.sounds(tick), drums = passage.tapping?.drums.filter { $0.tick >= tick } ?? []
            func sounding(_ key: Int, _ start: Int, _ end: Int, _ by: Sheet.Instrument = .piano) -> Sheet.Sounding {
                Sheet.Sounding(key: key, on: (passage.sounds(start) - from) * passage.tick, off: (passage.sounds(end) - from) * passage.tick, by: by)
            }
            // A stroke of the drums ends by itself.
            let beaten = drums.map { beat in
                Sheet.Sounding(key: beat.key, on: (passage.sounds(beat.tick) - from) * passage.tick, off: (passage.sounds(beat.tick) - from) * passage.tick + 0.05, velocity: Int((127 * beat.force * Double(passage.tapping!.drumming) / 100).rounded()), by: .drums)
            }
            try player.perform(own.map { sounding(notes[$0].key + passage.shift, notes[$0].start, notes[$0].end) } + bass.map { sounding($0.key, $0.start, $0.end, passage.tapping == nil || passage.spare != nil ? .singer : .piano) }
                               + bassist.map { sounding($0.key, $0.start, $0.end, .bass) } + beaten,
                               at: passage.start + from * passage.tick, follows: follows)
        } catch { log.error("sound failed: \(error, privacy: .public)") }
    }

    /// The wait after the last exercise, in which the notes that were hidden can be looked at.
    private func stay(_ passage: Passage) -> Double {
        passage.secret.isEmpty || passage.isStepwise || passage.tapping?.isHeard == true ? 0 : Double(passage.beats.span(max(0, settings.gap - 1))) * passage.tick
    }

    /// The next passage of a piece: the course names it and its key. One that cannot be engraved is left out.
    private func excerpt() -> Passage? {
        for _ in 0..<5 {
            if pace?.climb.isOver != false {
                (pace, climbing) = (nil, nil)
                guard case .climb(let own, let climb) = course.nextTurn(settings.push) else { return nil }
                (climbing, pace) = (own, (climb, own.id))
                altered = own.variation == nil && Speeds.shared.records[own.id]?.isDone == true && Int.random(in: 0..<100) < settings.playing.varied ? Sheet.Rhythm.allCases.randomElement() : nil
            }
            guard let exercise = climbing, let climb = pace?.climb, let (piece, own, _) = Pieces.shared.find(exercise.group + ":heart") else { return nil }
            let item = exercise.variation == "in" ? "\(exercise.group):in" : "\(exercise.group):\(climb.key)"
            do {
                guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
                let key = exercise.variation == "in" ? nil : MusicKey(rawValue: climb.key), hand = exercise.hand, hidden = exercise.variation == "heart" ? course.hidden(exercise) : 0
                var sheet = try Pieces.shared.sheet(item, rhythm: altered)
                let some = exercise.variation == "part" ? Speeds.shared.spot(exercise.group).map { max(0, min($0.place, sheet.bars.count - 2))..<min(sheet.bars.count, $0.place + 2) } : nil
                if let some { sheet = sheet.excerpt(some) }
                let engraving = try sheet.engraved(engraver, tolerant: true), metre = engraving.piece
                let first = key == nil ? max(0, own.bars.lowerBound - 2) : own.bars.lowerBound
                parts[passages.count] = (item, own.id, piece.name(own), piece.id, first + (some?.lowerBound ?? 0), sheet.begins, altered == nil && hand == nil && some == nil && (key == nil || key?.sharps == piece.sheet.sharps(at: own.bars.lowerBound)))
                pace?.climb.per = metre.metre.quarters
                func heading(_ tempo: Int, _ more: String?, _ isKnown: Bool) -> String {
                    let share = Double(tempo) / Double(max(1, piece.sheet.tempo))
                    let words = [key?.name ?? "within the piece", some.map { "only \(piece.sheet.name($0)), where it goes wrong" }, hidden > 0 ? hidden < 1 ? "by heart, \(Int((100 * hidden).rounded()))% of the notes hidden" : "by heart" : nil, hand.map { $0 == 0 ? "right hand alone" : "left hand alone" }, altered.map { $0.rawValue.lowercased() }, course.advice(exercise.group),
                             Passage.blank(metre.tempo(tempo) + (share < 0.995 ? ", \(Int((share * 100).rounded()))% of the piece's" : ""), unless: isKnown), more]
                    return piece.name(own) + "\n" + words.compactMap { $0 }.joined(separator: " · ")
                }
                let next = Passage(engraving.piece, settings, tempo: climb.tempo, hand: hand, caption: heading(climb.tempo, pushing(pace?.climb), true), item: item, extract: (own.id, course.subject.title, 0), strict: settings.playing.isStrict ? settings.strict : nil, heart: hidden)
                next.told = { ($0, heading($0, $1, $2), []) }
                return next
            } catch {
                log.error("passage \(item, privacy: .public): \(error, privacy: .public)")
                (pace, climbing) = (nil, nil)
            }
        }
        return nil
    }

    /// The whole piece with both hands: 95 % of the notes right as in a firm section, at four fifths of its tempo or more, and no bar in which it stood still.
    private func isThrough(_ passage: Passage, _ bars: [Int], of piece: String, stood: Bool) -> Bool {
        guard let own = self.part, own.hand == nil, let sheet = Pieces.shared[piece]?.sheet, own.bars == 0..<sheet.bars.count else { return false }
        guard !stood else { log.notice("whole piece \(piece, privacy: .public): no play-through, the music stood still"); return false }
        let all = passage.tallies(bars).compactMap(\.self), count = all.reduce(0) { $0 + $1.count }
        let right = count == 0 ? 0 : all.reduce(0) { $0 + $1.points } / Double(count), tempo = own.isFree ? passage.ownTempo ?? 0 : passage.tempo, isIt = right >= 0.95 && 5 * tempo >= 4 * sheet.tempo
        log.notice("whole piece \(piece, privacy: .public): \(Int(1000 * right)) of 1000 right, tempo \(tempo) of \(sheet.tempo): \(isIt ? "a play-through" : "none, 950 and four fifths of the tempo are asked for")")
        return isIt
    }

    /// A piece by itself: once, or again and again.
    private func whole(_ part: Part) -> Passage? {
        guard passages.isEmpty || part.repeats || pace?.climb.isOver == false, let piece = Pieces.shared[part.id] else { return nil }
        let tempo = pace?.climb.tempo ?? part.tempo, name = part.bars == 0..<piece.sheet.bars.count ? piece.title : "\(piece.title), \(piece.sheet.name(part.bars))"
        parts[passages.count] = (nil, "\(part.id)/", name, part.id, part.bars.lowerBound, [], part.hand == nil)
        do {
            guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
            let isWhole = part.bars == 0..<piece.sheet.bars.count, written = part.asPrinted && isWhole && piece.sheet.hasRepeats ? piece.sheet.writtenOut : nil
            order = written?.bars
            var sheet = written?.sheet ?? piece.sheet.excerpt(part.bars)
            if let sharps = part.sharps { sheet = try sheet.transposed(to: sharps) }
            // A loudness that is asked for takes the place of the piece's own.
            let shade = settings.playing.shade
            if shade != nil { for bar in sheet.bars.indices { sheet.bars[bar].signs?.removeAll(where: \.isLoudness) } }
            parts[passages.count]!.bars = sheet.begins
            let music = try sheet.engraved(engraver, tolerant: true).piece
            if pace != nil { pace!.climb.per = music.metre.quarters }
            func heading(_ tempo: Int, _ more: String?, _ isKnown: Bool) -> String {
                let words = [sheet.key(at: 0).name, part.hand.map { $0 == 0 ? "right hand alone" : "left hand alone" }, part.isFree ? "in free tempo" : Passage.blank(music.tempo(tempo), unless: isKnown), more]
                return name + "\n" + words.compactMap { $0 }.joined(separator: " · ")
            }
            let next = Passage(shade.map(music.shaded) ?? music, settings, tempo: tempo, hand: part.hand, caption: heading(tempo, pushing(pace?.climb), true), extract: (part.id, course.subject.title, 0), strict: part.isFree || !settings.playing.isStrict && pace == nil ? nil : settings.strict, shade: shade)
            if pace != nil { next.told = { ($0, heading($0, $1, $2), []) } }
            next.bends = piece.sheet.bends(order ?? Array(part.bars))
            log.notice("piece \(part.id, privacy: .public): \(sheet.bars.count) bars of \(piece.sheet.bars.count), \(next.bends.count) places in another tempo")
            return next
        } catch {
            log.error("piece \(part.id, privacy: .public): \(error, privacy: .public)")
            report = "This music cannot be shown"
            return nil
        }
    }

    /// Some of the exercises without signs for the loudness get those that went worst; in reading only long ones.
    private func shaded(_ piece: Piece, _ hand: Int?) -> (piece: Piece, shade: Shade?) {
        guard settings.options.dynamics != .no, !settings.options.rhythmOnly, !piece.hasLevels, Int.random(in: 0..<100) < settings.options.shaded else { return (piece, nil) }
        let hands = hand ?? settings.options.hands
        let shade = Shades.shared.next { $0.fits(piece.ticks, notesPerBeat: piece.density, hands: hands < 2 ? 1 : 2, chords: piece.hasChords) && (course.subject != .keys || $0.beats == 0 || $0.beats > 3) }
        return (shade.map(piece.shaded) ?? piece, shade)
    }

    /// What is said of an exercise of Technique when it is over.
    private func reported(_ passage: Passage, _ drill: Drill, _ share: Double) -> String {
        let even = passage.evenness(accent: drill.accent)
        figures = [passage.evenly.map { $0.problems.dropFirst(2).joined(separator: " · ") }.flatMap { $0.isEmpty ? nil : $0 }, even.time.map { "time ± \(Int($0.rounded())) ms" },
                even.loudness.map { "loudness ± \(Int($0.rounded()))" }, even.hands.map { "hands \(Int($0.rounded())) ms apart" }].compactMap { $0 }.joined(separator: " · ")
        return ["\(drill.title(in: passage.piece.key)): \(share.formatted(.percent.precision(.fractionLength(0)))) right", verdict(passage)].compactMap { $0 }.joined(separator: " · ")
    }

    /// Where a session that pushes the speed stands.
    private func tellClimb() {
        guard passages.indices.contains(playing) else { return }
        if passages[playing].isPractice { onClimb?(.init(text: "practice round")) }
        guard let climb = turns[playing].map({ runs[$0.run].climb }), !climb.isOver else { return }
        let number = climb.keys.count - climb.queue.count + 1, name = MusicKey(rawValue: climb.key).name
        onClimb?(climb.isAlone ? .init(text: "\(climb.keys.count > 1 ? name + " " : "")by itself, now \(climb.say(climb.tempo)), \(climb.isFalling ? "slower until it is perfect" : "up to \(climb.say(climb.top!))")\(climb.queue.count > 1 ? ", then \(climb.queue.count - 1) more" : "")")
            : .init(share: Double(number - 1) / Double(climb.keys.count), text: climb.keys.count > 1 ? "key \(number) of \(climb.keys.count) at \(climb.say(climb.tempo))" : "now \(climb.say(climb.tempo)), faster until the first mistake"))
    }

    private func pushing(_ climb: Climb?) -> String? {
        guard let climb else { return nil }
        if climb.isFalling { return "slower until it is perfect" }
        if let attempt = climb.attempt { return "\(climb.opens == true ? "a new key, " : climb.keys.count > 1 ? "\(climb.keys.count) keys, " : "")try \(attempt) of \(climb.tries!)" }
        if climb.keys.count == 1, climb.walls.isEmpty { return climb.missed?[climb.key].map { "below the limit of \(climb.say($0))" } ?? "faster until the first mistake" }
        return climb.isAlone ? "by itself, up to \(climb.say(climb.top!))" : "\(climb.keys.count) keys, faster until the first mistake"
    }

    /// What was not even, and in a session that pushes the speed how it goes on.
    private func verdict(_ passage: Passage) -> String? {
        let wrong = passage.evenly == nil ? 0 : passage.wrong
        let words = [wrong == 0 ? nil : "\(wrong) wrong note\(wrong == 1 ? "" : "s")"].compactMap { $0 } + (passage.evenly?.problems.prefix(2) ?? []) + [turn].compactMap { $0 }
        return words.isEmpty ? passage.evenly != nil && passage.isClean ? "clean" : nil : words.joined(separator: " · ")
    }

    /// The same of a rhythm or a progression.
    private func reported(_ passage: Passage, _ title: String, _ share: Double) -> String {
        let late = passage.lateness.map { late -> String in
            let mean = Int(late.mean.rounded())
            return (abs(mean) < 5 ? "on the beat on average" : "\(abs(mean)) ms \(mean < 0 ? "early" : "late") on average") + " · ± \(Int(late.spread.rounded())) ms"
        }
        return ["\(title): \(share.formatted(.percent.precision(.fractionLength(0)))) right", late].compactMap { $0 }.joined(separator: " · ")
    }

    /// An exercise in one of the chosen keys, some in a row in the same one: of the grade that is set, or an extract of the levels.
    private func pick() -> Passage? {
        guard var shelf else { return nil }
        defer { self.shelf = shelf }
        if shelf.hasOnlyBook { return stack?.pop().map(fromStack) }
        if series.left == 0 {
            guard let key = settings.sightKeys.filter({ "\($0.rawValue)" != series.item }).randomElement() ?? settings.sightKeys.first else { return nil }
            series = ("\(key.rawValue)", settings.perKey)
        }
        let key = MusicKey(rawValue: Int(series.item)!), low = Double(settings.levelLow) / 10, high = max(low, Double(settings.levelHigh) / 10)
        // Of a range that begins below the extracts a share by its length.
        if low < FirstSteps.end, series.left == settings.perKey || common?.swing == 0, let level = [Double.random(in: low...high)].first(where: { $0 < FirstSteps.end || high < FirstSteps.end }), let next = firstSteps(min(level, 0.99), key, item: nil) {
            return inRow(next)
        }
        let next = find(&shelf, [key] + settings.sightKeys.subtracting([key]).shuffled(), slack: 0, { _ in low...high }) { [self] in
            guard wanted.map({ $0.pace == pace(ofBook: settings.tempo, $0.metre) }) != false else { return nil }
            return stack?.pop(in: $0, metre: wanted?.metre).map(fromStack)
        }
        if let next, next.piece.key != key { series = ("\(next.piece.key.rawValue)", settings.perKey) }
        return next.map(inRow)
    }

    /// The next one of those in a row.
    private func inRow(_ next: Passage) -> Passage {
        series.left -= 1
        // Where the metre changes the next one goes on in that of the last bar.
        let last = next.piece.bar(at: next.piece.ticks).metre
        common = Common(metre: "\(last.beats)/\(last.unit)", pace: next.pace, isBook: next.grade != nil, swing: next.piece.lastSwing / 8)
        return next
    }

    /// Seconds of a tick in the book, whose tempo counts the beats of the metre.
    private func pace(ofBook tempo: Int, _ metre: String) -> Double { 60 / Double(tempo) / Double(4 * Piece.quarter / (Int(metre.split(separator: "/").last!) ?? 4)) }

    private func fromStack(_ entry: Bank.Entry) -> Passage {
        let (piece, shade) = shaded(banks[settings.grade]!.piece(entry), nil)
        return Passage(piece, settings, shade: shade)
    }

    /// The styles take turns. One that has nothing fitting leaves its turn to another, and the key to the next one of `keys`,
    /// or at last to the key with the same signature in the other mode.
    private func find(_ shelf: inout Shelf, _ keys: [MusicKey], slack: Double, _ level: (String) -> ClosedRange<Double>, hand: Int? = nil, item: String? = nil, book: (MusicKey) -> Passage?) -> Passage? {
        let first = shelf.style(), styles = [first] + shelf.styles.filter { $0 != first }.shuffled()
        shelf.isFree = isFree
        // Those in a row have the metre, the tempo and the swing of the first, where there is such a one; else at least its swing.
        if let common, series.left < perKey, !isFree, !course.isPlacing, let key = keys.first {
            (wanted, shelf.metre, shelf.swing) = (common, common.metre, common.swing)
            defer { (wanted, shelf.metre, shelf.swing) = (nil, nil, nil) }
            for search in [Shelf.Search.new, .old] {
                for style in styles {
                    if style == Shelf.book { if search == .new, common.swing == 0, let next = book(key) { return next } } else if common.pace == 60 / Double(settings.tempo) / Double(Piece.quarter),
                        let next = extract(&shelf, style, key, level(style), slack, search, hand: hand, item: item) { return next }
                }
            }
            (wanted, shelf.metre) = (nil, nil)
            for search in [Shelf.Search.new, .old] {
                for style in styles where style != Shelf.book || common.swing == 0 {
                    if let next = style == Shelf.book ? book(key) : extract(&shelf, style, key, level(style), slack, search, hand: hand, item: item) { return next }
                }
            }
        }
        for keys in [keys, keys.map(\.relative).filter { move?.modes.contains($0.isMinor) != false }] {
            for search in Shelf.Search.allCases {
                for key in keys {
                    for style in styles {
                        if let next = style == Shelf.book ? book(key) : extract(&shelf, style, key, level(style), slack, search, hand: hand, item: item) { return next }
                    }
                }
            }
        }
        log.notice("no extract in \(keys.map(\.name), privacy: .public) of \(styles, privacy: .public)")
        return nil
    }

    /// An extract as an exercise, with what it is from above it.
    private func extract(_ shelf: inout Shelf, _ style: String, _ key: MusicKey, _ level: ClosedRange<Double>, _ slack: Double, _ search: Shelf.Search, hand: Int?, item: String?) -> Passage? {
        // Transposed, one hand alone stands there alone.
        let step = move?.step, isAlone = step != nil && hand != nil
        for _ in 0..<(step?.kind == .five ? 60 : step?.isLine == true ? 20 : 5) {
            guard let index = shelf.pop(style, key: key, level: level, slack: slack, search) else { return nil }
            if let step, step.isLine, !shelf.library.isLine(index, hand.map { [$0] } ?? [0, 1], inPlace: step.kind == .five) { continue }
            do {
                let (piece, shade) = shaded(isAlone ? try shelf.library.sheet(index, in: key, alone: hand).engraved(shelf.library.engraver!, exercise: index, flows: true).piece : try shelf.library.piece(index, in: key), hand), own = shelf.library.level(index, sharps: key.sharps)
                // Some extracts leave one hand hardly anything, or lead it over to the other staff.
                if hand != nil, piece.notes.count(where: { $0.staff == hand && $0.key > 0 }) < 5 || isAlone && piece.notes.contains(where: { $0.staff != hand && $0.key > 0 }) { continue }
                // Transposed, it is as hard to read as in the key that is played.
                let played = move.map { MusicKey(rawValue: $0.there + (key.isMinor ? 22 : 7)) } ?? key, words = Scale.reading.words(shelf.level(index, sharps: played.sharps, isKnown: true))
                let parts = [key.name, step == nil ? words : words + " in \(played.name)", step?.kind == .parts ? Transposing.Step.instrument(move!.by).map { "as a part for \($0)" } : nil, isFree ? "in free tempo" : piece.tempo(settings.tempo),
                             hand.map { $0 == 0 ? "right hand alone" : "left hand alone" }, step == nil || !isAutomatic ? settings.autoKeys && course.subject == .keys && course.isPlacing ? "check-up" : nil : item.flatMap(course.remark)]
                let next = Passage(piece, settings, tempo: settings.tempo, hand: hand, caption: shelf.library.title(index) + "\n" + parts.compactMap { $0 }.joined(separator: " · "), item: item,
                               extract: (named(shelf.library.id(index)), style, own), shade: shade)
                next.difficulties = shelf.library.extracts[index].marks
                log.notice("extract \(shelf.library.id(index), privacy: .public) in \(key.name, privacy: .public): \(style, privacy: .public), level \(shelf.level(index, sharps: key.sharps)), \(level.lowerBound) to \(level.upperBound) asked, search \("\(search)", privacy: .public)")
                let library = shelf.library
                next.source = { Self.score(of: index, in: key, alone: isAlone ? hand : nil, library) }
                return next
            } catch {
                let id = shelf.library.id(index)
                log.error("extract \(id, privacy: .public) in \(key.name, privacy: .public): \(error, privacy: .public)")
            }
        }
        return nil
    }

    /// The bars of an extract.
    private static func score(of index: Int, in key: MusicKey, alone hand: Int? = nil, _ library: Library) -> Passage.Score? {
        do {
            var sheet = try library.sheet(index, in: key, alone: hand)
            let work = library.work(index), first = library.extracts[index].bar
            (sheet.title, sheet.composer) = ("\(work.composer): \(work.title)" + (first > 1 ? " (from bar \(first))" : ""), "")
            return Passage.Score(sheet: sheet)
        } catch {
            log.error("bars of \(library.id(index), privacy: .public) not read: \(error, privacy: .public)")
            return nil
        }
    }

    /// In free tempo the bars of the last extract that went wrong, once more.
    private func second() -> Passage? {
        guard !again.isEmpty else { return nil }
        let (passage, bars) = again.removeFirst()
        guard let music = passage.music, let engraver = Library.shared.engraver else { return nil }
        do {
            let sheet = music.sheet.excerpt(bars), piece = try sheet.engraved(engraver, tolerant: true).piece
            let next = Passage(piece, settings, tempo: passage.tempo, caption: (passage.caption?.split(separator: "\n").first.map(String.init) ?? sheet.title) + "\n" + [piece.key.name, "\(Work.name(bars)) once more"].joined(separator: " · "), item: passage.item, extract: (passage.id, passage.style ?? "", passage.level ?? 0))
            next.source = { Passage.Score(sheet: sheet, whole: music.sheet, first: bars.lowerBound) }
            seconds.insert(ObjectIdentifier(next))
            return next
        } catch {
            log.error("bars of \(passage.id, privacy: .public) once more: \(error, privacy: .public)")
            return nil
        }
    }

    /// Right the second time: only the reading was too slow. Wrong again: the hands cannot do it yet, and the bars become an exercise in Pieces.
    private func read(freely passage: Passage, _ share: Double) {
        let failed = passage.music.map { passage.failed(in: $0.sheet) } ?? []
        var words = [share.formatted(.percent.precision(.fractionLength(0))) + " right"] + (passage.ownTempo.map { [passage.piece.tempo($0)] } ?? [])
        if seconds.remove(ObjectIdentifier(passage)) != nil {
            if failed.isEmpty { words.append("clean the second time") } else if course.madeToday < settings.playing.made {
                passage.makeExercise()
                if let made = passage.made {
                    course.countMade()
                    words.append("wrong again: now an exercise in “Learn a piece”, \(made)")
                }
            } else { words.append("not clean yet") }
        } else {
            if settings.autoKeys, let level = passage.level { course.played(free: passage.id, level: level, marks: passage.difficulties, sharps: passage.piece.key.sharps, share: passage.fluency ?? share) } else { course.see(passage.id) }
            if let first = failed.first, let last = failed.last, passage.level != nil {
                again.append((passage, first..<last + 1))
                words.append("once more: \(Work.name(first..<last + 1))")
            }
        }
        report = words.joined(separator: " · ")
        log.notice("report \(self.report!, privacy: .public)")
    }

    /// The course names the key and the grade. An extract comes in that key at the level of its style; the book has its turn
    /// while its grade is about as hard as the extracts.
    private func choose() -> Passage {
        // In free tempo all keys are as likely: how hard the music is counts, not the step in the book.
        if series.left == 0 { series = (isFree ? course.path.filter { $0 != series.item }.randomElement() ?? course.next() : course.next(), settings.perKey) }
        let item = series.item, (grade, key) = Course.key(item)!
        if shelf!.hasOnlyBook { return inRow(fromBook(item, like: series.left < settings.perKey ? common : nil)!) }
        shelf!.fit = course.fit
        if !isFree, !settings.options.transposes, let level = course.firstLevel, let next = firstSteps(level, key, item: item) { return inRow(next) }
        let hand = isFree ? nil : course[item].hand, isShifted = settings.options.transposes, near = !isShifted && !isFree && course.isNear(grade: grade)
        guard let next = find(&shelf!, [key], slack: 0.5, { [course, isFree] in let level = isFree ? course.freeLevel : isShifted ? course.shiftedLevel : course.level($0); return max(1, level) - 0.5...max(1, level) + 0.5 }, hand: hand, item: item, book: { $0 == key && near ? self.fromBook(item, like: self.wanted) : nil })
        else { return inRow(fromBook(item)!) }
        if next.style != nil, !isFree { _ = course.takeHand(item) }
        return inRow(next)
    }

    /// A piece that is easier than all extracts.
    private func firstSteps(_ level: Double, _ key: MusicKey, item: String?) -> Passage? {
        // In a row they have one metre.
        let common = series.left < perKey && !course.isPlacing ? common : nil
        let own = (0..<30).lazy.map { _ in FirstSteps(level: level, key: key, seed: Int.random(in: 0..<1_000_000)) }.first { own in
            common.map { let time = own.sheet.time(at: 0); return "\(time.beats)/\(time.unit)" == $0.metre } != false
        } ?? FirstSteps(level: level, key: key, seed: Int.random(in: 0..<1_000_000))
        return passage(own.sheet, named(own.id), FirstSteps.style, own.stage.name, level: level, says: Scale.reading.words(level), item: item)
    }

    /// A page that no file holds as it is. `says`: how hard it is to read; a tune that is known is not read.
    private func passage(_ sheet: Sheet, _ id: String, _ style: String, _ words: String, level: Double, says: String? = nil, item: String?, tapping: Passage.Tapping? = nil) -> Passage? {
        guard let engraver = Library.shared.engraver else { return nil }
        let key = MusicKey(rawValue: sheet.sharps(at: 0) + (sheet.isMinor ? 22 : 7))
        do {
            let parts = [key.name, says, sheet.metres[0].tempo(settings.tempo), isAutomatic && course.isPlacing ? "check-up" : nil]
            let next = Passage(try sheet.engraved(engraver).piece, settings, tempo: settings.tempo, caption: "\(style): \(words)\n" + parts.compactMap { $0 }.joined(separator: " · "), item: item, extract: (id, style, level), tapping: tapping)
            next.source = { Passage.Score(sheet: sheet) }
            return next
        } catch {
            log.error("\(id, privacy: .public) in \(key.name, privacy: .public): \(error, privacy: .public)")
            return nil
        }
    }

    /// Of the book's exercises comes one that was not played yet, in whichever key, and if so set the one with the fewest
    /// notes to a beat. `like`: one that has the metre and the tempo of the one before; nothing where the tempo has to be another.
    private func fromBook(_ item: String, like: Common? = nil) -> Passage? {
        let (grade, key) = Course.key(item)!, bank = banks[grade] ?? (try! Bank(Bank.file(grade)!))
        var tempo = course.tempo(settings.tempo)
        if let like, !course.isPlacing {
            // After one of the book its tempo stays until the last in the row.
            if like.isBook { tempo = Int((60 / like.pace * pace(ofBook: 60, like.metre)).rounded()) } else if pace(ofBook: tempo, like.metre) != like.pace, wanted != nil { return nil }
        }
        let hand = course.takeHand(item)
        func left() -> [Bank.Entry] {
            func isMet(_ name: String) -> Bool { shown.contains(name) || course.isSeen(name) }
            return bank.entries.filter { $0.key == key && !isMet("\(grade)-\($0.exercise)") && Course.twin("\(grade)-\($0.exercise)").map(isMet) != true }
        }
        var entries = left()
        if entries.isEmpty {
            log.notice("the book's grade \(grade) in \(key.name, privacy: .public) is used up: all of the grade may come again")
            course.forget(grade: grade)
            shown = shown.filter { !$0.hasPrefix("\(grade)-") }
            entries = left()
        }
        if let like, !course.isPlacing {
            let same = entries.filter { $0.metre == like.metre }
            if same.isEmpty, wanted != nil { return nil }
            if !same.isEmpty { entries = same }
        }
        let entry = settings.easyFirst ? entries.min { (bank.density($0), $0.exercise) < (bank.density($1), $1.exercise) }! : entries.randomElement()!
        shown.insert("\(grade)-\(entry.exercise)")
        let (piece, shade) = shaded(bank.piece(entry), hand)
        // In 3/2 and 2/2 the half note goes at this tempo.
        let parts = [key.name, Course.words(grade), "\(tempo) \(piece.unit == 2 ? "half" : "quarter") notes a minute", hand.map { $0 == 0 ? "right hand alone" : "left hand alone" },
                     course.remark(item)]
        return Passage(piece, settings, grade: grade, tempo: tempo, hand: hand, caption: parts.compactMap { $0 }.joined(separator: " · "), shade: shade)
    }

    /// Hands the next exercise that is over to the course. One that was left alone is not counted.
    private func answer() {
        guard answered < passages.count else { return }
        let number = answered
        defer {
            (course.answers, isWaiting) = (nil, false)
            relay()
            settle()
            tellClimb()
        }
        if passages[number].isPractice {
            let passage = passages[number]
            answered += 1
            (report, figures) = ("Practice round: not graded", nil)
            log.notice("practice round \(passage.id, privacy: .public) in \(passage.piece.key.name, privacy: .public) \(passage.isFree ? "in free tempo" : "at \(passage.tempo)", privacy: .public)\(passage.isPlayed ? "" : ", not played", privacy: .public)")
            guard passage.isPlayed else { return }
            if let id = practices[number] { course.practised(id) }
            return statistics.notes.add(NoteLog.Exercise(kind: "practice round", exercise: passage.id, key: passage.piece.key.rawValue, tempo: passage.tempo, beat: Int((1 / passage.pace * 60 / Double(passage.tempo)).rounded()),
                                                         hand: passage.hand, share: nil, notes: passage.played, wrong: passage.extras.map { [Int($0.tick), $0.key, $0.staff] }, automatic: true))
        }
        passages[answered].judge()
        let passage = passages[answered], expression = passages[answered].express(touch: touch), score = passage.score, own = played[answered], part = parts[answered], beat = beaten[answered], chords = voiced[answered], sheet = led[answered]
        answered += 1
        if passage.tapping?.isHeard == true { return }
        if passage.isPlayed { log.notice("judged \(passage.id, privacy: .public): \(passage.account, privacy: .public)") } else {
            let struck = passage.played.filter { $0[3] > 0 }.count
            log.notice("not judged \(passage.id, privacy: .public): left alone, \(struck) of \(passage.played.count) notes and \(passage.extras.count) other keys, \(self.settings.leastPlayed) % asked")
            // It counted as long as it might still have been played.
            reckon()
            record()
        }
        // It counts for what it asked, whatever stands there by now.
        course.answers = questions[number]
        ask()
        if let more = expression.touch, passage.isPlayed {
            // Slowly and not far, so that playing too loud all the time does not become the measure.
            touch = min(15, max(-15, touch + 0.05 * (more - touch)))
            UserDefaults.standard.set(touch, forKey: "touch")
        }
        if let page = pages[answered - 1] {
            if let shade = passage.shade, passage.isPlayed { Shades.shared.played(shade, right: passage.loudness.right, of: passage.loudness.count) }
            return count(passage, answered - 1, page, expression.text)
        }
        if let text = expression.text, passage.isPlayed {
            report = text
            log.notice("report \(text, privacy: .public)")
        }
        guard passage.isPlayed || part != nil && part!.item == nil && score.points > 0 else { return }
        func share(_ score: (points: Double, count: Int)) -> Double { score.count == 0 ? 1 : score.points / Double(score.count) }
        let staves = (0..<2).map { share(passage.score(of: $0)) }
        log.notice("exercise \(passage.id, privacy: .public) in \(passage.piece.key.name, privacy: .public) right \(share(score)) staves \(staves, privacy: .public) tempo \(passage.tempo)")
        let loudness = passage.loudness, loud = loudness.count == 0 ? nil : Double(loudness.right) / Double(loudness.count)
        if let shade = passage.shade, passage.isPlayed { Shades.shared.played(shade, right: loudness.right, of: loudness.count) }
        turn = nil
        // One that still stood there when its exercise was put away changes nothing.
        let stood = turns[number], isDone = stood.map { runs[$0.run].climb.isOver } ?? false
        if let stood {
            let id = runs[stood.run].id, climbing = runs[stood.run].climbing
            // For a wall each turn counts, also the clean ones, and those of a smaller part.
            if !passage.isBrokenOff, let climbing, climbing.variation == nil || climbing.variation == "part" {
                let drill = played[answered - 1]?.drill, bars = part?.bars ?? []
                if let drill, drill.isDrawn {
                    let places = passage.isClean ? [] : passage.firstFaulty.compactMap { fault in drill.shape(at: fault.tick, fault.staff, in: passage.piece.key).map { (place: $0, hand: fault.staff) } }
                    for mark in drill.marks(in: passage.piece.key) { Speeds.shared.tried(climbing.group, mark, at: stood.tempo, passage.isClean, places) }
                } else {
                    // A part of a passage begins later in it, in bars of the same length.
                    let before = max(0, (part?.first ?? 0) - (Pieces.shared.find(climbing.group + ":heart")?.1.bars.lowerBound ?? 0)) * passage.piece.bar
                    let places = passage.isClean ? [] : passage.faulty.compactMap { fault -> (place: Int, hand: Int)? in
                        (drill.map { $0.origin(at: fault.tick, fault.staff, in: passage.piece.key) } ?? (bars.isEmpty ? nil : (fault.tick + before) / Wall.grid)).map { ($0, fault.staff) }
                    }
                    Speeds.shared.tried(climbing.group, stood.key, at: stood.tempo, passage.isClean, places)
                }
            }
            // In real pieces a rhythm is somewhere else each time: its wall is found in its own bars.
            if !passage.isBrokenOff, !isDone, settings.autoRhythm, let beat, !beat.exercise.starts.isEmpty {
                Speeds.shared.tried(id, stood.key, at: stood.tempo, passage.isClean, passage.isClean ? [] : passage.firstFaulty.map { (Rhythm.place($0.tick, beat.exercise.starts), $0.staff) })
            }
            if passage.isBrokenOff { turn = "stopped: \(passage.tempo) again" } else {
                // The first time of all is no record.
                let exercise = runs[stood.run].pushed, wasPlayed = Speeds.shared.best["\(id):\(stood.key)"] != nil
                turn = runs[stood.run].climb.count(passage.isClean ? .clean : .mistake, of: stood.key, at: stood.tempo, settings.push) { exercise?.name($0) ?? "" }
                let climb = runs[stood.run].climb
                if !isDone, Speeds.shared.keep(climb, of: id, clean: passage.isClean ? (stood.key, stood.tempo) : nil), wasPlayed { turn! += ", faster than ever" }
                if !isDone, let climbing, climb.isOver { course.climbed(climbing, climb) }
            }
            if !passage.isClean, !passage.isBrokenOff, let climbing, climbing.variation == nil {
                let drill = played[answered - 1]?.drill, begins = part?.bars
                let places = passage.faulty.compactMap { fault -> (place: Int, hand: Int)? in
                    (drill.map { $0.place(at: fault.tick, fault.staff, in: passage.piece.key) } ?? begins?.lastIndex { $0 <= fault.tick }).map { ($0, fault.staff) }
                }
                Speeds.shared.note(places, of: climbing.id, stood.key)
            }
            log.notice("push \(id) \(passage.isClean ? "clean" : "mistake"): \(self.turn!)\(self.runs[stood.run].climb.isOver ? "; put away" : "")")
        }
        statistics.notes.add(NoteLog.Exercise(kind: move != nil ? "transposed" : beat != nil ? "rhythm" : chords != nil ? "progression" : sheet != nil ? "lead" : own != nil ? "technique" : part == nil ? isFree ? "free" : "reading" : part!.item == nil ? "piece" : "passage", exercise: passage.id, key: passage.piece.key.rawValue, tempo: passage.tempo,
                                              beat: Int((1 / passage.pace * 60 / Double(passage.tempo)).rounded()), hand: passage.hand, share: share(score), notes: passage.played,
                                              wrong: passage.extras.map { [Int($0.tick), $0.key, $0.staff] }, uneven: passage.evenly?.problems, even: passage.evenShare, figures: move == nil ? passage.figures() : nil, shade: passage.shade?.id ?? (loud == nil ? nil : "signs"), shaded: loud, automatic: isAutomatic))
        if let part {
            let shares = passage.shares(part.bars), slow = self.part?.isFree == true ? passage.hesitations(part.bars) : shares.map { _ in false }
            // In its own key each bar's result is kept with the piece; bars that were not reached say nothing.
            if part.isOwn {
                let place = { (bar: Int) in self.order.map { $0.indices.contains(bar) ? $0[bar] : bar } ?? part.first + bar }
                if self.part?.isFree == true {
                    // Of a bar that was played twice the first time counts for the curve.
                    let tempos = passage.tempos(part.bars), known = Dictionary(tempos.indices.map { (place($0), tempos[$0]) }) { a, _ in a }
                    Pieces.shared.freely = (part.piece, part.first, order == nil ? tempos : (0...(known.keys.max() ?? 0)).map { known[$0] ?? nil })
                }
                // And of both times the worse one says how firm it is.
                Pieces.shared.played(part.piece, Dictionary(shares.indices.compactMap { bar in shares[bar].map { (place(bar), Work.Play(share: $0, isSlow: slow[bar])) } }) { a, b in Work.Play(share: min(a.share, b.share), isSlow: a.isSlow || b.isSlow) })
                Repertoire.shared.worked(on: part.piece, isWhole: isThrough(passage, part.bars, of: part.piece, stood: slow.contains(true)))
            }
            if part.item != nil {
                if let turn {
                    report = reported(passage, passage.caption?.components(separatedBy: "\n").first ?? course.subject.title, share(score)) + " · \(turn)"
                    log.notice("report \(self.report!, privacy: .public)")
                }
                return
            }
            let weak = shares.indices.filter { shares[$0].map { $0 < 0.9 } ?? false || slow[$0] }.map { bar in order.map { $0.indices.contains(bar) ? $0[bar] : bar } ?? part.first + bar }.reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }.map { Pieces.shared[part.piece]?.sheet.number($0) ?? $0 + 1 }
            // An upbeat has no number.
            let numbers = weak.filter { $0 > 0 }.prefix(12).map(String.init), named = [weak.contains(0) ? "upbeat" : nil, numbers.isEmpty ? nil : "bar\(numbers.count == 1 ? "" : "s") \(numbers.joined(separator: ", "))"].compactMap { $0 }.joined(separator: " and ")
            let stood = !weak.isEmpty && shares.indices.allSatisfy { shares[$0].map { $0 >= 0.9 } ?? true }
            report = ["\(share(score).formatted(.percent.precision(.fractionLength(0)))) right", self.part?.isFree == true ? passage.ownTempo.map(passage.piece.tempo) : verdict(passage),
                      expression.text, weak.isEmpty ? nil : "\(named) again" + (stood ? ": you stopped there" : "")].compactMap { $0 }.joined(separator: " · ")
            log.notice("report \(self.report!, privacy: .public)")
            return
        }
        if course.subject == .transposing, let item = passage.item {
            report = [share(score).formatted(.percent.precision(.fractionLength(0))) + " right", passage.target.map { "in " + $0.name }, passage.isFree ? passage.ownTempo.map(passage.piece.tempo) : nil, passage.loss].compactMap { $0 }.joined(separator: " · ")
            log.notice("report \(self.report!, privacy: .public)")
            let id = String(passage.id.split(separator: ":", maxSplits: 2).last ?? "")
            // As it is written it says nothing of the step, but from now on it is a tune that is known.
            if passage.shift == 0 {
                if share(score) >= Double(settings.practiceLow) / 100, !FirstSteps.isOne(id) { LeadBook.learn(id) }
                return
            }
            // At a tempo that the course did not name; the player's own says nothing where it is too short.
            if isAutomatic { course.played(harmony: item, share: share(score), at: passage.isFree ? Double(passage.ownTempo ?? 0) : settings.transposing.fixed > 0 ? Double(passage.tempo) : nil) }
            // Without the kind and the distance: read once, it does not come in another step either.
            course.see(sheet == nil ? id : id.split(separator: ":").last.map(String.init) ?? id)
            return
        }
        if let beat {
            report = reported(passage, beat.exercise.title, share(score)) + (turn.map { " · \($0)" } ?? "")
            log.notice("report \(self.report!, privacy: .public)")
            if settings.autoRhythm, !isDone { course.played(rhythm: beat.exercise.item, beat.variation, share: share(score), staves: staves, alone: passage.hand != nil, climb: passage.isBrokenOff ? nil : stood.map { runs[$0.run].climb }) }
            return
        }
        if let chords {
            report = reported(passage, "\(chords.exercise.progression.name ?? chords.exercise.progression.title) in \(chords.exercise.key.name)", share(score))
            log.notice("report \(self.report!, privacy: .public)")
            if settings.autoHarmony, chords.variation == nil, !passage.isBrokenOff { course.tried(harmony: chords.item, at: passage.tempo, share: share(score), passage.firstFaulty.compactMap { fault in Harmony.place(chords.item, fault.tick, rounds: settings.harmony.rounds).map { ($0, fault.staff) } }) }
            if settings.autoHarmony, course.played(harmony: chords.item, chords.variation, share: share(score)) { report! += " · once more at \(passage.tempo)" }
            return
        }
        if let sheet {
            report = [reported(passage, "\(sheet.exercise.tune.title) in \(sheet.exercise.key.name)", share(score)), passage.feeling].compactMap { $0 }.joined(separator: " · ")
            course.see(Songs.mark(sheet.exercise.tune.id))
            log.notice("report \(self.report!, privacy: .public)")
            if settings.autoLeads { course.played(harmony: sheet.item, share: share(score)) }
            course.learn(sheet.exercise.tune.id, sheet.item, share: share(score))
            // The tune is known now, where it is the player's and not the app's.
            if sheet.exercise.way.group != .accompany, share(score) >= Double(settings.practiceLow) / 100, let id = passage.id.split(separator: ":").last { LeadBook.learn(String(id)) }
            if let turn = sheet.turn { course.sing(turn, share: share(score)) }
            return
        }
        if let own {
            report = reported(passage, own.drill, share(score)) + (expression.text.map { " · \($0)" } ?? "")
            log.notice("report \(self.report!, privacy: .public)")
            if isAutomatic, course.isPlacing { course.placed(drill: Drill.split(own.item)!.group, share(score)) } else if settings.autoTechnique { course.played(loudness: own.item) }
            return
        }
        if let group = pieced[answered - 1] {
            report = [share(score).formatted(.percent.precision(.fractionLength(0))) + " right", passage.loss, expression.text].compactMap { $0 }.joined(separator: " · ")
            log.notice("report \(self.report!, privacy: .public)")
            if settings.autoTechnique { course.played(loudness: passage.item!) }
            course.played(piece: group, share: share(score))
            return
        }
        if isFree { return read(freely: passage, share(score)) }
        report = [share(score).formatted(.percent.precision(.fractionLength(0))) + " right", passage.loss, expression.text].compactMap { $0 }.joined(separator: " · ")
        log.notice("report \(self.report!, privacy: .public)")
        if FirstSteps.isOne(passage.id), let level = passage.level {
            if settings.autoKeys { course.played(first: level, passage.item ?? "", share: share(score)) }
            return
        }
        if let style = passage.style, let level = passage.level {
            if settings.autoKeys { course.played(extract: passage.id, style: style, level: level, marks: passage.difficulties, passage.item ?? "", share: share(score), staves: staves, alone: passage.hand != nil, shifted: passage.shift != 0) } else { course.see(passage.id) }
            return
        }
        course.played("\(passage.grade!):\(passage.piece.key.rawValue)", passage.id, share: share(score), staves: staves,
                      alone: passage.hand != nil, tempo: passage.tempo, goal: settings.tempo, automatic: settings.autoKeys)
    }

    /// How many exercises there are from the one that is played on: as many as the page shows, and the one after them. In the automatic mode what is
    /// played decides on the first that is not there yet.
    private var ahead: Int { max(isAutomatic ? settings.autoAhead : settings.ahead, room) }

    /// The seconds until what stands on the page is played.
    private var open: Double {
        passages.indices.dropFirst(playing).reduce(0) { sum, number in
            let passage = passages[number], wait = number == playing || isFree ? 0 : pause(before: passage, after: passages[number - 1])
            // How long one in free tempo takes is not known: as long as in its tempo.
            return sum + wait + (passage.end < .infinity ? max(0, passage.end - max(passage.start, Self.now)) : passage.sounds(passage.piece.ticks) * passage.pace)
        }
    }

    /// When an exercise begins that follows another; the beats between them are its own.
    private func beginning(of passage: Passage, after last: Passage) -> Double {
        last.end + pause(before: passage, after: last)
    }

    private func pause(before passage: Passage, after last: Passage) -> Double {
        Double(passage.beats.span(gap(before: passage, after: last) + silence(before: passage, after: last) + looks(passage))) * passage.pace
    }

    /// The beats counted off between two exercises.
    private func gap(before passage: Passage, after last: Passage) -> Int {
        if passage.isFree { return 0 }
        // Counted off anew after the verdicts.
        if stops(last) { return settings.countdown }
        return passage.comesLate || passage.waits ? wait(before: passage, after: last).counted : isOnePiece(passage, after: last) ? 0 : beats(before: passage, after: last)
    }

    private func tellGap() {
        let passage = passages[playing], last = passages[playing - 1], isSame = passage.piece.key.sharps == last.piece.key.sharps && passage.shift == last.shift
        let why = passage.isFree ? "free tempo" : passage.comesLate ? "it came late" : passage.waits ? "its tempo hangs on the one before" : isOnePiece(passage, after: last) ? "it goes on as one piece" : "as set"
        log.notice("\(self.counted) beats counted before \(passage.id, privacy: .public), \(self.silence(before: passage, after: last)) silent, \(self.looks(passage)) to look: \(why, privacy: .public); set are \(isSame ? self.settings.gapSame : self.settings.gap) for \(isSame ? "the same key" : "another key", privacy: .public)")
    }

    private func beats(before passage: Passage, after last: Passage) -> Int {
        settings.beats(isSame: passage.piece.key.sharps == last.piece.key.sharps && passage.shift == last.shift, bar: passage.beats.count)
    }

    /// Without a wait the music goes on as if it were one piece, and nothing on the page parts it: no heading. What has another key signature, metre or
    /// tempo, other hands or a part for the app is counted off in any case, and also what begins within a bar that the last one does not leave open.
    private func isOnePiece(_ passage: Passage, after last: Passage) -> Bool {
        let piece = passage.piece, before = last.piece
        let end = before.bar(at: before.ticks), begin = end.number == 0 ? before.upbeat : before.begins[end.number]
        guard !stops(last), piece.key.sharps == before.key.sharps, piece.metre == (before.counted.isEmpty ? before.metre : end.metre), (before.ticks - begin + piece.upbeat) % piece.bar == 0 else { return false }
        // The next line of a page.
        if passage.follows { return passage.pace == last.pace && !passage.comesLate }
        return settings.gapSame == 0 && settings.options.look == 0 && !passage.comesLate && passage.told == nil && !passage.isPractice && !last.isPractice && !isFree && passage.pace == last.pace && passage.beat == last.beat && passage.hand == last.hand
            && passage.shift == 0 && last.shift == 0 && passage.swung.goesOn(from: last.swung) && passage.secret.isEmpty && !passage.isPerformed && !last.isPerformed
    }

    /// The silent beats before those, in which the last exercise is judged and this one is made.
    private func silence(before passage: Passage, after last: Passage) -> Int { !passage.comesLate && !passage.waits ? 0 : wait(before: passage, after: last).silent }

    /// Both together are as many as are set. For one that was not there yet three are counted in any case, if so many are set, and it takes two seconds at least.
    private func wait(before passage: Passage, after last: Passage) -> (silent: Int, counted: Int) {
        let own = beats(before: passage, after: last), second = 1 / passage.pace / Double(passage.beat)
        if !passage.comesLate {
            let judged = Int(judging(last) * second + 0.1) + 1, all = max(own, judged + 1)
            return (judged, all - judged)
        }
        let judged = Int(Self.judging * second + 0.1) + 1
        let all = max(judged + max(own - judged, min(3, own)), Int(((passage.breath ?? Self.breath) * second).rounded(.up))), counted = min(own, all - judged)
        return (all - counted, counted)
    }

    /// The seconds after which one is judged that the next one's tempo hangs on: within its first beat.
    private func judging(_ passage: Passage) -> Double { min(Self.judging, 0.7 * passage.pace * Double(passage.beat)) }

    /// The silent beats before those, to look at the exercise.
    private func looks(_ passage: Passage) -> Int { passage.follows || passage.tapping?.isHeard == true ? 0 : Int((Double(settings.options.look) / passage.pace / Double(passage.beat)).rounded(.up)) }

    /// One in free tempo has no time of its own, and nothing after it before it is over.
    private func schedule(_ passage: Passage, at start: Double) {
        guard !passage.isFree, start < .infinity else { return }
        passage.schedule(start: start, tick: passage.pace)
        // One before it may still take another tempo.
        if let number = passages.firstIndex(where: { $0 === passage }), !passages[playing...number].allSatisfy(\.hasTempo) { return }
        report(passage, from: 0)
    }

    private func report(_ passage: Passage, from next: Int) {
        let piece = passage.piece, notes = piece.notes.indices.filter { piece.notes[$0].start >= next && passage.isPlayed($0) && passage.spare?.counts($0) != false && piece.notes[$0].touch != .grace }.map { piece.notes[$0] }
        if passage.tapping?.isHeard == true { return log.notice("to hear: \(passage.id, privacy: .public) at \(passage.start)") }
        log.notice("\(passage.isPractice ? "practice round" : "exercise", privacy: .public) \(passage.id, privacy: .public) in \(piece.key.name, privacy: .public) at \(passage.start) from \(next)\(passage.caption.map { ": \($0)" } ?? "", privacy: .public)")
        if isFree || passage.isFree {
            let moments = Dictionary(grouping: notes.filter { $0.key > 0 && $0.end > $0.start }, by: \.start).sorted { $0.key < $1.key }
            for first in stride(from: 0, to: moments.count, by: 100) { log.debug("free \(moments[first..<min(first + 100, moments.count)].map { $0.value.map { "\($0.key + passage.shift)" }.joined(separator: "+") }.joined(separator: " "), privacy: .public)") }
            return
        }
        let asked = settings.options.dynamics == .no || !piece.hasLevels ? nil : Expression.asked(piece.signs, ticks: piece.ticks)
        passage.tell(notes, asked)
    }

    /// Counts the beats down, then the music begins or goes on.
    private func run() {
        // A message that waits comes before the count.
        if Notices.shared.gap() {
            if phase == .stopped { phase = .ready }
            return
        }
        silence()
        if isFree {
            // Goes on where it stood.
            if phase != .paused {
                passages[playing].free()
                report(passages[playing], from: 0)
            }
            phase = .playing
            return
        }
        if passages[playing].isFree {
            wait()
            return goOn()
        }
        let first = passages[playing], piece = first.piece, tick = first.pace, number = max(0, first.beats.number(at: Double(from)))
        let start = Self.now + settings.countWait + (phase == .paused || first.tapping?.isHeard == true ? 0 : Double(settings.options.look)) - first.sounds(from - first.beats.span(settings.countdown, before: number)) * tick
        if phase == .paused {
            let next = first.next ?? piece.ticks
            first.resume(at: next, from: from, start: start)
            report(first, from: next)
        } else {
            schedule(first, at: start)
        }
        for index in passages.indices.dropFirst(playing + 1) { schedule(passages[index], at: beginning(of: passages[index], after: passages[index - 1])) }
        click = (playing, number - settings.countdown)
        touched = Self.now
        current = row(at: from)
        (top, turned, moved, counted) = (current, 0, 0, settings.countdown)
        goOn()
    }

    /// A practice round in free tempo begins, or goes on where it stood.
    private func wait() {
        let passage = passages[playing]
        if !passage.isScheduled {
            passage.free()
            report(passage, from: 0)
        }
        // No beat is counted before what comes after it is known to begin.
        (from, counted, click) = (0, 0, (playing + 1, 0))
        if phase != .playing {
            current = row(at: passage.waiting ?? 0)
            (top, turned, moved) = (current, 0, 0)
        }
    }

    private func goOn() {
        phase = .playing
        player.startClicks(settings, with: settings.options.sings && course.subject != .spare ? .singer : settings.playsBass && [.harmony, .leads].contains(course.subject) ? .bass : nil)
        task = Task {
            while !Task.isCancelled {
                let time = Self.now
                // The keys that wait for this thread were pressed before: a note is not missed while its key does.
                await withCheckedContinuation { next in DispatchQueue.main.async { next.resume() } }
                guard !Task.isCancelled else { return }
                advance(to: time)
                try? await Task.sleep(for: .milliseconds(8), tolerance: .zero)
            }
        }
    }

    private func advance(to time: Double) {
        if isFree {
            let row = self.row(at: passages[playing].waiting ?? 0)
            if passages[playing].waiting != nil {
                if row != current { current = row }
                return reckon()
            }
            reckon()
            record()
            if stops(passages[playing]) { return halt() }
            // In reading the bars that went wrong come once more, after what stands on the page already and also when the time is over.
            if part == nil { answer() }
            while passages.count < playing + 1 + ahead, part != nil || !again.isEmpty || isOver?(open) != true, append() {}
            guard playing + 1 < passages.count else { return finish() }
            if part != nil { answer() }
            playing += 1
            passages[playing].free()
            report(passages[playing], from: 0)
            current = self.row(at: 0)
            Notices.shared.gap()
            return
        }
        stand(time)
        if stops(passages[playing]), time > passages[playing].end + max(Self.settling, stay(passages[playing])) {
            near.filter { $0.isScheduled && !$0.isFree }.forEach { $0.advance(to: time); $0.score(at: time) }
            return halt()
        }
        // The next exercise has its turn from the end of the last bar on: the cursor goes there, and the beats between them are counted.
        while playing + 1 < passages.count, time >= passages[playing].end, !stops(passages[playing]) {
            playing += 1
            from = 0
            counted = gap(before: passages[playing], after: passages[playing - 1])
            isBetween = counted > 0 || passages[playing].isFree
            tellGap()
            if passages[playing].isFree { wait() }
            tellClimb()
        }
        for number in playing...min(playing + 1, passages.count - 1) where !sounding.contains(number) && (number == playing || !stops(passages[playing])) {
            let start = number == playing ? from : 0
            if passages[number].isPerformed, passages[number].isScheduled, time > passages[number].start + passages[number].sounds(start) * passages[number].tick - 0.4 { perform(number, from: start) }
        }
        for passage in near where passage.isScheduled && !passage.isFree {
            passage.advance(to: time)
            passage.score(at: time)
        }
        while answered < playing, time > passages[answered].end + (passages[answered + 1].hasTempo ? Self.settling : judging(passages[answered])) { answer() }
        // Counted off: here a message may come, once the last note before is over.
        if isBetween, answered == playing || passages[playing - 1].next == nil {
            isBetween = false
            Notices.shared.gap()
        }
        if !stops(passages[playing]), isWaiting, playing == passages.count - 1, answered == playing, time > passages[playing].end + Self.judging {
            answer()
            guard more() else { return finish() }
        }
        if isLast, heard == nil, playing == passages.count - 1, !stops(passages[playing]), time > passages[playing].end + max(Self.settling, stay(passages[playing])) {
            return finish()
        }
        // Where there is nothing to play it is over at once.
        if passages[playing].isFree { close(passages[playing], time) }
        let own = passages[playing], tick = own.isFree ? Double(own.waiting ?? own.piece.ticks - 1) : own.written((time - own.start) / own.tick), row = self.row(at: max(from, Int(tick)))
        // The beats are those of the bars, not of the first note.
        let left = max(0, own.beats.number(at: Double(from))) - own.beats.number(at: tick)
        let beat = left > 0 && left <= counted && tick < Double(from) ? left : nil
        if beat != count { count = beat }
        if row != current { (current, turned, moved) = (row, time, time) }
        let first = turned > 0 && row > 0 && (left > 2 || time < turned + Self.look) ? row - 1 : row
        if first != top { (top, moved) = (first, time) }
        if isStill(time) { fill() }
        hide(time)
        reckon()
        sound(until: time + 0.5)
    }

    /// After a fermata the beat waits for the next key, and what comes later with it.
    private func stand(_ time: Double, isStruck: Bool = false) {
        guard passages[playing].stand(at: time, isStruck: isStruck) else { return }
        for number in passages.indices.dropFirst(playing + 1) where passages[number].isScheduled && !passages[number].isFree {
            passages[number].move(to: beginning(of: passages[number], after: passages[number - 1]))
        }
    }

    /// The exercise is over, and stops for the player's verdict; one that was left alone, or broken off, is not asked about: there the next one is counted
    /// off, unless it was a pause that came.
    private func halt(goesOn: Bool = true) {
        let own = passages[playing]
        record()
        while answered < playing { answer() }
        phase = .paused
        end()
        near.forEach { $0.letGo(at: Self.now) }
        own.open(to: own.piece.ticks)
        (from, hidden, isBetween, asked) = (0, 0, false, own)
        (current, top) = (row(at: 0), row(at: 0))
        guard own.isPlayed, !own.isBrokenOff else {
            own.isWithheld = false
            answer()
            reckon()
            return next(runs: goesOn)
        }
        verdict.ask(course.subject, settings, .init(places: own.places) { [self] in
            own.isWithheld = false
            own.judge()
            let text = own.express(touch: touch).text, score = own.score, share = score.count == 0 ? 1 : score.points / Double(score.count)
            (report, figures) = ([share.formatted(.percent.precision(.fractionLength(0))) + " right", own.loss, text].compactMap { $0 }.joined(separator: " · "), nil)
            var judged = own.judged
            judged.count = { [weak self] mine in
                guard let self, answered == playing, asked === own else { return }
                if let mine { own.overrule(mine) }
                answer()
                reckon()
                if mine != nil { record() }
            }
            return judged
        } goOn: { [weak self] in self?.next() })
    }

    /// After a stop the next one is counted off as the first one was.
    private func next(runs: Bool = true) {
        asked = nil
        if isFree {
            guard part != nil || !again.isEmpty || isOver?(open) != true, append() else { return finish() }
        } else if playing + 1 == passages.count, isLast || !more() { return finish() }
        (playing, from, phase) = (playing + 1, 0, .ready)
        (current, top) = (row(at: 0), row(at: 0))
        tellClimb()
        fill()
        if runs { run() }
    }

    /// The last exercise is over.
    private func finish() {
        record()
        answer()
        course.waiting = []
        log.notice("\(self.course.subject.rawValue) stops after \(self.answered) exercises: the last one is over")
        phase = .stopped
        end()
        onEnd?()
    }

    /// Each bar disappears as it begins, or some beats before.
    private func hide(_ time: Double) {
        guard settings.options.hidesPlayed, !passages[playing].isFree else { return }
        let passage = passages[playing], piece = passage.piece, tick = passage.written((time - passage.start) / passage.tick) + Double(settings.options.hideBeats * passage.beat)
        let now = tick < 0 ? 0 : passage.bars.first { $0 > Int(tick) } ?? piece.ticks
        if now != hidden { hidden = now }
    }

    /// An exercise that is over and was left alone counts for nothing, as `answer` has it.
    private func isLeft(_ number: Int) -> Bool {
        number < answered && !passages[number].isPlayed && !(parts[number].map { $0.item == nil } == true && passages[number].score.points > 0)
    }

    private func reckon() {
        while settled.passages < playing - 1 {
            let score = isLeft(settled.passages) ? (points: 0, count: 0) : passages[settled.passages].score
            count(settled.passages, in: &tallies)
            settled = (settled.passages + 1, settled.points + score.points, settled.count + score.count)
            record()
        }
        let open = (settled.passages...min(playing + 1, passages.count - 1)).filter { !isLeft($0) }.map { passages[$0].scoreShown }
        let count = open.reduce(settled.count) { $0 + $1.count }
        let share = count == 0 ? nil : open.reduce(settled.points) { $0 + $1.points } / Double(count)
        if share != accuracy { accuracy = share }
    }

    /// By key, in Technique and for passages by what is played.
    private func count(_ number: Int, in tallies: inout [String: Tally]) {
        // A tune as it is written, before it is moved.
        if course.subject == .transposing && passages[number].shift == 0 || isLeft(number) { return }
        let passage = passages[number], score = passage.score, step = course.subject == .transposing ? passage.item : nil
        let own: String? = pages[number]?.item ?? beaten[number]?.exercise.item ?? voiced[number].map { Harmony.group($0.item) } ?? led[number].map { Leads.group($0.item) }
        let other: String? = own ?? played[number].map { "\($0.drill.material):\($0.drill.form.short)" } ?? pieced[number] ?? parts[number]?.name
        let item = step ?? other ?? "\(passage.piece.key.rawValue)"
        if score.count > 0 { tallies[item] = tallies[item, default: Tally()] + Tally(points: score.points, count: score.count) }
    }

    /// The statistics as they stand; what is still open replaces what it counted before.
    private func record() {
        var all = tallies
        for number in min(settled.passages, playing)...min(playing + 1, passages.count - 1) { count(number, in: &all) }
        statistics.set(home, all)
    }

    /// Hands the beats up to a time to the player. Those before an exercise always sound.
    private func sound(until time: Double) {
        while click.passage < passages.count {
            // The first beat after a round in free tempo is known when that is over.
            guard passages[click.passage].isScheduled, !passages[click.passage].isFree else { return }
            let passage = passages[click.passage], piece = passage.piece, beat = passage.beats[click.beat], tick = beat.tick
            guard tick < piece.ticks else {
                if stops(passage) { return }
                guard click.passage + 1 < passages.count, passages[click.passage + 1].hasTempo else { return }
                click = (click.passage + 1, -gap(before: passages[click.passage + 1], after: passage))
                continue
            }
            let at = passage.start + passage.sounds(tick) * passage.tick, stop = passage.fermatas.first ?? .max
            guard at < time, tick < stop else { return }
            let before = tick < (click.passage == playing ? from : 0), bars = settings.options.clickBars + settings.options.silentBars
            let bar = (piece.begins.lastIndex { $0 <= tick } ?? 0) - (piece.upbeat > 0 ? 1 : 0)
            let silent = settings.options.silentBars > 0 && bar >= 0 && bar % bars >= settings.options.clickBars
            let isLeft = !beat.isStrong && passage.tapping.map { own in own.isSparse && own.bends.contains { tick > $0.start && tick < $0.end } } ?? false
            // Those between two exercises that passed while the first one was judged are left out.
            // The drums have the beat, once they are there.
            if before || settings.metronome && !silent && !isLeft && !(tick >= 0 && passage.tapping?.drums.isEmpty == false), !passage.comesLate || at > time - 0.5 {
                player.click(at: at, strong: beat.isStrong)
                for own in passage.ticks(after: click.beat, settings) where own < stop { player.click(at: passage.start + passage.sounds(own) * passage.tick, strong: false, between: true) }
            }
            click.beat += 1
        }
    }
}
