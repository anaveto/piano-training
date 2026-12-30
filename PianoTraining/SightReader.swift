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
        let id: String, bars: Range<Int>
        var tempo: Int
        var sharps: Int?, hand: Int?
        /// No beat, the music waits for the notes; again and again.
        var isFree = false, repeats = false
        /// Again and again, faster when it is clean; `anyway`: also when that had its turn today.
        var pushes = false, anyway = false
        /// With the repeats, endings and jumps of the page.
        var asPrinted = false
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
    /// The extract that Rhythm took last.
    @ObservationIgnored private var lastPiece: String?
    @ObservationIgnored private var beaten: [Int: (exercise: RhythmExercise, variation: String?, isPushed: Bool)] = [:]
    /// Of Progressions: the chosen ones still to come, and what each exercise is.
    @ObservationIgnored private var chords: [(progression: Progression, voicing: Voicing, key: MusicKey)] = []
    /// Whose left hand an exercise has under its chords.
    @ObservationIgnored private var facts: [Int: Guide.Facts] = [:]
    @ObservationIgnored private var voiced: [Int: (exercise: HarmonyExercise, item: String, variation: String?)] = [:]
    /// Of Lead sheets: the same, the tunes that came last, and with chosen ones which comes next.
    @ObservationIgnored private var sheets: [(way: LeadWay, sharps: Int, tune: Int?)] = []
    @ObservationIgnored private var led: [Int: (exercise: LeadExercise, item: String)] = [:]
    @ObservationIgnored private var recent: [Int] = []
    /// Of Transposition: the music of each step, and what the exercises in a row have in common.
    @ObservationIgnored private var shelves: [String: Shelf] = [:]
    @ObservationIgnored private var move: (item: String, step: Transposing.Step, sharps: Int, by: Int, isMinor: Bool)?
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
    /// As they are used here, and as they were given.
    @ObservationIgnored private var settings = Settings()
    @ObservationIgnored private var given = Settings()
    /// What was still to come when each exercise was made: with it that is taken off the page again.
    private struct Decks {
        let drills: [(drill: Drill, key: MusicKey)], skills: [Skill], things: [String], lastPiece: String?, chords: [(progression: Progression, voicing: Voicing, key: MusicKey)], sheets: [(way: LeadWay, sharps: Int, tune: Int?)], recent: [Int]
        let stack: Stack?, shelf: Shelf?, shelves: [String: Shelf], move: (item: String, step: Transposing.Step, sharps: Int, by: Int, isMinor: Bool)?, series: (item: String, left: Int), common: Common?, shown: Set<String>
        let exercises: [Technique.Exercise], runs: Int, opening: (id: String, exercise: RhythmExercise, left: Int)?, seeds: [String: Int], again: [(passage: Passage, bars: Range<Int>)]
    }
    private var decks: Decks {
        get { Decks(drills: drills, skills: skills, things: things, lastPiece: lastPiece, chords: chords, sheets: sheets, recent: recent, stack: stack, shelf: shelf, shelves: shelves, move: move, series: series, common: common, shown: shown, exercises: exercises, runs: runs.count, opening: opening, seeds: seeds, again: again) }
        set {
            (drills, skills, chords, sheets, recent, stack, shelf) = (newValue.drills, newValue.skills, newValue.chords, newValue.sheets, newValue.recent, newValue.stack, newValue.shelf)
            (things, lastPiece, shelves, move) = (newValue.things, newValue.lastPiece, newValue.shelves, newValue.move)
            (series, common, shown, exercises, opening, seeds, again) = (newValue.series, newValue.common, newValue.shown, newValue.exercises, newValue.opening, newValue.seeds, newValue.again)
        }
    }
    @ObservationIgnored private var before: [Int: Decks] = [:]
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

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    static var now: Double { AVAudioTime.seconds(forHostTime: mach_absolute_time()) }

    /// The player says first how an exercise went: each stops at its end, and the next one is counted off once both verdicts were seen.
    private var asksOwn: Bool { settings.asksVerdict(course.subject) }
    private func stops(_ passage: Passage) -> Bool { asksOwn && !passage.isPractice && passage.tapping?.isHeard != true }
    /// The exercise whose verdicts are given.
    private(set) var asked: Passage?

    /// Begins a session with the first exercises ahead. `anyway`: with those that had their turn today.
    func start(_ settings: Settings, waiting: Bool, part: Part? = nil, anyway: Bool = false) {
        guard phase == .stopped else { return }
        course.anyway = anyway
        log.notice("\(self.course.subject.rawValue) starts\(waiting ? ", waits for the pedal" : "")\(part.map { ": \($0.id)" } ?? "")")
        self.part = part
        take(settings)
        width = Double(Engraver.width * Engraver.space)
        guard stock() else { return }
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
        loosen()
        (again, seconds, before) = ([], [], [:])
        (answered, shown, series.left, hidden) = (0, [], 0, 0)
        (drills, played, parts, report, figures) = ([], [:], [:], nil, nil)
        (runs, turns, questions, isWaiting) = ([], [:], [:], false)
        (practices, opening, seeds) = ([:], nil, [:])
        if let part, part.pushes, !part.isFree {
            guard let climb = Speeds.shared.climb(part.speed, [0], start: part.tempo, settings.push) ?? (part.anyway ? Speeds.shared.climb(part.speed, [0], start: part.tempo, anyway: true, settings.push) : nil) else { return log.notice("\(part.speed, privacy: .public) does not begin: it had its turn today") }
            runs = [Run(climb: climb, way: climb, id: part.speed)]
        }
        exercises = pushesTechnique ? settings.technique.exercises.filter { !anyway || $0.climb(settings.technique.tempo, settings.push) == nil }.reversed() : []
        (skills, things, heard, beaten, sounding, struck) = ([], [], nil, [:], [], [:])
        (chords, voiced, facts, shelves, move) = ([], [:], [:], [:], nil)
        while passages.count < ahead, more() {}
        guard !passages.isEmpty else { return log.notice("\(self.course.subject.rawValue, privacy: .public) does not begin: no exercise") }
        tellClimb()
        if waiting { phase = .ready } else { run() }
    }

    /// The settings as they hold here.
    private func take(_ settings: Settings) {
        (given, self.settings) = (settings, settings)
        Expression.usual = settings.levels.map(Double.init)
        // What is set for reading alone does not hold elsewhere; Pieces have options of their own.
        if course.subject != .keys { self.settings.options = course.subject == .passages ? settings.playing.options : Options() }
        if course.subject == .transposing { (self.settings.options.transposes, self.settings.options.dynamics) = (true, .no) }
    }

    /// Whether the music waits for the notes, and what does not go with that.
    private func loosen() {
        isFree = part?.isFree == true || course.subject == .keys && !course.isPlacing && (settings.readsFree || course.readsFree) || course.subject == .technique && !settings.autoTechnique && settings.technique.isFree
        if isFree, part == nil { (settings.options.rhythmOnly, settings.options.accompanied, settings.options.transposes, settings.options.hidesPlayed, settings.options.sings, settings.options.look) = (false, false, false, false, false, 0) }
    }

    /// What there is to read by the settings.
    private func stock() -> Bool {
        guard course.subject == .keys else { return true }
        do {
            shelf = Shelf(settings.reading, .shared, hasBook: Bank.isThere, seen: course.seen)
            if settings.reading.hasBook {
                for grade in settings.autoKeys ? Course.grades : [settings.grade] where banks[grade] == nil {
                    guard let file = Bank.file(grade) else { throw CocoaError(.fileNoSuchFile) }
                    banks[grade] = try Bank(file)
                }
            }
            stack = settings.autoKeys || !settings.reading.hasBook ? nil : Stack(banks[settings.grade]!, keys: settings.sightKeys, perKey: settings.perKey)
            guard !shelf!.isEmpty else { throw CocoaError(.fileNoSuchFile) }
            return true
        } catch {
            log.error("no exercises: \(error, privacy: .public); \(self.settings.autoKeys ? "automatic" : "grade \(self.settings.grade)", privacy: .public), \(self.shelf?.library.extracts.count ?? 0) extracts, the book \(self.settings.reading.hasBook ? "on" : "off", privacy: .public)")
            return false
        }
    }

    /// The settings were changed while an exercise stands open. It goes on, or comes again whole where it is judged, heard or counted off by other rules, or
    /// gives its place to another one where the settings no longer ask for it; what stands after it is made anew.
    func adopt(_ new: Settings) {
        guard phase != .stopped, new != given else { return }
        let paths = new.changes(since: given), old = (settings: settings, isFree: isFree), wasAutomatic = isAutomatic
        course.adopt(new)
        take(new)
        loosen()
        // Transposition sets the distance and the tempo of each exercise itself.
        var was = old.settings
        if course.subject == .transposing { (was.options.shift, was.tempo) = (settings.options.shift, settings.tempo) }
        // Whether the verdict is asked in another training changes nothing here.
        if asksOwn == was.asksVerdict(course.subject) { (was.verdictEverywhere, was.verdictIn) = (settings.verdictEverywhere, settings.verdictIn) }
        // Those that hold here: the options and the rules of judging may be the training's own.
        let changed = judged(settings).changes(since: judged(was)).filter { $0 != "options.shift" || settings.options.transposes }
        let acts = changed.map { (path: $0, act: Effect.of($0, in: course.subject, isAutomatic: isAutomatic && wasAutomatic)) }
        var act = acts.map(\.act).max() ?? .none
        if isFree != old.isFree { act = .made }
        let why = "\(paths)"
        passages.forEach { $0.show(settings) }
        /// Its area was just switched off: it is still played, and nothing after it.
        func isOff(_ number: Int) -> Bool { item(of: number).map { course.isOff($0) && !Area(subject: course.subject, part: course.part(of: $0)).isOff(old.settings) } ?? false }
        if act == .none, isOff(playing) { act = .next }
        // One that is over and waits for the player's verdict is judged as it was played.
        if asked != nil, act != .none { act = .next }
        guard act != .none else { return log.notice("settings \(why, privacy: .public): the exercise goes on") }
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
        let number = playing, isOff = isOff(number)
        // A piece by itself is what was opened: only its signs may be others.
        if act == .choice { act = isOff || part != nil || fits(number, old.settings) ? .next : .made }
        if act == .made, isOff { act = .rules }
        if act == .next, passages[number].isPractice, passages[number].isFree != (settings[practice: course.subject] == .free) { act = .rules }
        // What is to be heard or read first stands there for the one after it.
        var next = act == .made ? number : number + 1
        while next > number, next < passages.count, isFirst(passages[next - 1]) { next += 1 }
        if act == .made || passages.last.map(isFirst) != true || next < passages.count { heard = nil }
        let name = title(number), run = act == .made ? turns[number]?.run : nil
        takeOff(from: next, run: run, isChosenAnew: acts.contains { $0.act >= .choice || ["perKey", "transposing.perKey", "reading.byAmount"].contains($0.path) })
        guard stock(keeping: acts.map(\.path)) else { return close() }
        if act == .rules {
            for index in number..<next where !passages[index].isPractice { renew(index) }
            for index in number..<next where passages[index].isPractice { replace(index, with: passages[index + 1].practice(isFree: settings[practice: course.subject] == .free, keepsSecret: course.isPlacing)) }
            if let own = heard { heard = renewed(own, number) }
        }
        if act >= .rules { (from, phase, hidden, isBetween) = (0, .ready, 0, false) }
        (isWaiting, isLast) = (false, isOff)
        ask()
        while passages.count < playing + ahead, more() {}
        guard passages.count > number else { return close() }
        settle()
        (current, top) = (row(at: from), row(at: from))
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
        if asked != nil { answer() }
        verdict.drop()
        (phase, asked) = (.stopped, nil)
        (course.waiting, course.skipped, course.anyway) = ([], [], false)
        end()
        onEnd?()
    }

    private func title(_ number: Int) -> String {
        let line = passages[number].caption?.components(separatedBy: "\n").first?.components(separatedBy: " · ").first ?? course.subject.title
        return ["Listen: ", "Your turn: "].reduce(line) { $0.hasPrefix($1) ? String($0.dropFirst($1.count)) : $0 }
    }

    /// The exercise is still one of those that the settings ask for.
    private func fits(_ number: Int, _ old: Settings) -> Bool {
        let passage = passages[number], key = passage.piece.key, isKnown = item(of: number).map(course.asks) ?? true
        switch course.subject {
        case .keys:
            // Where no other was found the relative key came.
            let hasKey = settings.sightKeys.contains(key) || !old.sightKeys.contains(key) && settings.sightKeys.contains(key.relative)
            let isThere = passage.style.map { style in FirstSteps.isOne(passage.id) || Shelf(settings.reading, .shared, hasBook: false, seen: []).styles.contains(style) } ?? settings.reading.hasBook
            guard !settings.autoKeys else { return isThere && isKnown && (settings.firstSteps || !FirstSteps.isOne(passage.id)) }
            let level = passage.level.map { $0 > Double(settings.levelLow) / 10 - 0.05 && $0 < Double(max(settings.levelLow, settings.levelHigh)) / 10 + 0.05 } ?? (passage.grade == settings.grade)
            return hasKey && isThere && level
        case .technique: return settings.autoTechnique ? isKnown : settings.technique.list.contains { "\($0.drill.group):\($0.key.rawValue)" == played[number]?.item }
        case .rhythm:
            guard let exercise = beaten[number]?.exercise else { return true }
            guard exercise.on == .tap || settings.rhythm.keys.isEmpty || settings.rhythm.keys.contains(key) else { return false }
            if settings.autoRhythm { return isKnown }
            return settings.rhythm.kind == .against || settings.rhythm.metres.isEmpty == old.rhythm.metres.isEmpty && settings.rhythm.metres.isEmpty || settings.rhythm.metres.contains(exercise.metre)
                ? settings.rhythm.kind == .against || Rhythm.split(exercise.item)?.skill.map { settings.rhythm.skills.contains($0.id) } ?? true : false
        case .harmony: return settings.autoHarmony ? isKnown : settings.harmony.list.contains { "\($0.progression.id):\($0.voicing.rawValue):\($0.key.rawValue)" == voiced[number]?.item }
        case .leads:
            let own = settings.leads, book = LeadBook.shared
            return (settings.autoLeads ? isKnown : own.list.contains { "\($0.way.rawValue):\($0.sharps)" == led[number]?.item }) && book.takes(own).contains { passage.id.hasSuffix(":\(book.id($0))") }
        case .transposing:
            let own = settings.transposing
            guard let item = passage.item, let step = own.step(item) else { return isKnown }
            return (isAutomatic ? isKnown : own.list.contains(item)) && own.moves(step, isLimited: !isAutomatic || own.chosen).contains { $0.sharps == key.sharps && (passage.shift == 0 || $0.by == passage.shift) }
        default: return isKnown
        }
    }

    /// Takes the exercises from this number on off the page, as if they had not been made. `run`: this climb is over with them.
    private func takeOff(from next: Int, run: Int?, isChosenAnew: Bool) {
        if let old = before[next] {
            runs.removeSubrange(min(old.runs, runs.count)...)
            decks = old
        }
        func cut<Value>(_ all: inout [Int: Value]) { all = all.filter { $0.key < next } }
        cut(&beaten); cut(&voiced); cut(&led); cut(&played); cut(&facts); cut(&questions); cut(&practices); cut(&parts); cut(&turns); cut(&before)
        rows.removeAll { row in passages[min(next, passages.count)...].contains { $0 === row.passage } }
        passages.removeSubrange(min(next, passages.count)...)
        // The line above no longer leads into the next exercise.
        if let last = rows.last, last.passage === passages.last { rows[rows.count - 1] = Row(id: last.id, passage: last.passage, line: last.passage.piece.lines.last!, drawing: Drawing(last.passage.piece.lines.last!, of: last.passage.piece, secret: last.passage.secret), edges: last.passage.piece.lines.last!.edges) }
        if let run, runs.indices.contains(run) {
            runs.remove(at: run)
            turns = turns.compactMapValues { $0.run == run ? nil : ($0.run > run ? $0.run - 1 : $0.run, $0.key, $0.tempo) }
        }
        guard isChosenAnew else { return }
        // Those chosen now, from the one after that which stands open.
        let own = passages.indices.last.map { ($0, passages[$0]) }
        func rest<Value>(_ all: [Value], _ isIt: (Value) -> Bool) -> [Value] { Array((all.firstIndex(where: isIt).map { all[($0 + 1)...] } ?? all[...]).reversed()) }
        drills = settings.technique.isFree || !settings.technique.pushes ? rest(settings.technique.list) { next in own.flatMap { played[$0.0]?.item } == "\(next.drill.group):\(next.key.rawValue)" } : []
        chords = rest(settings.harmony.list) { next in own.flatMap { voiced[$0.0]?.item } == "\(next.progression.id):\(next.voicing.rawValue):\(next.key.rawValue)" }
        exercises = pushesTechnique ? settings.technique.exercises.filter { next in !runs.contains { $0.id == next.id } }.reversed() : []
        (skills, things, sheets, series.left) = ([], [], [], 0)
    }

    /// The shelf anew where what stands on it is chosen otherwise.
    private func stock(keeping paths: [String]) -> Bool {
        guard paths.contains(where: { ["autoKeys", "grade", "sightKeys", "perKey", "firstSteps"].contains($0) || $0.hasPrefix("reading.") }) else { return true }
        guard stock() else { return false }
        shelf?.favour(course.gaps)
        return true
    }

    private func renew(_ number: Int) { replace(number, with: renewed(passages[number], number)) }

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
        case .harmony: if let own = voiced[number]?.exercise { tapping = accompanied(tapping!, own, facts[number]?.shown != .notes) }
        case .leads, .transposing:
            guard let own = led[number]?.exercise else { break }
            tapping = accompanied(tapping!, own, facts[number]?.shown != .notes)
            judged.judgeRests = false
        case .technique:
            if let own = played[number]?.drill { judged = fitted(judged, own) }
            strict = judged.strict
        case .passages: strict = part?.isFree == true || !settings.playing.isStrict && (part == nil || passage.told == nil) ? nil : settings.strict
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

    /// Rhythm, Progressions and Lead sheets have limits of their own.
    private func judged(_ settings: Settings) -> Settings {
        let own: Int? = switch course.subject {
        case .rhythm: settings.rhythm.timing
        case .harmony: settings.harmony.timing
        case .leads: settings.leads.timing
        default: nil
        }
        guard let own else { return settings }
        var judged = settings
        (judged.timing, judged.judgeTiming, judged.judgeRests, judged.judgeWrongKeys) = (own, true, false, true)
        return judged
    }

    /// As in Technique each stroke is compared with those around it: long and short in turns is not even, though each one alone may pass.
    private func evenly(_ settings: Settings) -> Strict {
        var strict = settings.strict
        strict.judgesLoudness = false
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
        tapping.isAnywhere = isHidden && !settings.exact
        (tapping.bass, tapping.plays) = settings.playsBass && exercise.voicing.needsBass ? (exercise.bass, "the root") : ([], nil)
        return tapping
    }

    /// The same of a lead sheet.
    private func accompanied(_ tapping: Passage.Tapping, _ exercise: LeadExercise, _ isHidden: Bool) -> Passage.Tapping {
        var tapping = tapping
        let line = settings.leads.tune ? exercise.line : [], bass = settings.playsBass ? exercise.bass : []
        (tapping.isAnywhere, tapping.bass) = (isHidden && !settings.exact, line + bass)
        tapping.plays = line.isEmpty ? bass.isEmpty ? nil : "the bass" : bass.isEmpty ? "the tune" : "the tune and the bass"
        return tapping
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
        (facts.waits, facts.pushes, facts.isPiece) = (isFree || passage.isFree, isAutomatic || !runs.isEmpty, part != nil)
        (facts.hasKeys, facts.loudness, facts.key) = (passage.tapping?.split == nil, passage.shade?.name, passage.target?.name)
        (facts.isSwung, facts.isEither) = (!isFree && passage.piece.swings.contains { $0.unit > 0 }, !isFree && passage.isEither)
        return Guide.of(course.subject, passage.item ?? "", settings, facts)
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
        if passages[next - 1].tapping?.isHeard == true { heard = nil }
        // One that is played once more was answered already.
        var stays = passages[number].isRepeated ? Array(next..<passages.count) : []
        if let own, !passages[number].isRepeated {
            let question = questions[number] ?? .init(item: own)
            stays = (next..<passages.count).filter { number in questions[number].map { !course.takes(question, $0) } ?? false }
            (course.answers, course.waiting) = (question, stays.filter { !passages[$0].isBefore }.compactMap { questions[$0] })
            course.pass(own, level: passages[number].level ?? Course.key(own).flatMap { Course.bookLevels[$0.grade] })
            // Nothing more is asked: what stands there is not either.
            if course.isDecided { stays = [] }
            course.answers = nil
        }
        // What is of the same kind, or no easier, goes too; the others move up.
        if let last = passages.indices.last, !stays.contains(last) { heard = nil }
        keep(stays, from: next)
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

    /// Of the exercises from the number `next` on only these stay on the page; `first` comes before them.
    private func keep(_ stays: [Int], from next: Int, after first: Passage? = nil) {
        let left = stays.map { passages[$0] }, start = first == nil ? next : next + 1, still = before[next]
        func move<Value>(_ all: inout [Int: Value]) {
            let old = all
            all = all.filter { $0.key < next }
            for (index, number) in stays.enumerated() { all[start + index] = old[number] }
        }
        move(&beaten); move(&voiced); move(&led); move(&played); move(&facts); move(&questions); move(&practices); move(&parts); move(&turns); move(&before)
        if first != nil { before[next] = still }
        rows.removeAll { row in passages[next...].contains { $0 === row.passage } }
        log.notice("off the page: \(self.passages[next...].filter { passage in !left.contains { $0 === passage } }.map(\.id), privacy: .public); it stays: \(left.map(\.id), privacy: .public)")
        passages.removeSubrange(next...)
        if let first { write(first) }
        left.forEach(write)
    }

    // MARK: What the player chooses in a break

    /// What is at hand and was begun, and each one that is over. A piece by itself has only the first.
    func canRepeat(_ passage: Passage) -> Bool {
        guard phase == .paused || phase == .stopped, !verdict.isAsking, let number = passages.firstIndex(where: { $0 === passage }) else { return false }
        return number < max(playing, answered) ? part == nil : number == playing && (from > 0 || !passage.heard.isEmpty)
    }

    /// "Once more": what is at hand begins anew. One that is over comes before that, and counts for nothing but the time and the errors.
    func onceMore(_ passage: Passage) {
        guard canRepeat(passage), let number = passages.firstIndex(where: { $0 === passage }) else { return }
        log.notice("once more: \(passage.id, privacy: .public)")
        silence()
        verdict.drop()
        // One that is just over is judged first.
        while answered < playing { answer() }
        let place = number < answered ? max(playing, answered) : number
        if number < answered {
            keep(Array(place..<passages.count), from: place, after: passage.again())
            func same<Value>(_ all: inout [Int: Value]) { all[place] = all[number] }
            same(&beaten); same(&voiced); same(&led); same(&played); same(&facts); same(&parts)
        }
        (playing, from, hidden, isBetween, asked, phase) = (place, 0, 0, false, nil, .ready)
        sounding = sounding.filter { $0 < place }
        // A practice round in free tempo would go on where it stood.
        if passages[place].isFree {
            passages[place].free()
            report(passages[place], from: 0)
        }
        (current, top) = (row(at: 0), row(at: 0))
        tellClimb()
    }

    /// In a check-up "I can't play this" stands for it, and a piece by itself has no next one.
    var canSkip: Bool { (phase == .paused || phase == .ready) && part == nil && !(isAutomatic && course.isPlacing) && !verdict.isOpen }

    /// "Next": what is at hand is left as it stands and counts for nothing. Of an exercise that is pushed another key comes; without one it does not come again in this session.
    func skip() {
        guard canSkip, passages.indices.contains(playing) else { return }
        log.notice("left for the next one: \(self.passages[self.playing].id, privacy: .public)")
        silence()
        while answered < playing { answer() }
        if answered == playing {
            if !passages[playing].isRepeated {
                // What was to be heard or read first goes with what was to be played then.
                while passages[playing].isBefore, playing + 1 < passages.count { playing += 1 }
                if passages[playing].tapping?.isHeard == true { heard = nil }
                let own = turns[playing], climb = own.map { runs[$0.run].climb }, other = climb?.queue.first { $0 != own!.key }
                var stays = Array((playing + 1)..<passages.count)
                if isAutomatic, [.rhythm, .harmony].contains(course.subject), let item = item(of: playing) {
                    course.skipped.insert(item)
                    stays.removeAll { self.item(of: $0) == item }
                }
                if let own, let climb, !climb.isOver {
                    if let other { runs[own.run].climb = climb.standing(other, settings.push).climb } else { course.skipped.insert(runs[own.run].id) }
                    stays = other == nil ? stays.filter { turns[$0]?.run != own.run } : Array(stays.drop { turns[$0]?.run == own.run && turns[$0]?.key == own.key })
                }
                if stays.count < passages.count - playing - 1 {
                    if let last = passages.indices.last, !stays.contains(last) { heard = nil }
                    keep(stays, from: playing + 1)
                }
            }
            answered = playing + 1
        }
        (isWaiting, isLast, isBetween) = (false, false, false)
        settle()
        next(runs: false)
        if phase == .stopped { report = "There is no other exercise now" }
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
        (course.waiting, course.skipped, course.anyway) = ([], [], false)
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
        if let due = hold.due { hold.passage.release(due, at: time, pedal: isPedalDown) }
    }

    /// The last note of a practice round in free tempo tells when what comes after it begins.
    private func close(_ passage: Passage, _ time: Double) {
        guard passage.waiting == nil, passage.end == .infinity else { return }
        passage.close(at: time)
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
        if heard != nil { return append() }
        guard !isLast, !isWaiting else { return false }
        // The first that is not put away when all on the page is clean; else another one begins.
        going = runs.indices.first { !runs[$0].way.isOver && !course.skipped.contains(runs[$0].id) } ?? (part?.repeats == true ? runs.indices.last : nil)
        let own = going.map { runs[$0] }
        (pace, pushed, climbing, beating, altered) = (own.map { ($0.way, $0.id) }, own?.pushed, own?.climbing, own?.beating ?? "", own?.altered)
        ask()
        let isPlacing = isAutomatic && course.isPlacing, open = runs.filter { !$0.climb.isOver && !course.skipped.contains($0.id) }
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
        let began = Self.now, still = decks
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
        before[passages.count] = still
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
        if phase == .playing, passages.count > 1 { schedule(passage, at: beginning(of: passage, after: passages[passages.count - 2])) }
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
        let push = settings.push, last = playing, open = passages.filter { !$0.hasTempo }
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
            if start != passages[number].start || passages[number].tick != passages[number].pace || passages[number].hasTempo && open.contains(where: { $0 === passages[number] }) { schedule(passages[number], at: start) }
        }
    }

    /// A new key was played: where another row stands than the one that comes now, that one takes its place while the beats before it are counted, with time to read it.
    private func relay() {
        let next = answered
        guard phase == .playing, next > 0, next >= playing, next < passages.count, let own = turns[next], case let climb = runs[own.run].climb, climb.opens == true, !climb.isOver, climb.key != own.key, Self.now < passages[next].start else { return }
        let old = (passages, rows, runs, turns, played, facts, parts, practices, before)
        func cut<Value>(_ all: inout [Int: Value]) { all = all.filter { $0.key < next } }
        cut(&turns); cut(&played); cut(&facts); cut(&parts); cut(&practices); cut(&before)
        rows.removeAll { row in passages[next...].contains { $0 === row.passage } }
        passages.removeSubrange(next...)
        runs.removeSubrange((own.run + 1)...)
        (isWaiting, isLast) = (false, false)
        // As it will go from here on.
        settle()
        guard more() else {
            (passages, rows, runs, turns, played, facts, parts, practices, before) = old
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
    private var isAutomatic: Bool { course.subject == .rhythm ? settings.autoRhythm : course.subject == .harmony ? settings.autoHarmony : course.subject == .leads ? settings.autoLeads : course.subject == .transposing ? settings.autoTransposing : course.subject == .technique ? settings.autoTechnique : course.subject == .passages ? part == nil : settings.autoKeys }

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
                        guard let climb = next.climb(settings.technique.tempo, anyway: course.anyway, settings.push) else {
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
                    "\(title)\n" + (details + [free ? "in free tempo" : Passage.blank("\(tempo) quarter notes a minute", unless: isKnown), remark ?? more ?? ""].filter { !$0.isEmpty }).joined(separator: " · ")
                }
                played[passages.count] = (drill, item, variation)
                let settings = fitted(settings, drill)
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
                let judged = judged(settings), strict = own.judgesEvenness && exercise.piece == nil ? evenly(settings) : nil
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
            let progression: Progression, voicing: Voicing, key: MusicKey, item: String, tempo: Int, variation: String?, shown: Harmony.Shown, pattern: Harmony.Pattern, listens: Bool, under: Accompaniment?
            if settings.autoHarmony {
                item = course.next()
                guard let next = Harmony.split(item), let home = Harmony.key(item) else { return nil }
                (progression, voicing, key) = (next.progression, next.voicing, home)
                variation = course.isFirm(item) && Int.random(in: 0..<100) < own.varied ? (["numerals", "numerals", "quarters", "charleston", "broken"] + (voicing == .close ? own.fitting.map { _ in "own" } : [])).randomElement() : nil
                under = variation == "own" ? own.fitting.randomElement() : nil
                tempo = Int(course.tempo(harmony: Harmony.group(item), variation).rounded())
                // The notes stand there until it was right once.
                (shown, pattern) = (variation == "numerals" ? .numerals : settings.showsNew && course[item].steps == 0 && !course.isPlacing ? .notes : .symbols, Harmony.Pattern.allCases.first { "\($0)" == variation } ?? .held)
                listens = settings.listens
            } else {
                if chords.isEmpty { chords = own.list.reversed() }
                guard let next = chords.popLast() else { return nil }
                (progression, voicing, key) = next
                (item, tempo, variation, shown, pattern, listens) = ("\(progression.id):\(voicing.rawValue):\(key.rawValue)", own.tempo, nil, own.shown, own.pattern, settings.listens)
                under = voicing == .close ? own.fitting.first { $0.id == own.chosenOwn } : nil
            }
            do {
                guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
                guard let exercise = HarmonyExercise(progression, voicing, in: key, tempo: tempo, rounds: own.rounds, pattern: pattern, own: under, start: Int.random(in: 0..<4)) else { throw Music.Unfit("no voicing in \(key.name)") }
                let piece = try exercise.sheet.engraved(engraver, flows: true).piece, first = exercise.symbols.dropFirst().first?.tick ?? 0
                var tapping = Passage.Tapping(share: 100)
                (tapping.secret, tapping.shown) = (shown == .notes ? [] : Set(piece.notes.indices), first)
                tapping = accompanied(tapping, exercise, shown != .notes)
                tapping.symbols = exercise.symbols.map {
                    let numeral = own.numbers && !$0.numeral.isEmpty ? Numeral($0.numeral).number(isMinor: key.isMinor) : $0.numeral
                    return shown == .numerals ? ($0.tick, numeral, $0.form) : ($0.tick, $0.name, [numeral, $0.form].filter { !$0.isEmpty }.joined(separator: " · "))
                }
                tapping.tensions = exercise.tensions
                let judged = judged(settings)
                func passage(_ tapping: Passage.Tapping, _ word: String?) -> Passage {
                    let words = [word, progression.label].compactMap { $0 }.joined(separator: ": ")
                    let details = [key.name, voicing.name.lowercased(), under.map { "left hand as in \($0.name)" } ?? (pattern == .held ? nil : pattern.rawValue.lowercased()), "\(tempo) quarter notes a minute",
                                   settings.autoHarmony ? course.remark(item) : nil]
                    return Passage(piece, judged, tempo: tempo, caption: words + "\n" + details.compactMap { $0 }.joined(separator: " · "), item: item,
                                   extract: ("\(progression.id):\(voicing.rawValue):\(shown):\(under == nil ? "\(pattern)" : "own")", course.subject.title, voicing.level), tapping: tapping)
                }
                voiced[passages.count] = (exercise, item, variation)
                facts[passages.count] = .init(under: under?.name, shown: shown, pattern: pattern)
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

    // MARK: Lead sheets

    /// The next tune. A way of playing that is new is heard first. Of Transposition the key is given, and its symbols are for the other one.
    private func lead(_ move: (item: String, sharps: Int, step: Transposing.Step)? = nil) -> Passage? {
        if let next = heard {
            led[passages.count] = led[passages.count - 1]
            facts[passages.count] = facts[passages.count - 1]
            heard = nil
            return next
        }
        let own = settings.leads, book = LeadBook.shared, all = move.map { book.takes($0.step) } ?? book.takes(own)
        guard !all.isEmpty else { return nil }
        for _ in 0..<8 {
            let way: LeadWay, sharps: Int, item: String, tempo: Int, index: Int, listens: Bool, showsNotes: Bool
            /// By chance, but none of the last ones, and in Transposition none that was read before while there are others; with a level, of those near to it.
            /// In automatic practice first those whose chords can all be read: one that cannot counts like a whole level.
            func any(_ level: Double?, sharps: Int = 0) -> Int {
                let late = all.filter { !recent.contains($0) }, new = move == nil ? late : late.filter { !course.isSeen(book.id($0)) }, open = [new, late, all].first { !$0.isEmpty }!
                guard let level else { return open.randomElement()! }
                let far = Dictionary(uniqueKeysWithValues: open.map { index in (index, abs(book.level(index) - level) + (course.reads.map { Double(book.unread(index, sharps: sharps, $0)) } ?? 0)) })
                let sorted = open.sorted { far[$0]! < far[$1]! }
                return sorted.prefix(max(12, sorted.prefix { far[$0]! < 0.6 }.count)).randomElement()!
            }
            if let move {
                (item, sharps, way, index) = (move.item, move.sharps, move.step.way ?? settings.transposing.chords, any(isAutomatic ? course.tuneLevel : nil))
                (tempo, listens, showsNotes) = (settings.tempo, false, move.step.way != nil)
            } else if settings.autoLeads {
                item = course.next()
                guard let next = Leads.split(item) else { return nil }
                (way, sharps, index) = (next.way, next.sharps, any(course.tuneLevel, sharps: next.sharps))
                tempo = Int(course.tempo(harmony: way.rawValue).rounded())
                listens = settings.listens
                showsNotes = settings.showsNew && course[item].steps == 0 && !course.isPlacing
            } else {
                // Chosen tunes come from their beginning to their end, all others by chance.
                if sheets.isEmpty { sheets = own.list.flatMap { next in own.tunes.isEmpty ? [(next.way, next.sharps, nil)] : all.map { (next.way, next.sharps, $0) } }.reversed() }
                guard let next = sheets.popLast() else { return nil }
                (way, sharps, index) = (next.way, next.sharps, next.tune ?? any(nil))
                (item, tempo, listens, showsNotes) = ("\(way.rawValue):\(sharps)", own.tempo, settings.listens, own.showsNotes)
            }
            recent = (recent + [index]).suffix(60)
            log.notice("tune \(book.id(index), privacy: .public) for \(item, privacy: .public): level \(book.level(index))\(self.settings.autoLeads ? ", \(self.course.tuneLevel) asked" : ", one of those chosen", privacy: .public), \(all.count) tunes")
            let (number, extract) = book.all[index], tune = book.tunes[number]
            do {
                guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
                let bar = Sheet.Time(beats: tune.extracts[extract].time[0], unit: tune.extracts[extract].time[1]).ticks, fits = settings.harmony.own.filter { $0.ticks == bar }
                let under = way != .left || move != nil ? nil : settings.autoLeads ? course.isFirm(item) && Int.random(in: 0..<100) < settings.harmony.varied ? fits.randomElement() : nil : fits.first { $0.id == own.accompaniment }
                guard let exercise = LeadExercise(tune, extract, way, sharps: sharps, tempo: tempo, swings: own.swings[tune.id], own: under, start: Int.random(in: 0..<4)) else { throw Music.Unfit("no voicing in \(sharps) signs") }
                let piece = try exercise.sheet.engraved(engraver, flows: true).piece, first = exercise.symbols.dropFirst().first?.tick ?? 0
                var tapping = Passage.Tapping(share: 100)
                (tapping.symbols, tapping.tensions) = (exercise.symbols.map { ($0.tick, $0.name, $0.form) }, exercise.tensions)
                tapping = accompanied(tapping, exercise, !showsNotes)
                let chords = piece.notes.indices.filter { exercise.isChord(staff: piece.notes[$0].staff, start: piece.notes[$0].start, key: piece.notes[$0].key) }
                if !showsNotes { (tapping.secret, tapping.shown) = (Set(chords), first) }
                // Transposition has its own limits on its page.
                var judged = judged(settings)
                judged.judgeRests = false
                func passage(_ tapping: Passage.Tapping, _ word: String?) -> Passage {
                    let words = [word, tune.title + (tune.by.isEmpty ? "" : ", \(tune.by)")].compactMap { $0 }.joined(separator: ": ")
                    let details = [exercise.key.name, way.name.prefix(1).lowercased() + way.name.dropFirst(), under.map { "left hand as in \($0.name)" }, piece.tempo(tempo), Scale.lead.words(book.level(index)),
                                   isAutomatic ? course.remark(item) : nil]
                    let next = Passage(piece, judged, tempo: tempo, caption: words + "\n" + details.compactMap { $0 }.joined(separator: " · "), item: item,
                                       extract: (named("\(way.rawValue):\(showsNotes ? "notes" : "symbols"):\(book.id(index))"), course.subject.title, book.level(index)), tapping: tapping)
                    next.source = {
                        var sheet = exercise.sheet
                        (sheet.title, sheet.composer) = (tune.title, tune.by)
                        return Passage.Score(sheet: sheet, chords: tune.extracts[extract].bars.map { $0.c.map(\.type) })
                    }
                    return next
                }
                led[passages.count] = (exercise, item)
                facts[passages.count] = .init(under: under?.name, shown: showsNotes ? .notes : .symbols)
                guard listens else { return passage(tapping, nil) }
                heard = passage(tapping, "Your turn")
                (tapping.isHeard, tapping.secret) = (true, [])
                return passage(tapping, "Listen")
            } catch {
                log.error("lead sheet \(book.id(index), privacy: .public) \(item, privacy: .public): \(error, privacy: .public)")
            }
        }
        return nil
    }

    // MARK: Transposition

    /// The next exercise: the course names the step; by hand all of the chosen music has its turn. Some in a row keep the key and the distance.
    private func transposed() -> Passage? {
        if let next = heard {
            heard = nil
            return inRow(next)
        }
        let own = settings.transposing
        for _ in 0..<8 {
            if series.left == 0 || isAutomatic && course.isPlacing {
                let list = own.list
                guard let item = isAutomatic ? course.next() : list.filter({ $0 != series.item }).randomElement() ?? list.first, let step = own.step(item) else { return nil }
                // Of a new step the keys come in one after the other, those first that are used most.
                let share = isAutomatic && !course.isPlacing && course[item].stage == .learning ? Double(course[item].steps + 1) / Double(max(1, settings.transposingRule.known)) : 1
                guard let next = own.move(step, isLimited: !isAutomatic || own.chosen, share: share) else { return nil }
                (move, series) = ((item, step, next.sharps, next.by, !step.isMade && Int.random(in: 0..<3) == 0), (item, perKey))
            }
            guard let (item, step, sharps, by, isMinor) = move else { return nil }
            (settings.options.shift, settings.tempo) = (by, isAutomatic ? Int(course.tempo(harmony: item).rounded()) : own.tempo)
            if step.isKnown, !course.isPlacing, let next = known(step, item, sharps, by) { return next }
            if let next = [.leads, .chords].contains(step.kind) ? lead((item, sharps, step)) : music(of: step, item, MusicKey(rawValue: sharps + (isMinor ? 22 : 7))) { return inRow(next) }
            series.left = 0
        }
        return nil
    }

    /// A tune that was played right before. One that never was comes as it is written, and after it the same in the other key. Without tunes in the app it makes them.
    private func known(_ step: Transposing.Step, _ item: String, _ sharps: Int, _ by: Int) -> Passage? {
        let book = LeadBook.shared, all = book.takes(step).filter { !recent.contains($0) }, old = LeadBook.known, index = all.filter { old.contains(book.id($0)) }.randomElement()
        guard let any = index ?? all.randomElement() else {
            let own = FirstSteps(level: .random(in: 0..<0.4), key: MusicKey(rawValue: sharps + 7), seed: Int.random(in: 0..<1_000_000))
            return twice(own.sheet, own.id, FirstSteps.style, isKnown: false, level: own.level, item, by)
        }
        recent = (recent + [any]).suffix(60)
        let (number, extract) = book.all[any], tune = book.tunes[number]
        guard var sheet = try? tune.line(extract, tempo: settings.tempo).transposed(to: sharps) else { return nil }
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
        if shelves[item] == nil { shelves[item] = Shelf(step, .shared, seen: course.seen) }
        guard !shelves[item]!.isEmpty else { return nil }
        let level = isAutomatic ? min(max(course.tuneLevel, step.levels.lowerBound), step.levels.upperBound) : .random(in: step.levels)
        return find(&shelves[item]!, [key], slack: 0.5, { _ in level - 0.5...level + 0.5 }, hand: hand, item: item, book: { _ in nil }) ?? (step.kind == .five ? made() : nil)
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
        if isReal, var next = Rhythm.exercise(item, level: course.pieceLevel(for: item), in: own.keys, not: lastPiece, tempo: course.tempo(rhythm: item)) {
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
            next = Rhythm.exercise(skill, with: mixed, in: skill.metres, bars: own.bars, hands, on: on, key: key, tempo: tempo)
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
        var next = Rhythm.exercise(skill, with: chosen, in: own.metres.isEmpty ? skill.metres : Array(own.metres), bars: own.bars, hands, on: own.on, key: key, tempo: tempo)
        if own.accompanied, let alone = own.hands.alone { (next.hand, next.isAccompanied) = (alone, true) }
        return (next, nil, settings.listens)
    }

    /// A real piece with one of the chosen rhythms, or with the ratio: for both hands, or for one while the app plays the other. In one of the chosen keys, also where it was written in none of them.
    private func pickPiece() -> (RhythmExercise, String?, Bool)? {
        let own = settings.rhythm
        if things.isEmpty { things = own.inPieces.there.shuffled() }
        guard let thing = things.popLast(), var next = Rhythm.exercise("\(thing):\(Rhythm.piece)", level: own.level == 0 ? course.pieceLevel : Double(own.level), in: own.keys, hand: own.chosenHands.alone, metres: own.kind == .against ? [] : own.metres, not: lastPiece, tempo: Double(own.tempo), isExact: true) else { return nil }
        lastPiece = next.piece?.id
        if let key = next.piece?.key, !own.keys.contains(key), let near = own.keys.filter({ $0.isMinor == key.isMinor }).min(by: { abs($0.sharps - key.sharps) < abs($1.sharps - key.sharps) }) { next.piece!.key = near }
        return (next, nil, settings.listens)
    }

    /// Plays what the app has to play in an exercise from a tick on: all of it, or the other hand's part.
    private func perform(_ number: Int, from tick: Int) {
        let passage = passages[number], notes = passage.piece.notes
        let isOther = passage.tapping != nil || passage.settings.options.accompanied
        let own = notes.indices.filter { isOther && notes[$0].key > 0 && notes[$0].end > notes[$0].start && notes[$0].start >= tick && (passage.tapping?.isHeard == true ? passage.isPlayed($0) : !passage.isPlayed($0)) }
        let bass = (passage.tapping?.bass ?? passage.sung).filter { $0.start >= tick }
        // What sounds of the exercise before it may last until its end.
        let follows = sounding.contains(number - 1)
        sounding.insert(number)
        log.notice("the app plays \(own.count + bass.count) notes of \(passage.id, privacy: .public) at \(passage.start)")
        do {
            let from = passage.sounds(tick), isSung = passage.tapping == nil
            func sounding(_ key: Int, _ start: Int, _ end: Int, isSung: Bool = false) -> Sheet.Sounding {
                Sheet.Sounding(key: key, on: (passage.sounds(start) - from) * passage.tick, off: (passage.sounds(end) - from) * passage.tick, isSung: isSung)
            }
            try player.perform(own.map { sounding(notes[$0].key + passage.shift, notes[$0].start, notes[$0].end) } + bass.map { sounding($0.key, $0.start, $0.end, isSung: isSung) },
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
                parts[passages.count] = (item, own.id, piece.name(own), piece.id, first, sheet.begins, altered == nil && hand == nil && some == nil && (key == nil || key?.sharps == piece.sheet.sharps(at: own.bars.lowerBound)))
                pace?.climb.per = metre.metre.quarters
                func heading(_ tempo: Int, _ more: String?, _ isKnown: Bool) -> String {
                    let share = Double(tempo) / Double(max(1, piece.sheet.tempo))
                    let words = [key?.name ?? "within the piece", some.map { "only \(piece.sheet.name($0)), where it goes wrong" }, hidden > 0 ? hidden < 1 ? "by heart, \(Int((100 * hidden).rounded()))% of the notes hidden" : "by heart" : nil, hand.map { $0 == 0 ? "right hand alone" : "left hand alone" }, altered.map { $0.rawValue.lowercased() },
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
        guard passages.count <= playing || part.repeats || pace?.climb.isOver == false, let piece = Pieces.shared[part.id] else { return nil }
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
        common = Common(metre: "\(next.piece.beats)/\(next.piece.unit)", pace: next.pace, isBook: next.grade != nil, swing: next.piece.lastSwing / 8)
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
        for keys in [keys, keys.map(\.relative)] {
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
                let (piece, shade) = shaded(isAlone ? try shelf.library.sheet(index, in: key, alone: hand).engraved(shelf.library.engraver!, exercise: index).piece : try shelf.library.piece(index, in: key), hand), own = shelf.library.level(index, sharps: key.sharps)
                // Some extracts leave one hand hardly anything, or lead it over to the other staff.
                if isAlone, piece.notes.count(where: { $0.staff == hand && $0.key > 0 }) < 5 || piece.notes.contains(where: { $0.staff != hand && $0.key > 0 }) { continue }
                // Transposed, it is as hard to read as in the key that is played.
                let played = step == nil ? key : key.moved(by: move!.by), words = Scale.reading.words(shelf.level(index, sharps: played.sharps, isKnown: true))
                let parts = [key.name, step == nil ? words : words + " in \(played.name)", step?.kind == .parts ? Transposing.Step.instrument(move!.by).map { "as a part for \($0)" } : nil, isFree ? "in free tempo" : piece.tempo(settings.tempo),
                             hand.map { $0 == 0 ? "right hand alone" : "left hand alone" }, step == nil || !isAutomatic ? settings.autoKeys && course.subject == .keys && course.isPlacing ? "check-up" : nil : item.flatMap(course.remark)]
                let next = Passage(piece, settings, tempo: settings.tempo, hand: hand, caption: shelf.library.title(index) + "\n" + parts.compactMap { $0 }.joined(separator: " · "), item: item,
                               extract: (named(shelf.library.id(index)), style, own), shade: shade)
                next.difficulties = shelf.library.extracts[index].marks
                log.notice("extract \(shelf.library.id(index), privacy: .public) in \(key.name, privacy: .public): \(style, privacy: .public), level \(shelf.level(index, sharps: key.sharps)), \(level.lowerBound) to \(level.upperBound) asked, search \("\(search)", privacy: .public)")
                let library = shelf.library
                next.source = {
                    do {
                        var sheet = try library.sheet(index, in: key, alone: isAlone ? hand : nil)
                        let work = library.work(index), first = library.extracts[index].bar
                        (sheet.title, sheet.composer) = ("\(work.composer): \(work.title)" + (first > 1 ? " (from bar \(first))" : ""), "")
                        return Passage.Score(sheet: sheet)
                    } catch {
                        log.error("bars of \(library.id(index), privacy: .public) not read: \(error, privacy: .public)")
                        return nil
                    }
                }
                return next
            } catch {
                let id = shelf.library.id(index)
                log.error("extract \(id, privacy: .public) in \(key.name, privacy: .public): \(error, privacy: .public)")
            }
        }
        return nil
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
    private func passage(_ sheet: Sheet, _ id: String, _ style: String, _ words: String, level: Double, says: String? = nil, item: String?) -> Passage? {
        guard let engraver = Library.shared.engraver else { return nil }
        let key = MusicKey(rawValue: sheet.sharps(at: 0) + (sheet.isMinor ? 22 : 7))
        do {
            let parts = [key.name, says, sheet.metres[0].tempo(settings.tempo), isAutomatic && course.isPlacing ? "check-up" : nil]
            let next = Passage(try sheet.engraved(engraver).piece, settings, tempo: settings.tempo, caption: "\(style): \(words)\n" + parts.compactMap { $0 }.joined(separator: " · "), item: item, extract: (id, style, level))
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
            if passage.isBrokenOff { turn = "stopped: \(passage.tempo) again" } else {
                // The first time of all is no record.
                let exercise = runs[stood.run].pushed, wasPlayed = Speeds.shared.best["\(id):\(stood.key)"] != nil
                turn = runs[stood.run].climb.count(passage.isClean ? .clean : .mistake, of: stood.key, at: stood.tempo, settings.push) { exercise?.name($0) ?? "" }
                let climb = runs[stood.run].climb
                if climb.isExtra == true { if climb.isOver { course.skipped.insert(id) } } else if !isDone, Speeds.shared.keep(climb, of: id, clean: passage.isClean ? (stood.key, stood.tempo) : nil), wasPlayed { turn! += ", faster than ever" }
                if !isDone, climb.isExtra != true, let climbing, climb.isOver { course.climbed(climbing, climb) }
            }
            if !passage.isClean, !passage.isBrokenOff, runs[stood.run].climb.isExtra != true, let climbing, climbing.variation == nil {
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
        if passage.isRepeated {
            report = own.map { reported(passage, $0.drill, share(score)) } ?? [share(score).formatted(.percent.precision(.fractionLength(0))) + " right", passage.loss, expression.text].compactMap { $0 }.joined(separator: " · ")
            return log.notice("report \(self.report!, privacy: .public), once more")
        }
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
            report = [share(score).formatted(.percent.precision(.fractionLength(0))) + " right", passage.target.map { "in " + $0.name }, passage.loss].compactMap { $0 }.joined(separator: " · ")
            log.notice("report \(self.report!, privacy: .public)")
            let id = String(passage.id.split(separator: ":", maxSplits: 2).last ?? "")
            // As it is written it says nothing of the step, but from now on it is a tune that is known.
            if passage.shift == 0 {
                if share(score) >= Double(settings.practiceLow) / 100, !FirstSteps.isOne(id) { LeadBook.learn(id) }
                return
            }
            if isAutomatic { course.played(harmony: item, share: share(score)) }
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
            if settings.autoHarmony, course.played(harmony: chords.item, chords.variation, share: share(score)) { report! += " · once more at \(passage.tempo)" }
            return
        }
        if let sheet {
            report = reported(passage, "\(sheet.exercise.tune.title) in \(sheet.exercise.key.name)", share(score))
            log.notice("report \(self.report!, privacy: .public)")
            if settings.autoLeads { course.played(harmony: sheet.item, share: share(score)) }
            // The tune is known now, where it is the player's and not the app's.
            if sheet.exercise.way.group != .accompany, share(score) >= Double(settings.practiceLow) / 100, let id = passage.id.split(separator: ":").last { LeadBook.learn(String(id)) }
            return
        }
        if let own {
            report = reported(passage, own.drill, share(score)) + (expression.text.map { " · \($0)" } ?? "")
            log.notice("report \(self.report!, privacy: .public)")
            if isAutomatic, course.isPlacing { course.placed(drill: Drill.split(own.item)!.group, share(score)) } else if settings.autoTechnique { course.played(loudness: own.item) }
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
        guard !stops(last), piece.key.sharps == before.key.sharps, piece.beats == before.beats, piece.unit == before.unit, piece.metre == before.metre, (before.ticks - before.upbeat + piece.upbeat) % piece.bar == 0 else { return false }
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
    private func looks(_ passage: Passage) -> Int { Int((Double(settings.options.look) / passage.pace / Double(passage.beat)).rounded(.up)) }

    /// One in free tempo has no time of its own, and nothing after it before it is over.
    private func schedule(_ passage: Passage, at start: Double) {
        guard !passage.isFree, start < .infinity else { return }
        passage.schedule(start: start, tick: passage.pace)
        // One before it may still take another tempo.
        if let number = passages.firstIndex(where: { $0 === passage }), !passages[playing...number].allSatisfy(\.hasTempo) { return }
        report(passage, from: 0)
    }

    private func report(_ passage: Passage, from next: Int) {
        let piece = passage.piece, notes = piece.notes.indices.filter { piece.notes[$0].start >= next && passage.isPlayed($0) && piece.notes[$0].touch != .grace }.map { piece.notes[$0] }
        if passage.tapping?.isHeard == true { return log.notice("to hear: \(passage.id, privacy: .public) at \(passage.start)") }
        log.notice("\(passage.isPractice ? "practice round" : "exercise", privacy: .public) \(passage.id, privacy: .public) in \(piece.key.name, privacy: .public) at \(passage.start) from \(next)\(passage.caption.map { ": \($0)" } ?? "", privacy: .public)")
        if isFree || passage.isFree {
            let moments = Dictionary(grouping: notes.filter { $0.key > 0 && $0.end > $0.start }, by: \.start).sorted { $0.key < $1.key }
            for first in stride(from: 0, to: moments.count, by: 100) { log.debug("free \(moments[first..<min(first + 100, moments.count)].map { $0.value.map { "\($0.key + passage.shift)" }.joined(separator: "+") }.joined(separator: " "), privacy: .public)") }
            return
        }
        let asked = settings.options.dynamics == .no || !piece.hasLevels ? nil : Expression.asked(piece.signs, ticks: piece.ticks)
        // For the test keyboard; a log line holds about 1,000 characters.
        for first in stride(from: 0, to: notes.count, by: 50) {
            let part = notes[first..<min(first + 50, notes.count)].map { note -> String in
                let on = passage.sounds(note.start), off = passage.sounds(note.end)
                return "\(note.key == 0 ? 0 : note.key + passage.shift):\(Int(on.rounded())):\(Int((note.touch == .staccato ? (on + off) / 2 : off).rounded())):\(note.staff)" + (asked?(note.staff, note.start).map { ":\(Int($0.rounded()))" } ?? "")
            }.joined(separator: " ")
            log.debug("notes start=\(passage.start) tick=\(passage.tick) \(part, privacy: .public)")
        }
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
        let start = Self.now + settings.countWait + (phase == .paused ? 0 : Double(settings.options.look)) - first.sounds(from - first.beats.span(settings.countdown, before: number)) * tick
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
        player.startClicks(settings, sings: settings.options.sings)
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
        func judge() {
            own.isWithheld = false
            answer()
            reckon()
        }
        guard own.isPlayed, !own.isBrokenOff else {
            judge()
            return next(runs: goesOn)
        }
        verdict.ask(course.subject, settings, .init(places: own.places) {
            judge()
            return own.judged
        } goOn: { [weak self] in self?.next() })
    }

    /// After a stop the next one is counted off as the first one was.
    private func next(runs: Bool = true) {
        asked = nil
        if isFree {
            guard part != nil || !again.isEmpty || isOver?(open) != true, append() || playing + 1 < passages.count else { return finish() }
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
        let own: String? = beaten[number]?.exercise.item ?? voiced[number].map { Harmony.group($0.item) } ?? led[number].map { Leads.group($0.item) } ?? played[number].map { "\($0.drill.material):\($0.drill.form.short)" } ?? parts[number]?.name, item = step ?? own ?? "\(passage.piece.key.rawValue)"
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
            if before || settings.metronome && !silent && !isLeft, !passage.comesLate || at > time - 0.5 {
                player.click(at: at, strong: beat.isStrong)
                for own in passage.ticks(after: click.beat, settings) where own < stop { player.click(at: passage.start + passage.sounds(own) * passage.tick, strong: false, between: true) }
            }
            click.beat += 1
        }
    }
}
