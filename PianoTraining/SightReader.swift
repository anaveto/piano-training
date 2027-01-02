import AVFoundation
import Observation

/// Sight reading, Technique and all else that is played from the page: exercises follow each other without end at a steady beat, and each key is judged against them.
@MainActor @Observable
final class SightReader {
    var verdict = OwnVerdict()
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
        let id: String, bars: Range<Int>
        var tempo: Int
        var sharps: Int?, hand: Int?
        /// No beat, and the player says when it is over; again and again.
        var isFree = false, repeats = false
        /// Again and again, faster when it is clean; `anyway`: also when that had its turn today.
        var pushes = false, anyway = false
        /// With the repeats, endings and jumps of the page.
        var asPrinted = false
        /// Pushed no further than to this tempo.
        var most: Int?
        /// Some beats more than its bars: the notes that begin from this tick of the bar before them on, and up to this one of the bar after them.
        var from: Int?, to: Int?
        /// The step of "Learn it step by step"; and one hand by itself as both were too hard (PieceLevels.swift).
        var stage: PieceTurns.Kind?, isAlone = false
        /// One that is to get faster and had its turn today comes at the last tempo that was clean, again and again.
        @MainActor static func steady(_ own: Part) -> Part {
            guard own.pushes, Speeds.shared.rests(own.speed, 0) else { return own }
            var own = own
            (own.tempo, own.pushes, own.repeats) = (Speeds.shared.last[own.speed + ":0"]?.tempo ?? own.tempo, false, true)
            return own
        }
        /// The passage in the record of the fastest tempos.
        var speed: String { "\(id)/\(bars.lowerBound)-\(bars.upperBound):\(sharps.map(String.init) ?? "own"):\(hand ?? 2)" }
    }

    private(set) var phase = Phase.stopped
    private(set) var rows: [Row] = []
    /// The number of the row that is played now, or that is counted off: the one at the top of the page.
    private(set) var current = 0
    /// The count-off to the next exercise has begun, and no message had its turn there yet.
    @ObservationIgnored private var isGap = false
    /// When the page began to scroll last.
    @ObservationIgnored private var moved = 0.0
    /// Where the app plays an exercise before the user does.
    private(set) var turn: Turn?
    var takesTurns: Bool { rows.contains { $0.passage.tapping?.isHeard == true } }
    private(set) var strays = 0
    /// The beats left of the countdown, and from how many it counts.
    private(set) var count: Int?
    @ObservationIgnored private(set) var counted = 0
    /// The share of what was judged since the start that was right: green 1, yellow a half, red 0.
    private(set) var accuracy: Double?
    @ObservationIgnored private(set) var width = 1.0
    @ObservationIgnored private(set) var passages: [Passage] = []
    @ObservationIgnored private(set) var playing = 0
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
    @ObservationIgnored private var skills: [Rhythm.Work] = []
    /// The chosen rhythms that are still to come in real pieces.
    @ObservationIgnored private var things: [String] = []
    @ObservationIgnored private var heard: Passage?
    /// The extract that Rhythm took last.
    @ObservationIgnored private var lastPiece: String?
    @ObservationIgnored private var beaten: [Int: (exercise: RhythmExercise, variation: String?, isPushed: Bool)] = [:]
    /// Of Progressions: the chosen ones still to come, and what each exercise is.
    @ObservationIgnored private var chords: [Harmony.Work] = []
    /// The progression in free tempo that is at hand: it stays until its chords were right, or until it came as often as one may on a day.
    private struct Sought { let item: String, variation: String?, start: Int; var misses = 0, isOver = false }
    @ObservationIgnored private var sought: Sought?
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
    /// What is heard and played by ear: what each exercise is and the how manieth time it comes, what comes once more, the chosen ones still to come, the keys in turns, and what was asked.
    /// `stays`: it has a beat, and is new music, which stays until enough of it is right (AtSight).
    /// `isLoose`: the player wants it without the beat.
    private struct Asked { let question: Question, sheet: Sheet, tempo: Int; var time = 1, isNew = false, stays = false, isLoose = false }
    @ObservationIgnored private var asked: [Int: Asked] = [:]
    @ObservationIgnored private var repeated: Asked?
    /// A row that EarTrainer hands over: the only question of this session. The first answers since `enter`.
    @ObservationIgnored private var given: Asked?
    /// It asks for EarTrainer, which draws each question itself: what is drawn may be a whole tune, which is not asked here.
    @ObservationIgnored private var isAsked = false
    private(set) var score = Score()
    private var asksByEar: Bool { [.byEar, .notes].contains(course.subject) }
    /// What is looked for in free tempo has no beat, and what the app plays of it has no ticks.
    private var ticksByEar: Bool { settings.earMetronome && !(asksByEar && settings[quiz: course.subject].isFree) }
    @ObservationIgnored private var deck: [String] = []
    @ObservationIgnored private var keys = KeyDeck()
    @ObservationIgnored private var phrases: Set<String> = []
    @ObservationIgnored private var sounding: Set<Int> = []
    @ObservationIgnored private var struck: [Int: Double] = [:]
    /// The same of passages and pieces: the passage as the course names it, or nothing; the piece, its first bar here, and where the bars begin.
    @ObservationIgnored private var parts: [Int: (item: String?, excerpt: String, name: String, piece: String, first: Int, bars: [Int], isOwn: Bool, pages: [Int])] = [:]
    @ObservationIgnored private var part: Part?
    /// As it was begun: "Too easy" and "Too hard" change the one at hand.
    @ObservationIgnored private var top: Part?
    /// Its movements; the one at hand, and the number on the page with which it began. The next one comes when this one is over and the player begins it.
    @ObservationIgnored private var movements: [Part] = []
    @ObservationIgnored private var movement = 0
    @ObservationIgnored private var begun = 0
    /// One is over, and the next one waits.
    private(set) var isBetween = false
    /// Those that were a play-through, and the tempo of each bar that was played freely.
    @ObservationIgnored private var through: Set<Int> = []
    @ObservationIgnored private var freed: [Int: Double?] = [:]
    /// No beat, and each passage goes on until the player is done with it. In Sight reading the bars that went wrong come once more, and what goes wrong again becomes an exercise.
    @ObservationIgnored private(set) var isFree = false
    /// These come after what stands on the page already; `seconds`: the exercises that they became.
    @ObservationIgnored private var again: [(passage: Passage, bars: Range<Int>)] = []
    @ObservationIgnored private var seconds: Set<ObjectIdentifier> = []
    /// An exercise that is worked, and how far it is. Only the last one can be open: the next begins when it is put away.
    private struct Run {
        var climb: Climb
        let id: String
        var pushed: Technique.Exercise?, climbing: Course.Exercise?, beating = "", altered: Sheet.Rhythm?
    }
    @ObservationIgnored private var runs: [Run] = []
    /// By the number on the page: to which of them a round belongs.
    @ObservationIgnored private var turns: [Int: Int] = [:]
    /// The one that the next exercise belongs to.
    @ObservationIgnored private var pace: (climb: Climb, id: String)?
    /// New music, each passage until enough of it is right; which of them those on the page are; and the rounds of the last one that are to come, with the number of the one that they repeat.
    @ObservationIgnored private(set) var readings: [AtSight] = []
    @ObservationIgnored private(set) var read: [Int: Int] = [:]
    @ObservationIgnored private var rounds: [(passage: Passage, of: Int)] = []
    /// An exercise that the player plays in free tempo although it has a beat: its number on the page, how often it was played so, and what comes once more; the round with the beat that it
    /// takes the place of, which is none after the last mistake of the day; and the climb and the new music that this belongs to.
    private struct Loose { var number: Int; let timed: Passage?, run: Int?, reading: Int?; var times = 0, next: Passage? }
    private var loose: Loose?
    /// The player changed a setting on the page of the exercise, and it is to be kept.
    @ObservationIgnored var onSetting: ((@escaping (inout Settings) -> Void) -> Void)?
    /// The tempos that the player set for exercises of Technique that are not worked up a ladder, by what they are, in notes a minute.
    @ObservationIgnored private var handSpeeds: [String: Double] = [:]
    /// Of a check-up: what each exercise asks.
    @ObservationIgnored private(set) var questions: [Int: Placement.Question] = [:]
    /// Whether another one comes, or which, only the answers tell that are still to come.
    private var isWaiting = false
    /// The round that decides has a mistake: free tempo follows, and nothing is counted off.
    private var comesFree = false
    /// The rhythm or progression that is pushed, with the form in which it comes: "eighths:1~one".
    @ObservationIgnored private var beating = ""
    @ObservationIgnored private var pushed: Technique.Exercise?
    /// In the automatic mode of Technique and Pieces: the exercise that is at work.
    @ObservationIgnored private var climbing: Course.Exercise?
    /// By the number on the page: the practice rounds, and what each of them is for.
    @ObservationIgnored private var practices: [Int: String] = [:]
    /// The exercises of this session that had theirs.
    @ObservationIgnored private var begins: Set<String> = []
    /// The count-off before a round in free tempo: when that begins, and the beat to sound next, negative before it. By the number on the page: how long such a round was played.
    @ObservationIgnored private var opening: (at: Double, beat: Int)?
    /// The beat that sounded at the end of a round, as the first one before the next, which has this number.
    @ObservationIgnored private var ended: Int?
    @ObservationIgnored private var free: [Int: (since: Double?, spent: Double)] = [:]
    /// The time of a check-up is counted from here on; nothing in a pause.
    @ObservationIgnored private var since: Double?
    /// The time before it that no key was pressed in.
    @ObservationIgnored private var kept = 0.0
    /// The rhythm in which a passage comes that is done.
    @ObservationIgnored private var altered: Sheet.Rhythm?
    @ObservationIgnored private var exercises: [Technique.Exercise] = []
    /// Technique, and a piece by itself: how the last exercise went.
    private(set) var report: String?
    /// Its figures: said only while the music rests.
    private(set) var figures: String?
    @ObservationIgnored private var climbed: String?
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
    @ObservationIgnored private(set) var answered = 0
    @ObservationIgnored private var shown: Set<String> = []
    /// After the end of an exercise its last notes may still be held or late.
    private static let settling = 1.0
    /// Seconds at least between two exercises where the second one waits for the first one to be judged, and until it is.
    private static let breath = 2.0, judging = 0.6
    /// Seconds from the end of an exercise until the app plays the next one, in which it is judged; and until it plays once more what it was asked for.
    private static let rest = 0.8, lead = 0.1
    /// As they are used here, and as they were given.
    @ObservationIgnored private var settings = Settings()
    @ObservationIgnored private var handed = Settings()
    /// What was still to come when each exercise was made: with it that is taken off the page again.
    private struct Decks {
        let drills: [(drill: Drill, key: MusicKey)], skills: [Rhythm.Work], things: [String], lastPiece: String?, chords: [Harmony.Work], sheets: [(way: LeadWay, style: Style?, sharps: Int, tune: LeadBook.Place?, turn: Together.Turn?)], recent: [LeadBook.Place]
        let stack: Stack?, shelf: Shelf?, shelves: [SpareStep: Shelf], moves: [String: Shelf], move: (item: String, step: Transposing.Step, sharps: Int, by: Int, there: Int, isMinor: Bool, modes: Set<Bool>)?, series: (item: String, left: Int), common: Common?, shown: Set<String>
        let exercises: [Technique.Exercise], runs: Int, again: [(passage: Passage, bars: Range<Int>)], loudness: Course.Loudness?, repeated: Asked?, deck: [String], keys: KeyDeck
        let rounds: [(passage: Passage, of: Int)]
        let sung: Int, following: [(index: Int, key: MusicKey, step: SpareStep, shift: Int)], toPlay: [(passage: Passage, page: Page)], sought: Sought?
    }
    private var decks: Decks {
        get { Decks(drills: drills, skills: skills, things: things, lastPiece: lastPiece, chords: chords, sheets: sheets, recent: recent, stack: stack, shelf: shelf, shelves: shelves, moves: moves, move: move, series: series, common: common, shown: shown, exercises: exercises, runs: runs.count, again: again, loudness: course.loudness, repeated: repeated, deck: deck, keys: keys, rounds: rounds, sung: sung, following: following, toPlay: toPlay, sought: sought) }
        set {
            (drills, skills, chords, sheets, recent, stack, shelf) = (newValue.drills, newValue.skills, newValue.chords, newValue.sheets, newValue.recent, newValue.stack, newValue.shelf)
            (things, lastPiece, shelves, moves, move) = (newValue.things, newValue.lastPiece, newValue.shelves, newValue.moves, newValue.move)
            (sung, following, toPlay) = (newValue.sung, newValue.following, newValue.toPlay)
            (series, common, shown, exercises, again) = (newValue.series, newValue.common, newValue.shown, newValue.exercises, newValue.again)
            (course.loudness, repeated, deck, keys, rounds, sought) = (newValue.loudness, newValue.repeated, newValue.deck, newValue.keys, newValue.rounds, newValue.sought)
        }
    }
    @ObservationIgnored private var before: [Int: Decks] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Where the music began or goes on in the passage `playing`, in ticks; the countdown comes before it.
    @ObservationIgnored private(set) var from = 0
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
    /// A round in free tempo runs: it has no end but the player's word, `done()`.
    private(set) var asksDone = false
    /// Not all of its notes were struck in order yet: until then the pedal pauses, as in any other round, and only after that it says that the round is over.
    private(set) var awaitsNotes = false
    /// What was heard is looked for, or sounds before that: at the player's word it is heard once more, `replay()`. Nobody has to say that it is found.
    private(set) var asksAgain = false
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

    static var now: Double { Clock.now }

    /// The player says first how an exercise went: each stops at its end, and the next one is counted off once both verdicts were seen.
    private var asksOwn: Bool { settings.asksVerdict(course.subject) }
    /// Not in free tempo: nothing is judged there, and of what is looked for by ear each key says at once whether it was right.
    func stops(_ passage: Passage) -> Bool { asksOwn && !passage.isBefore && !isFree && !passage.isFree }
    /// The exercise whose verdicts are given.
    private(set) var atVerdict: Passage?
    /// "Play it anyway": the passages that were played so already.
    private var had: Set<String>? { course.anyway ? course.skipped : nil }

    /// Begins a session with the first exercises ahead. `anyway`: with those that had their turn today.
    func start(_ settings: Settings, waiting: Bool, part: Part? = nil, anyway: Bool = false) {
        guard phase == .stopped else { return }
        isToWait = waiting
        // The first piece is being drawn: then it begins so.
        if coming != nil { return }
        (drawn, vain) = (nil, [])
        course.anyway = anyway
        log.notice("\(self.course.subject.rawValue) starts\(waiting ? ", waits for the pedal" : "")\(part.map { ": \($0.id)" } ?? "")")
        (self.part, top) = (part, part)
        take(settings)
        width = Double(Engraver.width * Engraver.space)
        guard stock() else { return }
        // SwiftUI may hand the reader of the session before to a new one.
        rows = []
        passages = []
        (playing, from, current, isLast, atVerdict) = (0, 0, 0, false, nil)
        settled = (0, 0, 0)
        accuracy = nil
        tallies = [:]
        home = Area(subject: course.subject, part: part?.id ?? course.focus ?? "").home
        if given == nil {
            statistics.begin(home)
            course.begin(SkillMap.shared.gaps(course.subject))
        }
        shelf?.favour(course.gaps)
        loosen()
        (again, seconds, before) = ([], [], [:])
        (answered, shown, series.left, hidden, kept) = (0, [], 0, 0, 0)
        // What a question of Notes and chords by ear brought stands there while the next one is asked.
        (drills, played, parts, report, figures) = ([], [:], [:], given == nil ? nil : report, nil)
        (runs, turns, questions, isWaiting) = ([], [:], [:], false)
        (readings, read, rounds) = ([], [:], [])
        (practices, begins, opening, ended, free, loose, handSpeeds) = ([:], [], nil, nil, [:], nil, [:])
        movements = part.map { part in Pieces.shared[part.id].map { part.movements(of: $0.sheet) } ?? [part] } ?? []
        (movement, begun, isBetween, through, freed) = (0, 0, false, [], [:])
        guard climbs() || turnToNext() else { return }
        exercises = worksTechnique ? settings.technique.exercises.filter { !anyway || $0.climb(settings.technique, settings.push) == nil }.reversed() : []
        (skills, things, heard, beaten, sounding, struck) = ([], [], nil, [:], [], [:])
        chords = course.subject == .harmony && !settings.autoHarmony ? settings.harmony.works.filter { settings.harmony.waits || !anyway || $0.climb(settings.harmony.tempo, settings.push) == nil }.reversed() : []
        sought = nil
        (voiced, facts) = ([:], [:])
        (pages, following, toPlay, went, shelves, choosing, moves, move) = ([:], [], [], ([], .init(), []), [:], nil, [:], nil)
        (asked, repeated, deck) = ([:], nil, [])
        layOut()
        if passages.isEmpty, coming == nil { log.notice("\(self.course.subject.rawValue, privacy: .public) does not begin: no exercise") }
    }

    /// The first exercises are laid out, and it begins, or stands ready.
    private func layOut() {
        while passages.count < ahead, more() {}
        if coming != nil { return coming!.then = { [weak self] in
            guard let self else { return }
            layOut()
            // Nothing else fits: whoever waits for it goes on.
            if passages.isEmpty, coming == nil { onEnd?() }
        } }
        guard !passages.isEmpty else { return report = report ?? (settings.room.isWhole ? nil : settings.room.nothing) }
        tellClimb()
        if isToWait { phase = .ready } else { run() }
    }
    /// It stands ready until it is told to begin.
    @ObservationIgnored private var isToWait = false

    /// The next whole piece while it is drawn: what is made of it, and what waited for it. Nothing else comes meanwhile.
    private var coming: (page: PageDrawing, made: (Piece) throws -> Passage?, then: () -> Void)?
    /// It is drawn and not on the page yet.
    @ObservationIgnored private var drawn: Passage?
    /// The whole pieces that are being drawn or were drawn in vain, by their number: none of them is looked for again.
    @ObservationIgnored private var vain: Set<Int> = []
    /// What is changed now needs the next one at once.
    @ObservationIgnored private var isAtOnce = false
    /// The first one is being drawn.
    var isOpening: Bool { phase == .stopped && coming != nil }

    /// It is drawn: it comes, or another one where it does not fit, and what waited goes on.
    private func takeDrawn() {
        guard let own = coming else { return }
        coming = nil
        do { drawn = try own.made(own.page.piece.get()) } catch { log.error("a whole piece does not come: \(error, privacy: .public)") }
        own.then()
    }

    /// Before anything else is done with the session, what is being drawn comes.
    private func settle() {
        while coming != nil { takeDrawn() }
        if drawn != nil, phase == .playing { fill() }
    }

    /// A movement that is pushed begins its climb; not where it had its turn today.
    /// It ends at 120 beats a minute, a real piece that is faster at its own tempo, and one that the user begins faster there.
    private func end(_ own: Part) -> Int {
        if let most = own.most { return max(own.tempo, most) }
        let work = Pieces.shared[own.id], metre = work?.sheet.time(at: own.bars.lowerBound), real = work?.isExercise == true ? 0 : Int((work?.sheet.speed(at: own.bars.lowerBound) ?? 0).rounded())
        return max(own.tempo, real, Int((Double(Climb.fastest) * (metre.map { Piece.quarters($0.beats, $0.unit) } ?? 1)).rounded()))
    }
    private func climbs() -> Bool {
        guard movements.indices.contains(movement), case let own = movements[movement], own.pushes, !own.isFree else { return true }
        let most = end(own)
        guard let climb = Speeds.shared.climb(own.speed, [0], start: own.tempo, most: most, limit: Climb.unlimited, least: min(settings.playing.slowest, own.tempo), reads: reads, settings.push)
            ?? (own.anyway ? Speeds.shared.climb(anyway: own.speed, [0], start: own.tempo, most: most, limit: Climb.unlimited, least: min(settings.playing.slowest, own.tempo), had: course.skipped, settings.push) : nil) else { log.notice("\(own.speed, privacy: .public) does not begin: it had its turn today"); return false }
        runs.append(Run(climb: climb.begun(reads: reads), id: own.speed))
        return true
    }

    /// The movement at hand goes up from this tempo.
    private func climbs(from tempo: Int) {
        let own = movements[movement]
        guard own.pushes, !own.isFree else { return }
        runs.append(Run(climb: Climb(day: Speeds.shared.today(), start: tempo, most: end(own), limit: Climb.unlimited, least: min(settings.playing.slowest, tempo), reads: reads, settings.push), id: own.speed))
    }

    /// Another movement comes after the one at hand: again and again, the first one after the last.
    private var hasNext: Bool { movement + 1 < movements.count || movements.count > 1 && part?.repeats == true && part?.pushes != true }
    private func turnToNext() -> Bool {
        while hasNext {
            movement = (movement + 1) % movements.count
            (begun, isLast, isWaiting) = (passages.count, false, false)
            if climbs() { return true }
        }
        return false
    }

    /// The settings as they hold here.
    private func take(_ settings: Settings) {
        (handed, self.settings) = (settings, settings)
        Library.shared.reach = settings.handReach
        if course.subject == .keys, settings.readsWhole || course.readsWhole { Library.wholes.reach = settings.handReach }
        Expression.usual = settings.levels.map(Double.init)
        // What is set for reading alone does not hold elsewhere; Pieces have options of their own.
        if course.subject != .keys { self.settings.options = course.subject == .passages ? settings.playing.options : course.subject == .spare ? settings.spare.options : Options(dynamics: settings.technique.dynamics) }
        if course.subject == .transposing { (self.settings.options.transposes, self.settings.options.dynamics) = (true, .no) }
    }

    /// Whether the music waits for the notes, and what does not go with that.
    private func loosen() {
        isFree = part?.isFree == true || course.subject == .keys && !course.isPlacing && (settings.readsFree || course.readsFree) || course.subject == .technique && !settings.autoTechnique && settings.technique.isFree
        if isFree, part == nil { (settings.options.rhythmOnly, settings.options.accompanied, settings.options.transposes, settings.options.hidesPlayed, settings.options.sings, settings.options.look) = (false, false, false, false, false, 0) }
    }

    /// The grade of the book that is chosen by hand, and how many further on "Too easy" and "Too hard" have led.
    private var grade: Int { course.swaps.grade(settings.grade) }

    /// What there is to read by the settings: extracts and the book, or whole pieces. Where none of these can come Automatic practice goes on with extracts.
    private func stock() -> Bool {
        isWhole = asksWhole
        guard course.subject == .keys else { return true }
        if isWhole {
            shelf = Shelf(wholes: settings, seen: course.seen)
            if !shelf!.isEmpty { return true }
            log.notice("no whole piece of up to \(self.settings.wholeMost) s in what is chosen")
            guard leavesWhole() else { return false }
        }
        do {
            shelf = Shelf(settings.reading, .shared, hasBook: Bank.isThere, seen: course.seen)
            if settings.reading.hasBook {
                for grade in settings.autoKeys ? Course.grades : [grade] where banks[grade] == nil {
                    guard let file = Bank.file(grade) else { throw CocoaError(.fileNoSuchFile) }
                    banks[grade] = try Bank(file)
                }
            }
            if !settings.autoKeys,   // no fault: by itself nothing is taken from the pile
               settings.reading.hasBook { stack = Stack(banks[grade]!, keys: settings.sightKeys, perKey: settings.perKey, lies: lies) }
            guard !shelf!.isEmpty else { throw CocoaError(.fileNoSuchFile) }
            return true
        } catch {
            log.error("no exercises: \(error, privacy: .public); \(self.settings.autoKeys ? "automatic" : "grade \(self.settings.grade)", privacy: .public), \(self.shelf?.library.extracts.count ?? 0) extracts, the book \(self.settings.reading.hasBook ? "on" : "off", privacy: .public)")
            return false
        }
    }

    /// Whole pieces come, each a movement at a time.
    private(set) var isWhole = false
    /// Whether they are to come now: a check-up asks with extracts. It begins after the shelf was filled, and ends while music stands on the page.
    private var asksWhole: Bool { course.subject == .keys && !isCheckUp && (settings.readsWhole || course.readsWhole) }
    /// Automatic practice had asked for them, and there is none: extracts take their place.
    private func leavesWhole() -> Bool {
        guard isWhole, course.readsWhole, !settings.readsWhole else { return false }
        course.takeExtracts()
        isWhole = false
        return true
    }

    /// An exercise of the book lies on the keyboard in use.
    private func lies(_ entry: Bank.Entry) -> Bool {
        settings.room.isWhole ||   // no fault: there all of them lie, and none is looked at
            banks[grade]!.piece(entry).lies(on: settings.room, settings.options)
    }

    /// The settings were changed while an exercise stands open. It goes on, or comes again whole where it is judged, heard or counted off by other rules, or
    /// gives its place to another one where the settings no longer ask for it; what stands after it is made anew.
    func adopt(_ new: Settings) {
        guard new != handed else { return }
        settle()
        guard phase != .stopped else { return }
        let atOnce = isAtOnce
        isAtOnce = true
        defer { isAtOnce = atOnce }
        let paths = new.changes(since: handed), old = (settings: settings, isFree: isFree), wasAutomatic = isAutomatic
        course.adopt(new)
        take(new)
        loosen()
        // Transposition sets the distance and the tempo of each exercise itself.
        var was = old.settings
        if course.subject == .transposing { (was.options.shift, was.options.into, was.tempo) = (settings.options.shift, settings.options.into, settings.tempo) }
        // Whether the verdict is asked in another training changes nothing here.
        if asksOwn == was.asksVerdict(course.subject) { (was.verdictEverywhere, was.verdictIn) = (settings.verdictEverywhere, settings.verdictIn) }
        // Those that hold here: the options and the rules of judging may be the training's own.
        let changed = judged(settings).changes(since: judged(was)).filter { !["options.shift", "options.into"].contains($0) || settings.options.transposes }
        let acts = changed.map { (path: $0, act: Effect.of($0, in: course.subject, isAutomatic: isAutomatic && wasAutomatic)) }
        var act = acts.map(\.act).max() ?? .none
        if isFree != old.isFree { act = .made }
        let why = "\(paths)"
        passages.forEach { $0.show(settings) }
        /// Its area was just switched off: it is still played, and nothing after it.
        func isOff(_ number: Int) -> Bool { item(of: number).map { course.isOff($0) && !Area(subject: course.subject, part: course.part(of: $0)).isOff(old.settings) } ?? false }
        if act == .none, isOff(playing) { act = .next }
        // One that is over and waits for the player's verdict is judged as it was played.
        if atVerdict != nil, act != .none { act = .next }
        guard act != .none else { return log.notice("settings \(why, privacy: .public): the exercise goes on") }
        // The step or the levels that the player sets hold, and no longer what a press brought in their place.
        if course.subject == .spare, acts.contains(where: { ["spare.step", "spare.levelLow", "spare.levelHigh"].contains($0.path) }) { course.swaps = Swaps() }
        let runs = phase == .playing
        if runs {
            // What is played now is held and judged by what held until now.
            let now = (settings, isFree)
            (settings, isFree) = old
            pause()
            (settings, isFree) = now
            guard phase != .stopped else { return }
        }
        while answered < playing { answer() }
        // By other rules it comes with its beat.
        if act >= .rules, loose != nil { tighten() }
        let number = playing, isOff = isOff(number)
        // A piece by itself is what was opened: only its signs may be others.
        if act == .choice { act = isOff || part != nil || fits(number, old.settings) ? .next : .made }
        if act == .made, isOff { act = .rules }
        if act == .next, passages[number].isPractice, passages[number].isFree != waits(number) { act = .rules }
        // By ear the same question is asked once more: it is to be heard by the new rules, too.
        let question = act == .rules && asksByEar ? asked[number] : nil
        // What is to be heard or read first stands there for the one after it.
        var next = act == .made || question != nil ? number : number + 1
        while next > number, next < passages.count, isFirst(passages[next - 1]) { next += 1 }
        if act == .made || passages.last.map(isFirst) != true || next <= number || next < passages.count { heard = nil }
        // A piece by itself is worked on, whatever is changed.
        let name = title(number), run = act == .made && part == nil ? turns[number] : nil, order = (deck, keys), reading = read[number]
        takeOff(from: next, run: run, isChosenAnew: acts.contains { $0.act >= .choice || ["perKey", "transposing.perKey", "reading.byAmount"].contains($0.path) })
        guard stock(keeping: acts.map(\.path)) else { return close() }
        if act == .made { (course.loudness, rounds) = (nil, []) } else if question == nil { renewRounds() }
        if var own = question {
            let tempo = tempo(own.question)
            if tempo != own.tempo, let sheet = own.question.sheet(tempo: tempo) { own = Asked(question: own.question, sheet: sheet, tempo: tempo, time: own.time, isNew: own.isNew, isLoose: own.isLoose) }
            (deck, keys) = order
            comeAgain(own, number > 0 && read[number - 1] == reading ? reading : nil, number)
        } else if act == .rules {
            // What is graded first: the rounds before it are made from it.
            for index in (number..<next).reversed() { passages[index].isPractice ? renew(round: index, after: index - number, next) : replace(index, with: renewed(passages[index], index)) }
            if let own = heard { heard = renewed(own, number) }
        }
        if act >= .rules { (from, phase, hidden, isGap, free[number]) = (0, .ready, 0, false, nil) }
        (isWaiting, isLast) = (false, isOff)
        ask()
        while passages.count < playing + ahead, more() {}
        guard passages.count > number else { return close() }
        current = row(at: from)
        sounding = sounding.filter { $0 < number }
        if act == .made { (report, figures) = (title(number) == name ? "“\(name)” comes anew, by the new settings" : "“\(name)” is gone: the new settings ask for another exercise", nil) }
        tellClimb()
        record()
        reckon()
        log.notice("settings \(why, privacy: .public): \(act == .made ? "\(name) is gone, \(self.passages[number].id) comes" : act == .rules ? "\(name) comes again whole" : "\(name) goes on from \(self.from)", privacy: .public)\(isOff ? ", then its area ends as it is off" : "", privacy: .public)")
        if runs { self.run() }
    }

    /// What is to be heard, read or played as it is written first, with another one after it.
    private func isFirst(_ passage: Passage) -> Bool { passage.isBefore || course.subject == .transposing && passage.shift == 0 }

    /// Nothing more can be played by the settings.
    private func close() {
        log.notice("\(self.course.subject.rawValue) stops after \(self.answered) exercises: nothing is left by the new settings")
        if atVerdict != nil { answer() }
        verdict.drop()
        (phase, atVerdict) = (.stopped, nil)
        (course.waiting, course.skipped, course.anyway) = ([], [], false)
        end()
        onEnd?()
    }

    private func title(_ number: Int) -> String {
        passages[number].caption?.components(separatedBy: "\n").first?.components(separatedBy: " · ").first ?? course.subject.title
    }

    /// The exercise is still one of those that the settings ask for.
    private func fits(_ number: Int, _ old: Settings) -> Bool {
        let passage = passages[number], key = passage.piece.key, isKnown = item(of: number).map(course.asks) ?? true
        // What is worked by hand goes on only as the one that it is.
        if !isAutomatic, part == nil, facts[number]?.figure == nil, let run = turns[number], !works.contains(runs[run].id) { return false }
        switch course.subject {
        // Whether these are asked for has been seen to (EarTrainer.swift).
        case .notes: return true
        case .byEar:
            guard let own = asked[number]?.question else { return true }
            return (isAutomatic ? isKnown : settings.byEar.list.contains(own.item)) && settings.byEar.keys(for: own.item, all: isAutomatic && !settings.byEar.limited).contains(own.key)
        case .keys:
            // Where no other was found the relative key came.
            let hasKey = settings.sightKeys.contains(key) || !old.sightKeys.contains(key) && settings.sightKeys.contains(key.relative)
            let isThere = passage.style.map { style in
                if FirstSteps.isOne(passage.id) { return true }
                guard isWhole else { return Shelf(settings.reading, .shared, hasBook: false, seen: []).styles.contains(style) }
                let length = Library.wholes.index(of: passage.id).map { Library.wholes.lengths[$0].seconds(asPrinted: settings.playing.asPrinted) } ?? 0
                return length <= Double(settings.wholeMost) && Shelf(wholes: settings, seen: []).styles.contains(style)
            } ?? settings.reading.hasBook
            guard !settings.autoKeys else { return isThere && isKnown && (settings.firstSteps || !FirstSteps.isOne(passage.id)) }
            let level = passage.level.map { $0 > Double(settings.levelLow) / 10 - 0.05 && $0 < Double(max(settings.levelLow, settings.levelHigh)) / 10 + 0.05 } ?? (passage.grade == grade)
            return hasKey && isThere && level
        case .technique:
            guard !settings.autoTechnique else { return isKnown }
            if let figure = facts[number]?.figure { return settings.technique.groups.contains(figure) }
            return settings.technique.list.contains { "\($0.drill.group):\($0.key.rawValue)" == played[number]?.item }
        case .rhythm:
            guard let exercise = beaten[number]?.exercise else { return true }
            guard exercise.on == .tap || settings.rhythm.keys.isEmpty || settings.rhythm.keys.contains(key) else { return false }
            if settings.autoRhythm { return isKnown }
            return settings.rhythm.kind == .against || settings.rhythm.metres.isEmpty == old.rhythm.metres.isEmpty && settings.rhythm.metres.isEmpty || settings.rhythm.metres.contains(exercise.metre)
                ? settings.rhythm.kind == .against || Rhythm.split(exercise.item)?.skill.map { settings.rhythm.skills.contains($0.id) } ?? true : false
        case .harmony: return settings.autoHarmony ? isKnown : settings.harmony.list.contains { "\($0.progression.id):\($0.voicing.rawValue):\($0.key.rawValue)" == voiced[number]?.item }
        case .leads:
            let own = settings.leads, book = LeadBook.shared
            guard let now = led[number], now.turn == nil else { return isKnown }
            return (settings.autoLeads ? isKnown : own.list.contains { "\($0.way.rawValue):\($0.sharps)" == now.item })
                && book.takes(own, whole: own.isWhole(now.exercise.way, automatic: settings.autoLeads) && !(isCheckUp && !now.exercise.way.isWhole)).contains { passage.id.hasSuffix(":\(book.id($0))") }
        case .spare:
            let own = settings.spare, now = passage.target ?? key
            guard own.keys.isEmpty || own.keys.contains(now), let step = passage.spare?.step, passage.style.map(Shelf(step, .shared, own.reading, own.keys, seen: []).styles.contains) ?? true else { return false }
            return settings.autoSpare ? isKnown : step.rawValue == sparing.step && passage.level.map { $0 > sparing.levels.lowerBound - 0.55 && $0 < sparing.levels.upperBound + 0.55 } ?? true
        case .transposing:
            let own = settings.transposing
            guard let item = passage.item, let step = own.step(item) else { return isKnown }
            return (isAutomatic ? isKnown : own.list.contains(item)) && own.moves(step, isLimited: !isAutomatic || own.chosen).contains { $0.sharps == key.sharps && (passage.shift == 0 || $0.by == passage.shift && $0.there == passage.target?.sharps) }
        default: return isKnown
        }
    }

    /// The names of those that are chosen by hand and worked.
    private var works: [String] {
        switch course.subject {
        case .technique: settings.technique.exercises.map(\.id)
        case .rhythm: settings.rhythm.works.map(\.id)
        case .harmony: settings.harmony.works.map(\.id)
        default: []
        }
    }

    /// Takes the exercises from this number on off the page, as if they had not been made. `run`: this climb is over with them.
    private func takeOff(from next: Int, run: Int?, isChosenAnew: Bool) {
        // The rounds before an exercise were made with it.
        if next < passages.count, let old = before.filter({ $0.key <= next }).max(by: { $0.key < $1.key })?.value {
            runs.removeSubrange(min(old.runs, runs.count)...)
            decks = old
            turns = turns.filter { runs.indices.contains($0.value) }
        }
        func cut<Value>(_ all: inout [Int: Value]) { all = all.filter { $0.key < next } }
        cut(&asked); cut(&free); cut(&beaten); cut(&voiced); cut(&led); cut(&pages); cut(&played); cut(&facts); cut(&questions); cut(&practices); cut(&parts); cut(&turns); cut(&read); cut(&before)
        readings.removeSubrange((read.values.max().map { $0 + 1 } ?? 0)...)
        rows.removeAll { row in passages[min(next, passages.count)...].contains { $0 === row.passage } }
        passages.removeSubrange(min(next, passages.count)...)
        // The line above no longer leads into the next exercise.
        if let last = rows.last, last.passage === passages.last { rows[rows.count - 1] = Row(id: last.id, passage: last.passage, line: last.passage.piece.lines.last!, drawing: Drawing(last.passage.piece.lines.last!, of: last.passage.piece, secret: last.passage.secret), edges: last.passage.piece.lines.last!.edges) }
        if let run, runs.indices.contains(run) {
            runs.remove(at: run)
            turns = turns.compactMapValues { $0 == run ? nil : $0 > run ? $0 - 1 : $0 }
        }
        guard isChosenAnew else { return }
        // Those chosen now, from the one after that which stands open.
        let own = passages.indices.last.map { ($0, passages[$0]) }
        func rest<Value>(_ all: [Value], _ isIt: (Value) -> Bool) -> [Value] { Array((all.firstIndex(where: isIt).map { all[($0 + 1)...] } ?? all[...]).reversed()) }
        /// First the one that is worked, then those after it; which of them had their turn today is seen when they come.
        func turned<Value>(_ all: [Value], _ id: (Value) -> String) -> [Value] {
            let at = runs.last.flatMap { run in all.firstIndex { id($0) == run.id } } ?? 0
            return Array((all[at...] + all[..<at]).reversed())
        }
        drills = worksTechnique ? [] : rest(settings.technique.list) { next in own.flatMap { played[$0.0]?.item } == "\(next.drill.group):\(next.key.rawValue)" }
        exercises = worksTechnique ? turned(settings.technique.exercises, \.id) : []
        chords = course.subject == .harmony && !settings.autoHarmony ? turned(worked, \.id) : []
        sought = nil
        (skills, things, sheets, series.left, deck) = ([], [], [], 0, [])
        (following, toPlay, shelves) = ([], [], [:])
    }

    /// The shelf anew where what stands on it is chosen otherwise.
    private func stock(keeping paths: [String]) -> Bool {
        var all = ["autoKeys", "grade", "sightKeys", "perKey", "firstSteps", "keyCount", "keyRange", "readsWhole", "wholeMost", "playing.asPrinted"]
        // What is struck of an exercise, and where: on few keys other ones lie on them then.
        if !settings.room.isWhole { all += ["options.hands", "options.transposes", "options.shift", "options.rhythmOnly"] }   // no fault: with all keys the same pile would only begin anew
        guard paths.contains(where: { all.contains($0) || $0.hasPrefix("reading.") }) else { return true }
        guard stock() else { return false }
        shelf?.favour(course.gaps)
        return true
    }

    /// Whether the music waits for the notes in a round before the one that is graded.
    private func waits(_ number: Int) -> Bool {
        read[number] != nil || turns[number].map { runs[$0].climb.begins != true || settings[practice: course.subject] != .beat } ?? (settings[practice: course.subject] == .free)
    }

    /// What was clean once, and a passage by heart, begins as it is graded, its notes hidden. After a mistake they stand there.
    private func isByHeart(_ run: Run) -> Bool { run.climb.begins == true && (!run.climb.isNew || run.climbing?.variation == "heart") }

    /// A round before the one that is graded, by the settings as they are now; after the last failure of the day there is none. `after`: so many rounds after the one at hand.
    private func renew(round number: Int, after: Int, _ end: Int) {
        let graded = passages[end - 1].isPractice ? renewed(passages[number], number) : passages[end - 1], run = turns[number].map { runs[$0] }, climb = run?.climb
        if let own = read[number] { return replace(number, with: free(graded, own)) }
        replace(number, with: graded.practice(isFree: waits(number), keepsSecret: climb == nil && course.isPlacing, isByHeart: run.map(isByHeart) ?? false, round: climb.map { "Free tempo, round \($0.played + 1 + after) of \($0.frees)" }, without: climb?.words))
    }

    /// The round in free tempo of new music.
    private func free(_ passage: Passage, _ own: Int) -> Passage { passage.practice(isFree: true, keepsSecret: true, round: "Free tempo") }

    /// The rounds of new music that are to come, by the settings as they are now; none where each passage comes once.
    private func renewRounds() {
        guard !settings.once, let own = readings.indices.last else { return rounds = [] }
        rounds = rounds.map { passage, number in
            if passage.tapping?.isHeard == true { return (renewed(passages[number - 1], number - 1), number) }
            let next = renewed(passages[number], number)
            next.isAgain = passage.isAgain
            return (passage.isPractice ? free(next, own) : next, number)
        }
    }

    /// A question by ear from the round at hand on, by the settings as they are now. `at`: rounds of it were played before, and its tries go on; where it no longer stays until enough of it is right they count as the times it came.
    private func comeAgain(_ own: Asked, _ at: Int?, _ number: Int) {
        var own = own
        own.stays = stays(own)
        if let at, own.stays, !settings.once, let (example, answer) = try? passages(of: own) {
            // Those that were to come, this one among them; without any it is the first one with the beat.
            let first = rounds.first?.of ?? number - 1, still = rounds.isEmpty ? [false] : rounds.filter { $0.passage.tapping?.isHeard != true }.map(\.passage.isPractice)
            asked[first] = own
            rounds = still.flatMap { isFree in
                let next = answer.again()
                next.isAgain = !readings[at].isNew
                return [(example.again(), first), (isFree ? free(next, at) : next, first)]
            }
        } else {
            if let at { own.time = max(own.time, readings[at].tries + 1) }
            (rounds, repeated) = ([], own)
        }
    }

    /// The same exercise by the settings as they are now, with nothing played of it.
    private func renewed(_ passage: Passage, _ number: Int) -> Passage {
        var judged = judged(settings), tapping = passage.plain, strict = passage.strict == nil ? nil : settings.strict
        switch course.subject {
        case .rhythm:
            guard let own = beaten[number]?.exercise else { break }
            tapping!.split = own.on == .tap ? settings.rhythm.split : nil
            tapping!.share = settings.rhythm.share
            if own.swings { tapping!.swing = Double(settings.rhythm.swing) / 100 }
            strict = settings.rhythm.judgesEvenness && own.piece == nil ? evenly(settings) : nil
        case .harmony:
            guard let own = voiced[number]?.exercise else { break }
            tapping = accompanied(tapping!, own, facts[number]?.shown != .notes)
            judged = self.judged(settings, isPedalled: own.style?.isDry == false)
        case .leads, .transposing:
            guard let own = led[number]?.exercise else { break }
            tapping = accompanied(tapping!, own, facts[number]?.shown != .notes, tapping!.round)
            judged = self.judged(settings, isPedalled: own.isPedalled)
            judged.judgeRests = false
        case .technique:
            guard let own = played[number]?.drill else {
                (judged, strict) = (whole(judged), passage.strict == nil ? nil : shaped)
                break
            }
            judged = fitted(judged, own)
            strict = judged.strict
        case .spare: (judged.options.hands, judged.options.sings) = (passage.hand ?? 2, passage.spare?.step.sings == true && settings.options.sings && !passage.isFree)
        case .passages: strict = part?.isFree == true || !settings.playing.isStrict && (part == nil || !passage.isPushed) ? nil : shaped
        default: break
        }
        return passage.again(judged, strict, tapping)
    }

    private func replace(_ number: Int, with passage: Passage) {
        let old = passages[number]
        passage.isWithheld = stops(passage)
        passages[number] = passage
        for index in rows.indices where rows[index].passage === old {
            let line = rows[index].line
            rows[index] = Row(id: rows[index].id, passage: passage, line: line, drawing: Drawing(line, of: passage.piece, secret: passage.secret), edges: line.edges)
        }
    }

    /// Rhythm, Progressions and Lead sheets have limits of their own. On a page to leave notes out of, how long a note lasts comes after the beat.
    /// `isPedalled`: what a pedal holds is as long as it likes; only short notes have to be short.
    private func judged(_ settings: Settings, isPedalled: Bool = false) -> Settings {
        if course.subject == .spare {
            var judged = settings
            (judged.judgeTiming, judged.judgeLength, judged.judgeRests, judged.judgeWrongKeys) = (true, false, false, true)
            return judged
        }
        let own: Int? = switch course.subject {
        case .rhythm: settings.rhythm.timing
        case .harmony: settings.harmony.timing
        case .leads: settings.leads.timing
        default: nil
        }
        guard let own else { return settings }
        var judged = settings
        (judged.timing, judged.judgeTiming, judged.judgeRests, judged.judgeWrongKeys) = (own, true, false, true)
        if isPedalled { judged.judgeLength = false }
        return judged
    }

    /// As in Technique each stroke is compared with those around it: long and short in turns is not even, though each one alone may pass.
    private func evenly(_ settings: Settings) -> Strict {
        var strict = settings.strict
        strict.judgesLoudness = false
        return strict
    }

    /// In a piece the music shapes the loudness from note to note. A single one counts as uneven where the dynamics count, and where the user pushes the speed of a passage.
    private var shaped: Strict {
        var strict = settings.strict
        if settings.options.dynamics != .counted, part?.pushes != true { strict.judgesLoudness = false }
        return strict
    }

    private func fitted(_ settings: Settings, _ drill: Drill) -> Settings {
        var settings = settings
        // The pedal is what it is about.
        if drill.form.isPedalled { settings.options.pedal = .counted }
        if drill.loudness.isVoice { settings.strict.hands = max(settings.strict.hands, Strict.lead) }
        return settings
    }

    /// What the app plays with a progression, and whether its chords may lie in any octave.
    private func accompanied(_ tapping: Passage.Tapping, _ exercise: HarmonyExercise, _ isHidden: Bool) -> Passage.Tapping {
        var tapping = tapping
        (tapping.isAnywhere, tapping.positions) = (isHidden && !(settings.exact && settings.room.isWhole), exercise.positions)
        tapping.basses = exercise.basses
        if let style = exercise.style { return accompanied(tapping, style, exercise.bass, exercise.drums) }
        (tapping.bass, tapping.plays) = settings.playsBass && exercise.voicing.needsBass ? (exercise.bass, "the root") : ([], nil)
        return tapping
    }

    /// In a style: the bass where the left hand has none, and the drums.
    private func accompanied(_ tapping: Passage.Tapping, _ style: Style, _ bass: [(key: Int, start: Int, end: Int)], _ drums: [Style.Beat]) -> Passage.Tapping {
        var tapping = tapping
        tapping.isRhythm = true
        if !style.hasBass { tapping.low = 48 }
        tapping.bassist = settings.playsBass && !style.hasBass ? bass : []
        (tapping.drums, tapping.drumming) = (settings.harmony.drums ? drums : [], settings.harmony.drumming)
        let all = [tapping.bass.isEmpty ? nil : "the tune", tapping.bassist.isEmpty ? nil : "the bass", tapping.drums.isEmpty ? nil : "the drums"].compactMap { $0 }
        tapping.plays = all.isEmpty ? nil : all.count < 3 ? all.joined(separator: " and ") : all.dropLast().joined(separator: ", ") + " and " + all.last!
        return tapping
    }

    /// The same of a lead sheet. `round`: that of "One song, three styles".
    private func accompanied(_ tapping: Passage.Tapping, _ exercise: LeadExercise, _ isHidden: Bool, _ round: Style.Round? = nil) -> Passage.Tapping {
        var tapping = tapping
        let line = settings.leads.tune ? exercise.line : [], bass = settings.playsBass ? exercise.bass : []
        (tapping.isAnywhere, tapping.bass, tapping.positions) = (isHidden && !(settings.exact && settings.room.isWhole) && !exercise.way.isFree, exercise.style == nil ? line + bass : line, exercise.positions)
        tapping.basses = exercise.basses
        if let style = exercise.style { return accompanied(tapping, style, exercise.bass, exercise.drums) }
        tapping.plays = line.isEmpty ? bass.isEmpty ? nil : "the bass" : bass.isEmpty ? "the tune" : "the tune and the bass"
        // Where the rhythm is free the tune stands on the page, and the app has that hand.
        if exercise.way.group == .styles { tapping.plays = "the tune" }
        if let round {
            (tapping.round, tapping.feels) = (round, round.feels)
            (tapping.drums, tapping.drumming) = (settings.harmony.drums ? round.drums(settings.metronome) : [], settings.harmony.drumming)
            if !tapping.drums.isEmpty { tapping.plays = "the tune and the drums" }
        }
        return tapping
    }

    /// Begins, or goes on at the next note not played.
    func resume() {
        settle()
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
        (facts.waits, facts.pushes, facts.isPiece) = (isFree || passage.isFree, isAutomatic || !runs.isEmpty, part != nil || facts.figure != nil)
        (facts.hasKeys, facts.loudness, facts.key) = (passage.tapping?.split == nil, passage.shade?.name, passage.target?.name)
        (facts.isSwung, facts.isEither) = (!isFree && passage.piece.swings.contains { $0.unit > 0 }, !isFree && passage.isEither)
        facts.isFirst = FirstSteps.isOne(passage.id)
        if course.subject == .technique, let own = played[playing] { (facts.drill, facts.isNamed) = (own.drill, isAutomatic && own.variation == "symbol") }
        return Guide.of(course.subject, passage.item ?? "", settings, facts)
    }

    /// The exercise at hand whose speed is pushed, for the trial of a wall: not one hand alone, another touch or form, or music that is another one each time.
    var stands: (id: String, key: Int, tempo: Int)? {
        _ = current
        guard phase != .stopped, isAutomatic, settings.wall.isOn, !course.isPlacing, facts[playing]?.figure == nil, let index = turns[playing], runs.indices.contains(index) else { return nil }
        let run = runs[index], climb = run.climb, clean = max(climb.fastest ?? 0, climb.before ?? 0), tempo = clean > 0 ? clean : climb.tempo
        guard let own = run.climbing else {
            guard !run.id.contains("~") else { return nil }
            if let chords = voiced[playing] { return chords.exercise.progression.chords.count > 1 ? (run.id, 0, tempo) : nil }
            return (run.id, climb.key, tempo)
        }
        guard own.variation == nil || own.variation == "part" else { return nil }
        return (own.group, course.subject == .technique && Drill(own.group)?.isDrawn == true ? Drill.marked : climb.key, tempo)
    }

    func pause(judging: Bool = true) {
        if isOpening { isToWait = true }
        guard phase == .playing else { return }
        settle()
        let atOnce = isAtOnce
        isAtOnce = true
        defer { isAtOnce = atOnce }
        advance(to: Self.now)
        guard phase == .playing else { return }
        if judging, stops(passages[playing]), Self.now > passages[playing].end { return halt(goesOn: false) }
        // A movement that is over does not come again.
        if judging, isLast, hasNext, !isFree, playing == passages.count - 1, Self.now > passages[playing].end {
            passages[playing].leave()
            return finish()
        }
        // One that is over is judged at once: during the pause the next one stands there, and its tempo.
        if judging, phase == .playing, !isFree, answered < passages.count, passages[answered].next == nil, Self.now > passages[answered].end, isWaiting {
            log.notice("judged now, as it was over before the pause: \(self.passages[self.answered].id, privacy: .public)")
            passages[answered].leave()
            answer()
            fill()
        }
        record()
        guard phase == .playing else { return }
        spend(in: passages[playing])
        since = nil
        (phase, opening, ended) = (.paused, nil, nil)
        tellDone()
        end()
        near.forEach { $0.letGo(at: Self.now) }
        if isFree { return }
        near.forEach { $0.leave() }
        // What the app plays goes on from there as well.
        sounding = sounding.filter { $0 < playing }
        // The last note of an exercise may still be due when the next one has begun. After the very last one its last beat comes again.
        // One that is to be heard first is heard from its beginning.
        func isHeard(_ number: Int) -> Bool { passages[number].tapping?.isHeard == true && Self.now < passages[number].end }
        // What was judged or skipped is over, however much of it is open.
        let left = near.indices.first(where: { $0 >= answered && (passages[$0].isFree || passages[$0].next != nil || isHeard($0)) }) ?? playing, beats = passages[left].beats
        // One in free tempo goes on where it stood; one that was not begun stands there from its beginning.
        if passages[left].isFree {
            (playing, from) = (left, 0)
            current = row(at: passages[left].place)
            if let own = free[left], let since = own.since { free[left] = (nil, own.spent + max(0, touched - since)) }
            log.notice("paused in \(self.passages[left].id, privacy: .public)")
            return
        }
        let next = passages[left].next ?? (isHeard(left) ? 0 : passages[left].piece.ticks - 1)
        playing = left
        from = max(0, beats[beats.number(at: Double(next))].tick)
        (current, hidden) = (row(at: from), 0)
        passages[..<playing].suffix(2).forEach { $0.open(to: $0.piece.ticks) }
        passages[playing].open(to: next)
        log.notice("paused; next \(self.passages[left].id, privacy: .public) at \(next), from \(self.from)")
    }

    /// What an exercise is in the path of its training.
    func item(of number: Int) -> String? {
        asked[number]?.question.item ?? beaten[number]?.exercise.item ?? voiced[number]?.item ?? led[number]?.item ?? played[number]?.item ?? passages[number].item ?? passages[number].grade.map { "\($0):\(passages[number].piece.key.rawValue)" }
    }

    /// "I can't play this", in a check-up: it is broken off, and the next one is counted off. "Too easy": the same, and it counts as right.
    func pass(isEasy: Bool = false) {
        settle()
        // After a stop for the player's verdict the next one is counted off, as after the verdict.
        let stood = verdict.isOpen
        guard course.isPlacing, phase != .stopped, passages.indices.contains(playing), verdict.yields() else { return }
        atVerdict = nil
        // Just after the end it means the one before, if that was left alone.
        let number = phase == .playing && answered < playing && !passages[answered].isPlayed ? answered : playing, own = item(of: number), waits = phase != .playing && !stood
        passages[number].isWithheld = false
        if phase == .playing { pause(judging: false) }
        while answered < number { answer() }
        loose = nil
        sought?.isOver = true
        // Whoever says so was there, and its time counts.
        course.spend(kept)
        kept = 0
        // What was to be heard or read first goes with what was to be played then.
        var next = number + 1
        while passages[next - 1].isBefore, next < passages.count { next += 1 }
        if passages[next - 1].tapping?.isHeard == true { (heard, following, toPlay) = (nil, [], []) }
        // One that is played once more was answered already.
        var stays = passages[number].isRepeated ? Array(next..<passages.count) : []
        if let own, !passages[number].isRepeated {
            let question = questions[number] ?? .init(item: own)
            stays = (next..<passages.count).filter { number in questions[number].map { !course.takes(question, $0) } ?? false }
            (course.answers, course.waiting) = (question, stays.filter { !passages[$0].isBefore }.compactMap { questions[$0] })
            if let asked = asked[number] { note(asked, passages[number], isEasy) } else { leave(number, isEasy ? Level.easy.rawValue.lowercased() : "could not play it") }
            course.pass(own, level: passages[number].level ?? Course.key(own).flatMap { Course.bookLevels[$0.grade] }, isEasy: isEasy)
            // The next ones are chosen by what is known now.
            if isEasy { stays = [] }
            // Nothing more is asked: what stands there is not either.
            if course.isDecided { stays = [] }
            course.answers = nil
        }
        // What is of the same kind, or no easier, goes too; the others move up.
        if let last = passages.indices.last, !stays.contains(last) { (heard, following, toPlay) = (nil, [], []) }
        keep(stays, from: next)
        (answered, isWaiting, isLast) = (next, false, false)
        ask()
        course.closeCheckUp()
        goOn(with: next, waits)
    }

    /// The passage at hand is left, with what belongs to it, and the session goes on with the next one. Nothing of it counts. What is worked up its ladder rests until
    /// tomorrow. In a check-up it is "I can't play this". `level`: it was too easy or too hard, and what comes next goes by that (Levels.swift).
    func skip(_ level: Level? = nil) {
        settle()
        guard phase != .stopped, level != nil || !verdict.isOpen, passages.indices.contains(playing) else { return }
        if isCheckUp { return pass(isEasy: level == .easy) }
        // In place of the player's own verdict, or after it, the next one is counted off as after the verdict.
        let number = playing, waits = phase != .playing && !verdict.isOpen
        if verdict.isOpen {
            verdict.drop()
            atVerdict = nil
            passages[number].isWithheld = false
        }
        silence()
        if phase == .playing { pause(judging: false) }
        while answered < number { answer() }
        // In free tempo it is the same exercise.
        let isLoose = loose != nil
        if let own = loose { (turns[own.number], read[own.number], loose) = (own.run, own.reading, nil) }
        if let level, part != nil { return step(level, waits, isLoose) }
        let undo = level.map { _ in course.wayBack() }
        log.notice("\(level?.rawValue ?? "skipped", privacy: .public): \(self.passages[number].id, privacy: .public)")
        if !passages[number].isRepeated { leave(number, level.how) }
        var next = number + 1
        // One that is played once more stands there alone.
        if !passages[number].isRepeated {
            if let own = turns[number] ?? turns[number + 1], own == runs.count - 1 {
                next = passages.count
                runs[own].climb.skip()
                if part == nil {
                    if runs[own].climb.isExtra == true { course.skipped.insert("\(runs[own].id):\(runs[own].climb.key)") } else { _ = Speeds.shared.keep(runs[own].climb, of: runs[own].id, clean: nil) }
                } else { isLast = true }
                pace = nil
            } else if let own = read[number] {
                next = (read.filter { $0.value == own }.keys.max() ?? number) + 1
                if own == readings.count - 1 { rounds = [] }
                readings[own].skip()
            } else { while passages[next - 1].isBefore, next < passages.count { next += 1 } }
            if passages[next - 1].tapping?.isHeard == true || next == passages.count { heard = nil }
            if course.loudness != nil, played[number]?.variation == "loudness" {
                course.loudness = nil
                while next < passages.count, played[next]?.variation == "loudness" { next += 1 }
            }
        }
        for own in number..<next { passages[own].isSkipped = true }
        // It was seen: it is no new music any more.
        if course.subject == .keys { course.see(passages[number].id) }
        // Another progression comes, and this one not before the next session.
        if let own = sought, voiced[number]?.item == own.item, !passages[number].isRepeated {
            sought!.isOver = true
            if isAutomatic { course.skipped.insert(own.item) }
        }
        if let level, let undo {
            let said = say(level, number)
            // What stands there after it was chosen before that.
            takeOff(from: next, run: nil, isChosenAnew: false)
            (heard, rounds, repeated, pace, sought, isLast, series.left, course.loudness) = (nil, [], nil, nil, nil, false, 0, nil)
            (following, toPlay) = ([], [])
            if !isAutomatic, let said { change(said, number) }
            tell(said, undo)
        }
        (answered, isWaiting) = (next, false)
        ask()
        if part != nil, next == passages.count, turnToNext() { isBetween = true }
        goOn(with: next, waits || isBetween)
    }

    // MARK: Too easy, too hard (Levels.swift)

    /// A piece by itself: its next step up or down begins at once (PieceLevels.swift), or, after the last one, the next movement or step of "Learn it step by step". Without one it ends.
    /// `isLoose`: the player plays it in free tempo instead.
    private func step(_ level: Level, _ waits: Bool, _ isLoose: Bool) {
        guard var part, let top, let piece = Pieces.shared[part.id] else { return }
        // The tempo of the movement at hand, as it would be at the beginning.
        let here = movements[movement], climb = pace == nil ? nil : runs.last?.climb
        let now = Int((Double(climb?.tempo ?? here.tempo) * Double(part.tempo) / Double(max(1, here.tempo))).rounded()), title = part.stage.map(piece.name) ?? parts[playing]?.name ?? piece.title
        isBetween = false
        let undo = course.wayBack(), old = (part: part, top: top, movement: movement, turn: PieceTurns.shared.turns[part.id], stepped: Pieces.shared.stepped), said: Said
        part.isFree = part.isFree || isLoose
        if level == .hard, part.stage == .free, part.isFree, !part.isAlone, PieceTurns.shared.putBack(part.id) {
            // Nothing of it counts, and the next new piece is easier.
            Pieces.shared.stepped = (nil, piece.plays)
            said = Said(level: level, item: piece.title)
            go(to: nil, 0, from: 0, waits)
        } else if let next = part.stepped(level, hasBoth: piece.hasBoth(part.bars)) {
            said = Said(level: level, item: part.words, next: next.words)
            if part.stage != nil { Pieces.shared.stepped = (next == top ? top.stage : nil, piece.plays) }
            go(to: next, movement, from: now, waits)
        } else if level == .hard {
            said = Said(level: level, item: part.words)
            go(to: part, movement, from: now, waits)
        } else if let stage = part.stage {
            let turns = PieceTurns.shared, next = turns.know(stage, of: part.id)
            said = Said(level: level, item: title, next: next.map(piece.name))
            Pieces.shared.stepped = (next, piece.plays)
            guard let next, let new = turns.part(of: turns.step(next, of: piece, settings), settings) else {
                go(to: nil, 0, from: 0, waits)
                return tell(said) { undo(); turns.set(old.turn, of: old.part.id) }
            }
            self.top = new
            go(to: new, 0, from: new.tempo, waits)
        } else {
            let isLast = movement + 1 >= movements.count
            said = Said(level: level, item: title, next: isLast ? nil : piece.sheet.movements.first { $0.contains(movements[movement + 1].bars.lowerBound) }.flatMap(piece.sheet.name(ofMovement:)) ?? "Movement \(movement + 2)")
            isBetween = !isLast
            go(to: isLast ? nil : part, movement + 1, from: part.tempo, !isLast || waits)
        }
        tell(said) { [weak self] in
            undo()
            PieceTurns.shared.set(old.turn, of: old.part.id)
            Pieces.shared.stepped = old.stepped
            guard let self, phase != .stopped else { return }
            let waits = phase == .ready
            silence()
            if phase == .playing { pause(judging: false) }
            while answered < playing { answer() }
            self.top = old.top
            go(to: old.part, old.movement, from: now, waits)
            if isLoose { set(free: true) }
        }
    }

    /// What stands there is left without a word, and this part of a piece comes, from this movement on and at this tempo; nothing: it ends.
    private func go(to part: Part?, _ movement: Int, from tempo: Int, _ waits: Bool) {
        let next = playing + 1
        passages[playing].isSkipped = true
        // A climb that stayed open would give its tempo to what comes now.
        for own in runs.indices { runs[own].climb.skip() }
        takeOff(from: next, run: nil, isChosenAnew: false)
        (pace, isLast, isWaiting, through, freed, answered, begun) = (nil, false, false, [], [:], next, next)
        if let part {
            (self.part, self.movement) = (part, movement)
            movements = Pieces.shared[part.id].map { part.movements(of: $0.sheet) } ?? [part]
            loosen()
            climbs(from: Int((Double(tempo) * Double(movements[movement].tempo) / Double(max(1, part.tempo))).rounded()))
        } else { isLast = true }
        ask()
        goOn(with: next, waits)
    }

    private func tell(_ said: Said, _ undo: @escaping () -> Void) {
        statistics.note(said, course)
        course.tell(said, undo)
    }

    /// What it is that was too easy or too hard, as its training names it.
    private func say(_ level: Level, _ number: Int) -> Said? {
        let passage = passages[number], item = item(of: number)
        if let own = played[number], own.variation == "loudness", let shade = own.drill.shade {
            return Said(level: level, item: shade.name, next: Shades.shared.say(level, shade)?.name)
        }
        if course.subject == .keys {
            let level0 = passage.level ?? passage.grade.flatMap { Course.bookLevels[$0] } ?? course.level("")
            return course.say(level, of: item ?? "", reading: level0, isFree ? .free : settings.options.transposes ? .shifted : .timed, style: passage.style ?? "", isBook: passage.grade != nil, whole: passage.isWholePiece)
        }
        guard var item else { return nil }
        // Chosen by hand it is all music of a kind: the step with this distance.
        if course.subject == .transposing, !isAutomatic { item = course.path.first { Transposing.kind($0) == Transposing.kind(item) && settings.transposing.step($0)?.by.contains(passage.shift) == true } ?? item }
        guard course.subject == .technique || course.subject == .passages else {
            var said = course.say(level, of: item)
            // Of pages that are chosen by hand harder or easier ones come in any case.
            if course.subject == .spare, !isAutomatic, said.next == nil { said.isAgain = true }
            return said
        }
        if let own = turns[number].map({ runs[$0] }), let exercise = own.climbing { return course.say(level, of: exercise, own.climb.key) }
        guard let (group, key) = Drill.split(item) else { return nil }
        return course.say(level, of: .init(id: group, group: group, keys: course.keysOf[group] ?? [key.rawValue], goal: course.goal(group)), key.rawValue)
    }

    /// By hand what comes next takes the place of what was too easy or too hard, for this session.
    private func change(_ said: Said, _ number: Int) {
        if course.subject == .keys {
            course.swaps.move(said.level)
            _ = stock()
            return
        }
        let next = course.swaps.put(said, course)
        // What comes had its turn today, perhaps.
        func open(_ id: String, _ keys: [Int], _ climb: Climb?) { if climb == nil { Speeds.shared.rework(id, keys) } }
        // Nothing is easier: it begins anew, and may be all that there is.
        if next == nil, said.level == .hard, let run = turns[number].map({ runs[$0] }) { Speeds.shared.rework(run.id, [run.climb.key]) }
        switch course.subject {
        case .harmony:
            let own = next ?? course.group(said.item)
            chords = worked.reversed()
            if next != nil || said.level == .hard, let index = chords.firstIndex(where: { "\($0.progression.id):\($0.style?.id ?? $0.voicing.rawValue)" == own }) {
                chords.append(chords.remove(at: index))
                open(chords.last!.id, chords.last!.keys, chords.last!.climb(settings.harmony.tempo, settings.push))
            }
        case .technique:
            guard let (group, key) = Drill.split(said.item), said.level == .easy || next != nil else { return }
            // In the other keys it goes on, after that.
            exercises = exercises.compactMap { own in
                let keys = own.keys.filter { own.drill.group != group || $0 != key }
                return keys.isEmpty ? nil : .init(drill: own.drill, keys: keys)
            }
            drills.removeAll { $0.drill.group == group && $0.key == key }
            guard let next = next.flatMap(settings.technique.exercise) else { return }
            if worksTechnique {
                exercises.append(next)
                open(next.id, next.keys.map(\.rawValue), next.climb(settings.technique, settings.push))
            } else { drills.append((next.drill, next.keys[0])) }
        case .rhythm:
            let own = next ?? (said.level == .hard ? String(said.item.prefix { $0 != ":" }) : nil)
            (skills, things) = (course.swaps.of(settings.rhythm).works.filter { $0.skill?.id == own }, own.map { [$0] } ?? [])
            skills.forEach { open($0.id, $0.keys, $0.climb(settings.rhythm.tempo, settings.push)) }
        case .leads: sheets = next.flatMap { name in Leads.split("\(name):0").map { [($0.way, Leads.style(name), Leads.split(said.next ?? said.item)?.sharps ?? 0, nil, nil)] } } ?? []
        case .transposing: settings.transposing.music = Set(course.swaps.of(settings.transposing.list).compactMap(Transposing.kind))
        case .byEar, .notes: deck = next.map { [$0] } ?? []
        // After the last step come harder pages, before the first one easier ones.
        case .spare where next == nil: course.swaps.move(said.level)
        default: break
        }
    }

    /// The progressions that are chosen by hand, with what came in their place.
    private var worked: [Harmony.Work] { course.swaps.of(settings.harmony) }

    /// Says what has come of it, and how to take it back: what was too easy or too hard comes once more.
    private func tell(_ said: Said?, _ undo: @escaping () -> Void) {
        guard let said else { return }
        statistics.note(said, course)
        course.tell(said) { [weak self] in
            guard let self else { return undo() }
            settle()
            silence()
            if phase == .playing { pause(judging: false) }
            undo()
            if !said.item.isEmpty, course.subject != .keys { course.wanted = said.item }
            guard phase != .stopped else { return }
            // What stands there is left without a word.
            let waits = phase == .ready && !isBetween
            while answered < playing { answer() }
            takeOff(from: playing + 1, run: nil, isChosenAnew: !isAutomatic)
            (heard, rounds, repeated, pace, sought, isLast, isWaiting, series.left) = (nil, [], nil, nil, nil, false, false, 0)
            (following, toPlay) = ([], [])
            if let own = turns[playing] { runs[own].climb.skip() }
            if let own = read[playing] { readings[own].skip() }
            for index in playing..<passages.count { passages[index].isSkipped = true }
            answered = playing + 1
            ask()
            goOn(with: playing + 1, waits)
        }
    }

    /// Counts off what stands on the page with this number, or ends where nothing comes. `waits`: only when it is told to go on.
    private func goOn(with next: Int, _ waits: Bool) {
        record()
        // What was skipped showed its share until the next key, and a day that ended there took it along.
        reckon()
        while passages.count < next + ahead, more() {}
        if passages.count == next, coming != nil { return coming!.then = { [weak self] in self?.goOn(with: next, waits) } }
        if passages.count == next {
            log.notice("\(self.course.subject.rawValue) stops after \(self.answered) exercises: nothing comes after it")
            (course.waiting, course.skipped, course.anyway) = ([], [], false)
            phase = .stopped
            end()
            onEnd?()
            return
        }
        (playing, from, isGap) = (next, 0, false)
        sounding = sounding.filter { $0 < next }
        phase = .ready
        current = row(at: 0)
        tellClimb()
        if !waits { run() }
    }

    /// Of the exercises from the number `next` on only these stay on the page; `first` come before them.
    private func keep(_ stays: [Int], from next: Int, after first: [Passage] = []) {
        let left = stays.map { passages[$0] }, start = next + first.count, still = before[next]
        func move<Value>(_ all: inout [Int: Value]) {
            let old = all
            all = all.filter { $0.key < next }
            for (index, number) in stays.enumerated() { all[start + index] = old[number] }
        }
        move(&asked); move(&free); move(&beaten); move(&voiced); move(&led); move(&pages); move(&played); move(&facts); move(&questions); move(&practices); move(&parts); move(&turns); move(&read); move(&before)
        if let own = loose, let index = stays.firstIndex(of: own.number) { loose!.number = start + index }
        if !first.isEmpty { before[next] = still }
        rows.removeAll { row in passages[next...].contains { $0 === row.passage } }
        log.notice("off the page: \(self.passages[next...].filter { passage in !left.contains { $0 === passage } }.map(\.id), privacy: .public); it stays: \(left.map(\.id), privacy: .public)")
        passages.removeSubrange(next...)
        (first + left).forEach(write)
    }

    // MARK: The tempo by hand

    /// The question by ear at hand: what is heard first belongs to the one that is played after it.
    private var heardOrAsked: Asked? { asked[playing] ?? (passages[playing].tapping?.isHeard == true ? asked[playing + 1] : nil) }
    /// The first round with a beat from the one at hand on: this one, or that to which it leads.
    private var timed: Int? { passages.indices.first { $0 >= playing && !passages[$0].isBefore }.flatMap { passages[$0].isFree ? nil : $0 } }
    /// The climb that what is at hand belongs to.
    private var own: Int? { (turns[playing] ?? timed.flatMap { turns[$0] }).flatMap { runs[$0].climb.isOver ? nil : $0 } }

    /// The beat of the exercise at hand, for the page. Nothing where it has none by the settings.
    var timing: Timing? {
        // It changes with these.
        _ = (current, rows.count, loose?.number)
        guard phase != .stopped, !isFree, passages.indices.contains(playing) else { return nil }
        if let loose { return Timing(tempo: (loose.timed ?? passages[loose.number]).beatsAMinute, isFree: true) }
        if let own = heardOrAsked { return settings[quiz: course.subject].isFree || !own.isLoose && isAlone(own) ? nil : Timing(tempo: passages[playing].piece.metre.count(own.tempo), isFree: own.isLoose) }
        if let timed { return Timing(tempo: passages[timed].beatsAMinute, isFree: false) }
        return own.map { Timing(tempo: runs[$0].climb.say(runs[$0].climb.tempo), isFree: false) }
    }

    /// What is played stops, so that something of it can be changed. A round that is over is judged first; one that is broken off counts for nothing and is no mistake. Whether it was
    /// playing; nothing where the player is asked something first.
    private func halted() -> Bool? {
        guard timing != nil, !verdict.isOpen else { return nil }
        let runs = phase == .playing, number = playing
        silence()
        if runs { pause(judging: passages[number].next == nil && Self.now > passages[number].end) }
        guard phase == .ready || phase == .paused, !verdict.isOpen else { return nil }
        while answered < min(max(number, playing), passages.count) { answer() }
        if playing < number { (playing, from) = (number, 0) }
        // What was to be heard first has its answer beside it.
        while timed == nil, heard != nil || !rounds.isEmpty || !following.isEmpty || !toPlay.isEmpty, append() {}
        return runs
    }

    /// What was changed begins with a count-off of its own. A round in free tempo that only leads there goes on where it stood.
    private func goOnChanged(_ runs: Bool, _ why: String) {
        (isWaiting, isLast) = (false, false)
        ask()
        // What was taken off the page comes again first.
        fill()
        guard passages.indices.contains(playing) else { return close() }
        if !passages[playing].isFree || !passages[playing].isScheduled { (from, phase, hidden, isGap, free[playing]) = (0, .ready, 0, false, nil) }
        current = row(at: from)
        sounding = sounding.filter { $0 < playing }
        tellClimb()
        record()
        reckon()
        log.notice("by hand: \(self.passages[self.playing].id, privacy: .public) \(why, privacy: .public)")
        if runs { run() }
    }

    /// The player sets the tempo, in the beats that stand above the music. The round at hand begins again with it, and the app goes on from there.
    func set(tempo beats: Int) {
        settle()
        isAtOnce = true
        defer { isAtOnce = false }
        let beats = min(Timing.range.upperBound, max(Timing.range.lowerBound, beats))
        guard let now = timing, !now.isFree, now.tempo != beats else { return }
        if let own = heardOrAsked {
            let quarters = passages[playing].tempo(of: beats)
            return choose {
                guard own.question.isRow else { return $0[quiz: self.course.subject].tempo = quarters }
                // A row of notes has its tempo from their length and the silence after each: both change by the same share.
                let share = 60 / Double(quarters) / ($0.duration + $0.spacing)
                ($0.duration, $0.spacing) = ($0.duration * share, $0.spacing * share)
            }
        }
        guard let runs = halted() else { return }
        let number = timed ?? playing, old = passages[number], tempo = old.tempo(of: beats), climb = old.isRepeated ? nil : own, words = climb.map { self.runs[$0].climb.words }, scale = scale(number)
        if let climb {
            self.runs[climb].climb.set(max(1, Int((Double(tempo) / scale).rounded())))
            keep(climb)
        } else if !old.isRepeated { goOn(from: tempo, number, scale) }
        let after = climb.map { self.runs[$0].climb.words }
        func changed(_ passage: Passage, _ at: Int) -> Passage {
            // Beside the piece's own tempo stands how much of it that is.
            let share = passage.caption?.contains("% of the piece's") == true || climbing?.variation == "in" ? parts[at].flatMap { Pieces.shared[$0.piece] }.map { 100 * tempo / max(1, $0.sheet.tempo) }.flatMap { $0 < 100 ? $0 : nil } : nil
            return passage.at(tempo, words, after, share: share, symbols: beaten[at].map { self.words(over: $0.exercise, Double(tempo) / scale) })
        }
        if timed != nil {
            if number + 1 < passages.count { heard = nil }
            takeOff(from: number + 1, run: nil, isChosenAnew: false)
            for index in playing...number where !passages[index].isFree { replace(index, with: changed(passages[index], index)) }
        }
        if let next = heard { heard = changed(next, number) }
        rounds = rounds.map { ($0.passage.isFree ? $0.passage : changed($0.passage, $0.of), $0.of) }
        toPlay = toPlay.map { (changed($0.passage, number), $0.page) }
        goOnChanged(runs, "at \(beats)")
    }

    /// Beats a minute of its climb, or of the course, to one of the page.
    private func scale(_ number: Int) -> Double {
        if let own = beaten[number]?.exercise { return own.share }
        return course.subject == .technique && settings.autoTechnique ? 1 / Double(max(1, played[number]?.drill.figure ?? 1)) : 1
    }

    /// Kept, so that it goes on from there when it is taken up again today.
    private func keep(_ run: Int) {
        guard runs[run].climb.isExtra != true else { return }
        _ = Speeds.shared.keep(runs[run].climb, of: runs[run].id, clean: nil)
    }

    /// A setting that the player changed on the page of the exercise.
    private func choose(_ change: @escaping (inout Settings) -> Void) {
        var new = handed
        change(&new)
        onSetting?(change)
        adopt(new)
    }

    /// Where nothing is worked up a ladder, the course goes on from this tempo, or the one that is set in the training is changed.
    private func goOn(from tempo: Int, _ number: Int, _ scale: Double) {
        func set(_ change: @escaping (inout Settings) -> Void) { change(&handed); change(&settings); onSetting?(change) }
        let own = Double(tempo) / scale
        switch course.subject {
        case .rhythm: if settings.autoRhythm { item(of: number).map { course.set(tempo: own, for: $0) } } else { set { $0.rhythm.tempo = Int(own.rounded()) } }
        case .harmony: if settings.autoHarmony { item(of: number).map { course.set(tempo: own, for: $0) } } else { set { $0.harmony.tempo = tempo } }
        case .leads: if settings.autoLeads { item(of: number).map { course.set(tempo: own, for: $0) } } else { set { $0.leads.tempo = tempo } }
        case .transposing:
            if settings.autoTransposing { item(of: number).map { course.set(tempo: own, for: $0) } } else { set { $0.transposing.tempo = tempo } }
            settings.tempo = tempo
        case .technique:
            if let group = played[number]?.drill.group { handSpeeds[group] = own }
            questions[number]?.speed = own
        case .passages:
            func changed(_ old: Int) -> Int { max(1, old * tempo / max(1, passages[number].tempo)) }
            movements.indices.forEach { movements[$0].tempo = changed(movements[$0].tempo) }
            part.map { part!.tempo = changed($0.tempo) }
        case .spare: set { $0.tempo = tempo }
        // The Bach exercises have a tempo of their own up to the one that is set.
        case .keys: if settings.autoKeys, passages[number].grade != nil, tempo <= settings.tempo { course.set(tempo: Double(tempo), for: "") } else {
            set { $0.tempo = tempo }
            if settings.autoKeys, passages[number].grade != nil { course.set(tempo: Double(tempo), for: "") }
        }
        default: break
        }
    }

    /// The exercise at hand without a beat, or with it again: from its beginning, and nothing of what was played of it counts.
    func set(free: Bool) {
        settle()
        isAtOnce = true
        defer { isAtOnce = false }
        guard let now = timing, now.isFree != free else { return }
        if let own = heardOrAsked {
            guard let runs = halted() else { return }
            return ask(again: own, isLoose: free, runs)
        }
        guard let runs = halted() else { return }
        free ? loosenOne() : tighten()
        goOnChanged(runs, free ? "in free tempo" : "with the metronome")
    }

    /// A question by ear is heard once more, and what was heard is found without a beat, or played with it.
    private func ask(again own: Asked, isLoose: Bool, _ runs: Bool) {
        var own = own
        own.isLoose = isLoose
        // As where the settings change: it is asked once more, below what was played of it.
        let number = playing, order = (deck, keys), reading = read[number]
        heard = nil
        takeOff(from: number, run: nil, isChosenAnew: false)
        (deck, keys) = order
        comeAgain(own, number > 0 && read[number - 1] == reading ? reading : nil, number)
        goOnChanged(runs, isLoose ? "in free tempo" : "with the metronome")
    }

    private func loosenOne() {
        // Of a page that is heard first all lines are heard before the first one is played.
        let base = passages.indices.first { $0 >= playing && passages[$0].tapping?.isHeard != true } ?? playing, at = timed ?? base
        if at + 1 < passages.count { heard = nil }
        takeOff(from: at + 1, run: nil, isChosenAnew: false)
        // The practice rounds before it have no use any more.
        keep([at], from: base)
        let own = passages[base], run = turns[base], climb = run.map { runs[$0] }
        loose = Loose(number: base, timed: own.isPractice ? nil : own, run: run, reading: read[base])
        (turns[base], read[base], practices[base], rounds) = (nil, nil, nil, [])
        replace(base, with: own.practice(isFree: true, keepsSecret: run == nil, isByHeart: climb.map(isByHeart) ?? false, round: "in free tempo", without: climb?.climb.words))
    }

    private func tighten() {
        guard let own = loose else { return }
        loose = nil
        (turns[own.number], read[own.number]) = (own.run, own.reading)
        // Kept, as the climb comes again from there where the page began with it.
        if let run = own.run { runs[run].climb.beginBeat(); keep(run) }
        guard let timed = own.timed else { return takeOff(from: own.number, run: nil, isChosenAnew: false) }
        let next = timed.again()
        next.isAgain = timed.isAgain
        replace(own.number, with: next)
    }

    /// The player is done with it in free tempo. With enough of its notes, or after as many times as one tries a thing on a day, the next exercise comes, and this one rests: no failure, and
    /// tomorrow it begins as it would have today.
    private func leaveLoose(_ passage: Passage) {
        guard var own = loose else { return }
        own.times += 1
        let share = passage.found, number = own.number
        log.notice("in free tempo by hand: \(passage.id, privacy: .public), \(share) of its notes, time \(own.times)")
        guard share >= course.hard || own.times >= settings.tries else {
            own.next = passage.again()
            loose = own
            return report = "Free tempo: \(AtSight.percent(share))% of the notes, once more"
        }
        report = "Free tempo: \(AtSight.percent(share))% of the notes"
        loose = nil
        if let run = own.run {
            runs[run].climb.skip()
            if part == nil { runs[run].climb.isExtra == true ? _ = course.skipped.insert("\(runs[run].id):\(runs[run].climb.key)") : keep(run) }
        }
        if let reading = own.reading { readings[reading].skip() }
        if played[number]?.variation == "loudness" { course.loudness = nil }
        if course.subject == .keys { course.see(passage.id) }
        // The lines of its page that were played before it have been seen, and those after it count as a page.
        if let page = pages[number] {
            course.see(pages: (page.begins ? [] : went.ids) + [String(passage.id.drop { $0 != ":" }.dropFirst())])
            went = ([], .init(), [])
        }
    }

    private func comesLoose() -> Bool {
        guard let next = loose?.next, let old = loose?.number else { return false }
        let number = passages.count
        func same<Value>(_ all: inout [Int: Value]) { all[number] = all[old] }
        same(&pages); same(&beaten); same(&voiced); same(&led); same(&played); same(&facts); same(&parts); same(&questions)
        self.before[number] = decks
        write(next)
        (loose!.number, loose!.next) = (number, nil)
        return true
    }

    // MARK: What the player chooses in a break

    /// What is at hand and was begun, and each one that is over. A piece by itself has only the first.
    func canRepeat(_ passage: Passage) -> Bool {
        // What the app played comes again with what was played after it.
        guard phase == .paused || phase == .stopped, !verdict.isAsking, !(asksByEar && passage.tapping?.isHeard == true), let number = passages.firstIndex(where: { $0 === passage }) else { return false }
        return number < max(playing, answered) ? part == nil : number == playing && (from > 0 || !passage.heard.isEmpty)
    }

    /// "Once more": what is at hand begins anew. One that is over comes before that, and counts for nothing but the time and the errors.
    func onceMore(_ passage: Passage) {
        settle()
        guard canRepeat(passage), let number = passages.firstIndex(where: { $0 === passage }) else { return }
        log.notice("once more: \(passage.id, privacy: .public)")
        silence()
        verdict.drop()
        // One that is just over is judged first.
        while answered < playing { answer() }
        let place = number < answered ? max(playing, answered) : number
        if number < answered {
            // By ear it is heard first, as it was.
            let heard = asksByEar && number > 0 && passages[number - 1].tapping?.isHeard == true ? [passages[number - 1].again(isRepeated: true)] : [], own = place + heard.count
            keep(Array(place..<passages.count), from: place, after: heard + [passage.again(isRepeated: true)])
            func same<Value>(_ all: inout [Int: Value]) { all[own] = all[number] }
            same(&beaten); same(&voiced); same(&led); same(&pages); same(&played); same(&facts); same(&parts)
        }
        (playing, from, hidden, isGap, atVerdict, phase) = (place, 0, 0, false, nil, .ready)
        sounding = sounding.filter { $0 < place }
        // A practice round in free tempo would go on where it stood.
        if passages[place].isFree { passages[place].rewind() }
        current = row(at: 0)
        tellClimb()
    }

    func stop() {
        // What is still being drawn comes no more.
        (coming, drawn) = (nil, nil)
        guard phase != .stopped else { return }
        record()
        // Left before the player's verdict: the exercise counts all the same.
        while answered < playing + (atVerdict == nil ? 0 : 1), answered < passages.count { answer() }
        atVerdict = nil
        // A practice round that was played to its end was the first look.
        if answered < passages.count, passages[answered].isPractice, !passages[answered].isFree, passages[answered].isScheduled, passages[answered].next == nil { answer() }
        // Of a piece also the bars that were reached count.
        if part != nil, answered < passages.count { answer() }
        log.notice("\(self.course.subject.rawValue) stops after \(self.answered) exercises")
        (course.waiting, course.skipped, course.anyway) = ([], [], false)
        if isAutomatic { course.closeCheckUp() }
        phase = .stopped
        end()
    }

    /// The player is done with the round in free tempo: what comes after it begins.
    func done() {
        guard asksDone else { return }
        let own = passages[playing], time = Self.now
        log.notice("done with \(own.id, privacy: .public)")
        rouse(at: time)
        touched = time
        if isFree {
            own.finish(at: time)
            return advance(to: time)
        }
        // The last note of a movement was struck: the next one is counted off.
        if !own.isFree {
            own.leave()
            return stops(own) ? halt() : finish(goesOn: true)
        }
        // The hands go back to the keys before the first beat of the count-off.
        own.finish(at: playing + 1 < passages.count && passages[playing + 1].isFree ? time : time + 0.3)
        close(own)
        advance(to: time)
    }

    /// Every note of the movement was struck or is past, and another one comes.
    private var isMovementPlayed: Bool { isLast && hasNext && !isFree && playing == passages.count - 1 && !passages[playing].isFree && passages[playing].isScheduled && passages[playing].next == nil }
    /// Then the button for it says so.
    var asksNext: Bool { asksDone && hasNext && playing == passages.count - 1 }

    private func tellDone() {
        let isThere = phase == .playing && passages.indices.contains(playing), isSought = isThere && passages[playing].isSought
        let own = isThere && !isSought && ((isFree || passages[playing].isFree) && passages[playing].isScheduled && !passages[playing].isDone || isMovementPlayed)
        if own != asksDone { asksDone = own }
        let awaits = own && (isFree || passages[playing].isFree) && !passages[playing].isThrough
        if awaits != awaitsNotes { awaitsNotes = awaits }
        let hears = phase == .playing && willAskAgain == true
        if hears != asksAgain { asksAgain = hears }
    }
    /// By the question itself: some are in free tempo although that is switched off (`isAlone`), and of progressions only some are heard.
    var willAskAgain: Bool? {
        guard passages.indices.contains(playing) else { return nil }
        return leadsToSearch(playing) || passages[playing].isSought && !passages[playing].isDone && playing > 0 && passages[playing - 1].tapping?.isHeard == true
    }

    /// The app plays it, and then it is looked for without a beat: none is heard with it either.
    private func leadsToSearch(_ number: Int) -> Bool { passages[number].tapping?.isHeard == true && (number + 1 < passages.count ? passages[number + 1] : heard)?.isSought == true }

    /// Plays what is looked for once more, from its beginning. What was found of it stays found.
    func replay() {
        guard phase == .playing, asksAgain else { return }
        let number = passages[playing].tapping?.isHeard == true ? playing : playing - 1
        guard passages.indices.contains(number), passages[number].tapping?.isHeard == true else { return }
        log.notice("to hear once more: \(self.passages[number].id, privacy: .public)")
        passages[number].schedule(start: Self.now + Self.lead, tick: passages[number].pace)
        perform(number, from: 0)
        if number < playing { passages[playing].hearAgain() }
    }

    /// The app plays once more what is looked for: until when no key counts, and when it is over.
    private var sounds: (last: Double, end: Double)? {
        guard passages.indices.contains(playing), passages[playing].isSought, playing > 0, case let own = passages[playing - 1], own.tapping?.isHeard == true, own.isScheduled else { return nil }
        return (own.lastSound, own.end)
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
                try? await Clock.wait((notes.map(\.off).max() ?? 0) + 0.5)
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
        tellDone()
        task?.cancel()
        (count, turn) = (nil, nil)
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
        rouse(at: time)
        touched = time
        // With its last note all of it was heard: whoever knows it begins, also while that one sounds.
        if down, passages[playing].tapping?.isHeard == true, playing + 1 < passages.count, passages[playing + 1].isSought, time >= passages[playing].lastSound { passages[playing].cut(at: time) }
        if down, let sounds, time < sounds.end {
            guard time >= sounds.last else {
                strays += 1
                return log.notice("no effect \(key): the app plays it once more")
            }
            passages[playing - 1].cut(at: time)
        }
        // For the recording it belongs to the exercise that has begun, or is about to.
        if down { (near.last { $0.isScheduled && time > $0.start - 0.25 } ?? passages[playing]).keep(key, true, statistics.notes.velocities([key])[0], at: time) } else { near.forEach { $0.keep(key, false, 0, at: time) } }
        if isFree {
            if down {
                passages[playing].add(press: key, at: time, as: passages[playing].follow(passages[playing].own(key, at: time), at: time, velocity: statistics.notes.velocities([key])[0]))
                advance(to: time)   // no fault: the next look at the clock does the same, a moment later
            }
            return
        }
        if down { stand(time, isStruck: true) }
        advance(to: time)
        if passages[playing].isFree {
            let own = passages[playing], before = playing > 0 && !passages[playing - 1].isFree ? passages[playing - 1] : nil
            guard down else { return release(key, time) }
            if playing > 0, passages[playing - 1].isWithLast(key, at: time) { return log.notice("no mistake \(key): it belongs to the last chord of the exercise before") }
            if let opening, time > opening.at - 0.25 { wait() }
            // A last note of the exercise before may still come late.
            if let before, let late = before.match(before.own(key, at: time), at: time) {
                release(key, time)
                before.press(late.due, late: late.late, velocity: statistics.notes.velocities([key])[0], struck: key)
                before.add(press: key, at: time, for: late.due)
                held[key] = (before, late.due)
            } else if let opening {
                strays += 1
                log.notice("no effect \(key): \(Int((opening.at - time) * 1000)) ms before the music begins")
            } else {
                own.add(press: key, at: time, as: own.follow(own.own(key, at: time), at: time, velocity: statistics.notes.velocities([key])[0]))
                // With its last note the pedal ends it, from that key on.
                tellDone()
            }
            return
        }
        // Two keys struck by one hand at once are one stroke, where any key counts.
        if down, passages[playing].tapping?.split != nil {   // no fault: elsewhere each key is a tone of its own, and none can be struck twice in 30 ms
            let tone = passages[playing].own(key, at: time)
            if let last = struck[tone], time - last < 0.03 { return log.notice("no mistake \(key): one stroke with the key \(Int((time - last) * 1000)) ms before") }
            struck[tone] = time
        }
        guard down else { return release(key, time) }
        // The keys of an ornament belong there, unless one comes in time for a note of the next exercise.
        let turning = near.last { $0.isScheduled && !$0.isFree && $0.isTurning($0.own(key, at: time), at: time) }
        let matches = near.compactMap { passage in passage.match(passage.own(key, at: time), at: time).map { (passage: passage, due: $0.due, late: $0.late) } }
            .filter { turning == nil || $0.passage === turning || abs($0.late) <= Double(settings.timing) / 1000 }
        if let best = matches.min(by: { abs($0.late) < abs($1.late) }) {
            // Struck again before it was told as up, it held the note before until now.
            release(key, time)
            best.passage.press(best.due, late: best.late, velocity: statistics.notes.velocities([key])[0], struck: key)
            best.passage.add(press: key, at: time, for: best.due)
            held[key] = (best.passage, best.due)
        } else if stops(passages[playing]), time > passages[playing].end {
            log.notice("no effect \(key): the exercise is over")
        } else if time > begin - passages[playing].reach {
            // For the exercise whose open note is the nearest: a first note may come before the last bar is over.
            // One that is over has to do with it only where a note of its end is still open.
            let own = turning ?? near.filter { $0 === passages[playing] || $0.isScheduled && !$0.isFree && time > $0.start - $0.reach && (time < $0.end || $0.distance(at: time) < $0.reach) }.min { $0.distance(at: time) < $1.distance(at: time) } ?? passages[playing]
            own.add(press: key, at: time, as: own.pressWrong(own.own(key, at: time), at: time))
            // Struck again before it was told as up, it goes on for the note it was struck for.
            if held[key] == nil { held[key] = (own, nil) }
            if own.tapping?.isHeard == true { strays += 1 }
        } else {
            strays += 1
            log.notice("no effect \(key): \(Int((self.begin - time) * 1000)) ms before the music begins")
        }
    }

    private func release(_ key: Int, _ time: Double) {
        guard let hold = held.removeValue(forKey: key) else { return }
        if let due = hold.due { hold.passage.release(due, at: time, pedal: isPedalDown) } else { hold.passage.lift(key, at: time) }
    }

    /// The end of a practice round in free tempo tells when what comes after it begins.
    private func close(_ passage: Passage) {
        // Nothing can change it any more: whether the exercise rests now is known before the next one is counted off.
        while answered <= playing { answer() }
        if let own = turns[playing], runs[own].climb.isOver, playing + 1 < passages.count {
            for number in playing + 1..<passages.count { turns[number] = nil }
            rows.removeAll { row in passages[(playing + 1)...].contains { $0 === row.passage } }
            passages.removeSubrange((playing + 1)...)
        }
        guard playing + 1 < passages.count else { return }
        click = (playing + 1, -gap(before: passages[playing + 1], after: passage))
        for number in passages.indices.dropFirst(playing + 1) { schedule(passages[number], at: beginning(of: passages[number], after: passages[number - 1])) }
    }

    /// Where the beat stands now in a row, from its left end; in the countdown and in a break, where the music goes on. In free tempo there is no beat, and nothing marks a place.
    func position(in row: Row) -> Double? {
        guard phase != .stopped, atVerdict == nil else { return nil }
        if isFree || row.passage.isFree { return nil }
        // By ear it would beat the time, and among hidden notes tell their rhythm.
        let isByEar = row.passage.tapping?.isByEar == true
        if isByEar, !ticksByEar { return nil }
        // What comes after one in free tempo has no time yet.
        guard phase != .playing || row.passage.isScheduled else { return nil }
        let first = row.passage === passages[playing] ? Double(from) : 0
        let tick = phase != .playing ? first : max(first, row.passage.written((Self.now - row.passage.start) / row.passage.tick))
        guard tick >= Double(row.line.start), tick < Double(row.line.end) else { return nil }
        let beats = row.passage.beats
        return row.line.cursor(tick, isByEar && settings.cursor == .notes ? .beats : settings.cursor, beat: beats[beats.number(at: tick)].tick, bars: row.passage.bars, edges: row.edges)
    }

    /// What comes after a row: the music goes on in the next one, or another exercise follows after so many beats, as soon as these are known. Where a mistake has been made and free tempo follows, no count is announced.
    enum Ending: Equatable { case goesOn, counted(Int?) }
    func ending(of row: Row) -> Ending? {
        if Int(row.line.end) < row.passage.piece.ticks { return .goesOn }
        guard !isFree, let number = passages.firstIndex(where: { $0 === row.passage }) else { return nil }
        guard number + 1 < passages.count else { return isWaiting && !comesFree && !asksByEar && !listens(number) ? .counted(nil) : nil }
        if number + 1 == begun || beginsAtOnce(passages[number + 1]) { return nil }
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
        guard phase == .playing, let next = passages.firstIndex(where: { $0 === row.passage }).map({ $0 + 1 }), next < passages.count else { return 0 }
        let passage = passages[next]
        let all = gap(before: passage, after: row.passage)
        if passage.isFree { return next > playing ? 0 : opening == nil ? all : count.map { max(0, all - $0 + 1) } ?? 0 }
        guard passage.isScheduled else { return 0 }
        return min(all, max(0, passage.beats.number(at: (Self.now - passage.start) / passage.tick + Double(passage.beats[0].tick)) + 1 + all))
    }

    /// Which of the beats that are counted after a row begin a bar.
    func strong(after row: Row, _ count: Int) -> [Bool] {
        guard let next = passages.firstIndex(where: { $0 === row.passage }).map({ $0 + 1 }), next < passages.count else { return Array(repeating: false, count: count) }
        return passages[next].beats.strong(count)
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
        if coming != nil { return false }
        if heard != nil || !rounds.isEmpty || loose == nil && !(following.isEmpty && toPlay.isEmpty) { return append() }
        // What is played in free tempo comes once more, or the next one, when the player is done with it.
        if loose?.next != nil { return comesLoose() }
        if loose != nil {
            isWaiting = true
            return false
        }
        guard !isLast, !isWaiting else { return false }
        // Another keyboard may have been connected in the middle of it, or the last thing that was chosen taken out.
        guard !isAutomatic || !course.isEmpty else { return false }
        // The same comes again, or another one.
        if asksByEar || passages.last?.isSought == true, answered < passages.count {
            isWaiting = true
            return false
        }
        // What a whole piece showed tells which one comes next.
        if isWhole, answered < passages.count {
            isWaiting = true
            return false
        }
        ask()
        // One is worked to its end, and what comes next in it the round that was played last tells.
        let open = runs.indices.last { !runs[$0].climb.isOver }
        if let open, turns.contains(where: { $0.key >= answered && $0.value == open }) {
            isWaiting = true
            return false
        }
        // Whether new music stays its last round tells.
        if read.contains(where: { $0.key >= answered }) {
            isWaiting = true
            return false
        }
        // As many of an exercise for the loudness as it takes at least.
        if let own = course.loudness, played.filter({ $0.key >= answered && $0.value.variation == "loudness" && !passages[$0.key].isPractice }).count >= Course.twice - own.right {
            isWaiting = true
            return false
        }
        let own = open.map { runs[$0] }
        (pace, pushed, climbing, beating, altered) = (own.map { ($0.climb, $0.id) }, own?.pushed, own?.climbing, own?.beating ?? "", own?.altered)
        let isPlacing = isAutomatic && course.isPlacing
        // Asked only between two that are pushed: each takes as long as it takes.
        let asks = !isPlacing || course.asksMore, hasTime = asks && (own != nil || repeated != nil || course.loudness != nil || passages.isEmpty || isOver?(self.open) != true)
        if hasTime, append() { return true }
        if coming != nil { return false }
        if answered < passages.count, isPlacing { isWaiting = true } else { isLast = true }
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
        if coming != nil { return false }
        let began = Self.now, still = decks
        let passage: Passage, goesOn = heard != nil || !rounds.isEmpty
        /// Each passage is another one: music to read, tunes, and what is asked for as it was heard.
        var isNew = false
        course.pending = Set(passages[min(answered, passages.count)...].compactMap(\.item))
        if let next = rounds.first {
            rounds.removeFirst()
            (passage, isNew) = (next.passage, true)
            func same<Value>(_ all: inout [Int: Value]) { all[passages.count] = all[next.of] }
            same(&beaten); same(&led); same(&facts); same(&asked)
            // Only the first answer counts, whatever is changed in between.
            if readings.last!.runs > 0 { asked[passages.count]?.time = 2 }
        } else if course.subject == .rhythm {
            guard let next = rhythm() else { return false }
            // A real piece is another one each time, too; what is made up is worked up its ladder.
            (passage, isNew) = (next, !settings.autoRhythm && settings.rhythm.kind == .echo || pace == nil && beaten[passages.count]?.exercise.piece != nil)
        } else if asksByEar {
            guard let next = phrase() else { return false }
            (passage, isNew) = (next, asked[passages.count]?.stays == true)
        } else if course.subject == .harmony {
            guard let next = progression() else { return false }
            passage = next
        } else if course.subject == .leads {
            guard let next = lead() else { return false }
            // A tune from memory has steps of its own, and a whole one is as long as a piece.
            (passage, isNew) = (next, led[passages.count].map { $0.exercise.way != .heart && !recent.last!.isWhole } ?? true)
        } else if course.subject == .spare {
            guard let next = nextPage() else { return false }
            passage = next
        } else if course.subject == .technique {
            guard let next = exercise() else { return false }
            passage = next
        } else if course.subject == .passages {
            guard let next = part == nil ? excerpt() : whole() else { return false }
            passage = next
        } else if course.subject == .transposing {
            guard let next = transposed() else { return false }
            (passage, isNew) = (next, !settings.transposing.isFree)
        } else if let next = second() {
            passage = next
        } else if course.subject != .keys {
            // By ear nothing is there that is played in a row.
            return false
        } else if let next = drawn, isWhole, asksWhole {
            (drawn, passage, isNew) = (nil, found(next), true)
        } else if settings.autoKeys {
            if isWhole != asksWhole {
                guard stock() else { return false }
                shelf?.favour(course.gaps)
                series.left = 0
            }
            // With few keys another one may have what the first one has not.
            var next = choose()
            for _ in 0..<(settings.room.isWhole && !isWhole ? 0 : 5) where next == nil && coming == nil {
                series.left = 0
                next = choose()
            }
            if next == nil, coming == nil, leavesWhole(), stock() {
                series.left = 0
                next = choose()
            }
            guard let next else { return false }
            (passage, isNew) = (next, true)
        } else {
            guard let next = pick() else { return false }
            (passage, isNew) = (next, true)
        }
        // It stays until enough of it is right: not in a check-up, and not where the whole session has no beat.
        if isNew, !settings.once, !isFree, !isCheckUp {
            if !goesOn { readings.append(AtSight(bars: settings.bars)) }
            read[passages.count] = readings.count - 1
        }
        passage.comesLate = phase == .playing && passages.last.map { Self.now > $0.end } == true
        passage.isRung = passage.comesLate && ended == passages.count
        passage.cameIn = phase == .playing && (passages.count <= playing + 1 || passages.last?.comesIn == true) ? ProcessInfo.processInfo.systemUptime : nil
        if let part = parts[passages.count] { passage.bars = part.bars }
        if isAutomatic, course.isPlacing, var own = course.asks {
            if course.subject == .keys { own = .init(item: passage.item ?? own.item, level: course.placedLevel) }
            questions[passages.count] = own
            if !goesOn {
                let seconds = length(ofCheckUp: passage)
                guard course.hasTime(seconds) else {
                    log.notice("the check-up ends in time: \(passage.id, privacy: .public) would take \(Int(seconds)) s, and it has gone on for \(Int(self.course.placement?.seconds ?? 0)) s")
                    (heard, questions[passages.count]) = (nil, nil)
                    course.finishPlacing()
                    return more()
                }
                course.expects = seconds
            }
        }
        self.before[passages.count] = still
        let id = unread(passage), late = passage.comesLate, stands = passages.count - playing, seconds = passages.isEmpty ? 0 : open
        /// A round before the one that is graded, with the same notes.
        func before(_ first: Passage) {
            let number = passages.count
            (first.comesLate, first.isRung, passage.comesLate, passage.isRung, first.cameIn) = (passage.comesLate, passage.isRung, false, false, passage.cameIn)
            passage.cameIn = nil
            write(first)
            if phase == .playing, number > 0 { schedule(first, at: beginning(of: first, after: passages[number - 1])) }
            func same<Value>(_ all: inout [Int: Value]) { all[number + 1] = all[number] }
            same(&beaten); same(&voiced); same(&played); same(&facts); same(&parts); same(&questions); same(&read)
        }
        var isLeft = true
        if let pace, passage.tapping?.isHeard != true {
            passage.isPushed = true
            if let last = runs.indices.last, !runs[last].climb.isOver { (runs[last].climb.per, runs[last].pushed) = (pace.climb.per, pushed) } else {
                runs.append(Run(climb: pace.climb.begun(reads: reads), id: pace.id, pushed: pushed, climbing: climbing, beating: beating, altered: altered))
            }
            let climb = runs.last!.climb, begins = climb.begins == true
            for number in climb.played..<max(climb.played, climb.frees) {
                turns[passages.count] = runs.count - 1
                before(passage.practice(isFree: !begins || settings[practice: course.subject] != .beat, keepsSecret: false, isByHeart: isByHeart(runs.last!), round: "Free tempo, round \(number + 1) of \(climb.frees)", without: climb.words))
            }
            // After the last failure of the day nothing is graded any more.
            if climb.ends { isLeft = false } else { turns[passages.count] = runs.count - 1 }
        }
        if let id {
            // Both stand there at once: what is graded after it is the same.
            practices[passages.count] = id
            before(passage.practice(isFree: settings[practice: course.subject] == .free, keepsSecret: course.isPlacing))
        }
        if isLeft { write(passage) }
        if isLeft, phase == .playing, passages.count > 1 { schedule(passage, at: beginning(of: passage, after: passages[passages.count - 2])) }
        // The round in free tempo before it is over already: its beats begin now.
        if phase == .playing, passages[playing].isFree, passages[playing].end < .infinity, playing + 1 < passages.count { click = (playing + 1, -gap(before: passages[playing + 1], after: passages[playing])) }
        log.notice("line \(self.rows.count) ready in \((Self.now - began) * 1000) ms, \(late ? "late: the one before was over" : "in time", privacy: .public); \(stands) exercises stood there, \(Int(seconds)) s to play")
        return true
    }

    /// How long an exercise of a check-up takes as it is written, with its count-offs, and with the rounds before it in which it is heard and read.
    private func length(ofCheckUp passage: Passage) -> Double {
        let isHeard = passage.tapping?.isHeard == true, isRead = isHeard ? reads && [.rhythm, .harmony].contains(course.subject) : unread(passage) != nil
        let count = settings.countWait + Double(passage.beats.span(passage.beats.counted(settings.countdown, at: passage.pace))) * passage.pace, all = passage.sounds(passage.piece.ticks) * passage.pace
        // Short notes are read slower than they are played: half a second for each moment.
        let moments = Set(passage.piece.notes.filter { $0.key > 0 && $0.end > $0.start }.map(\.start)).count
        let slowly = max(all, 0.5 * Double(moments))
        if isHeard, heard?.isSought == true { return settings.countWait + all + slowly }   // no fault: an answer is only to come while the app plays
        // Chords by their symbols: until all their keys are found.
        if passage.isSought { return settings.countWait + 2 * Double(moments) }
        return count + all + (isHeard ? settings.countWait + all : 0) + (isRead ? (settings.countsFree || settings[practice: course.subject] != .free ? count : 0) + slowly : 0)
    }

    /// The same passage comes again: in free tempo and then with the beat, or with the beat alone. What was to be heard before it is heard before each.
    private func repeats(_ number: Int, isFree: Bool = true) {
        let own = passages[number], next = own.again(), listens = listens(number)
        next.isAgain = !readings[read[number]!].isNew
        for round in (isFree ? [free(own, read[number]!)] : []) + [next] {
            if listens { rounds.append((passages[number - 1].again(), number)) }
            rounds.append((round, number))
        }
    }

    /// Each round of it is heard first.
    private func listens(_ number: Int) -> Bool { number > 0 && passages[number - 1].tapping?.isHeard == true && read[number] != nil && read[number - 1] == read[number] }

    /// An exercise that is not worked to a tempo, as the course names it: the first time in a session a practice round comes before the one that is graded.
    private func unread(_ passage: Passage) -> String? {
        guard isAutomatic, pace == nil, passage.tapping?.isHeard != true, !passage.isSought else { return nil }
        let number = passages.count, id: String? = switch course.subject {
        case .rhythm: beaten[number].flatMap { $0.variation == nil ? $0.exercise.item : nil }
        case .harmony: voiced[number].flatMap { $0.variation == nil ? Harmony.group($0.item) : nil }
        case .technique: played[number].flatMap { course.isPlacing ? Drill.split($0.item)?.group : "\($0.item) \($0.drill.id)" }
        default: nil
        }
        guard let id, reads, !begins.contains(id), !practices.contains(where: { $0.key >= answered && $0.value == id }) else { return nil }
        return id
    }

    private func write(_ passage: Passage) {
        passage.goesOn = passages.count > begun && passages.last.map { isOnePiece(passage, after: $0) } ?? false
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

    /// Technique as it is chosen, with a beat: each exercise is worked, up to the tempo that is set or beyond it.
    private var worksTechnique: Bool { course.subject == .technique && !settings.autoTechnique && !settings.technique.isFree && !settings.technique.inPieces }

    var isCheckUp: Bool { isAutomatic && course.isPlacing }
    /// Each exercise begins with a round that is not graded.
    private var reads: Bool { settings[practice: course.subject] != .off }
    /// What is asked by ear was not right yet, and comes again.
    var isMissed: Bool { passages.indices.contains { $0 >= playing && (passages[$0].isAgain || asked[$0].map { $0.time > 1 } == true) } }
    /// Whether what is played decides what comes.
    private var isAutomatic: Bool { asksByEar ? settings[autoQuiz: course.subject] : course.subject == .rhythm ? settings.autoRhythm : course.subject == .harmony ? settings.autoHarmony : course.subject == .leads ? settings.autoLeads : course.subject == .spare ? settings.autoSpare : course.subject == .transposing ? settings.autoTransposing : course.subject == .technique ? settings.autoTechnique : course.subject == .passages ? part == nil : settings.autoKeys }

    /// The next exercise of Technique. One that cannot be engraved is left out.
    private func exercise() -> Passage? {
        // To see whether a pattern lies on the keys takes no time.
        for _ in 0..<(settings.room.isWhole ? tries : 1000) {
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
                            climb.per = drill.perBeat
                            (pushed, climbing, pace) = (Technique.Exercise(drill: drill, keys: own.keys.map(MusicKey.init)), own, (climb, own.id))
                        case .loudness: variation = "loudness"
                        case .piece(let group): guard begins(pieceWith: group) else { continue }
                        case nil: return nil
                        }
                    }
                    if let id = pace?.id, Figures.extract(id) != nil {
                        if let next = piece(id) { return next }
                        continue
                    }
                    if let climb = pace?.climb {
                        (drill, key, speed) = (pushed!.drill, MusicKey(rawValue: climb.key), Double(climb.tempo))
                        variation = climbing!.variation
                    } else {
                        let (group, own) = course.loudness.map { ($0.group, $0.key) } ?? course.simple()
                        (speed, key) = (handSpeeds[group] ?? max(60, min(240, 0.6 * course.speed(group))), MusicKey(rawValue: own))
                        drill = Drill(group, speed: speed, hand: nil, variation: nil)
                    }
                    item = "\(drill.group):\(key.rawValue)"
                }
                tempo = max(1, Int((speed / drill.perBeat).rounded()))
            } else {
                if worksTechnique {
                    // One comes until it is put away for the day, key after key; then the next one.
                    while pace?.climb.isOver != false {
                        guard let next = exercises.last else { return nil }
                        guard let climb = next.climb(settings.technique, anyway: had, reads: reads, settings.push) else {
                            log.notice("\(next.id, privacy: .public) had its turn today")
                            exercises.removeLast()
                            continue
                        }
                        log.notice("climb \(next.id, privacy: .public) \(climb.account, privacy: .public)")
                        (pace, pushed) = ((climb, next.id), next)
                        if settings.technique.changes { pushed!.drill.shade = nil }
                    }
                    (drill, key, tempo) = (pushed!.drill, MusicKey(rawValue: pace!.climb.key), pace!.climb.tempo)
                } else {
                    if let own = pace, !own.climb.isOver, Figures.extract(own.id) != nil {
                        if let next = piece(own.id) { return next }
                        continue
                    }
                    if drills.isEmpty { drills = course.swaps.of(settings.technique) }
                    guard let next = drills.popLast() else { return nil }
                    if settings.technique.inPieces {
                        // One for each pattern, not for each key: a piece has its own.
                        while drills.last?.drill.group == next.drill.group { drills.removeLast() }
                        // In free tempo there is none to be worked up to.
                        if isFree, let id = course.extract(next.drill.group, not: lastPiece), let own = piece(id) { return own }
                        if !isFree, begins(pieceWith: next.drill.group), let own = piece(pace!.id) { return own }
                        continue
                    }
                    (drill, key, tempo) = (next.drill, next.key, settings.technique.tempo)
                }
                item = "\(drill.group):\(key.rawValue)"
            }
            do {
                guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
                // The same notes each time until it is learned.
                var drill = drill.numbered(pace.map { Speeds.shared.number($0.id, key.rawValue) } ?? 0, in: key, settings.room).fitted(in: key, settings.room)
                guard settings.room.isWhole || settings.room.fits(drill.hands(in: key).joined().joined().map(\.key)) else { throw Lacks(room: settings.room) }
                if variation == "part" { drill.cut = drill.around(Speeds.shared.spot(drill.group, key.rawValue)?.place ?? 0, in: key) }
                if settings.autoTechnique ? variation == "loudness" : settings.technique.changes && pushed?.drill.shade == nil {
                    if let own = course.loudness { drill.shade = own.shade } else {
                    let plain = try drill.piece(in: key, engraver), hands = drill.hands == 2 ? 2 : 1
                    if let shade = Shades.shared.next({ $0.fits(plain.ticks, notesPerBeat: Double(drill.figure), hands: hands, chords: plain.hasChords) }) { drill.shade = shade }
                    }
                    if variation == "loudness", course.loudness == nil { course.loudness = .init(group: drill.group, key: key.rawValue, shade: drill.shade) }
                    // While its speed is pushed it keeps the same one.
                    pushed?.drill.shade = drill.shade
                }
                let page = settings.autoTechnique ? variation == "symbol" ? .symbol : .notes : settings.technique.page
                let piece = try drill.piece(in: key, engraver, fingers: page == .notes ? settings.technique.fingers : .none)
                let next = settings.technique.order == .random ? "the next key" : "the next key by \(settings.technique.order.rawValue.lowercased())"
                let title = page == .notes ? drill.title(in: key) : page == .symbol ? drill.symbol(in: key) : "\(drill.name): \(next)"
                let details = (climbing?.level.map { [$0] } ?? []) + drill.details, remark = course.isPlacing ? course.remark(item) : nil, free = isFree
                func heading(_ tempo: Int, _ more: String?) -> String {
                    "\(title)\n" + (details + [climbing.flatMap { course.advice($0.group) } ?? "", free ? "in free tempo" : "\(tempo) quarter notes a minute", remark ?? more ?? ""].filter { !$0.isEmpty }).joined(separator: " · ")
                }
                played[passages.count] = (drill, item, variation)
                let settings = fitted(settings, drill)
                let isStepwise = drill.form == .reach && (settings.technique.oneByOne || variation == "next")
                let passage = Passage(piece, settings, tempo: tempo, hand: drill.hands < 2 ? drill.hands : nil, caption: heading(tempo, pace?.climb.words), item: item,
                               extract: (drill.id, course.subject.title, drill.source.level), strict: settings.strict, accent: drill.accent, shade: drill.shade, heart: page == .notes && !isStepwise ? 0 : 1, isStepwise: isStepwise, isByHand: !drill.form.isPedalled, swing: Double(drill.swing) / 100)
                return try lying(passage)
            } catch {
                log.error("exercise \(drill.id, privacy: .public) in \(key.name, privacy: .public): \(error, privacy: .public)")
                if variation == "loudness" { course.loudness = nil }
                leaveOut(error)
            }
        }
        return nil
    }

    /// An extract of a real piece with the pattern of a group begins its climb; not where there is none that is open today.
    private func begins(pieceWith group: String) -> Bool {
        pace = course.extract(group, not: lastPiece).flatMap { id in course.climb(extract: id, settings.push).map { ($0, id) } }
        if let pace { log.notice("climb \(pace.id, privacy: .public) \(pace.climb.account, privacy: .public)") }
        return pace != nil
    }

    /// An extract by its name in the record of the speeds (`Figures.id`), at the tempo to which it has come. It is worked and judged as an exercise; how loud each note is the music says.
    private func piece(_ id: String) -> Passage? {
        guard let (group, row) = Figures.extract(id), let drill = Drill(group) else { return nil }
        do {
            let library = Library.shared, piece = try library.piece(row.extract, in: row.key), tempo = pace?.climb.tempo ?? settings.technique.tempo
            pace?.climb.per = piece.metre.quarters
            let named = Figures.isOwn(group) ? "\(drill.name.capitalizedFirst) in a real piece" : "Like “\(drill.name)”, in a real piece"
            let caption = "\(named)\n" + [library.title(row.extract), isFree ? "in free tempo" : piece.tempo(tempo), pace?.climb.words].compactMap { $0 }.joined(separator: " · ")
            let passage = try lying(Passage(piece, whole(settings), tempo: tempo, caption: caption, item: "\(group):\(row.key.rawValue)", extract: (row.id, library.work(row.extract).style, row.level), strict: isFree ? nil : shaped))
            (lastPiece, facts[passages.count]) = (row.id, .init(figure: group))
            return passage
        } catch {
            log.error("piece \(row.id, privacy: .public): \(error, privacy: .public)")
            leaveOut(error)
            return nil
        }
    }

    /// A real piece in Scales and exercises has both hands as they are written, whatever is set for the exercises.
    private func whole(_ settings: Settings) -> Settings {
        var own = settings
        (own.options.rhythmOnly, own.options.hands, own.options.transposes, own.options.sings) = (false, 2, false, false)
        return own
    }

    /// What cannot be drawn makes room for another one: it would be the same again.
    private func leaveOut(_ error: any Error) {
        guard let own = pace else { return }
        if error is Lacks { Speeds.shared.lacks(own.id, own.climb.key) } else { Speeds.shared.leaveOut(own.id, own.climb.key) }
        pace = nil
    }

    /// Nothing asks for a key that is not there: what goes farther makes room for another one.
    private func lying(_ passage: Passage) throws -> Passage {
        guard passage.fits(settings.room) else { throw Lacks(room: settings.room) }
        return passage
    }
    /// With few keys more has to be looked at until something lies on them.
    private var tries: Int { settings.room.isWhole ? 5 : 40 }

    // MARK: Rhythm

    /// The next exercise of Rhythm. One that is to be heard first comes twice: the app plays it, then the user.
    private func rhythm() -> Passage? {
        if let next = heard {
            beaten[passages.count] = beaten[passages.count - 1]
            heard = nil
            return next
        }
        for _ in 0..<tries {
            guard let (drawn, variation, listens) = settings.autoRhythm ? chooseRhythm() : pickRhythm() else { return nil }
            // Where the hands do not lie on the keys the same rhythm is tapped.
            let chosen = drawn.lying(on: settings.room) ?? drawn.tapped
            do {
                guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
                let own = settings.rhythm, (exercise, piece) = try chosen.engraved(engraver)
                pace?.climb.per = exercise.metre.quarters / exercise.share
                let isEcho = settings.echoes, remark = settings.autoRhythm ? course.remark(exercise.item) : nil
                var tapping = Passage.Tapping(split: exercise.on == .tap ? own.split : nil, share: own.share)
                (tapping.isAccompanied, tapping.isByEar, tapping.secret) = (exercise.isAccompanied, isEcho, isEcho ? Set(piece.notes.indices) : [])
                if exercise.swings { tapping.swing = Double(own.swing) / 100 }
                (tapping.bends, tapping.isSparse, tapping.accents) = (exercise.bends, exercise.item.hasPrefix("alone:"), exercise.accents)
                let judged = judged(settings), strict = own.judgesEvenness && exercise.piece == nil ? evenly(settings) : nil
                func passage(_ tapping: Passage.Tapping) -> Passage {
                    let words = isEcho ? own.kind.rawValue : exercise.title
                    let hands = exercise.hand.map { ["right hand", "left hand"][$0] }
                    // Of the climb, else the exercise's own.
                    let beats = pace.map { Double($0.climb.tempo) } ?? Double(exercise.sheet.tempo) / exercise.share, tempo = max(10, Int((exercise.share * beats).rounded()))
                    let texts = exercise.details.map { pace != nil && $0.hasSuffix(" a minute") ? exercise.metre.tempo(tempo) : $0 }
                    let details = [exercise.on == .tap ? "any key" : piece.key.name, hands] + texts + [pace?.climb.words ?? remark]
                    var tapping = tapping
                    tapping.symbols = self.words(over: exercise, beats)
                    let next = Passage(piece, judged, tempo: tempo, hand: exercise.hand, caption: words + "\n" + details.compactMap { $0 }.joined(separator: " · "), item: exercise.item,
                                       extract: (exercise.item, course.subject.title, exercise.level), strict: strict, tapping: tapping)
                    if exercise.piece == nil { next.bars = exercise.sheet.begins }
                    return next
                }
                _ = try lying(passage(tapping))
                beaten[passages.count] = (exercise, variation, pace != nil)
                guard listens || isEcho else { return passage(tapping) }
                heard = passage(tapping)
                (tapping.isHeard, tapping.isAccompanied) = (true, false)
                return passage(tapping)
            } catch {
                log.error("rhythm \(chosen.item, privacy: .public): \(error, privacy: .public)")
                // Other bars of it.
                if !(error is Lacks), let pace { Speeds.shared.learned(bars: settings.autoRhythm ? beating : pace.id) }
            }
        }
        return nil
    }

    /// What stands above a rhythm, with the tempos where it changes.
    private func words(over exercise: RhythmExercise, _ beats: Double) -> [(tick: Int, name: String, more: String)] {
        exercise.words.map { word in (word.tick, word.name + (word.part.map { " to \(exercise.metre.count(Int(($0 * exercise.share * beats).rounded())))" } ?? ""), "") }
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
        search: for _ in 0..<tries {
            let progression: Progression, voicing: Voicing, key: MusicKey, item: String, tempo: Int, variation: String?, shown: Harmony.Shown, pattern: Harmony.Pattern, listens: Bool, under: Accompaniment?, style: Style?
            // By hand: key after key, and from the first one on once more when all had their turn. A style has its beat, and is worked with it.
            if !settings.autoHarmony, own.waits, sought?.isOver != false, pace?.climb.isOver != false, chords.isEmpty { chords = worked.reversed() }
            if !settings.autoHarmony, own.waits, sought?.isOver == false || pace?.climb.isOver != false && chords.last?.style == nil {
                if sought?.isOver != false {
                    pace = nil
                    guard let next = chords.last, let first = next.keys.first else { return nil }
                    chords[chords.count - 1].keys.removeFirst()
                    if chords.last!.keys.isEmpty { chords.removeLast() }
                    sought = Sought(item: "\(next.progression.id):\(next.voicing.rawValue):\(first)", variation: nil, start: 0)
                }
                guard let next = Harmony.split(sought!.item), let home = Harmony.key(sought!.item) else { return nil }
                (progression, voicing, key, item, variation) = (next.progression, next.voicing, home, sought!.item, nil)
                (tempo, shown, pattern, listens, under, style) = (own.tempo, own.shown, own.pattern, settings.listens, nil, nil)
            } else if settings.autoHarmony {
                guard let (chosen, other) = chooseProgression() else { return nil }
                (item, variation) = (chosen, other)
                guard let next = Harmony.split(item), let home = Harmony.key(item) else { return nil }
                (progression, voicing, key, style) = (next.progression, next.voicing, home, Harmony.style(item))
                under = own.fitting.first { "own.\($0.id)" == variation }
                tempo = pace?.climb.tempo ?? Int(course.tempo(harmony: Harmony.group(item)).rounded())
                // The notes stand there until it was right once.
                (shown, pattern) = (variation == "numerals" ? .numerals : settings.showsNew && course[item].steps == 0 && !course.isPlacing ? .notes : .symbols, Harmony.Pattern.allCases.first { "\($0)" == variation } ?? .held)
                listens = settings.listens
            } else {
                // As in Technique: one is worked up to the tempo that is set, key after key.
                while pace?.climb.isOver != false {
                    // The last style had its turn: all of them come once more.
                    guard let next = chords.last else { if own.waits { continue search } else { return nil } }
                    if own.waits, next.style == nil { continue search }
                    guard let climb = next.climb(own.tempo, least: own.slowest, anyway: had, reads: reads, settings.push) else {
                        chords.removeLast()
                        continue
                    }
                    log.notice("climb \(next.id, privacy: .public) \(climb.account, privacy: .public)")
                    pace = (climb, next.id)
                }
                guard let climb = pace?.climb, let next = chords.last else { return nil }
                (progression, voicing, style, key) = (next.progression, next.voicing, next.style, MusicKey(rawValue: climb.key))
                (item, tempo, variation, shown, pattern, listens) = ("\(progression.id):\(style?.id ?? voicing.rawValue):\(key.rawValue)", climb.tempo, nil, own.shown, style == nil ? own.pattern : .held, settings.listens)
                under = voicing == .close && style == nil ? own.fitting.first { $0.id == own.chosenOwn } : nil
            }
            do {
                guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
                // Without a beat, but for a style and for what has the left hand of a piece.
                let waits = own.isFree && under == nil && style == nil
                let start = waits ? sought?.start ?? 0 : pace.map { Speeds.shared.number($0.id, key.rawValue) % 4 } ?? start(item)
                let rounds = settings.autoHarmony ? 1 : own.rounds
                // On few keys one of the places of its first chord may do where another one does not.
                guard let exercise = (0..<(settings.room.isWhole ? 1 : 4)).lazy.compactMap({ [settings] place -> HarmonyExercise? in
                    HarmonyExercise.lying(progression, voicing, style, in: key, tempo: tempo, rounds: rounds, pattern: pattern, own: under, start: (start + place) % 4, isFree: waits, on: settings.room)
                }).first else {
                    if !settings.room.isWhole { throw Lacks(room: settings.room) }
                    throw Music.Unfit("no voicing in \(key.name)")
                }
                // The rhythm of a style is written out once.
                let piece = try exercise.sheet.engraved(engraver, flows: true).piece, first = max(exercise.symbols.dropFirst().first?.tick ?? 0, (style?.ticks ?? 0) * (style?.bars ?? 0))
                var tapping = Passage.Tapping(share: 100)
                (tapping.secret, tapping.shown) = (shown == .notes ? [] : Set(piece.notes.indices), first)
                tapping = accompanied(tapping, exercise, shown != .notes)
                tapping.symbols = exercise.symbols.map {
                    let numeral = own.numbers && !$0.numeral.isEmpty ? Numeral($0.numeral).number(isMinor: key.isMinor) : $0.numeral
                    let more = [shown == .numerals ? "" : numeral, $0.form, $0.tick == 0 ? exercise.begins ?? "" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
                    return ($0.tick, shown == .numerals ? numeral : $0.name, more)
                }
                (tapping.tensions, tapping.chordal) = (exercise.tensions, exercise.chordal)
                let judged = judged(settings, isPedalled: style?.isDry == false)
                func passage(_ tapping: Passage.Tapping) -> Passage {
                    let details: [String?] = [key.name, (style?.name ?? voicing.name).lowercased(), under.map { "left hand as in \($0.name)" } ?? (pattern == .held ? nil : pattern.rawValue.lowercased()), waits ? "in free tempo" : "\(tempo) quarter notes a minute",
                                   pace?.climb.words ?? (settings.autoHarmony ? course.remark(item) : nil)]
                    return Passage(piece, judged, tempo: tempo, caption: progression.label + "\n" + details.compactMap { $0 }.joined(separator: " · "), item: item,
                                   extract: ("\(progression.id):\(style?.id ?? voicing.rawValue):\(shown):\(under == nil ? "\(pattern)" : "own")", course.subject.title, style?.level ?? voicing.level), tapping: tapping)
                }
                _ = try lying(passage(tapping))
                voiced[passages.count] = (exercise, item, variation)
                facts[passages.count] = .init(under: under?.name, shown: shown, pattern: pattern, isSwung: style?.isSwung == true)
                let answer = passage(tapping)
                if waits { answer.waitForNotes() }
                guard listens else { return answer }
                heard = answer
                (tapping.isHeard, tapping.secret) = (true, [])
                let example = passage(tapping)
                if waits { example.closeWithSound() }
                return example
            } catch {
                log.error("progression \(item, privacy: .public): \(error, privacy: .public)")
                if pace == nil, own.isFree, style == nil {
                    course.skipped.insert(item)
                    sought?.isOver = true
                }
                leaveOut(error)
            }
        }
        return nil
    }

    /// From which of its notes up the first chord of an exercise stands: from its root, as nothing came before it. What goes well begins from the others, too, and that note stands under its symbol.
    private func start(_ item: String) -> Int { !course.isPlacing && course.isFirm(item) ? .random(in: 0..<4) : 0 }

    /// The course names it, and its ladder the key. One that is worked goes on until it is put away in each key that has its turn; after it comes another one, if there is one.
    private func chooseProgression() -> (item: String, variation: String?)? {
        guard !course.isPlacing else {
            pace = nil
            let item = course.next()
            sought = Sought(item: item, variation: nil, start: 0)
            return (item, nil)
        }
        func own(_ climb: Climb) -> (item: String, variation: String?) {
            let (group, form) = Course.split(form: beating)
            return ("\(group):\(climb.key)", form)
        }
        if let pace, !pace.climb.isOver { return own(pace.climb) }
        if !settings.harmony.isFree, let next = course.wanted.flatMap(course.climb(wanted:)) {
            course.bring()
            (pace, beating) = ((next.climb, Course.id(harmony: next.name)), next.name)
            return own(next.climb)
        }
        if settings.harmony.isFree {
            pace = nil
            if let sought, !sought.isOver { return (sought.item, sought.variation) }
            // A style, and what has the left hand of a piece, has a beat, and is worked with it: what was begun goes on.
            func worked(_ name: String) -> (item: String, variation: String?)? {
                guard let climb = course.climb(harmony: name) else { return nil }
                (pace, beating) = ((climb, Course.id(harmony: name)), name)
                return own(climb)
            }
            if let next = course.begun.flatMap(worked) { return next }
            for _ in 0..<20 {
                let item = course.next()
                guard settings.harmony.isFree(item) else {
                    if let next = worked(course.drawn(harmony: item)) { return next }
                    continue
                }
                let form = course.form(harmony: item)
                if let form, form.hasPrefix("own."), let next = worked("\(Harmony.group(item))~\(form)") { return next }
                sought = Sought(item: item, variation: form?.hasPrefix("own.") == true ? nil : form, start: start(item))
                return (item, sought!.variation)
            }
            return nil
        }
        let last = runs.last.map(\.beating)
        for number in 0..<20 {
            // In which form a firm one comes is drawn with it, not between two rounds.
            let name = number == 0 ? course.begun ?? last : nil
            let next = name ?? course.drawn(harmony: last?.split(separator: ":").first.flatMap(course.next(after:)) ?? course.next())
            guard let climb = course.climb(harmony: next) else { continue }
            (pace, beating) = ((climb, Course.id(harmony: next)), next)
            return own(climb)
        }
        return nil
    }

    // MARK: By ear

    /// Counts anew.
    func enter() { score = Score() }

    /// What was asked last was left.
    var isLeft: Bool { passages.last?.isSkipped == true }

    /// One question of Notes and chords by ear that has a beat; `onEnd` tells when it is done with.
    func ask(_ question: Question, _ settings: Settings, isNew: Bool) {
        stop()
        let tempo = tempo(question, settings)
        let question = question.lying(on: settings.room)
        (given, isAsked) = (question.sheet(tempo: tempo).map { Asked(question: question, sheet: $0, tempo: tempo, isNew: isNew) }, true)
        if given != nil { start(settings, waiting: false) }
        guard phase == .stopped else { return }
        log.error("by ear \(question.item, privacy: .public) is left out: it cannot be written")
        given = nil
        Task { onEnd?() }
    }

    private func tempo(_ question: Question, _ own: Settings? = nil) -> Int {
        let settings = own ?? settings
        return question.isRow ? min(Timing.range.upperBound, max(Timing.range.lowerBound, Int((60 / (settings.duration + settings.spacing)).rounded()))) : settings[quiz: course.subject].tempo
    }

    /// What is heard and then played back. In free tempo: the app plays it, and the user finds the keys. In time: the app plays it, it is counted off, and the user plays it in the same beat; an answer that
    /// is not right brings it back. What is asked never stands there but for its first note at the very beginning.
    private func phrase() -> Passage? {
        if let next = heard {
            asked[passages.count] = asked[passages.count - 1]
            heard = nil
            return next
        }
        let began = Self.now
        for _ in 0..<tries {
            guard var own = repeated ?? question() else { return nil }
            let found = Self.now
            repeated = nil
            own.stays = stays(own)
            do {
                let (example, answer) = try passages(of: own)
                _ = try lying(answer)
                (asked[passages.count], heard) = (own, answer)
                log.notice("quiz \(own.question.item, privacy: .public) asked in \(own.question.key.name, privacy: .public), time \(own.time)\(self.isAlone(own) ? ", notes alone" : "", privacy: .public)")
                // Up to 36.8 the first one after a start waited for the phrases of all tunes, 0.4 to 0.6 s on the iPad.
                if Self.now - began > 0.1 { log.notice("slow: the question was found in \(Int((found - began) * 1000)) ms, its notes written in \(Int((Self.now - found) * 1000)) ms") }
                return example
            } catch {
                log.error("by ear \(own.question.item, privacy: .public): \(error, privacy: .public)")
            }
        }
        return nil
    }

    /// The notes count alone, without a beat.
    private func isAlone(_ own: Asked) -> Bool { own.isLoose || settings[quiz: course.subject].isFree || !isCheckUp && course.countsNotesAlone(own.question.item) }
    private func stays(_ own: Asked) -> Bool { !own.question.isRow && !isAlone(own) }

    /// What the app plays of a question, and what is played back.
    private func passages(of own: Asked) throws -> (example: Passage, answer: Passage) {
        let quiz = settings[quiz: course.subject], question = own.question, item = question.item, isAlone = isAlone(own)
        guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
        let piece = try own.sheet.engraved(engraver, flows: true).piece, first = piece.notes.filter { $0.key > 0 }.map(\.start).min() ?? 0
        var tapping = Passage.Tapping(share: 100, isByEar: true, isCopied: true)
        (tapping.secret, tapping.shown, tapping.shownHand) = (Set(piece.notes.indices), quiz.gives(item, course, isCheckUp: isCheckUp) && !question.isRow ? first + 1 : 0, question.hand)
        if !quiz.exact || !settings.room.isWhole, !question.isRow { (tapping.isMovable, tapping.isAnywhere) = ([.melody, .mode, .voices].contains(question.kind), [.bass, .progression].contains(question.kind)) }
        if [.bass, .progression].contains(question.kind) {
            tapping.symbols = zip(question.parts[0], question.names).map { ($0.start, $1, "") }
            tapping.hidesSymbols = true
            tapping.tensions = zip(question.parts[0], question.may).map { ($0.start, $1) }
        }
        func passage(_ tapping: Passage.Tapping) -> Passage {
            // The name of a row is what is looked for; that of a phrase is its level.
            let title = question.isRow ? "\(question.answer.count) notes" : question.kind == .mode ? "A scale" : [.voices: "Two voices", .bass: "Bass line", .progression: "Progression"][question.kind, default: "Melody"] + " in \(question.key.name)"
            let details = [question.phrase != nil ? Quiz.name(item) : nil, isAlone && tapping.isHeard == false ? "in free tempo" : piece.tempo(own.tempo), own.time > 1 && !own.stays ? "once more" : nil, isAutomatic ? course.remark(item) : nil]
            return Passage(piece, settings, tempo: own.tempo, hand: tapping.isHeard ? nil : question.hand, caption: title + "\n" + details.compactMap { $0 }.joined(separator: " · "), item: item, extract: (item, course.subject.title, 0), tapping: tapping)
        }
        let answer = passage(tapping)
        if isAlone { answer.waitForNotes() }
        tapping.isHeard = true
        if question.kind == .bass { tapping.levels = [quiz.chordLevel, quiz.bassLevel] }
        let example = passage(tapping)
        if isAlone { example.closeWithSound() }
        return (example, answer)
    }

    /// The course names it, or it is one of those chosen. No phrase twice, as long as there are others.
    private func question() -> Asked? {
        if let own = given {
            given = nil
            return own
        }
        guard course.subject == .byEar, !isAsked else { return nil }
        let own = settings[quiz: course.subject]
        if !isAutomatic, deck.isEmpty { deck = course.swaps.of(own.list).filter { settings.room.takes($0, of: course.subject) }.shuffled() }
        guard let item = isAutomatic ? course.next(not: asked[passages.count - 1]?.question.item) : deck.popLast() else { return nil }
        guard Quiz.kind(item) == .melody else {
            log.error("no phrase: \(item, privacy: .public)")
            return nil
        }
        var keys = own.keys(for: item, all: isAutomatic && !own.limited)
        if isAutomatic {
            let few = keys.filter { $0.place <= Double(course.signs(for: item)) }
            if !few.isEmpty { keys = few }
        }
        var key = self.keys.next("melody", from: keys)
        var last: Asked?
        for number in 0..<settings.room.draws {
            guard let next = Question(item, in: key, tempo: own.tempo, given: own.gives(item, course, isCheckUp: isCheckUp))?.lying(on: settings.room), let sheet = next.sheet(tempo: own.tempo) else { continue }
            if !next.fits(settings.room) {
                // With few keys not every key has room for it: of these keys first, then of all.
                key = (number < settings.room.draws / 3 ? keys : own.keys(for: item, all: true)).randomElement() ?? key
                continue
            }
            last = Asked(question: next, sheet: sheet, tempo: own.tempo)
            let notes = next.notes
            if phrases.insert("\(next.says) \(notes.map { $0 - notes[0] })").inserted { break }
        }
        return last
    }

    /// Right with as many points as Sight reading asks for: in time also with no key wrong, in free tempo of the notes that the first key found. Only the first answer counts.
    private func answer(_ own: Asked, _ number: Int, _ question: Placement.Question?) {
        course.answers = question
        ask()
        let passage = passages[number], score = passage.score, share = score.count == 0 ? 0 : score.points / Double(score.count), item = own.question.item, isPlacing = isAutomatic && course.isPlacing
        // Whoever strikes a key has answered, however far off the beat.
        guard !passage.heard.isEmpty else {
            log.notice("not judged \(item, privacy: .public): left alone")
            leave(number, "not answered")
            if read[number] != nil { repeats(number, isFree: false) } else if !isPlacing { repeated = own }
            return report = "Not played: not counted"
        }
        // What is looked for is answered when it is found, and not before.
        let isFound = passage.isSought, isRight = isFound ? share >= course.hard : passage.next == nil && !passage.reasons.contains { $0.mark == .wrong && $0.slips != [.rest] } && share >= course.hard
        log.notice("quiz \(item, privacy: .public) \(isRight ? "correct" : "incorrect", privacy: .public), time \(own.time), \(share) of the points: \(passage.account, privacy: .public)")
        // What is new is met first, and counts from the next time on.
        if own.isNew { if isRight || isFound { course.shown(item) } } else if own.time == 1 {
            note(own, passage, isRight)
            let seconds = passage.recording.map(\.off).max() ?? 0
            if own.question.isRow { course.answer(own.question.notes, keys(passage, of: own.question), seconds: seconds, right: isRight) } else { course.answer(heard: item, right: isRight, seconds: seconds) }
        }
        if isRight {
            if own.question.phrase != nil { course.phraseWasRight() }
            if let tune = own.question.source { LeadBook.learn(tune) }
        }
        var next: String?
        if let at = read[number] {
            next = count(share, of: at, passage)
            if !readings[at].isOver { repeats(number) }
        } else if !isRight, !isFound, !isPlacing, !own.stays, own.time < 3 {
            repeated = own
            repeated!.time += 1
            next = "once more"
        }
        // All of it was found: what it was may be said.
        report = [isRight || isFound ? own.question.says : nil, "\(AtSight.percent(share))% \(isFound && share < 1 ? "found with the first key" : "right")", flawed(passage, parts[number]), next].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        log.notice("report \(self.report!, privacy: .public)")
    }

    /// What was not right, for the page: one or two are named, more are summed up.
    private func flawed(_ passage: Passage, _ part: (item: String?, excerpt: String, name: String, piece: String, first: Int, bars: [Int], isOwn: Bool, pages: [Int])?) -> String? {
        let flaws = passage.flaws(isPerfect: true) { self.bar(at: $0, of: passage, part) }
        return 1...2 ~= flaws.count ? flaws.joined(separator: "; ") : passage.loss
    }

    /// Counts a round of new music with the beat; what the page says of how it goes on.
    private func count(_ share: Double, of own: Int, _ passage: Passage) -> String? {
        readings[own].bars = settings.bars
        readings[own].count(share)
        log.notice("new music \(passage.id, privacy: .public), try \(self.readings[own].tries) with the beat: \(self.readings[own].last) of 100; \(self.readings[own].isOver ? "the next one comes" : "it stays", privacy: .public)")
        return readings[own].words
    }

    /// New music with too little played for a result comes again: where some of it was played, in free tempo first; where nobody played, it is as new as before.
    private func resume(_ number: Int, _ own: Int, _ passage: Passage) -> String? {
        readings[own].bars = settings.bars
        if passage.isBegun { readings[own].breakOff() }
        if !readings[own].isOver { repeats(number, isFree: passage.isBegun) }
        return passage.isBegun ? ["Broken off", readings[own].words].compactMap { $0 }.joined(separator: ": ") : nil
    }

    /// The key that was struck for each note of a row; 0 for none.
    private func keys(_ passage: Passage, of question: Question) -> [Int] {
        if let first = passage.firstKeys, first.count == question.notes.count { return first }
        let keys = passage.heard.map(\.key), played = passage.played
        return keys.count == question.notes.count ? keys : question.notes.indices.map { played.indices.contains($0) && played[$0][3] > 0 ? question.notes[$0] : 0 }
    }

    /// The first answer, for the statistics and the record.
    private func note(_ own: Asked, _ passage: Passage, _ right: Bool) {
        score.add(right)
        if own.question.isRow {
            let notes = own.question.notes, played = keys(passage, of: own.question)
            statistics.add(.notes, zip(notes, played).map { ("\($0)", $0 == $1) })
            return statistics.notes.add(NoteLog.Answer(kind: "ear", notes: notes, played: passage.heard.map(\.key), velocities: passage.heard.map(\.velocity), right: right, seconds: passage.recording.map(\.off).max(), automatic: isAutomatic))
        }
        statistics.add(course.subject, [(own.question.item, right)])
        statistics.notes.add(NoteLog.Answer(kind: "byear", notes: own.question.notes, chord: own.question.item, symbol: "\(own.question.key.rawValue)", played: passage.heard.map(\.key), velocities: passage.heard.map(\.velocity),
                                            right: right, seconds: passage.recording.map(\.off).max(), automatic: isAutomatic, source: own.question.origin, says: own.question.says))
    }

    /// What was left stands in the record, too: an exercise that was skipped, broken off or not played, a question that got no answer.
    private func leave(_ number: Int, _ how: String) {
        let passage = passages[number]
        // What is heard first belongs to what is played after it.
        if let question = (asked[number] ?? (passage.tapping?.isHeard == true ? asked[number + 1] : nil))?.question {
            return statistics.notes.add(NoteLog.Left(training: question.isRow ? Subject.notes.rawValue : course.subject.rawValue, how: how, notes: question.notes, chord: question.isRow ? nil : question.item, symbol: question.isRow ? nil : "\(question.key.rawValue)",
                                                     source: question.origin, says: question.says, automatic: isAutomatic))
        }
        if asksByEar { return }
        statistics.notes.add(NoteLog.Left(training: course.subject.rawValue, how: how, exercise: passage.id, key: passage.piece.key.rawValue, tempo: passage.tempo, hand: passage.hand, title: passage.title, automatic: isAutomatic))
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
        let own = settings.leads, book = LeadBook.shared, room = settings.room
        /// The tune with its chords lies on the keys that there are.
        func lies(_ place: LeadBook.Place, _ way: LeadWay, _ sharps: Int, _ style: Style? = nil) -> Bool {
            if room.isWhole { return true }
            let up = move == nil ? 0 : settings.options.shift
            return book.lies(.init(place: place, way: way, sharps: sharps, style: style?.id, up: up, room: room, moved: Room.moved)) {
                guard let own = LeadExercise(book.tunes[place.tune], style == nil ? book.music(place) : book.music(place).counted, way, sharps: sharps, tempo: 80, on: room, style: style) else { return false }
                return room.fits(own.sheet.bars.lazy.flatMap(\.voices).flatMap(\.events).flatMap(\.pitches).map { $0.key + up })
            }
        }
        for attempt in 0..<(room.isWhole ? 8 : 40) {
            let way: LeadWay, sharps: Int, item: String, tempo: Int, place: LeadBook.Place, listens: Bool, showsNotes: Bool, style: Style?, turn: Together.Turn?
            /// None of the last ones. In the automatic mode one near to the level, and of those one whose chords occur most; in Automatic practice only of those
            /// whose chords are firm in Chord notation. A whole tune in a new key is no longer than two pages.
            func any(_ way: LeadWay, _ sharps: Int, _ item: String?, _ style: Style?) -> LeadBook.Place? {
                // A check-up asks for a few bars.
                let isWhole = own.isWhole(way, automatic: settings.autoLeads) && (way.isWhole || !course.isPlacing)
                var every = book.takes(own, way, style, whole: isWhole)
                // Tunes that the user chose come as they are.
                if own.tunes.isEmpty {
                    if let style { every = style.tunes(every, of: book) }
                    if way.group == .styles {
                        // In four, where most styles are; and three of them in one that was met before.
                        let four = every.filter { book.metre($0) == .four }
                        if !four.isEmpty { every = four }
                        let met = way == .named ? every.filter { course.seen.contains(Songs.mark(book.tunes[$0.tune].id)) } : []
                        if met.count > 3 { every = met }
                    }
                }
                // Four bars tell a check-up enough.
                let few = isCheckUp ? every.filter { book.bars($0) <= 4 } : []
                var all = few.isEmpty ? every : few
                // Where the app plays the tune, one and the same note or chord from beginning to end is nothing to practise.
                if [.accompany, .styles].contains(way.group), case let some = all.filter({ book.changes($0, way) }), !some.isEmpty { all = some }
                guard let item else {
                    let late = all.filter { !recent.contains($0) }, open = late.isEmpty ? all : late
                    return room.isWhole ? open.randomElement() : open.shuffled().prefix(400).first { lies($0, way, sharps, style) }
                }
                let known = course.knows.map { book.known(all, sharps: sharps, $0) } ?? all, open = known.isEmpty ? all : known, level = course.tuneLevel(for: item)
                if way == .heart, let id = course.tuneByHeart(sharps, among: Set(open.map { book.tunes[$0.tune].id })), let own = open.first(where: { book.tunes[$0.tune].id == id }), lies(own, way, sharps) { return own }
                let short = isWhole && !course.isFirm(item) ? open.filter { book.tunes[$0.tune].song!.count <= 36 } : open
                var some = short.isEmpty ? open : short
                // Of the nearest ones those that lie there.
                if !room.isWhole { some = Array(some.map { ($0, abs(book.level($0) - level)) }.sorted { $0.1 < $1.1 }.prefix(400).lazy.map(\.0).filter { lies($0, way, sharps, style) }.prefix(24)) }
                return book.pick(some, near: level, not: recent, sharps: sharps, settings.chordSource)
            }
            if let move {
                (item, sharps, way) = (move.item, move.sharps, move.step.way ?? settings.transposing.chords)
                guard let tune = tune(of: book.takes(move.step), { $0 }, book.id, room.isWhole ? nil : { [way, sharps] in lies($0, way, sharps) }) else { return nil }
                (place, tempo, listens, showsNotes, style, turn) = (tune, settings.tempo, false, move.step.way != nil, nil, nil)
            } else if settings.autoLeads {
                // A tune for a firm progression comes in turns with the others: what follows it goes by how it went.
                let due = attempt > 0 || led.contains { $0.key >= min(answered, passages.count - 1) && $0.value.turn != nil } ? nil : Together.turn(course, not: recent)
                turn = due.flatMap { own in Leads.split(own.item).map { lies(own.place, $0.way, $0.sharps, Leads.style(own.item)) } == true ? own : nil }
                item = turn?.item ?? course.next()
                guard var next = Leads.split(item) else { return nil }
                if next.way == .chart, turn == nil {
                    let all = book.takes(own, whole: true)
                    next.sharps = course.chartKey { sharps in course.knows.map { !book.known(all, sharps: sharps, $0).isEmpty } ?? true }
                }
                guard let tune = turn?.place ?? any(next.way, next.sharps, item, Leads.style(item)) else { continue }
                (way, sharps, place, style) = (next.way, next.sharps, tune, Leads.style(item))
                tempo = Int(course.tempo(harmony: Leads.group(item)).rounded())
                listens = settings.listens
                showsNotes = settings.showsNew && course[item].steps == 0 && !course.isPlacing && !way.isFree && way != .chart
            } else {
                // Chosen tunes come from their beginning to their end, all others by chance.
                if sheets.isEmpty, !sequences.isEmpty {
                    sheets = Together.songs(for: sequences[sung % sequences.count], course, not: recent).map { song in
                        let own = course.swaps.of([(way: song.sequence.way, style: nil, sharps: song.sharps)])[0]
                        return (own.way, own.style, song.sharps, song.place, song)
                    }.reversed()
                    sung += 1
                } else if sheets.isEmpty { sheets = course.swaps.of(own.list).flatMap { next in own.tunes.isEmpty ? [(next.way, next.style, next.sharps, nil, nil)] : book.takes(own, next.way, next.style, whole: own.isWhole(next.way, automatic: false)).map { (next.way, next.style, next.sharps, $0, nil) } }.reversed() }
                guard let next = sheets.popLast() else { return nil }
                guard let tune = next.tune ?? any(next.way, next.sharps, nil, next.style), lies(tune, next.way, next.sharps, next.style) else { continue }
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
                guard let exercise = LeadExercise(tune, music, way, sharps: sharps, tempo: tempo, swings: way == .named ? nil : own.swings[tune.id], own: under, start: settings.autoLeads && move == nil ? start(item) : 0, on: room, style: style) else { throw Music.Unfit("no voicing in \(sharps) signs") }
                let piece = try exercise.sheet.engraved(engraver, flows: true).piece, time = exercise.sheet.bars[0].time!, first = max(exercise.opening, (style?.ticks ?? 0) * (style?.bars ?? 0))
                var tapping = Passage.Tapping(share: 100)
                (tapping.symbols, tapping.chordal, tapping.tensions) = (exercise.symbols.enumerated().map { ($1.tick, $1.name, [$1.form, $0 == 0 ? exercise.begins ?? "" : ""].filter { !$0.isEmpty }.joined(separator: " · ")) }, exercise.chordal, exercise.tensions)
                // "One song, three styles": two bars of drums, then the tune, in one style after the other.
                let round = way == .named ? Style.Round(styles: styles, bars: alone.bars.count, ticks: time.ticks, metre: metre) : nil
                tapping = accompanied(tapping, exercise, !showsNotes, round)
                if way == .chart { (tapping.chart, tapping.symbols) = (exercise.chart, []) }
                let chords = piece.notes.indices.filter { exercise.isChord(staff: piece.notes[$0].staff, start: piece.notes[$0].start, key: piece.notes[$0].key) }
                if !showsNotes { (tapping.secret, tapping.shown) = (Set(chords), way == .chart ? 0 : first) }
                var hidden = 0.0
                if way.isFree {
                    // Nothing of the chords stands there before they were due. From memory more of the tune and of the symbols is hidden each time.
                    (tapping.unders, tapping.shown) = (exercise.unders, 0)
                    if way == .heart {
                        hidden = course.hidden(tune: tune.id, sharps, ahead: led.filter { $0.key >= answered && $0.value.item == item && $0.value.exercise.tune.id == tune.id }.count)
                        tapping.secret.formUnion(piece.secret(hidden, 0, rests: true))
                        tapping.hidden = Piece.secret(hidden, of: exercise.symbols.map(\.tick))
                    }
                }
                if let round {
                    tapping.symbols = (tapping.symbols + styles.enumerated().map { ($0 * round.length, $1.kind.rawValue, "") }).sorted { $0.tick < $1.tick }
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
                }
                // Transposition has its own limits on its page.
                var judged = judged(settings, isPedalled: exercise.isPedalled)
                judged.judgeRests = false
                func passage(_ tapping: Passage.Tapping) -> Passage {
                    let words = tune.title + (tune.by.isEmpty ? "" : ", \(tune.by)")
                    let sequence = turn?.sequence.name(numbers: settings.harmony.numbers), key: String? = turn?.sequence.key == exercise.key ? nil : exercise.key.name
                    let name = style?.name ?? way.name, details = [sequence, way == .chart ? nil : key, name.prefix(1).lowercased() + name.dropFirst(), under.map { "left hand as in \($0.name)" }, piece.tempo(tempo), [.accompany, .styles].contains(way.group) ? Scale.accompanied.words(book.part(place, way)) : Scale.lead.words(book.level(place)), hidden == 0 ? nil : hidden < 1 ? "\(Int((100 * hidden).rounded()))% hidden" : "all of it hidden",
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
                _ = try lying(passage(tapping))
                led[passages.count] = (exercise, item, turn)
                facts[passages.count] = .init(under: under?.name, shown: showsNotes ? .notes : .symbols, example: exercise.example, isSwung: exercise.sheet.swings.contains { $0.unit > 0 })
                // A rhythm of one's own cannot be heard before.
                guard listens, way.group != .styles else { return passage(tapping) }
                heard = passage(tapping)
                // What the left hand has to find is not told before.
                (tapping.isHeard, tapping.secret) = (true, way.isFree ? tapping.secret : [])
                return passage(tapping)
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

    /// The step and the levels that are chosen by hand, with what "Too easy" or "Too hard" brought in their place.
    private var sparing: (step: String, levels: ClosedRange<Double>) {
        let own = settings.spare, low = Double(own.levelLow) / 10, levels = course.swaps.of(low...max(low, Double(own.levelHigh) / 10), from: 0.5)
        return (course.swaps.of([own.step.rawValue])[0], levels.0...levels.1)
    }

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
            let item = settings.autoSpare ? course.next() : sparing.step
            guard let asked = SpareStep(rawValue: item) else { return nil }
            let isLow = settings.autoSpare && !course.isPlacing && asked.hasTune && course.takeStop(), step = isLow ? .strong : asked
            let own = course.pageLevel(asked), level = settings.autoSpare ? own - 0.5...own + 0.5 : sparing.levels
            var shelf = shelves[step] ?? Shelf(step, .shared, settings.spare.reading, settings.spare.keys, settings.spare.music, seen: course.seen.union(course.reading?.seen ?? []))
            defer { shelves[step] = shelf }
            guard !shelf.isEmpty else { return nil }
            shelf.fit = settings.autoSpare ? course.reading?.fit : nil
            shelf.room = settings.room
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
    /// `lies`: of those that lie on the keys that there are.
    private func tune<Own>(of all: [Own], _ place: (Own) -> LeadBook.Place, _ id: (Own) -> String, _ lies: ((Own) -> Bool)? = nil) -> Own? {
        let all = all.filter { isInMode(place($0)) }, book = LeadBook.shared, own = settings.transposing, lead = Scale.lead, low = Scale.reading.half(own.levelLow), high = max(low, Scale.reading.half(own.levelHigh)), wanted = lead.own(Scale.reading.level(course.tuneLevel))
        /// How far it is from there.
        func off(_ one: Own) -> Double { let level = book.level(place(one)); return isAutomatic ? abs(level - wanted) : max(0, low - lead.level(level), lead.level(level) - high) }
        let inside = isAutomatic ? all : all.filter { off($0) == 0 }, some = inside.isEmpty ? all : inside, late = some.filter { !recent.contains(place($0)) }, new = late.filter { !course.isSeen(id($0)) }
        let open = [new, late, some].first { !$0.isEmpty } ?? [], sorted = open.map { ($0, off($0)) }.sorted { $0.1 < $1.1 }
        if let lies { return Array(sorted.prefix(400).lazy.map(\.0).filter(lies).prefix(12)).randomElement() }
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
        for _ in 0..<max(8, tries) {
            if series.left == 0 || isAutomatic && course.isPlacing {
                let list = course.swaps.of(own.list.filter { settings.room.takes($0, of: .transposing) })
                guard let item = isAutomatic ? course.next() : course.swaps.takeFirst() ?? list.filter({ $0 != series.item }).randomElement() ?? list.first, let step = own.step(item) else { return nil }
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
    private func inTime(_ next: Passage) -> Passage { settings.transposing.isFree && !(isAutomatic && course.isPlacing) ? next.freed() : next }

    /// The same, and heard before where that is set. A tune that comes as it is written first is not: the player plays it then.
    private func asSet(_ next: Passage) -> Passage {
        let mine = inTime(next)
        guard settings.transposing.listens else { return mine }
        heard = mine
        return next.model()
    }

    /// So many are looked at where the music has to have something: much of what is left out, a singer, or more bars after it.
    private static let looks = [SpareStep.singer: 40, .stage: 12, .octaves: 4, .repeats: 4, .figures: 4, .inner: 4]

    private func page(_ shelf: inout Shelf, _ step: SpareStep, _ key: MusicKey, _ level: ClosedRange<Double>) -> Passage? {
        let library = shelf.library, first = shelf.style(), styles = [first] + shelf.styles.filter { $0 != first }.shuffled(), hand = alone(step)
        func find() -> Int? {
            for search in Shelf.Search.allCases {
                for style in styles {
                    for _ in 0..<(settings.room.isWhole ? 1 : 60) {
                        guard let index = shelf.pop(style, key: key, level: level, slack: 0.5, search, hand: hand) else { break }
                        if shelf.fits(index, key: key, hand: hand) { return index }
                    }
                }
            }
            return nil
        }
        var best: (passage: Passage, share: Double)?, longest: (index: Int, more: [Int])?
        for _ in 0..<(Self.looks[step] ?? 3) {
            guard let index = find() else { break }
            if step == .stage {
                // A whole page: the longest that goes on, up to sixteen bars; every line of it is of about the same level.
                let more = library.following(index, most: 3).prefix { library.extracts[$0].isMinor == key.isMinor && library.extracts[$0].metre == library.extracts[index].metre && library.level($0, sharps: key.sharps) < level.upperBound + 1 && shelf.fits($0, key: key, hand: hand) }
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

    /// The hand that plays, where it is one: the bass alone is of the left hand.
    private func alone(_ step: SpareStep) -> Int? { step.hasTune && settings.options.hands < 2 ? settings.options.hands : nil }

    /// An extract as a page: one that has a bass, something to leave out, and something that counts in the hand that plays. `shift`: as the line before it, where it is transposed.
    private func page(_ index: Int, in key: MusicKey, _ step: SpareStep, shift: Int) -> Passage? {
        let library = Library.shared, id = library.id(index)
        do {
            let hand = alone(step), isFree = settings.spare.isFree && !course.isPlacing
            let (piece, shade) = shaded(try library.piece(index, in: key), hand), spare = Spare(piece, step, line: TuneLine.all[id]), level = library.level(index, sharps: key.sharps)
            guard spare.parts.values.contains(.bass), !spare.kinds.isEmpty || step == .stage, spare.parts.keys.contains(where: { hand == nil || piece.notes[$0].staff == hand }) else { return nil }
            var judged = judged(settings)
            (judged.options.hands, judged.options.sings) = (hand ?? 2, settings.options.sings && step.sings)
            if shift != 0 { judged.options.shift = shift }
            if isFree { (judged.options.accompanied, judged.options.sings, judged.options.rhythmOnly) = (false, false, false) }
            let parts: [String?] = [step.name, key.name, Scale.ofBoth(Scale.reading.words(level), hand), isFree ? "in free tempo" : piece.tempo(settings.tempo), hand.map { $0 == 0 ? "right hand alone" : "left hand alone" },
                         isAutomatic && course.isPlacing ? "check-up" : nil]
            let next = Passage(piece, judged, tempo: settings.tempo, caption: library.title(index) + "\n" + parts.compactMap { $0 }.joined(separator: " · "), item: step.rawValue,
                               extract: ("\(step.rawValue):\(id)", library.work(index).style, level), shade: shade, spare: spare)
            if isFree { next.openEnd() }
            next.source = { Self.score(of: index, in: key, library) }
            return next.fits(settings.room) ? next : nil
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
                                                  share: score.count == 0 ? 1 : score.points / Double(score.count), notes: passage.played, wrong: passage.extras.map { [Int($0.tick), $0.key, $0.staff] }, automatic: isAutomatic,
                                                  title: passage.title, ends: passage.dueEnds, metre: passage.metre))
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
        // Which music keeps the fingers in place is known once all of it was measured: the first time after new music came. Until then the app makes it.
        if step.kind == .five, !Library.shared.isMeasured {
            Library.shared.measure()
            return made()
        }
        if moves[item] == nil { moves[item] = Shelf(step, .shared, seen: course.seen) }
        guard !moves[item]!.isEmpty else { return nil }
        moves[item]!.inPlace = step.kind == .five ? hand.map { [$0] } ?? [0, 1] : nil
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

    /// The course names it, and the form in which a firm one comes: on notes, in any key, or a ratio in turns with another one.
    private func chooseRhythm() -> (RhythmExercise, String?, Bool)? {
        let own = settings.rhythm
        var name = beating
        // One that is worked comes in the same bars until it is put away; after it another pattern, if there is one.
        if pace?.climb.isOver != false {
            let first = course.wanted == nil ? nil : course.wanted, begun = first == nil ? course.begun : nil
            name = begun ?? course.next()
            if begun == nil, name != first, !course.isPlacing {
                if let last = runs.last?.beating.split(separator: ":").first, name.split(separator: ":").first == last { name = course.next(after: last) ?? name }
                name = course.drawn(rhythm: name)
            }
            // Each real piece is another one: there is nothing to push.
            if course.isPlacing || Rhythm.split(name)?.way == Rhythm.piece { pace = nil } else {
                guard let climb = course.climb(rhythm: name) else { return nil }
                (pace, beating) = ((climb, Course.id(rhythm: name)), name)
            }
        }
        let (item, form) = Course.split(form: name)
        guard let (skill, ratio, way) = Rhythm.split(item) else { return nil }
        if way == Rhythm.piece, var next = Rhythm.exercise(item, level: course.pieceLevel(for: item), in: own.keys, not: lastPiece, tempo: course.tempo(rhythm: item), bending: own.bending, least: own.slowest, on: settings.room) {
            lastPiece = next.piece?.id
            // Where even the easiest are hard, the hand that has the rhythm begins, and the app plays the other one; once that was right, both play.
            if !course.isPlacing, course[item].steps == 0, next.level >= course.pieceLevel(for: item) + 1, let single = next.single { (next.hand, next.isAccompanied) = (single, true) }
            return (next, nil, settings.listens)
        }
        let number = pace == nil ? nil : course.step(rhythm: name), step = number.map { Rhythm.steps(item)[$0] }
        // Others where it is another step's turn, or another number of bars or other keys were chosen since, or a slowest tempo that spreads them over other beats.
        let beats = course.beats(rhythm: item)
        if pace != nil, let kept = Speeds.shared.bars[name], kept.step == number, kept.asked ?? own.bars == own.bars, kept.on == .tap || own.keys.isEmpty || own.keys.contains(kept.sheet.key(at: 0)), kept.lying(on: settings.room) != nil, kept.beats ?? 1 == beats { return (kept, form, settings.listens) }
        // What was learned with one hand comes with the other one.
        let alone = way == 1 ? Speeds.shared.hands[name].map { 1 - $0 } ?? Int.random(in: 0...1) : nil, every = own.keys.isEmpty ? MusicKey.major.union(MusicKey.minor) : own.keys
        // Simple notes begin in the keys that occur most, and as one kind of them; each day another kind joins.
        let isSimple = way == (ratio == nil ? Rhythm.notes : 1), few = isSimple ? every.filter { $0.place <= Double(course[item].steps) } : every
        let known = Set(course.path.filter { $0 != item && course.isFirm($0) }), tempo = pace.map { Double($0.climb.tempo) } ?? course.tempo(rhythm: item)
        func draw() -> RhythmExercise {
            let key = (few.isEmpty ? every : few).randomElement()!, on: Rhythm.On = isSimple ? Rhythm.simple(ratio != nil).prefix(course[item].steps + 1).randomElement()! : [.one, .five, .scale].first { "\($0)" == form } ?? .tap
            guard let skill else { return Rhythm.exercise(Ratio(right: ratio!.right, left: ratio!.left, beats: beats), form == "turns" ? course.others(than: ratio!).randomElement() : nil, bars: own.bars, alone: nil, on: on, key: key, tempo: tempo) }
            // The first rhythms are mixed into the others from the beginning.
            let mixed = Skill.all.filter { other in ["quarters", "eighths", "compound"].contains(other.id) || (1...3).contains { known.contains("\(other.id):\($0)") } }
            let hands: Rhythm.Hands = alone == 0 && way == 1 ? .right : alone == 1 && way == 1 ? .left : way == 3 ? .both : Bool.random() ? .beatLeft : .beatRight
            return Rhythm.exercise(skill, with: mixed, in: step?.isPlaced == true ? [skill.metre(way)] : skill.metres, bars: own.bars, hands, on: on, key: key, tempo: tempo, step: step, seed: .random(in: 0..<1_000_000), bending: own.bending)
        }
        var next = draw()
        // On few keys another key, or other notes, lie where these do not.
        for _ in 0..<tries where next.lying(on: settings.room) == nil { next = draw() }
        (next.item, next.step, next.asked, next.beats) = (item, number, own.bars, beats == 1 ? nil : beats)
        if pace != nil { Speeds.shared.keep(next, of: name) }
        return (next, form, settings.listens)
    }

    /// One of the chosen rhythms, in the same bars until it is clean at the tempo that is set or put away; then another one. Or the ratio that is set. An echo asks
    /// for what was just heard: it is another one each time.
    private func pickRhythm() -> (RhythmExercise, String?, Bool)? {
        let own = course.swaps.of(settings.rhythm)
        if own.on == .pieces { return pickPiece() }
        let all = own.works
        var work = all.first { $0.id == pace?.id }
        if own.kind == .echo {
            if skills.isEmpty { skills = all.shuffled() }
            work = skills.popLast()
        } else if pace?.climb.isOver != false {
            let open = all.filter { $0.climb(own.tempo, anyway: had, settings.push) != nil }, last = work?.id
            skills.removeAll { some in !open.contains { $0.id == some.id } }
            if skills.isEmpty { skills = open.filter { $0.id != last }.shuffled() }
            work = open.first { Speeds.shared.climbs(today: $0.id).contains { !$0.isOver } } ?? skills.popLast() ?? open.first
            guard let work, let climb = work.climb(own.tempo, least: own.slowest, anyway: had, reads: reads, settings.push) else { return nil }
            log.notice("climb \(work.id, privacy: .public) \(climb.account, privacy: .public)")
            pace = (climb, work.id)
        }
        guard let work, let any = own.on == .tap ? MusicKey(rawValue: 7) : own.keys.randomElement() else { return nil }
        let tempo = pace.map { Double($0.climb.tempo) } ?? Double(own.tempo)
        guard let skill = work.skill else {
            // The app plays the other hand, so both are written.
            var next = Rhythm.exercise(own.ratio, own.switches ? Ratio(right: own.other.right, left: own.other.left, beats: own.ratio.beats) : nil, bars: own.bars, alone: own.accompanied ? nil : own.pair.alone,
                                       on: own.on, key: pace.map { MusicKey(rawValue: $0.climb.key) } ?? any, tempo: tempo)
            if own.accompanied, let alone = own.pair.alone { (next.hand, next.isAccompanied) = (alone, true) }
            return (next, nil, settings.listens)
        }
        if pace != nil, let kept = Speeds.shared.bars[work.id] { return (kept, nil, settings.listens) }
        var hands = own.hands
        if own.accompanied, let alone = hands.alone { hands = alone == 0 ? .beatLeft : .beatRight }
        var next = Rhythm.exercise(skill, with: all.compactMap(\.skill), in: own.metres.isEmpty ? skill.metres : Array(own.metres), bars: own.bars, hands, on: own.on, key: any, tempo: tempo, seed: .random(in: 0..<1_000_000), bending: own.bending)
        if own.accompanied, let alone = own.hands.alone { (next.hand, next.isAccompanied) = (alone, true) }
        if pace != nil { Speeds.shared.keep(next, of: work.id) }
        return (next, nil, settings.listens)
    }

    /// A real piece with one of the chosen rhythms, or with the ratio: for both hands, or for one while the app plays the other. In one of the chosen keys, also where it was written in none of them.
    private func pickPiece() -> (RhythmExercise, String?, Bool)? {
        let own = course.swaps.of(settings.rhythm)
        if things.isEmpty { things = own.inPieces.there.shuffled() }
        var found: RhythmExercise?
        while found == nil, let thing = things.popLast() {
            found = Rhythm.exercise("\(thing):\(Rhythm.piece)", level: own.level == 0 ? course.pieceLevel : min(10, max(1, Double(own.level) + course.swaps.levels)), in: own.keys, hand: own.chosenHands.alone, metres: own.kind == .against ? [] : own.metres, not: lastPiece, tempo: Double(own.tempo), isExact: true, bending: own.bending, on: settings.room)
            // Another rhythm may have a piece that lies on fewer keys.
            if settings.room.isWhole { break }
        }
        guard var next = found else { return nil }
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
        /// Where a note has an accent two levels louder than the others, as from mf to ff.
        func force(_ note: Piece.Note) -> Int? {
            let own = passage.tapping?.levels?[note.staff]
            guard let accents = passage.tapping?.accents, !accents.isEmpty, accents[note.staff].contains(note.start) else { return own }
            return Int(Expression.velocity(min(7, Expression.level(Double(own ?? player.velocity)) + 2)).rounded())
        }
        // What sounds of the exercise before it may last until its end.
        let follows = sounding.contains(number - 1)
        sounding.insert(number)
        let lift = passage.lift
        log.notice("the app plays \(own.count + bass.count + bassist.count) notes of \(passage.id, privacy: .public) at \(passage.start)\(lift == 0 ? "" : ", \(lift) half steps away", privacy: .public)")
        do {
            let from = passage.sounds(tick), drums = passage.tapping?.drums.filter { $0.tick >= tick } ?? []
            func sounding(_ key: Int, _ start: Int, _ end: Int, _ velocity: Int? = nil, _ by: Sheet.Instrument = .piano) -> Sheet.Sounding {
                Sheet.Sounding(key: key, on: (passage.sounds(start) - from) * passage.tick, off: (passage.sounds(end) - from) * passage.tick, velocity: velocity, by: by)
            }
            // A stroke of the drums ends by itself.
            let beaten = drums.map { beat in
                Sheet.Sounding(key: beat.key, on: (passage.sounds(beat.tick) - from) * passage.tick, off: (passage.sounds(beat.tick) - from) * passage.tick + 0.05, velocity: Int((127 * beat.force * Double(passage.tapping!.drumming) / 100).rounded()), by: .drums)
            }
            // What is to be struck afterwards sounds on the keys on which it is looked for; what sounds with it goes along only where it would not lie below it any more. The bass of a band stays where it is.
            let isNear = (own.filter { !passage.isAsked($0) }.map { notes[$0].key + passage.shift } + bass.map(\.key)).contains { $0 >= (passage.lowest ?? 0) + lift }
            func place(_ key: Int, _ isAsked: Bool) -> Int { isAsked || isNear ? key + lift : key }
            try player.perform(own.map { sounding(place(notes[$0].key + passage.shift, passage.isAsked($0)), notes[$0].start, notes[$0].end, force(notes[$0])) }
                               + bass.map { sounding(place($0.key, false), $0.start, $0.end, nil, passage.tapping == nil || passage.spare != nil ? .singer : .piano) } + bassist.map { sounding($0.key, $0.start, $0.end, nil, .bass) } + beaten,
                               at: passage.start + from * passage.tick, follows: follows)
        } catch { log.error("sound failed: \(error, privacy: .public)") }
    }

    /// The wait after the last exercise, in which the notes that were hidden can be looked at.
    private func stay(_ passage: Passage) -> Double {
        passage.secret.isEmpty || passage.isStepwise || passage.tapping?.isHeard == true ? 0 : Double(max(0, settings.gap - 1))
    }

    /// The next passage of a piece: the course names it and its key. One that cannot be engraved is left out.
    private func excerpt() -> Passage? {
        for _ in 0..<tries {
            if pace?.climb.isOver != false {
                (pace, climbing) = (nil, nil)
                guard case .climb(let own, let climb) = course.nextTurn(settings.push) else { return nil }
                (climbing, pace) = (own, (climb, own.id))
                // The same way each time until it was at its tempo once more.
                let record = Speeds.shared.records[own.id]
                var dice = Leap.Dice(state: own.id.utf8.reduce(UInt64(record?.atGoal ?? 0)) { $0 &* 31 &+ UInt64($1) })
                altered = own.variation == nil && record?.isDone == true && Int.random(in: 0..<100, using: &dice) < settings.playing.varied ? Sheet.Rhythm.allCases.randomElement(using: &dice) : nil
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
                parts[passages.count] = (item, own.id, piece.name(own), piece.id, first + (some?.lowerBound ?? 0), sheet.begins, altered == nil && hand == nil && some == nil && (key == nil || key?.sharps == piece.sheet.sharps(at: own.bars.lowerBound)), [])
                pace?.climb.per = metre.metre.quarters
                func heading(_ tempo: Int, _ more: String?) -> String {
                    let share = Double(tempo) / Double(max(1, piece.sheet.tempo))
                    let words = [key?.name ?? "within the piece", some.map { "only \(piece.sheet.name($0)), where it goes wrong" }, hidden > 0 ? hidden < 1 ? "by heart, \(Int((100 * hidden).rounded()))% of the notes hidden" : "by heart" : nil, hand.map { $0 == 0 ? "right hand alone" : "left hand alone" }, altered.map { $0.rawValue.lowercased() }, course.advice(exercise.group),
                             metre.tempo(tempo) + (share < 0.995 ? ", \(Int((share * 100).rounded()))% of the piece's" : ""), more]
                    return piece.name(own) + "\n" + words.compactMap { $0 }.joined(separator: " · ")
                }
                let next = Passage(engraving.piece, settings, tempo: climb.tempo, hand: hand, caption: heading(climb.tempo, pace?.climb.words), item: item, extract: (own.id, course.subject.title, 0), strict: settings.playing.isStrict ? shaped : nil, heart: hidden)
                return try lying(next)
            } catch {
                log.error("passage \(item, privacy: .public): \(error, privacy: .public)")
                leaveOut(error)
            }
        }
        return nil
    }

    /// The whole piece with both hands: 95 % of the notes right as in a firm section, at four fifths of its tempo or more; in free tempo in one go. Of several movements each one.
    private func isThrough(_ passage: Passage, _ bars: [Int], of piece: String) -> Bool {
        guard let own = self.part, own.hand == nil, let sheet = Pieces.shared[piece]?.sheet, own.bars == 0..<sheet.bars.count, movements.indices.contains(movement) else { return false }
        let all = passage.tallies(bars).compactMap(\.self), count = all.reduce(0) { $0 + $1.count }, asked = Int(sheet.speed(at: movements[movement].bars.lowerBound).rounded())
        let right = count == 0 ? 0 : min(own.isFree ? passage.longest : 1, all.reduce(0) { $0 + $1.points } / Double(count)), tempo = own.isFree ? passage.ownTempo ?? 0 : passage.tempo, isIt = right >= 0.95 && 5 * tempo >= 4 * asked
        if isIt { through.insert(movement) }
        let isAll = isIt && through.count == movements.count
        log.notice("whole piece \(piece, privacy: .public)\(self.movements.count > 1 ? ", movement \(self.movement + 1) of \(self.movements.count)" : ""): \(Int(1000 * right)) of 1000 right, tempo \(tempo) of \(asked): \(isAll ? "a play-through" : isIt ? "a play-through with the others" : "none, 950 and four fifths of the tempo are asked for")")
        if isAll { through = [] }
        return isAll
    }

    /// The music of a piece to learn. It is drawn beside: nothing yet, and what it is for is asked for once more when it is there. The next round has the same page.
    private func engraved(_ sheet: Sheet) throws -> Piece? {
        let page = learned.flatMap { $0.sheet == sheet ? $0 : nil } ?? PageDrawing(sheet) { [weak self] own in if self?.coming?.page === own { self?.takeDrawn() } }
        learned = page
        guard isAtOnce || page.isDone else {
            coming = (page, { _ in nil }, {})
            return nil
        }
        return try page.piece.get()
    }
    /// The page of the piece to learn that was drawn last.
    @ObservationIgnored private var learned: PageDrawing?

    /// A piece by itself, or its movement at hand: once, or again and again.
    private func whole() -> Passage? {
        guard movements.indices.contains(movement), case let part = movements[movement] else { return nil }
        guard passages.count <= max(playing, begun) || part.repeats && !part.pushes && movements.count == 1 || pace?.climb.isOver == false, let piece = Pieces.shared[part.id] else { return nil }
        let tempo = pace?.climb.tempo ?? part.tempo, isWhole = part.bars == 0..<piece.sheet.bars.count, own = piece.sheet.movements.first { $0.contains(part.bars.lowerBound) }
        let title = movements.count > 1 ? own.flatMap(piece.sheet.name(ofMovement:)).map { "\(piece.title) · \($0)" } ?? piece.title : piece.title
        let name = isWhole || movements.count > 1 && own == part.bars ? title : "\(title), \(piece.sheet.name(part.bars))"
        do {
            let written = part.asPrinted && piece.sheet.hasRepeats(part.bars) ? piece.sheet.writtenOut(part.bars) : nil, pages = written?.bars ?? Array(part.bars.lowerBound - (part.from == nil ? 0 : 1)..<part.bars.upperBound + (part.to == nil ? 0 : 1))
            var sheet = written?.sheet ?? piece.sheet.excerpt(part.bars, from: part.from, to: part.to)
            if let sharps = part.sharps { sheet = try sheet.transposed(to: sharps) }
            // A loudness that is asked for takes the place of the piece's own.
            let shade = settings.playing.shade
            if shade != nil { for bar in sheet.bars.indices { sheet.bars[bar].signs?.removeAll(where: \.isLoudness) } }
            let begins = sheet.begins
            parts[passages.count] = (nil, "\(part.id)/", isWhole || movements.count > 1 ? piece.title : name, part.id, part.bars.lowerBound, begins, part.hand == nil, pages)
            guard let music = try engraved(sheet) else { return nil }
            if pace != nil { pace!.climb.per = music.metre.quarters }
            func heading(_ tempo: Int, _ more: String?) -> String {
                let words = [sheet.key(at: 0).name, part.hand.map { $0 == 0 ? "right hand alone" : "left hand alone" }, part.isFree ? "in free tempo" : music.tempo(tempo), more]
                return name + "\n" + words.compactMap { $0 }.joined(separator: " · ")
            }
            let next = Passage(shade.map(music.shaded) ?? music, settings, tempo: tempo, hand: part.hand, caption: heading(tempo, pace?.climb.words), extract: (part.id, course.subject.title, 0), strict: part.isFree || !settings.playing.isStrict && pace == nil ? nil : shaped, shade: shade)
            next.bends = piece.sheet.bends(pages).compactMap { bend in
                let cut = part.from ?? 0, start = max(0, bend.start - cut), end = min(begins.last!, bend.end - cut)
                return start < end ? Bend(start: start, end: end, from: bend.from, to: bend.to) : nil
            }
            if let written { next.ways = Passage.ways(written.ways, begins) }
            if !next.fits(settings.room), let needed = settings.room.lacks(music.notes.indices.filter { music.notes[$0].key > 0 && next.isPlayed($0) }.map { music.notes[$0].key + next.shift }) {
                log.notice("piece \(part.id, privacy: .public) needs \(needed) keys: \(self.settings.room.keys) are there")
                report = "This music needs \(needed) keys, and \(settings.room.isPart ? "\(settings.room.keys) are set for the keyboard in use" : "the keyboard in use has \(settings.keyCount)")"
                return nil
            }
            log.notice("piece \(part.id, privacy: .public)\(self.movements.count > 1 ? ", movement \(self.movement + 1) of \(self.movements.count)" : "", privacy: .public): \(sheet.bars.count) bars of \(piece.sheet.bars.count), \(next.ways.count) times to another place of the page, \(next.bends.count) places in another tempo")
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
        let shade = Shades.shared.next { $0.fits(piece.ticks, notesPerBeat: piece.density, hands: hands < 2 ? 1 : 2, chords: piece.hasChords) && ($0.beats == 0 || $0.beats > 3) }
        return (shade.map(piece.shaded) ?? piece, shade)
    }

    /// What is said of an exercise of Technique when it is over.
    private func reported(_ passage: Passage, _ drill: Drill, _ share: Double) -> String {
        let even = passage.evenness(accent: drill.accent)
        figures = [passage.evenly.map { $0.problems.dropFirst(2).joined(separator: " · ") }.flatMap { $0.isEmpty ? nil : $0 }, even.time.map { "time ± \(Int($0.rounded())) ms" },
                even.loudness.map { "loudness ± \(Int($0.rounded()))" }, even.hands.map { "hands \(Int($0.rounded())) ms apart" }].compactMap { $0 }.joined(separator: " · ")
        if isFailed { return "\(AtSight.percent(share))% right · \(climbed!)" }
        return ["\(drill.title(in: passage.piece.key)): \(share.formatted(.percent.precision(.fractionLength(0)))) right", verdict(passage)].compactMap { $0 }.joined(separator: " · ")
    }

    /// Where a session that pushes the speed stands.
    private func tellClimb() {
        guard passages.indices.contains(playing) else { return }
        if var own = read[playing].map({ readings[$0] }) {
            own.bars = settings.bars
            onClimb?(.init(text: passages[playing].isPractice ? "free tempo, then in time" : own.now))
        } else if passages[playing].isPractice { onClimb?(.init(text: "practice round")) }
        if loose?.number == playing { onClimb?(.init(text: "free tempo")) }
        guard let climb = turns[playing].map({ runs[$0].climb }), !climb.isOver else { return }
        let name = climbing == nil && course.subject != .harmony ? "" : MusicKey(rawValue: climb.key).name + ": "
        onClimb?(.init(text: name + (passages[playing].isPractice ? "free tempo, then \(climb.ends ? "it rests" : "\(climb.say(climb.tempo))")" : "now \(climb.say(climb.tempo)), \(climb.words)")))
    }

    /// What was not even, and in a session that pushes the speed how it goes on.
    private func verdict(_ passage: Passage) -> String? {
        let wrong = passage.evenly == nil ? 0 : passage.wrong
        let words = [wrong == 0 ? nil : "\(wrong) wrong note\(wrong == 1 ? "" : "s")"].compactMap { $0 } + (passage.evenly?.problems.prefix(2) ?? []) + [climbed].compactMap { $0 }
        return words.isEmpty ? passage.evenly != nil && passage.isClean ? "clean" : nil : words.joined(separator: " · ")
    }

    /// The same of a rhythm or a progression.
    private func reported(_ passage: Passage, _ title: String, _ share: Double) -> String {
        let late = passage.lateness.map { late -> String in
            let mean = Int(late.mean.rounded())
            return (abs(mean) < 5 ? "on the beat on average" : "\(abs(mean)) ms \(mean < 0 ? "early" : "late") on average") + " · ± \(Int(late.spread.rounded())) ms"
        }
        figures = isFailed ? late : nil
        return isFailed ? "\(AtSight.percent(share))% right" : ["\(title): \(AtSight.percent(share))% right", late].compactMap { $0 }.joined(separator: " · ")
    }

    /// The exercise that is worked was not clean: the room below the music belongs to the reason.
    private var isFailed: Bool { climbed?.hasPrefix("not clean") == true }

    /// How the bar is called on the page: by its number in the piece, else counted from the first one of the exercise.
    private func bar(at tick: Double, of passage: Passage, _ part: (item: String?, excerpt: String, name: String, piece: String, first: Int, bars: [Int], isOwn: Bool, pages: [Int])?) -> String? {
        guard let part, let sheet = Pieces.shared[part.piece]?.sheet, let last = part.bars.dropLast().lastIndex(where: { Double($0) <= tick }) else { return passage.bar(at: tick) }
        return "bar \(sheet.number(part.pages.indices.contains(last) ? part.pages[last] : part.first + last))"
    }

    /// An exercise in one of the chosen keys, some in a row in the same one: of the grade that is set, or an extract of the levels.
    private func pick() -> Passage? {
        guard var shelf else { return nil }
        defer { self.shelf = shelf }
        /// Of the book as many as lie on the keys.
        func book(_ next: () -> Bank.Entry?) -> Passage? {
            for _ in 0..<tries {
                guard let entry = next() else { return nil }
                if let own = try? lying(fromStack(entry)) { return own }
            }
            return nil
        }
        if shelf.hasOnlyBook { return book { stack?.pop() } }
        if series.left == 0 {
            guard let key = settings.sightKeys.filter({ "\($0.rawValue)" != series.item }).randomElement() ?? settings.sightKeys.first else { return nil }
            series = ("\(key.rawValue)", settings.perKey)
        }
        let key = MusicKey(rawValue: Int(series.item)!), chosen = Double(settings.levelLow) / 10...Double(max(settings.levelLow, settings.levelHigh)) / 10, (low, high) = course.swaps.of(chosen, from: course.lowest)
        // Of a range that begins below the extracts a share by its length.
        if low < FirstSteps.end, series.left == settings.perKey || common?.swing == 0, let level = [Double.random(in: low...high)].first(where: { $0 < FirstSteps.end || high < FirstSteps.end }), let next = firstSteps(min(level, 0.99), key, item: nil) {
            return inRow(next)
        }
        let next = find(&shelf, [key] + settings.sightKeys.subtracting([key]).shuffled(), slack: 0, { _ in low...high }) { [self] in
            guard wanted.map({ $0.pace == pace(ofBook: settings.tempo, $0.metre) }) != false else { return nil }
            let key = $0
            return book { stack?.pop(in: key, metre: wanted?.metre) }
        }
        return next.map(found)
    }

    /// What goes with an extract or a whole piece that was found: by hand another key may have had it, and by itself the hand that it was for had its turn.
    private func found(_ next: Passage) -> Passage {
        if settings.autoKeys { if next.style != nil, !isFree { _ = course.takeHand(series.item) } } else if "\(next.piece.key.rawValue)" != series.item { series = ("\(next.piece.key.rawValue)", settings.perKey) }
        return inRow(next)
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
        let (piece, shade) = shaded(banks[grade]!.piece(entry), nil)
        return Passage(piece, settings, grade: grade, shade: shade)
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
        if coming == nil { log.notice("no extract in \(keys.map(\.name), privacy: .public) of \(styles, privacy: .public)") }
        return nil
    }

    /// An extract as an exercise, with what it is from above it.
    private func extract(_ shelf: inout Shelf, _ style: String, _ key: MusicKey, _ level: ClosedRange<Double>, _ slack: Double, _ search: Shelf.Search, hand: Int?, item: String?) -> Passage? {
        if coming != nil { return nil }
        // Transposed, one hand alone stands there alone.
        let step = move?.step, isAlone = step != nil && hand != nil
        let one = hand ?? (settings.options.hands < 2 ? settings.options.hands : nil)
        (shelf.room, shelf.by) = (settings.room, settings.options.transposes ? settings.options.shift : 0)
        for _ in 0..<(step?.kind == .five || !settings.room.isWhole ? 60 : step?.isLine == true ? 20 : 5) {
            guard let index = shelf.pop(style, key: key, level: level, slack: slack, search, hand: one) else { return nil }
            guard shelf.fits(index, key: key, hand: one), !isWhole || !vain.contains(index) else { continue }
            if let step, step.isLine, !shelf.library.isLine(index, hand.map { [$0] } ?? [0, 1], inPlace: step.kind == .five) { continue }
            do {
                let page = isWhole ? try shelf.library.page(index, in: key, asPrinted: settings.playing.asPrinted) : nil, library = shelf.library, own = library.level(index, sharps: key.sharps), here = shelf.level(index, sharps: key.sharps)
                // Transposed, it is as hard to read as in the key that is played.
                let played = move.map { MusicKey(rawValue: $0.there + (key.isMinor ? 22 : 7)) } ?? key, words = Scale.ofBoth(Scale.reading.words(shelf.level(index, sharps: played.sharps, isKnown: true)), one)
                /// As it stands on the page; nothing where a hand has hardly anything to do.
                func made(_ drawn: Piece) throws -> Passage? {
                    let (piece, shade) = shaded(drawn, hand)
                    // Some extracts leave one hand hardly anything, or lead it over to the other staff.
                    if hand != nil, piece.notes.count(where: { $0.staff == hand && $0.key > 0 }) < 5 || isAlone && piece.notes.contains(where: { $0.staff != hand && $0.key > 0 }) { return nil }
                    let parts = [key.name, step == nil ? words : words + " in \(played.name)", step?.kind == .parts ? Transposing.Step.instrument(move!.by).map { "as a part for \($0)" } : nil, isFree ? "in free tempo" : piece.tempo(settings.tempo),
                                 hand.map { $0 == 0 ? "right hand alone" : "left hand alone" }, step == nil || !isAutomatic ? settings.autoKeys && course.subject == .keys && course.isPlacing ? "check-up" : nil : item.flatMap(course.remark)]
                    let next = Passage(piece, settings, tempo: settings.tempo, hand: hand, caption: [library.title(index), page?.name].compactMap { $0 }.joined(separator: " · ") + "\n" + parts.compactMap { $0 }.joined(separator: " · "), item: item,
                                       extract: (named(library.id(index)), style, own), shade: shade)
                    next.difficulties = library.extracts[index].marks
                    log.notice("extract \(library.id(index), privacy: .public) in \(key.name, privacy: .public): \(style, privacy: .public), level \(here), \(level.lowerBound) to \(level.upperBound) asked, search \("\(search)", privacy: .public)")
                    if let page {
                        next.ways = Passage.ways(page.ways, page.sheet.begins)
                        next.source = { Passage.Score(sheet: page.sheet) }
                    } else { next.source = { Self.score(of: index, in: key, alone: isAlone ? hand : nil, library) } }
                    return try lying(next)
                }
                /// A whole piece is drawn beside, and comes when it is there.
                func whole(_ page: Library.Page) throws -> Passage? {
                    func sung(_ piece: Piece) -> Piece { var piece = piece; piece.sung = page.sung; return piece }
                    let drawing = PageDrawing(page.sheet) { [weak self] own in if self?.coming?.page === own { self?.takeDrawn() } }
                    if isAtOnce || drawing.isDone { return try made(sung(try drawing.piece.get())) }
                    vain.insert(index)
                    coming = (drawing, { [weak self] in
                        let next = try made(sung($0))
                        if next != nil { self?.vain.remove(index) }
                        return next
                    }, {})
                    return nil
                }
                if let page {
                    if let next = try whole(page) { return next }
                    if coming != nil { return nil }
                } else if let next = try made(isAlone ? library.sheet(index, in: key, alone: hand).engraved(library.engraver!, exercise: index, flows: true).piece : library.piece(index, in: key)) { return next }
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
        let (passage, bars) = again.removeFirst(), name = passage.isWholePiece ? passage.music?.sheet.name(bars) ?? Work.name(bars) : Work.name(bars)
        guard let music = passage.music, let engraver = Library.shared.engraver else { return nil }
        do {
            let sheet = music.sheet.excerpt(bars), piece = try sheet.engraved(engraver, tolerant: true).piece
            let next = Passage(piece, settings, tempo: passage.tempo, caption: (passage.caption?.split(separator: "\n").first.map(String.init) ?? sheet.title) + "\n" + [piece.key.name, "\(name) once more"].joined(separator: " · "), item: passage.item, extract: (passage.id, passage.style ?? "", passage.level ?? 0))
            next.source = { Passage.Score(sheet: sheet, whole: music.sheet, first: bars.lowerBound) }
            _ = try lying(next)
            seconds.insert(ObjectIdentifier(next))
            return next
        } catch {
            log.error("bars of \(passage.id, privacy: .public) once more: \(error, privacy: .public)")
            return nil
        }
    }

    /// The bars of a whole piece that went wrong, each place by itself and no longer than an extract: what was right between them does not come again.
    static func places(_ failed: [Int], most: Int = 4) -> [Range<Int>] {
        failed.reduce(into: []) { out, bar in
            if let last = out.last, bar - last.lowerBound < most, bar - last.upperBound < 2 { out[out.count - 1] = last.lowerBound..<bar + 1 } else { out.append(bar..<bar + 1) }
        }
    }

    /// Right the second time: only the reading was too slow. Wrong again: the hands cannot do it yet, and the bars become an exercise in Pieces.
    private func read(freely passage: Passage, _ share: Double) {
        let failed = passage.music.map { passage.failed(in: $0.sheet) } ?? []
        var words = ["Free tempo"] + (passage.ownTempo.map { [passage.piece.tempo($0)] } ?? [])
        if seconds.remove(ObjectIdentifier(passage)) != nil {
            if failed.isEmpty { words.append("clean the second time") } else if course.madeToday < settings.playing.made {
                passage.makeExercise()
                if let made = passage.made {
                    course.countMade()
                    words.append("wrong again: now an exercise in “Learn a piece”, \(made)")
                }
            } else { words.append("not clean yet") }
        } else {
            if settings.autoKeys, let level = passage.level { course.played(free: passage.id, level: level, marks: passage.difficulties, sharps: passage.piece.key.sharps, share: share, whole: passage.isWholePiece) } else { course.see(passage.id) }
            if passage.isWholePiece { course.see(Library.wholes.parts(of: passage.id)) }
            if let first = failed.first, let last = failed.last, passage.level != nil {
                let places = passage.isWholePiece ? Self.places(failed) : [first..<last + 1]
                again += places.map { (passage, $0) }
                words.append("once more: " + (places.count > 3 ? "\(places.count) places" : places.map { passage.isWholePiece ? passage.music?.sheet.name($0) ?? Work.name($0) : Work.name($0) }.joined(separator: ", ")))
            }
        }
        report = words.joined(separator: " · ")
        log.notice("report \(self.report!, privacy: .public)")
    }

    /// The course names the key and the grade. An extract comes in that key at the level of its style; the book has its turn
    /// while its grade is about as hard as the extracts.
    private func choose() -> Passage? {
        // In free tempo all keys are as likely: how hard the music is counts, not the step in the book.
        if series.left == 0 { series = (isFree ? course.path.filter { $0 != series.item }.randomElement() ?? course.next() : course.next(), settings.perKey) }
        let item = series.item, (grade, key) = Course.key(item)!
        if shelf!.hasOnlyBook { return fromBook(item, like: series.left < settings.perKey ? common : nil).map(inRow) }
        shelf!.fit = isWhole ? nil : course.fit
        // They swing not: a row that does goes on with extracts.
        if !isFree, !settings.options.transposes, series.left == settings.perKey || common?.swing == 0, let level = course.firstStep(), let next = firstSteps(level, key, item: item) { return inRow(next) }
        let hand = isFree ? nil : course[item].hand, isShifted = settings.options.transposes, near = !isShifted && !isFree && course.isNear(grade: grade)
        guard let next = find(&shelf!, [key], slack: 0.5, { [course, isFree, isWhole] in guard isFree || isShifted else { return course.range($0, whole: isWhole) }; let level = isFree ? course.freeLevel(whole: isWhole) : course.shiftedLevel; return level - 0.5...level + 0.5 }, hand: hand, item: item, book: { $0 == key && near ? self.fromBook(item, like: self.wanted) : nil })
        else { return settings.reading.hasBook && !isWhole ? fromBook(item).map(inRow) : nil }
        return found(next)
    }

    /// A piece that is easier than all extracts.
    private func firstSteps(_ level: Double, _ key: MusicKey, item: String?) -> Passage? {
        // In a row they have one metre.
        let common = series.left < perKey && !course.isPlacing ? common : nil
        func lies(_ own: FirstSteps) -> Bool { settings.options.rhythmOnly || settings.options.hands < 2 || own.sheet.range.map { settings.room.fits($0.lowerBound, $0.upperBound) } != false }
        let own = (0..<30).lazy.map { [isWhole] _ in FirstSteps(level: level, key: key, seed: Int.random(in: 0..<1_000_000), isWhole: isWhole) }.first { own in
            lies(own) && common.map { let time = own.sheet.time(at: 0); return "\(time.beats)/\(time.unit)" == $0.metre } != false
        } ?? (0..<(settings.room.isWhole ? 1 : 30)).lazy.map { [isWhole] _ in FirstSteps(level: level, key: key, seed: Int.random(in: 0..<1_000_000), isWhole: isWhole) }.first(where: lies)
        guard let own else { return nil }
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
            return try lying(next)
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
        if !settings.room.isWhole { entries = entries.filter { entry in settings.room.fits(bank.piece(entry).notes.filter { $0.key > 0 && (hand ?? $0.staff) == $0.staff }.map(\.key)) } }
        guard !entries.isEmpty else { return nil }
        let entry = settings.easyFirst ? entries.min { (bank.density($0), $0.exercise) < (bank.density($1), $1.exercise) }! : entries.randomElement()!
        shown.insert("\(grade)-\(entry.exercise)")
        let (piece, shade) = shaded(bank.piece(entry), hand)
        // In 3/2 and 2/2 the half note goes at this tempo.
        let parts = [key.name, Scale.ofBoth(Course.words(grade), hand), "\(tempo) \(piece.unit == 2 ? "half" : "quarter") notes a minute", hand.map { $0 == 0 ? "right hand alone" : "left hand alone" },
                     course.remark(item)]
        return Passage(piece, settings, grade: grade, tempo: tempo, hand: hand, caption: parts.compactMap { $0 }.joined(separator: " · "), shade: shade)
    }

    /// Hands the time since the last exercise to the check-up. While no key is pressed with the beat it is kept: with the next key it counts, with what the app played before.
    private func spend(in passage: Passage) {
        rouse(at: Self.now)
        guard let since else { return }
        (kept, self.since) = (kept + Self.now - since, Self.now)
        guard passage.isFree || !passage.heard.isEmpty else { return }
        if isAutomatic { course.spend(kept) }
        kept = 0
    }

    /// In free tempo nothing was played for a while: as in the practice time that does not count.
    private func rouse(at time: Double) {
        guard let own = since, passages.indices.contains(playing), passages[playing].isFree else { return }
        // What the app played before it is no wait.
        let from = max(touched, own, playing > 0 ? passages[playing - 1].end : own)
        if time - from > Double(statistics.idle) { since = own + time - from }
    }

    /// Hands the next exercise that is over to the course. One that was left alone is not counted.
    private func answer() {
        guard answered < passages.count else { return }
        spend(in: passages[answered])
        let number = answered
        defer {
            (course.answers, isWaiting) = (nil, false)
            tellClimb()
        }
        if passages[number].isPractice {
            let passage = passages[number]
            answered += 1
            (report, figures) = ("Practice round: not graded", nil)
            log.notice("practice round \(passage.id, privacy: .public) in \(passage.piece.key.name, privacy: .public) \(passage.isFree ? "in free tempo" : "at \(passage.tempo)", privacy: .public)\(passage.isPlayed ? "" : ", not played", privacy: .public)")
            // In free tempo the player says that it was read, whatever was played; one that was broken off comes again.
            guard passage.isFree ? passage.isDone : passage.isPlayed else { return }
            if loose?.number == number { leaveLoose(passage) }
            if let id = practices[number] { begins.insert(id) }
            if read[number] != nil { report = "Free tempo: now in time" }
            if turns[number] != nil { report = (passage.isFree ? "Free tempo: " : "Practice round: ") + count(.free, number, passage, seconds: passage.isFree ? free[number].map { own in own.spent + (own.since.map { max(0, touched - $0) } ?? 0) } ?? 0 : passage.sounds(passage.piece.ticks) * passage.pace) }
            free[number] = nil
            return statistics.notes.add(NoteLog.Exercise(kind: "practice round", exercise: passage.id, key: passage.piece.key.rawValue, tempo: passage.tempo, beat: Int((1 / passage.pace * 60 / Double(passage.tempo)).rounded()),
                                                         hand: passage.hand, share: nil, notes: passage.played, wrong: passage.extras.map { [Int($0.tick), $0.key, $0.staff] }, automatic: true,
                                                         title: passage.title, ends: passage.dueEnds, metre: passage.metre))
        }
        passages[answered].judge()
        let passage = passages[answered], expression = passages[answered].express(touch: touch), score = passage.score, own = played[answered], part = parts[answered], beat = beaten[answered], chords = voiced[answered], sheet = led[answered]
        answered += 1
        if passage.tapping?.isHeard == true { return }
        // Nobody was at the piano: a check-up waits, and its time stands still.
        if passage.heard.isEmpty { kept = 0 }
        if let own = asked[number] { return answer(own, number, questions[number]) }
        if passage.isPlayed { log.notice("judged \(passage.id, privacy: .public): \(passage.account, privacy: .public)") } else {
            let struck = passage.played.filter { $0[3] > 0 }.count
            log.notice("not judged \(passage.id, privacy: .public): left alone, \(struck) of \(passage.played.count) notes and \(passage.extras.count) other keys, \(self.settings.leastPlayed) % asked")
            if !passage.isRepeated { leave(number, passage.heard.isEmpty ? "not played" : "broken off") }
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
        if let page = pages[answered - 1], !passage.isRepeated {
            if let shade = passage.shade, passage.isPlayed { Shades.shared.played(shade, right: passage.loudness.right, of: passage.loudness.count) }
            return count(passage, answered - 1, page, expression.text)
        }
        if let text = expression.text, passage.isPlayed {
            report = text
            log.notice("report \(text, privacy: .public)")
        }
        // A tune as it is written, before it is moved, is no round of it.
        let worked = self.isFirst(passage) ? nil : read[number]
        guard passage.isPlayed || part != nil && part!.item == nil && score.points > 0 else {
            if let own = worked, !settings.once { report = resume(number, own, passage) ?? report }
            if isCheckUp, !passage.heard.isEmpty, let own = item(of: number), course.tried() {
                course.pass(own, level: passage.level ?? Course.key(own).flatMap { Course.bookLevels[$0.grade] })
                report = "Hardly anything of it was played twice: counted as not known"
            }
            return
        }
        func share(_ score: (points: Double, count: Int)) -> Double { score.count == 0 ? 1 : score.points / Double(score.count) }
        let staves = (0..<2).map { share(passage.score(of: $0)) }
        log.notice("exercise \(passage.id, privacy: .public) in \(passage.piece.key.name, privacy: .public) right \(share(score)) staves \(staves, privacy: .public) tempo \(passage.tempo)")
        let loudness = passage.loudness, loud = loudness.count == 0 ? nil : Double(loudness.right) / Double(loudness.count)
        if let shade = passage.shade, passage.isPlayed { Shades.shared.played(shade, right: loudness.right, of: loudness.count) }
        climbed = nil
        var isFirst = true
        if let own = worked {
            isFirst = readings[own].isNew
            climbed = count(share(score), of: own, passage)
            if !readings[own].isOver, !settings.once { repeats(number) }
        }
        let stood = turns[number], isStopped = self.isStopped(number), isUntried = stood.map { runs[$0].climb.isUntried } ?? true
        if let stood {
            let id = runs[stood].id, key = runs[stood].climb.key, climbing = runs[stood].climbing
            if isAutomatic, !isStopped, runs[stood].climb.isExtra != true { tried(passage, number, runs[stood]) }
            if isStopped { climbed = "stopped: \(passage.tempo) again" } else {
                climbed = count(passage.isClean ? .clean : .mistake, number, passage, seconds: passage.sounds(passage.piece.ticks) * passage.pace)
            }
            if !passage.isClean, !isStopped, runs[stood].climb.isExtra != true, let climbing, climbing.variation == nil {
                let drill = played[answered - 1]?.drill, begins = part?.bars
                let places = passage.faulty.compactMap { fault -> (place: Int, hand: Int)? in
                    (drill.map { $0.place(at: fault.tick, fault.staff, in: passage.piece.key) } ?? begins?.lastIndex { $0 <= fault.tick }).map { ($0, fault.staff) }
                }
                Speeds.shared.note(places, of: climbing.id, key)
            }
            log.notice("push \(id) \(passage.isClean ? "clean" : "mistake"): \(self.climbed!)\(self.runs[stood].climb.isOver ? "; put away" : "")")
            // "not clean at 60: 4 in free tempo, then 40" says what comes; before it stands why.
            if !isStopped, let why = passage.flaw({ self.bar(at: $0, of: passage, part) }) {
                climbed = "\(climbed!.components(separatedBy: ": ")[0]): \(why)" + (climbed!.components(separatedBy: ": ").dropFirst().map { " · \($0)" }.joined())
            }
        }
        statistics.notes.add(NoteLog.Exercise(kind: passage.spare != nil ? "spare" : move != nil ? "transposed" : beat != nil ? "rhythm" : chords != nil ? "progression" : sheet != nil ? "lead" : own != nil ? "technique" : part == nil ? isFree ? "free" : "reading" : part!.item == nil ? "piece" : "passage", exercise: passage.id, key: passage.piece.key.rawValue, tempo: passage.tempo,
                                              beat: Int((1 / passage.pace * 60 / Double(passage.tempo)).rounded()), hand: passage.hand, share: share(score), notes: passage.played,
                                              wrong: passage.extras.map { [Int($0.tick), $0.key, $0.staff] }, uneven: passage.evenly?.problems, even: passage.evenShare, figures: move == nil ? passage.figures() : nil, shade: passage.shade?.id ?? (loud == nil ? nil : "signs"), shaded: loud, automatic: isAutomatic, again: isFirst && !passage.isRepeated ? nil : true, beats: move == nil && beat == nil && chords == nil && own == nil ? passage.beats.runs : nil,
                                              title: passage.title, ends: passage.dueEnds, metre: passage.metre))
        if passage.isRepeated {
            report = own.map { reported(passage, $0.drill, share(score)) } ?? ["\(AtSight.percent(share(score)))% right", passage.loss, expression.text].compactMap { $0 }.joined(separator: " · ")
            return log.notice("report \(self.report!, privacy: .public), once more")
        }
        // Of an exercise that is worked it stands in what is said of the tempo.
        let why = stood != nil ? "" : flawed(passage, part).map { " · \($0)" } ?? ""
        if let part {
            let shares = passage.shares(part.bars)
            // In its own key each bar's result is kept with the piece; bars that were not reached, and those of which only some beats were played, say nothing.
            if part.isOwn {
                let place = { (bar: Int) in part.pages.indices.contains(bar) ? part.pages[bar] : part.first + bar }
                if self.part?.isFree == true {
                    // Of a bar that was played twice the first time counts for the curve.
                    let tempos = passage.tempos(part.bars), first = self.part?.bars.lowerBound ?? part.first
                    freed.merge(Dictionary(tempos.indices.map { (place($0), tempos[$0]) }) { a, _ in a }) { $1 }
                    Pieces.shared.freely = (part.piece, first, (first...max(first, freed.keys.max() ?? first)).map { freed[$0] ?? nil })
                }
                // And of both times the worse one says how firm it is.
                let faults = passage.faults(part.bars)
                Pieces.shared.played(part.piece, Dictionary(shares.indices.filter { self.part?.bars.contains(place($0)) != false }.compactMap { bar in shares[bar].map { (place(bar), Work.Play(share: $0, isWrong: faults[bar])) } }) { a, b in Work.Play(share: min(a.share, b.share), isWrong: a.isWrong == true || b.isWrong == true) })
                Repertoire.shared.worked(on: part.piece, isWhole: isThrough(passage, part.bars, of: part.piece))
            }
            if part.item != nil {
                if let climbed {
                    report = reported(passage, passage.caption?.components(separatedBy: "\n").first ?? course.subject.title, share(score)) + " · \(climbed)" + (isFailed ? "" : expression.text.map { " · \($0)" } ?? "")
                    log.notice("report \(self.report!, privacy: .public)")
                }
                return
            }
            let weak = shares.indices.filter { shares[$0].map { $0 < 0.9 } ?? false }.map { bar in part.pages.indices.contains(bar) ? part.pages[bar] : part.first + bar }.reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }.map { Pieces.shared[part.piece]?.sheet.number($0) ?? $0 + 1 }
            // An upbeat has no number.
            let numbers = weak.filter { $0 > 0 }.prefix(12).map(String.init), named = [weak.contains(0) ? "upbeat" : nil, numbers.isEmpty ? nil : "bar\(numbers.count == 1 ? "" : "s") \(numbers.joined(separator: ", "))"].compactMap { $0 }.joined(separator: " and ")
            report = [self.part?.isFree == true ? "Free tempo" : "\(share(score).formatted(.percent.precision(.fractionLength(0)))) right", self.part?.isFree == true ? passage.ownTempo.map(passage.piece.tempo) : verdict(passage),
                      expression.text, weak.isEmpty ? nil : "\(named) again"].compactMap { $0 }.joined(separator: " · ")
            log.notice("report \(self.report!, privacy: .public)")
            return
        }
        if course.subject == .transposing, let item = passage.item {
            report = ["\(AtSight.percent(share(score)))% right", passage.target.map { "in " + $0.name }, climbed, passage.isFree ? passage.ownTempo.map(passage.piece.tempo) : nil, passage.loss].compactMap { $0 }.joined(separator: " · ")
            log.notice("report \(self.report!, privacy: .public)")
            let id = String(passage.id.split(separator: ":", maxSplits: 2).last ?? "")
            // As it is written it says nothing of the step, but from now on it is a tune that is known.
            if passage.shift == 0 {
                if share(score) >= Double(settings.practiceLow) / 100, !FirstSteps.isOne(id) { LeadBook.learn(id) }
                return
            }
            // At a tempo that the course did not name; the player's own says nothing where it is too short.
            if isAutomatic, isFirst { course.played(harmony: item, share: share(score), at: passage.isFree ? Double(passage.ownTempo ?? 0) : settings.transposing.fixed > 0 ? Double(passage.tempo) : nil) }
            // Without the kind and the distance: read once, it does not come in another step either.
            course.see(sheet == nil ? id : id.split(separator: ":").last.map(String.init) ?? id)
            return
        }
        if let beat {
            report = reported(passage, beat.exercise.title, share(score)) + (climbed.map { " · \($0)" } ?? "") + why + (expression.text.map { " · \($0)" } ?? "")
            log.notice("report \(self.report!, privacy: .public)")
            if settings.autoRhythm, isFirst, stood == nil || !isStopped { course.played(rhythm: beat.exercise.item, beat.variation, share: share(score), staves: staves, alone: passage.hand != nil, climb: stood.map { runs[$0].climb }) }
            return
        }
        if let chords {
            if passage.isSought, sought?.item == chords.item {
                // The chords were right, and another one comes; else the same once more.
                if share(score) < course.hard { sought!.misses += 1 }
                sought!.isOver = share(score) >= course.hard || isCheckUp || sought!.misses >= settings.tries
                if !sought!.isOver { climbed = "once more" }
            }
            report = reported(passage, "\(chords.exercise.progression.name ?? chords.exercise.progression.title) in \(chords.exercise.key.name)", share(score)) + (climbed.map { " · \($0)" } ?? "") + why
            log.notice("report \(self.report!, privacy: .public)")
            if settings.autoHarmony, stood == nil || !isStopped { course.played(harmony: chords.item, chords.variation, share: share(score), climb: stood.map { runs[$0].climb }) }
            return
        }
        if let sheet {
            report = reported(passage, "\(sheet.exercise.tune.title) in \(sheet.exercise.key.name)", share(score)) + [passage.feeling, climbed].compactMap { $0 }.map { " · \($0)" }.joined() + why
            course.see(Songs.mark(sheet.exercise.tune.id))
            log.notice("report \(self.report!, privacy: .public)")
            if settings.autoLeads, isFirst { course.played(harmony: sheet.item, share: share(score)) }
            if isFirst { course.learn(sheet.exercise.tune.id, sheet.item, share: share(score)) }
            // The tune is known now, where it is the player's and not the app's.
            if sheet.exercise.way.group != .accompany, share(score) >= Double(settings.practiceLow) / 100, let id = passage.id.split(separator: ":").last { LeadBook.learn(String(id)) }
            if isFirst, let turn = sheet.turn { course.sing(turn, share: share(score)) }
            return
        }
        if let own {
            report = reported(passage, own.drill, share(score)) + (expression.text.map { " · \($0)" } ?? "")
            log.notice("report \(self.report!, privacy: .public)")
            if isAutomatic, course.isPlacing { course.placed(drill: Drill.split(own.item)!.group, share(score)) } else if settings.autoTechnique { course.played(loudness: own.item, isRight: loud ?? 1 >= 0.9 && share(score) >= 0.9, seconds: passage.sounds(passage.piece.ticks) * passage.pace) }
            return
        }
        if let group = facts[answered - 1]?.figure {
            report = ["\(AtSight.percent(share(score)))% right", climbed, stood == nil ? flawed(passage, part) : nil, expression.text].compactMap { $0 }.joined(separator: " · ")
            log.notice("report \(self.report!, privacy: .public)")
            // How hard the next ones are the first round with the beat tells, before it was worked.
            if isUntried, !isStopped { course.played(piece: group, settings.autoTechnique ? passage.item : nil, share: share(score)) }
            return
        }
        if isFree { return read(freely: passage, share(score)) }
        report = ["\(AtSight.percent(share(score)))% right", climbed, flawed(passage, part), expression.text].compactMap { $0 }.joined(separator: " · ")
        log.notice("report \(self.report!, privacy: .public)")
        // What it was at sight counted the first time.
        guard isFirst else { return }
        if FirstSteps.isOne(passage.id), let level = passage.level {
            if settings.autoKeys { course.played(first: level, passage.item ?? "", share: share(score)) }
            return
        }
        if let style = passage.style, let level = passage.level {
            if settings.autoKeys { course.played(extract: passage.id, style: style, level: level, marks: passage.difficulties, passage.item ?? "", share: share(score), staves: staves, alone: passage.hand != nil, shifted: passage.shift != 0, whole: passage.isWholePiece) } else { course.see(passage.id) }
            if passage.isWholePiece { course.see(Library.wholes.parts(of: passage.id)) }
            return
        }
        course.played("\(passage.grade!):\(passage.piece.key.rawValue)", passage.id, share: share(score), staves: staves,
                      alone: passage.hand != nil, tempo: passage.tempo, goal: settings.tempo, automatic: settings.autoKeys)
    }

    /// It was broken off and comes once more at its tempo. Twice one after the other nobody was called away: it is too fast there, and that counts as a mistake. Else it came at that tempo for ever.
    private func isStopped(_ number: Int) -> Bool {
        guard passages[number].isBrokenOff else { return false }
        return number == 0 || turns[number] == nil || turns[number - 1] != turns[number] || !passages[number - 1].isBrokenOff
    }

    /// For a wall each round with the beat counts, also a clean one, and one of a smaller part: at which place it went wrong.
    private func tried(_ passage: Passage, _ number: Int, _ run: Run) {
        let speeds = Speeds.shared, tempo = run.climb.tempo, isClean = passage.isClean
        func places(_ faults: [(tick: Int, staff: Int)], _ place: (Int, Int) -> Int?) -> [(place: Int, hand: Int)] {
            isClean ? [] : faults.compactMap { fault in place(fault.tick, fault.staff).map { ($0, fault.staff) } }
        }
        guard let own = run.climbing else {
            // Another form of it has a tempo of its own.
            guard !run.id.contains("~") else { return }
            if let chords = voiced[number] {
                speeds.tried(run.id, 0, at: tempo, isClean, places(passage.firstFaulty) { tick, _ in Harmony.place(chords.item, tick, rounds: settings.harmony.rounds) })
            } else if let beat = beaten[number], !beat.exercise.starts.isEmpty {
                // In real pieces a rhythm is somewhere else each time: its wall is found in its own bars.
                speeds.tried(run.id, run.climb.key, at: tempo, isClean, places(passage.firstFaulty) { tick, _ in Rhythm.place(tick, beat.exercise.starts) })
            }
            return
        }
        guard own.variation == nil || own.variation == "part" else { return }
        let key = passage.piece.key, drill = played[number]?.drill
        if let drill, drill.isDrawn {
            let all = places(passage.firstFaulty) { drill.shape(at: $0, $1, in: key) }
            for mark in drill.marks(in: key) { speeds.tried(own.group, mark, at: tempo, isClean, all) }
        } else if let drill {
            speeds.tried(own.group, run.climb.key, at: tempo, isClean, places(passage.faulty) { drill.origin(at: $0, $1, in: key) }, goal: own.level == nil ? nil : own.goal)
        } else if let part = parts[number], !part.bars.isEmpty {
            // A part of a passage begins later in it, in bars of the same length.
            let before = max(0, part.first - (Pieces.shared.find(own.group + ":heart")?.1.bars.lowerBound ?? 0)) * passage.piece.bar
            speeds.tried(own.group, run.climb.key, at: tempo, isClean, places(passage.faulty) { tick, _ in (tick + before) / Wall.grid })
        }
    }

    /// Counts a round of the exercise that is worked, and keeps where it stands.
    private func count(_ turn: Climb.Turn, _ number: Int, _ passage: Passage, seconds: Double) -> String {
        let index = turns[number]!, id = runs[index].id, key = runs[index].climb.key, now = runs[index].climb.tempo, wasPlayed = Speeds.shared.best["\(id):\(key)"] != nil
        runs[index].climb.seconds += seconds
        let isExtra = runs[index].climb.isExtra == true, played = (isExtra ? [] : Speeds.shared.climbs(today: id).filter { $0.key != key }).reduce(runs[index].climb.seconds) { $0 + $1.seconds }
        var text = runs[index].climb.count(turn, settings.push, isLate: settings.push.minutes > 0 && played >= Double(60 * settings.push.minutes))
        let climb = runs[index].climb
        // What is played anyway leaves the next day as it is.
        if isExtra {
            if climb.isOver { course.skipped.insert("\(id):\(key)") }
            return text
        }
        // The first time of all is no record.
        if Speeds.shared.keep(climb, of: id, clean: turn == .clean ? now : nil), wasPlayed { text += ", faster than ever" }
        if climb.isOver, let climbing = runs[index].climbing { course.climbed(climbing, climb) }
        if facts[number]?.figure != nil {
            if climb.isOver { course.climbed(extract: id, climb) }
            return text
        }
        guard isAutomatic else {
            // Clean at the tempo that is set: other notes the next time.
            if climb.isLearned, part == nil { Speeds.shared.bars[id] == nil ? Speeds.shared.turnPage(id, [key]) : Speeds.shared.renew(id, key) }
            return text
        }
        if climb.isOver, turn == .free, let own = beaten[number] { course.played(rhythm: own.exercise.item, own.variation, share: 0, staves: [], alone: passage.hand != nil, climb: climb) }
        if climb.isOver, turn == .free, let own = voiced[number] { course.played(harmony: own.item, own.variation, share: 0, climb: climb) }
        return text
    }

    /// How many exercises there are from the one that is played on: as many as the page shows, and the one after them. In the automatic mode what is
    /// played decides on the first that is not there yet.
    private var ahead: Int { isWhole ? 2 : max(isAutomatic ? settings.autoAhead : settings.ahead, room) }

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
        let at = last.end + pause(before: passage, after: last)
        // What the app plays has no beat to keep: it sounds whole, also when it was made late.
        return passage.tapping?.isHeard == true ? max(at, Self.now + Self.lead) : at
    }

    private func pause(before passage: Passage, after last: Passage) -> Double {
        // The lines of a page that is heard first follow as they do when it is played.
        if passage.tapping?.isHeard == true { return passage.follows ? 0 : Self.rest }
        return Double(passage.beats.span(gap(before: passage, after: last) + silence(before: passage, after: last) + looks(passage))) * passage.pace
    }

    /// Nothing is counted off before it: the app plays it, or it has no beat. The count is there to play in time. Before free tempo it can be switched on, but not by ear.
    private func beginsAtOnce(_ passage: Passage) -> Bool { passage.tapping?.isHeard == true || passage.isFree && (passage.tapping?.isByEar == true || !settings.countsFree) }

    /// The beats counted off between two exercises.
    private func gap(before passage: Passage, after last: Passage) -> Int {
        if beginsAtOnce(passage) { return 0 }
        // Counted off anew after the verdicts.
        if stops(last) { return passage.beats.counted(settings.countdown, at: passage.pace) }
        // Between two rounds in free tempo of the same passage nothing changes.
        if passage.isFree, last.isFree, isSame(passage, last) { return 0 }
        return passage.comesLate ? wait(before: passage, after: last).counted : isOnePiece(passage, after: last) ? 0 : beats(before: passage, after: last)
    }

    /// The same notes in the same time.
    private func isSame(_ one: Passage, _ other: Passage) -> Bool { one.pace == other.pace && one.beat == other.beat && isRound(one, other) }

    /// The same notes, at any tempo.
    private func isRound(_ one: Passage, _ other: Passage) -> Bool {
        one.id == other.id && one.piece.key == other.piece.key && one.piece.notes.elementsEqual(other.piece.notes) { ($0.key, $0.start, $0.end) == ($1.key, $1.start, $1.end) }
    }

    private func tellGap() {
        let passage = passages[playing], last = passages[playing - 1], isSame = passage.piece.key.sharps == last.piece.key.sharps && passage.shift == last.shift
        let why = passage.comesLate ? "it came late" : isOnePiece(passage, after: last) ? "it goes on as one piece" : "as set"
        log.notice("\(self.counted) beats counted before \(passage.id, privacy: .public), \(self.silence(before: passage, after: last)) silent, \(self.looks(passage)) to look: \(why, privacy: .public); set are \(isSame ? self.settings.gapSame : self.settings.gap) at 60 for \(isSame ? "the same key" : "another key", privacy: .public)")
    }

    private func beats(before passage: Passage, after last: Passage) -> Int {
        let own = passage.piece.key.sharps == last.piece.key.sharps && passage.shift == last.shift ? settings.gapSame : settings.gap
        // Whole bars, three beats at least.
        let bar = passage.beats.count
        return own == 0 ? (3 + bar - 1) / bar * bar : passage.beats.counted(own, at: passage.pace)
    }

    /// Without a wait the music goes on as if it were one piece, and nothing on the page parts it: no heading. What has another key, metre or
    /// tempo, other hands or a part for the app is counted off in any case, and also what begins within a bar that the last one does not leave open.
    private func isOnePiece(_ passage: Passage, after last: Passage) -> Bool {
        let piece = passage.piece, before = last.piece
        let end = before.bar(at: before.ticks), begin = end.number == 0 ? before.upbeat : before.begins[end.number]
        guard !stops(last), piece.key == before.key, piece.metre == (before.counted.isEmpty ? before.metre : end.metre), (before.ticks - begin + piece.upbeat) % piece.bar == 0 else { return false }
        // The next line of a page.
        if passage.follows { return passage.pace == last.pace && !passage.comesLate }
        return settings.gapSame == 0 && settings.options.look == 0 && !passage.comesLate && !passage.isPushed && !passage.isPractice && !last.isPractice && !isFree && passage.pace == last.pace && passage.beat == last.beat && passage.hand == last.hand
            && passage.shift == 0 && last.shift == 0 && passage.swung.goesOn(from: last.swung) && passage.secret.isEmpty && !passage.isPerformed && !last.isPerformed
    }

    /// The silent beats before those, in which the last exercise is judged and this one is made.
    private func silence(before passage: Passage, after last: Passage) -> Int { !passage.comesLate || beginsAtOnce(passage) ? 0 : wait(before: passage, after: last).silent }

    /// For one that was not there yet. As many are counted as are set, in any case. The first one may have sounded when the last bar was over (sound); else those in which the last one is
    /// judged stand before them. With another exercise it takes two seconds at least.
    private func wait(before passage: Passage, after last: Passage) -> (silent: Int, counted: Int) {
        let own = beats(before: passage, after: last), second = 1 / passage.pace / Double(passage.beat)
        if isRound(passage, last) { return (passage.isRung ? 0 : Int(Self.judging * second + 0.1) + 1, own) }
        let least = Int((Self.breath * second).rounded(.up))
        return passage.isRung ? (0, max(own, least)) : (max(Int(Self.judging * second + 0.1) + 1, least - own), own)
    }

    /// The silent beats before those, to look at the exercise.
    private func looks(_ passage: Passage) -> Int { passage.follows || passage.tapping?.isHeard == true ? 0 : Int((Double(settings.options.look) / passage.pace / Double(passage.beat)).rounded(.up)) }

    /// One in free tempo has no time of its own, and nothing after it before it is over.
    private func schedule(_ passage: Passage, at start: Double) {
        guard !passage.isFree else { return }
        // After one without a beat nobody knows when: the time that it had, before that one was put in, is over by then.
        guard start < .infinity else { return passage.loseTime() }
        passage.schedule(start: start, tick: passage.pace)
        report(passage, from: 0)
    }

    private func report(_ passage: Passage, from next: Int) {
        let piece = passage.piece, notes = piece.notes.indices.filter { piece.notes[$0].start >= next && passage.isPlayed($0) && passage.spare?.counts($0) != false && piece.notes[$0].touch != .grace }.map { piece.notes[$0] }
        if passage.tapping?.isHeard == true { return log.notice("to hear: \(passage.id, privacy: .public) at \(passage.start)") }
        log.notice("\(passage.isPractice ? "practice round" : "exercise", privacy: .public) \(passage.id, privacy: .public) in \(piece.key.name, privacy: .public) at \(passage.start) from \(next)\(passage.caption.map { ": \($0)" } ?? "", privacy: .public)")
        if isFree || passage.isFree {
            let moments = Dictionary(grouping: notes.filter { $0.key > 0 && $0.end > $0.start }, by: \.start).sorted { $0.key < $1.key }, name = passage.isSought ? "to find" : "free"
            for first in stride(from: 0, to: moments.count, by: 100) { log.debug("\(name, privacy: .public) \(moments[first..<min(first + 100, moments.count)].map { $0.value.map { "\($0.key + passage.shift + passage.lift)" }.joined(separator: "+") }.joined(separator: " "), privacy: .public)") }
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
        isBetween = false
        if isFree {
            // Goes on where it stood.
            if phase != .paused {
                passages[playing].free()
                report(passages[playing], from: 0)
            }
            phase = .playing
            return tellDone()
        }
        if passages[playing].isFree {
            // When it is over nobody knows: what stands after it loses the time that it had before this one was put in.
            for index in passages.indices.dropFirst(playing + 1) { schedule(passages[index], at: beginning(of: passages[index], after: passages[index - 1])) }
            // What was looked for before a pause is heard once more.
            let isOpen = passages[playing].isScheduled
            if isOpen || beginsAtOnce(passages[playing]) { wait() } else { countIn() }
            goOn()
            tellDone()
            if isOpen { replay() }
            return
        }
        let first = passages[playing], piece = first.piece, tick = first.pace, number = max(0, first.beats.number(at: Double(from))), count = beginsAtOnce(first) ? 0 : first.beats.counted(settings.countdown, at: tick, before: number)
        let start = Self.now + settings.countWait + (phase == .paused || first.tapping?.isHeard == true ? 0 : Double(settings.options.look)) - first.sounds(from - first.beats.span(count, before: number)) * tick
        if phase == .paused {
            let next = first.next ?? piece.ticks
            first.resume(at: next, from: from, start: start)
            report(first, from: next)   // no fault: it only writes the log
        } else {
            schedule(first, at: start)
        }
        for index in passages.indices.dropFirst(playing + 1) { schedule(passages[index], at: beginning(of: passages[index], after: passages[index - 1])) }
        click = (playing, number - count)
        touched = Self.now
        current = row(at: from)
        (moved, counted) = (0, count)
        // One that begins anew has no marks any more.
        reckon()
        goOn()
    }

    /// Where a count before free tempo is switched on: a round that was not begun is counted off as any other, at the start and after a pause.
    private func countIn() {
        let passage = passages[playing], count = passage.beats.counted(settings.countdown, at: passage.pace)
        opening = (Self.now + settings.countWait + Double(passage.beats.span(count)) * passage.pace, -count)
        (from, counted, click, current) = (0, count, (playing + 1, 0), row(at: 0))
        moved = 0
    }

    /// A practice round in free tempo begins, or goes on where it stood.
    private func wait() {
        let passage = passages[playing]
        (opening, free[playing]) = (nil, (Self.now, free[playing]?.spent ?? 0))
        if !passage.isScheduled {
            passage.free()
            report(passage, from: 0)
        }
        // No beat is counted before what comes after it is known to begin.
        (from, counted, click) = (0, 0, (playing + 1, 0))
        if phase != .playing {
            current = row(at: passage.place)
            moved = 0
        }
    }

    private func goOn() {
        (phase, since) = (.playing, Self.now)
        player.startClicks(settings, with: settings.options.sings && course.subject != .spare ? .singer : settings.playsBass && [.harmony, .leads].contains(course.subject) ? .bass : nil)
        task = Task {
            while !Task.isCancelled {
                let time = Self.now
                // The keys that wait for this thread were pressed before: a note is not missed while its key does.
                await withCheckedContinuation { next in DispatchQueue.main.async { next.resume() } }
                guard !Task.isCancelled else { return }
                advance(to: time)
                try? await Clock.wait(0.008)
            }
        }
    }

    func advance(to time: Double) {
        if isFree {
            guard passages[playing].isDone else {
                let row = self.row(at: passages[playing].place)
                if row != current { current = row }
                tellDone()
                return reckon()
            }
            if coming != nil { return }
            reckon()
            record()
            // In reading the bars that went wrong come once more, after what stands on the page already and also when the time is over.
            if part == nil { answer() }
            while passages.count < playing + 1 + (isWhole ? 1 : ahead), part != nil || !again.isEmpty || isOver?(open) != true, append() {}
            guard playing + 1 < passages.count else { return coming == nil ? finish() : () }
            if part != nil { answer() }
            playing += 1
            passages[playing].free()
            report(passages[playing], from: 0)
            current = self.row(at: 0)
            Notices.shared.gap()
            return tellDone()
        }
        stand(time)
        if stops(passages[playing]), time > passages[playing].end + max(Self.settling, stay(passages[playing])) {
            near.filter { $0.isScheduled && !$0.isFree }.forEach { $0.advance(to: time); $0.score(at: time) }
            return halt()
        }
        turnOver(time)
        for number in playing...min(playing + 1, passages.count - 1) where !sounding.contains(number) && (number == playing || !stops(passages[playing])) {
            let start = number == playing ? from : 0
            if passages[number].isPerformed, passages[number].isScheduled, time > passages[number].start + passages[number].sounds(start) * passages[number].tick - 0.4 { perform(number, from: start) }
        }
        for passage in near where passage.isScheduled && !passage.isFree {
            passage.advance(to: time)
            passage.score(at: time)
        }
        // What the app played has nothing that could come late: before it is looked for it is put away at once.
        while answered < playing, time > passages[answered].end + (passages[answered + 1].isSought ? 0 : Self.settling) { answer() }
        // Between two: here a message may come, once the last note before is over.
        if isGap, answered == playing || passages[playing - 1].next == nil {
            isGap = false
            Notices.shared.gap()
        }
        if !stops(passages[playing]), isWaiting, playing == passages.count - 1, answered == playing, time >= passages[playing].end + (passages[playing].isUnsettled ? min(Self.judging, Self.judging * passages[playing].pace * Double(passages[playing].beat)) : 0) {
            answer()
            guard more() else { return coming == nil ? finish() : () }
            if passages[playing].isFree { click = (playing + 1, -gap(before: passages[playing + 1], after: passages[playing])) }
            // What is played after it is written before the page goes there.
            if isStill(time) { fill() }
            turnOver(time)
        }
        if isLast, heard == nil, playing == passages.count - 1, !stops(passages[playing]), time > passages[playing].end + max(Self.settling, stay(passages[playing])) {
            return finish()
        }
        // It was played on to its last note, but one before it was wrong: whoever thinks that it is over hears it once more.
        if passages[playing].isPlayedThrough, time > touched + Self.breath { replay() }
        // Where there is nothing to play it is over at once.
        if passages[playing].isFree, passages[playing].isDone, answered <= playing { close(passages[playing]) }
        countOff(time)
        tellDone()
        let own = passages[playing], comesFree = isWaiting && !settings.countsFree && turns[playing] != nil && !own.isPractice && !own.isWithheld && own.wrong > 0
        if comesFree != self.comesFree { self.comesFree = comesFree }
        let tick = own.isFree ? Double(own.place) : own.written((time - own.start) / own.tick), row = self.row(at: max(from, Int(tick)))
        // The beats are those of the bars, not of the first note.
        let left = max(0, own.beats.number(at: Double(from))) - own.beats.number(at: tick)
        let ahead = opening.map { Int((($0.at - time) / own.pace / Double(own.beat)).rounded(.up)) } ?? (tick < Double(from) ? left : 0)
        let beat = ahead > 0 && ahead <= counted ? ahead : playing == passages.count - 1 ? first(time) : nil
        if beat != count { count = beat }
        let next = whose(time, left: beat)
        if next != turn { turn = next }
        if row != current { (current, moved) = (row, time) }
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
        (from, hidden, isGap, atVerdict) = (0, 0, false, own)
        current = row(at: 0)
        guard own.isPlayed, !isStopped(playing) else {
            own.isWithheld = false
            answer()
            reckon()
            return next(runs: goesOn)
        }
        verdict.ask(course.subject, settings, .init(places: own.places) { [self] in
            own.isWithheld = false
            own.judge()
            let text = own.express(touch: touch).text, score = own.score, share = score.count == 0 ? 1 : score.points / Double(score.count)
            // By ear the count of it says what may be said.
            (report, figures) = (asksByEar ? nil : ["\(AtSight.percent(share))% right", own.loss, text].compactMap { $0 }.joined(separator: " · "), nil)
            var judged = own.judged
            judged.count = { [weak self] mine in
                guard let self, answered == playing, atVerdict === own else { return }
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
        atVerdict = nil
        if playing + 1 == passages.count, isLast || !more() {
            guard coming != nil else { return finish() }
            return coming!.then = { [weak self] in self?.next(runs: runs) }
        }
        (playing, from, phase) = (playing + 1, 0, .ready)
        current = row(at: 0)
        tellClimb()
        fill()
        if runs { run() }
    }

    /// The number of the first beat after a round that stays, while a note of it is still open and nothing more is known of the next one.
    private func first(_ time: Double) -> Int? {
        let own = passages[playing]
        return isWaiting && ended == playing + 1 && time >= own.end ? beats(before: own, after: own) : nil
    }

    /// The next exercise has its turn from the end of the last bar on: the page goes there, and the beats between them are counted.
    private func turnOver(_ time: Double) {
        while playing + 1 < passages.count, time >= passages[playing].end, !stops(passages[playing]) {
            // What stands there already begins from its end on, which nobody knew before.
            if passages[playing].isFree, answered <= playing {
                close(passages[playing])
                guard playing + 1 < passages.count else { return }
            }
            playing += 1
            from = 0
            counted = gap(before: passages[playing], after: passages[playing - 1])
            // Not between what was heard and the player's turn.
            isGap = passages[playing - 1].tapping?.isHeard != true && (counted > 0 || passages[playing].isFree || passages[playing].tapping?.isHeard == true)
            tellGap()
            if passages[playing].isFree { if counted > 0 { opening = (beginning(of: passages[playing], after: passages[playing - 1]), -counted) } else { wait() } }
            tellClimb()
        }
    }

    /// `left`: the beats before the music begins or goes on.
    private func whose(_ time: Double, left: Int?) -> Turn? {
        let own = passages[playing]
        if own.tapping?.isHeard == true || sounds.map({ time < $0.end }) == true { return .listen }
        // A round in free tempo may come between.
        guard time < own.end, passages[..<playing].last(where: { !$0.isPractice })?.tapping?.isHeard == true else { return nil }
        // Before the first beat that is counted all of them are left.
        return opening == nil && (own.isFree || time >= begin) ? .play : .soon(left ?? max(1, counted))
    }

    /// The beats before a round in free tempo, at the pace of the tempo that it is worked for; then it is the player's.
    private func countOff(_ time: Double) {
        guard var own = opening else { return }
        let passage = passages[playing], second = passage.pace * Double(passage.beat)
        while own.beat < 0, own.at + Double(own.beat) * second < time + 0.5 {
            // The first one may have sounded before it was known what comes.
            if !passage.isRung || own.beat > -counted { player.click(at: own.at + Double(own.beat) * second, strong: -own.beat % max(1, passage.beats.count) == 0) }
            own.beat += 1
        }
        opening = own
        if time >= own.at { wait() }
    }

    /// The last exercise is over. Another movement waits until the player begins it; `goesOn`: that has just been said, as in free tempo with "Done".
    private func finish(goesOn: Bool = false) {
        record()
        answer()
        reckon()
        if turnToNext() {
            let waits = !goesOn && !isFree
            log.notice("a movement is over, \(self.movement + 1) of \(self.movements.count) \(waits ? "waits" : "begins")")
            (phase, isBetween) = (.ready, waits)
            end()
            return goOn(with: passages.count, waits)
        }
        (course.waiting, course.skipped, course.anyway) = ([], [], false)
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
            let score = isLeft(settled.passages) || passages[settled.passages].isAgain ? (points: 0, count: 0) : passages[settled.passages].score
            count(settled.passages, in: &tallies)
            settled = (settled.passages + 1, settled.points + score.points, settled.count + score.count)
            record()
        }
        let open = (settled.passages...min(playing + 1, passages.count - 1)).filter { !isLeft($0) && !passages[$0].isAgain }.map { passages[$0].scoreShown }
        let count = open.reduce(settled.count) { $0 + $1.count }
        let share = count == 0 ? nil : open.reduce(settled.points) { $0 + $1.points } / Double(count)
        // In free tempo nothing is graded.
        if !isFree, share != accuracy { accuracy = share }
    }

    /// By key, in Technique and for passages by what is played.
    private func count(_ number: Int, in tallies: inout [String: Tally]) {
        // A tune as it is written, before it is moved.
        if course.subject == .transposing && passages[number].shift == 0 || isLeft(number) || passages[number].isAgain { return }
        let passage = passages[number], score = passage.score, step = course.subject == .transposing ? passage.item : nil
        let own: String? = pages[number]?.item ?? beaten[number]?.exercise.item ?? voiced[number].map { Harmony.group($0.item) } ?? led[number].map { Leads.group($0.item) }
        let other: String? = own ?? played[number].map { "\($0.drill.material):\($0.drill.form.short)" } ?? facts[number]?.figure ?? parts[number]?.name
        let item = step ?? other ?? "\(passage.piece.key.rawValue)"
        if score.count > 0 { tallies[item] = tallies[item, default: Tally()] + Tally(points: score.points, count: score.count) }
    }

    /// The statistics as they stand; what is still open replaces what it counted before.
    private func record() {
        // Its answers count, not its notes.
        if asksByEar { return }
        var all = tallies
        for number in min(settled.passages, playing)...min(playing + 1, passages.count - 1) { count(number, in: &all) }
        statistics.set(home, all)
    }

    /// It is worked: another round of it may follow.
    private func stays(_ number: Int) -> Bool { turns[number].map { !runs[$0].climb.isOver } ?? read[number].map { !readings[$0].isOver } ?? false }

    /// Shortly before the end of a round: what comes after it has a beat, too. After a failure come rounds in free tempo, before which nothing ticks, and with such a one a new exercise begins.
    private func goesOnInTime(_ number: Int) -> Bool {
        if settings.countsFree || passages[number].isPractice { return true }
        guard let own = passages[number].certain else { return false }
        if let index = turns[number] {
            var climb = runs[index].climb
            _ = climb.count(.clean, settings.push)
            return own.isClean && (!climb.isOver || settings[practice: course.subject] != .free)
        }
        guard var reading = read[number].map({ readings[$0] }) else { return true }
        reading.count(own.share)
        return reading.isOver
    }

    /// Hands the beats up to a time to the player. Those before an exercise always sound.
    private func sound(until time: Double) {
        while click.passage < passages.count {
            // The first beat after a round in free tempo is known when that is over.
            guard passages[click.passage].isScheduled, !passages[click.passage].isFree else { return }
            let passage = passages[click.passage], piece = passage.piece, beat = passage.beats[click.beat], tick = beat.tick
            guard tick < piece.ticks else {
                if stops(passage) { return }
                guard click.passage + 1 < passages.count else {
                    // What was played decides on the next round. Its first beat begins with the end of this one, before that is judged, as soon as it is certain that the next one has a beat.
                    if isWaiting, ended != click.passage + 1, passage.end < time, Self.now <= passage.end, stays(click.passage), !listens(click.passage), goesOnInTime(click.passage) {
                        player.click(at: passage.end, strong: true)
                        ended = click.passage + 1
                    }
                    return
                }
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
            let ticks = passage.tapping?.isByEar == true ? ticksByEar : settings.metronome && !leadsToSearch(click.passage) && !(tick >= 0 && passage.tapping?.drums.isEmpty == false)
            if before || ticks && !silent && !isLeft, !passage.comesLate || at > time - (passage.isRung ? 0.5 : 0.65) {
                player.click(at: at, strong: beat.isStrong)
                for own in passage.ticks(after: click.beat, settings) where own < stop { player.click(at: passage.start + passage.sounds(own) * passage.tick, strong: false, between: true) }
            }
            click.beat += 1
        }
    }
}
