import Foundation

/// "1 beat", "2 beats".
func counted(_ number: Int, _ word: String) -> String { "\(number) \(word)\(number == 1 ? "" : "s")" }

/// A number that is typed for a setting. It means what the page shows: "1 day" may be kept as 2, "held up to 110%" as 10.
struct Typing {
    let range: ClosedRange<Int>, text: (Int) -> String

    static func numbers(_ text: String) -> [Double] { text.matches(of: #/\d+(?:[.,]\d+)?/#).compactMap { Double($0.output.replacing(",", with: ".")) } }

    /// The number that stands there for a value; where words do, the one before the next.
    func shown(_ value: Int) -> Double {
        func own(_ value: Int) -> Double? {
            let all = Self.numbers(text(value))
            return all.contains(Double(value)) ? Double(value) : all.first
        }
        // A sign stands there in words, as "easier".
        return range.lowerBound < 0 ? Double(value) : own(value) ?? (value < range.upperBound ? own(value + 1).map { $0 - 1 } : nil) ?? Double(value)
    }

    /// Names of notes have a number that is not theirs alone.
    var isThere: Bool { range.count > 1 && shown(range.lowerBound) != shown(range.lowerBound + 1) }
    var ends: ClosedRange<Double> {
        // None may be told by the number of something else.
        let ends = [shown(range.lowerBound), shown(range.upperBound), range.contains(0) && !Self.numbers(text(0)).isEmpty ? 0 : shown(range.lowerBound)]
        return ends.min()!...ends.max()!
    }

    /// Nothing for what lies outside.
    func value(_ typed: Double) -> Int? {
        guard ends.contains(typed) else { return nil }
        if let own = Int(exactly: typed), range.contains(own), own == 0 || shown(own) == typed { return own }
        return range.min { abs(shown($0) - typed) < abs(shown($1) - typed) }
    }
}

let keyNames = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
let blackKeys: Set = [1, 3, 6, 8, 10]

/// How a note or a rest was played: green, yellow, red.
enum Mark { case right, off, wrong }

/// A note as written: `step` counts staff positions (C4 is 28, D4 is 29), `alter` is -1 for a flat, 1 for a sharp.
struct Written: Hashable {
    var step: Int
    var alter: Int

    static let naturals = [0, 2, 4, 5, 7, 9, 11]

    init(step: Int, alter: Int) {
        self.step = step
        self.alter = alter
    }

    func up(_ octaves: Int) -> Written { Written(step: step + 7 * octaves, alter: alter) }

    /// A key of the keyboard, black keys as sharps.
    init(key: Int) {
        let letter = Self.naturals.lastIndex { $0 <= key % 12 }!
        self.init(step: (key / 12 - 1) * 7 + letter, alter: key % 12 - Self.naturals[letter])
    }

    /// The key on this letter, with up to two signs; none where that is not enough. `letter`: from C up.
    init?(key: Int, letter: Int) {
        let alter = ((key - Self.naturals[letter]) % 12 + 18) % 12 - 6
        guard abs(alter) < 3 else { return nil }
        self.init(step: ((key - alter) / 12 - 1) * 7 + letter, alter: alter)
    }

    var name: String { Music.letters[letter] + ["𝄫", "♭", "", "♯", "𝄪"][alter + 2] }
    /// From C up, also below the lowest C of a piano.
    var letter: Int { (step % 7 + 7) % 7 }
    var key: Int { ((step - letter) / 7 + 1) * 12 + Self.naturals[letter] + alter }
}

/// How the automatic mode of one training goes on (Course.swift).
struct Rule: Codable, Equatable {
    /// Steps until an item is known: right answers in a row, or exercises.
    var known: Int
    /// Other questions between the first two steps, and by how much that grows from step to step.
    var distance = 2
    var growth = 2.0
    /// By chance up to so many per cent more, or it could be told when an item comes.
    var chance = 50
    /// The last step is on another day.
    var nextDay = true
    /// Steps that a miss takes back; 0 for all. So many misses in a row make a known item one to be learned.
    var loss = 0
    var slips = 1
    /// Longer than so many times the usual, and than so many seconds, is slow: no step.
    var judgeSlow = true
    var slow = 2.0
    var quick = 1.0
    /// The usual time is the median of so many right answers, the last ones; before there are `timesLeast`, none is slow.
    var times = 50
    var timesLeast = 10
    /// An item is drilled until it has so many steps. New ones come in while fewer than `few` are drilled; `most` at a time.
    var firm: Int
    var few = 2
    var most: Int
    /// How many come in at the very start.
    var start: Int
    /// Per cent of the questions that go to what is known.
    var fresh = 33
    /// Days until a known item comes back, and by how much that grows each time, without end.
    var days: Int
    var dayGrowth = 2.0
    /// The same after a slow answer, or a miss that does not make it one to be learned.
    var soonDays = 1

    /// The days until it comes again when it was right after so many: longer each time, and what came late and was still right waits the longer, by half of the days that it was late, as in Anki.
    /// So what does not fit into the days thins out by itself.
    func gap(after days: Int, late: Int) -> Int { max(days + 1, Int(((Double(days) + Double(max(0, late)) / 2) * dayGrowth).rounded())) }

    /// Other questions, at least, between this step and the next one.
    func questions(after steps: Int) -> Double { min(1e6, Double(distance) * pow(growth, Double(max(0, steps - 1)))) }
}

/// What sight reading takes its exercises from ("What to read").
struct Reading: Codable, Equatable {
    /// Places as "Style/Composer/Collection"; nil for everything, also what a later version brings.
    var chosen: Set<String>?
    /// Only these; all where none is chosen.
    var kinds: Set<String> = [], metres: Set<String> = []
    /// Only extracts with one of these difficulties; all where none is chosen.
    var marks: Set<String> = []
    /// As many of each style as it has, in place of equal shares.
    var byAmount = false

    /// The exercises of the book, which are no extracts.
    static let book = "Exercises/BachScholar/Sight-Reading & Harmony"

    func takes(_ place: String) -> Bool { chosen?.contains(place) ?? true }
    var hasBook: Bool { takes(Self.book) && kinds.isEmpty && metres.isEmpty && marks.isEmpty }
}

/// Whenever an exercise begins it is only read at first: with the metronome, or in free tempo. That round is not graded.
enum PracticeRound: String, Codable, CaseIterable { case off = "Off", beat = "With the metronome", free = "In free tempo" }

/// Which bars have their number above them, on the page of a piece and in print: as usual in print the first one of each line.
enum BarNumbers: String, Codable, CaseIterable { case lines = "Each line", bars = "Every bar", none = "None" }

/// How passages of the user's pieces are practised, and how a piece is played by itself.
struct Playing: Codable, Equatable {
    /// Before a new passage.
    var practice = PracticeRound.free
    /// The app goes no slower by itself, in beats a minute; 0: no limit of its own.
    var slowest = 0
    /// Exercises that Sight reading in free tempo makes a day of bars that went wrong twice.
    var made = 1
    /// Per cent of the firm passages that come in another rhythm.
    var varied = 10
    /// Each hand alone at first; at the end within the piece; from memory once it is known in its key.
    var apart = true
    var within = true
    var heart = true
    func takes(_ item: String) -> Bool { (within || !item.hasSuffix(":in")) && (heart || !item.hasSuffix(":heart")) }
    /// A piece by itself: per cent of its tempo; no beat; again and again.
    var tempo = 100
    var isFree = false
    var repeats = false
    /// The whole piece with the repeats, endings and jumps that the page prints; otherwise each bar once.
    var asPrinted = true
    /// It comes again and again, faster when it is clean; and with a beat each note is judged against its neighbours.
    var pushes = false
    enum Times: String, CaseIterable { case once = "Once", again = "Again and again", faster = "Get faster when perfect" }
    /// Only with the metronome there is a speed to push.
    var times: Times {
        get { pushes && !isFree ? .faster : repeats ? .again : .once }
        set {
            (repeats, pushes) = (newValue == .again, newValue == .faster)
            if newValue == .faster { isFree = false }
        }
    }
    var isStrict = true
    /// A loudness that is asked for in a passage that is played by itself.
    var shade: Shade?
    var numbers = BarNumbers.lines
    var options = Options()
}

/// How music is read or played, apart from its notes: the same choices for sight reading and for Pieces, each by itself.
struct Options: Codable, Equatable {
    /// Each bar disappears as it begins, or so many beats before.
    var hidesPlayed = false
    var hideBeats = 0
    /// Seconds to look at an exercise before it begins.
    var look = 0
    /// Bars with the metronome and then without it; 0: always with it.
    var clickBars = 2
    var silentBars = 0
    /// One hand alone (0 right, 1 left, 2 both), and whether the app plays the other one.
    var hands = 2
    var accompanied = false
    /// Songs: the app plays what the singer has.
    var sings = false
    /// Any key counts, only the time is judged.
    var rhythmOnly = false
    /// It is played so many half steps above what is written; 0: another distance each time.
    var transposes = false
    var shift = 0

    enum Judged: String, Codable, CaseIterable { case no = "Off", shown = "Shown", counted = "Counts" }
    /// The loudness that the signs ask for, the melody louder than the rest, and the right pedal. A loudness that did not come is told, and no mistake unless the user wants it so.
    var dynamics = Judged.shown, melody = Judged.no, pedal = Judged.no
    /// Per cent of the exercises without signs for the loudness that get some: those that went worst.
    var shaded = 50
    /// Steps of loudness (of 127) that the melody is louder at least.
    var melodyLeast = 5

    /// Whether something is said after each exercise.
    var tells: Bool { [dynamics, melody, pedal].contains { $0 != .no } }

    /// By chance one of these.
    static let drawn = [-5, -4, -3, -2, -1, 1, 2, 3, 4, 5]
    /// How far a piece is moved, so that it stays on the keyboard.
    func moved(_ piece: Piece) -> Int {
        guard transposes else { return 0 }
        let by = shift != 0 ? shift : Self.drawn.randomElement()!, keys = piece.notes.map(\.key).filter { $0 > 0 }
        guard let low = keys.min(), let high = keys.max() else { return by }
        return high + by > 108 ? by - 12 : low + by < 21 ? by + 12 : by
    }

    /// By the number of half steps.
    static let distances = ["", "half step", "whole step", "minor third", "major third", "fourth", "tritone", "fifth", "minor sixth", "major sixth", "minor seventh", "major seventh", "octave"]
    static func steps(_ shift: Int) -> String {
        let far = abs(shift), name = distances.indices.contains(far) ? (far == 12 ? "an " : "a ") + distances[far] : "\(far) half steps"
        return name + (shift > 0 ? " up" : " down")
    }
}

/// The pedals by their controller numbers.
let pedalNames = [66: "middle", 67: "left", 64: "right"]

/// What pedals or keys of the piano do besides music: `confirm` also starts, pauses and goes on; the other two are the buttons
/// that stand side by side on a page.
enum Act: CaseIterable {
    case confirm, left, right

    /// The pedals have their controller numbers, the keys of the piano theirs from 1000 on.
    static let pedals = [67, 66, 64]
    static func number(ofKey key: Int) -> Int { 1000 + key }
    /// "the middle pedal", "the key A0".
    static func name(_ number: Int) -> String {
        guard number >= 1000 else { return "the \(pedalNames[number] ?? "middle") pedal" }
        let key = number - 1000
        return "the key \(["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"][key % 12])\(key / 12 - 1)"
    }
    /// "the middle pedal or the key A0".
    static func names(_ numbers: [Int]) -> String { numbers.map(name).joined(separator: " or ") }
    /// "Middle pedal or key A0".
    static func title(_ numbers: [Int]) -> String {
        let all = numbers.map { String(name($0).dropFirst(4)) }.joined(separator: " or ")
        return all.prefix(1).uppercased() + all.dropFirst()
    }
}

/// How near a mark has to be to a mistake.
enum Nearness: String, Codable, CaseIterable { case note = "The note", beat = "The beat", bar = "The bar" }

enum Cursor: String, Codable, CaseIterable { case notes = "Note by note", beats = "Beat by beat", bars = "Bar by bar", smooth = "Evenly" }

struct Settings: Codable, Equatable {
    /// The app chooses what to ask (Course.swift), in place of the range, the keys, the chords and the grade below.
    var autoNotes = true
    var autoByEar = true
    var autoTheory = true
    var autoSolo = true
    var autoChords = true
    var autoKeys = true
    var autoTechnique = true
    var autoRhythm = true
    var autoHarmony = true
    var autoLeads = true
    var autoTransposing = true
    var duration = 0.2
    /// Time between two notes: in a sequence, from an answer to its replay, and from there to the next question.
    var spacing = 0.2
    var low = 60
    var high = 71
    var keys = Set(0..<12)
    var count = 1
    var repeatCorrect = true
    /// After a wrong answer the question is shown and played, and the next one follows; otherwise it is asked again.
    var showAnswer = false
    var roots = Set(0..<12)
    var chords = Set(ChordType.allCases)
    /// Time that a correct chord's sheet music stands before the next one; where the app plays the chord, before and
    /// after that.
    var chordSpacing = 1.0
    var chordRepeat = false
    var chordShowAnswer = false
    /// The chords asked are the most frequent ones, this many, in place of the chosen roots and chords.
    var byFrequency = false
    var frequentCount = 5
    var grade = 2
    var sightKeys = MusicKey.major.union(MusicKey.minor)
    /// Beats a minute; in the automatic mode the most.
    var tempo = 60
    var metronome = true
    /// The same in all that is played by ear: off, the count-off gives the tempo, and the rhythm is found by ear.
    var earMetronome = false
    /// Rhythms are heard, and then played.
    var echoes: Bool { !autoRhythm && rhythm.kind == .echo }
    /// Exercises in one key before the key changes.
    var perKey = 2
    /// Beats between two exercises: where the key signature changes, and where it stays.
    var gap = 8
    var gapSame = 4
    /// New music comes once each and goes on; else a passage that was below the target stays until it is this much right in time, for so many tries at most, the first one among them.
    var once = false
    var replayDone = 95
    var replayMost = 4
    /// Sight reading without a beat.
    var readsFree = false
    /// The countdown begins at the pedal, not when the sheet music opens.
    var waitForPedal = true
    /// What sight reading judges, and what is still green: milliseconds off the beat, percent off the note's length.
    var judgeTiming = true
    var timing = 100
    var judgeLength = true
    var length = 25
    var judgeRests = true
    var judgeWrongKeys = true
    var noteColors = true

    // The rest stands on the page behind the gear (SettingsView.swift).

    var noteRule = Rule(known: 7, firm: 3, most: 4, start: 3, days: 2)
    var chordRule = Rule(known: 7, firm: 3, most: 4, start: 2, days: 2)
    var byEarRule = Rule(known: 5, judgeSlow: false, firm: 3, most: 5, start: 3, days: 2)
    /// Of what Notes and chords by ear asks besides single notes.
    var heardRule = Rule(known: 5, judgeSlow: false, firm: 3, most: 5, start: 3, days: 2)
    var theoryRule = Rule(known: 5, judgeSlow: false, firm: 3, most: 5, start: 3, days: 2)
    var keyRule = Rule(known: 4, distance: 0, nextDay: false, slips: 2, firm: 4, most: 4, start: 2, days: 1)
    var techniqueRule = Rule(known: 4, slips: 2, firm: 2, most: 6, start: 4, days: 2)
    var soloRule = Rule(known: 4, slips: 2, firm: 2, most: 4, start: 2, days: 2)
    var harmonyRule = Rule(known: 4, slips: 2, firm: 2, most: 4, start: 2, days: 2)
    var leadsRule = Rule(known: 4, slips: 2, firm: 2, most: 4, start: 2, days: 2)
    var transposingRule = Rule(known: 4, slips: 2, firm: 2, most: 4, start: 2, days: 2)
    var rhythmRule = Rule(known: 4, slips: 2, firm: 2, most: 4, start: 2, days: 2)
    var passageRule = Rule(known: 4, slips: 2, firm: 2, most: 4, start: 1, days: 2)
    /// The notes that the automatic mode brings in, and the most in a row.
    var autoLow = 48
    var autoHigh = 83
    var autoCount = 8
    /// A new note stands on the staff before it is asked; a note that was played for another one comes back with it.
    var showNew = true
    var askMistaken = true
    var mistakenWithin = 3
    /// The order in which the items come in, where the user changed it.
    var noteOrder: [String] = []
    var byEarOrder: [String] = []
    var theoryOrder: [String] = []
    var chordOrder: [String] = []
    var keyOrder: [String] = []
    var techniqueOrder: [String] = []
    var harmonyOrder: [String] = []
    var soloOrder: [String] = []
    var leadsOrder: [String] = []
    var transposingOrder: [String] = []
    var rhythmOrder: [String] = []
    var passageOrder: [String] = []
    /// Seconds before the first question, and before the count of sight reading.
    var firstWait = 0.5
    var countWait = 0.5
    /// Rows under "Most errors".
    var errors = 5
    var byEar = Quiz()
    var heard = Quiz(.notes)
    /// Notes and chords by ear without the automatic mode: single notes, or the other questions.
    var asksNotes = true
    var theory = Quiz(.theory)
    /// Per cent of the size that the staff has by itself, and of the page's width for sight reading.
    var staffSize = 100
    var lineSize = 100
    /// The automatic mode's chords: so many of the most frequent ones, or of those only the chosen roots and chords.
    var autoFrequent = Settings.allChords
    var autoChosen = false
    /// The frequencies, of progressions too, and whether symbols with a bass note come, too: one of the chord's own, or another one.
    var chordSource = ChordSource.both
    var inversions = true
    var otherBass = true
    /// Per cent of the questions that write the chord in another way than the usual one.
    var otherWritings = 33
    /// What may be missing: the fifth, and in larger chords the ninth; the root. Whether the root has to be the lowest
    /// note where the symbol names no other.
    var omissions = true
    var rootless = false
    var rootLowest = false
    /// The notes of a new chord come up at a wrong answer, and after so many seconds.
    var chordHelp = true
    var chordHelpAfter = 5.0
    /// Seconds that a chord sounds.
    var chordDuration = 0.5

    var technique = Technique()
    /// How even an exercise is played, in Technique and Pieces, and how a session pushes the speed.
    var strict = Strict()
    var push = Push()
    /// How hard the keys are struck from ppp to fff.
    var levels = [22, 32, 44, 56, 68, 82, 96, 110]
    var harmony = Harmony()
    var solo = Solo()
    var leads = Leads()
    var transposing = Transposing()
    var rhythm = Rhythm()
    /// Where chords are played by their symbols: only the right octave counts, something new has its notes written out until it was right once, and the app
    /// plays the bass note that the hands leave out.
    var exact = false
    var showsNew = false
    var playsBass = true
    /// The app plays the exercise first, where it has chords or a rhythm.
    var listens = false
    /// And for passages.
    var playing = Playing()
    /// Plain errors of a page that was read are corrected by the app itself (ScanRepair.swift).
    var correctsScans = true
    var tempoStep = 5
    /// Of Sight reading: the app goes no slower by itself, in beats a minute; 0: no limit of its own.
    var slowest = 0
    /// Steps that an exercise above the target is worth.
    var easySteps = 2
    /// Sight reading: the levels of the extracts follow the reader's own results (Fit.swift).
    var fitsLevels = true
    /// Below level 1, where no extract is, come the pieces of FirstSteps.swift; the check-up begins with them.
    var firstSteps = true
    /// The weaker hand comes alone when it is under the target and the other one above it.
    var weakHand = true
    /// Per cent of an exercise's keys that have to be pressed for it to count.
    var leastPlayed = 25
    var easyFirst = true
    var autoGrades: Set = [2, 4, 6, 8, 10]
    /// Signs in the key by which a harder grade comes later.
    var gradeSigns = 3
    /// Only the chosen keys come in the automatic mode.
    var autoKeysChosen = false
    /// What sight reading takes its exercises from, and the selections that the user saved by name.
    var reading = Reading()
    var readings: [String: Reading] = [:]
    /// Without the automatic mode: the levels that extracts come from, in tenths.
    var levelLow = 10
    var levelHigh = 20
    /// While reading.
    var options = Options()

    /// Per cent right at least and at most, in each training by itself and in Automatic practice: below it gets easier, above harder.
    var practiceLow = 80
    var practiceHigh = 90
    /// Automatic practice: minutes of a block at least and at most, minutes of a session (0: no end), and the trainings that it leaves out.
    var practiceShort = 3
    var practiceBlock = 5
    /// Minutes that a check-up takes at most, alone, too.
    var practiceCheckUp = 5
    var practiceLength = 0
    var practiceWithout: Set<String> = []
    /// Single areas that it leaves out, "rhythm.3:2"; new ones a day in each training; minutes until it suggests a break, 0 for never.
    var practiceWithoutAreas: Set<String> = []
    /// Only in automatic practice.
    var leavesAreas = false
    /// So many keys the keyboard in use has: what needs more waits (Room.swift). It comes with the keyboard (Keyboards.swift).
    var keyCount = 88
    /// Of them only these, where a part is set by hand.
    var keyRange: ClosedRange<Int>?
    /// And the largest number of those that are paired.
    var mostKeys = 88
    var practiceNew = 1
    /// So many areas of one training are weak and at work at a time.
    var practiceOpen = 2
    /// While the days are too short for all areas: one of which nothing is learned comes back every day, one that is no longer weak after so many, a firmer one later.
    var practiceGap = 10
    /// Per cent of the practice of a day that go to what was learned and comes back, at most.
    var practiceBack = 15
    var practiceBreak = 30
    /// Seconds that what comes next is announced; minutes without a gain after which a turn ends.
    var practiceCard = 4
    var practiceStall = 2
    /// The check-up: per cent right that pass an exercise.
    var placeShare = 80
    /// Per cent right from which on an exercise is clean, and how often one is tried on a day until it is.
    var clean = 95
    var tries = 3
    /// An exercise whose speed is pushed is done when it was clean at its tempo on so many days.
    var goalDays = 3
    /// After so many turns that brought nothing it rests for so many days; one: it comes on the next day as always.
    var stuckTurns = 5
    /// After so many turns without a gain a smaller part of it comes; 0: never.
    var partTurns = 2
    var stuckDays = 1
    /// Trainings that the home screen does not show.
    var hidden: Set<String> = []
    /// The cards of the home screen that stand open, and the seconds in which parts of a page open, close and move.
    var homeOpen: Set<String> = []
    var motion = 0.2

    /// Beats counted down, and exercises ready ahead.
    var countdown = 4
    /// Before what is played in free tempo, too, which has no beat to keep. By ear there is none in any case.
    var countsFree = false
    var ahead = 4
    var autoAhead = 4
    /// How loud the other beats of a bar are, per cent of the first.
    var weakBeat = 60
    /// Below so many beats a minute the metronome also ticks between them: so many times a minute at least and at most, and as loud as so many per cent of
    /// the beats after the first of a bar.
    var divides = true
    /// After a fermata the beat waits for the next key.
    var fermatas = true
    var divideBelow = 60
    var divideLeast = 80
    var divideMost = 300
    var betweenBeat = 60
    /// The bar that moves with the beat, and how it moves.
    var showsBar = true
    var cursor = Cursor.notes
    /// Seconds in which the page scrolls to the next line.
    var scroll = 0.2
    /// Above an exercise stands in a line what is to be played.
    var showsTask = true
    /// The colours come for a whole bar, when the next one begins; otherwise note by note.
    var scoresBars = true
    /// The controller number of the pedal that starts and pauses: 66 the middle one, 67 the left, 64 the right.
    var pedal = 66
    /// What presses the left and the right one of two buttons: a pedal, or a key (`Act`).
    var leftButton = 67
    var rightButton = 64
    /// Other pedals and keys that do the same as these three.
    var alsoPedal: [Int] = [], alsoLeft: [Int] = [], alsoRight: [Int] = []
    /// The player says first how it went: in every training, also in those of a later version, or in these.
    var verdictEverywhere = false
    var verdictIn: Set<String> = []
    var verdictNear = Nearness.beat
    /// Minutes of practice until a break is suggested outside automatic practice, 0 for never; minutes without practice that are a break.
    var otherBreak = 0
    var breakLength = 5
    /// What the app says without being asked stands so many seconds, or as a pop-up until it is taken away.
    var noticeSeconds = 8
    var noticeHolds = false
    /// A key counts for a note up to so many milliseconds before or after it.
    var reach = 300
    /// Notes shorter than so many milliseconds may be off by as much as one of this length.
    var shortest = 600
    /// And no note by more than so many.
    var longest = 500
    /// Per cent of the tolerance under a slur; how much of a staccato note may sound at most, per cent.
    var legato = 80
    var staccatoMost = 75
    /// A staccato note may last so many milliseconds in any case.
    var staccatoLeast = 150
    /// A note is too short when it sounds like the next shorter length in the exercise: it lasts longer than that by so many per cent of the
    /// difference, but no more than so much of itself is asked for. This part of itself always has to sound.
    var nextShare = 15
    var leastShare = 60
    var aloneShare = 20
    /// And however long it is, it ends no more than so many milliseconds early.
    var mostEarly = 1200
    /// Before the same key again it may be lifted so many milliseconds ahead in any case: the finger has to come up.
    var repeatLift = 400
    /// A note is too long in any case when it lasts longer by so many per cent of itself: of a fast one the tolerance would reach to twice its length.
    var longShare = 50
    /// The reason stands beside each yellow and red note.
    var saysWhy = true
    /// What a yellow note counts, per cent.
    var yellow = 50
    /// Beats after a missed note in which a wrong key is the same mistake.
    var mistakeBeats = 1.0
    /// Red, green and blue of the notes, 0 to 1.
    var rightColor = [0.50, 0.73, 0.56]
    var offColor = [0.90, 0.74, 0.44]
    var wrongColor = [0.88, 0.55, 0.51]

    static let allChords = 100_000

    var notes: [Int] {
        let all = (low...high).filter { keys.contains($0 % 12) }
        return room.isWhole ? all : Set(all.map(room.near)).filter(room.range.contains).sorted()
    }

    init() {}

    /// Values that an earlier version did not save keep their defaults.
    init(saved data: Data) throws {
        func merge(_ saved: Any, into standard: Any) -> Any {
            guard let saved = saved as? [String: Any], let standard = standard as? [String: Any] else { return saved }
            return standard.merging(saved) { merge($1, into: $0) }
        }
        let standard = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Settings()))
        let all = merge(try JSONSerialization.jsonObject(with: data), into: standard)
        self = try JSONDecoder().decode(Settings.self, from: JSONSerialization.data(withJSONObject: all))
        // The version that knew 16 kinds of chords, 192 in all: who had all of them has all now.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], old["chordSource"] == nil {
            if autoFrequent == 192 { autoFrequent = Self.allChords }
            if (old["chords"] as? [String])?.count == 16 { chords = Set(ChordType.allCases) }
        }
        // Sixteenths at 180 were wanted before; beyond 120 speed gains little.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], old["practiceBlock"] == nil, technique.most == 720 { technique.most = Technique().most }
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], (old["push"] as? [String: Any])?["begins"] == nil, stuckDays == 7 { stuckDays = 1 }
        // Before version 18 the loudness was not judged, and from then on until 35.11 it counted: neither was chosen by the user.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], (old["technique"] as? [String: Any])?["dynamics"] == nil {
            for path in [\Settings.options.dynamics, \.playing.options.dynamics] where old["levels"] == nil || self[keyPath: path] == .counted { self[keyPath: path] = .shown }
        }
        // Before version 22 new questions of Theory came with their answer.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], old["cursor"] == nil { theory.showNew = false }
        // Before version 23 a rhythm was known at the tempo of its start, and could go on up to 160.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], old["showsNew"] == nil, (old["harmony"] as? [String: Any])?["showsNew"] == nil, rhythm.most == 160 { rhythm.most = Rhythm().most }
        // Before version 36 only one pedal did something: the others give way to it.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], old["leftButton"] == nil {
            if pedal == leftButton { leftButton = 66 }
            if pedal == rightButton { rightButton = 66 }
        }
        let first = Settings()
        // The levels of loudness are taken by their number, and each is above the one before.
        if levels.count != first.levels.count || zip(levels, levels.dropFirst()).contains(where: { $0 >= $1 }) { levels = first.levels }
        // Before progressions came in free tempo what grows by itself went on up to 200 and 160: beyond 120 there is nothing to learn. A limit that the user set stays.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], (old["harmony"] as? [String: Any])?["isFree"] == nil {
            if harmony.most == 200 { harmony.most = first.harmony.most }
            if solo.most == 200 { solo.most = first.solo.most }
            if leads.most == 160 { leads.most = first.leads.most }
        }
        // Before each training had a slowest tempo that of Sight reading was 20, which is as slow as the app plays. What got faster went by per cent, 8 at first, and two clean ones ended it.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], let push = old["push"] as? [String: Any], push["steps"] == nil {
            if let own = push["faster"] as? Int, own != 8 {
                let least = max(5, Int((Double(own * 60) / 100).rounded()))
                (self.push.steps.third, self.push.steps.second, self.push.steps.first) = (least, max(least, self.push.steps.second), max(least, self.push.steps.first))
            }
            if self.push.again == 2 { self.push.again = first.push.again }
        }
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], (old["push"] as? [String: Any])?["steps"] == nil, slowest == 20 { slowest = first.slowest }
        // Until version 35 several trainings had these each for itself: what was set in one of them is now that of all.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], old["listens"] == nil {
            func own<Value: Equatable>(_ name: String, _ first: Value, _ trainings: [String] = ["harmony", "leads"]) -> Value { trainings.compactMap { (old[$0] as? [String: Any])?[name] as? Value }.first { $0 != first } ?? first }
            (listens, exact, showsNew, playsBass) = (own("listens", first.listens, ["harmony", "leads", "rhythm"]), own("exact", first.exact), own("showsNew", first.showsNew), own("bass", first.playsBass))
            if chordSource == first.chordSource { chordSource = ChordSource(rawValue: own("source", first.chordSource.rawValue, ["harmony", "solo"])) ?? first.chordSource }
            errors = ["note", "byEar", "theory", "chord", "key", "technique", "harmony", "solo", "leads", "transposing", "rhythm", "passage"].compactMap { old[$0 + "Errors"] as? Int }.first { $0 != first.errors } ?? first.errors
        }
        // The limits of the tunes were whole numbers of the measure of the extracts.
        if let old = (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["leads"] as? [String: Any], old["levelLow"] == nil, let low = old["lowest"] as? Int, let high = old["highest"] as? Int {
            (leads.levelLow, leads.levelHigh) = (low == 1 ? 0 : 10 * low, 10 * high)
        }
        // Before version 32 one wait stood for both, 4 at first, and none came where the key stayed.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], old["gapSame"] == nil, gap == 4 { gap = first.gap }
        // Rhythm and Progressions had a first tempo each before; one that the user changed is now that of all.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], (old["push"] as? [String: Any])?["firstTempo"] == nil {
            let changed = ["rhythm", "harmony"].compactMap { (old[$0] as? [String: Any])?["first"] as? Int }.first { $0 != first.push.firstTempo }
            // Never above the fastest of either.
            push.firstTempo = min(max(20, changed ?? first.push.firstTempo), rhythm.most, harmony.most)
        }
        // Before the rounds in free tempo a new rhythm or progression was read with the metronome, unless the user chose another way.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], (old["push"] as? [String: Any])?["freeRounds"] == nil {
            if rhythm.practice == .beat { rhythm.practice = first.rhythm.practice }
            if harmony.practice == .beat { harmony.practice = first.harmony.practice }
        }
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], old["heard"] == nil { part(hasQuiz: old["byEar"] != nil) }
        // Before version 35.12 the first note stood there each time, or never, and the line to copy was on the staff.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], old["earMetronome"] == nil {
            func isOff(_ name: String) -> Bool { (old[name] as? [String: Any])?["given"] as? Bool == false }
            if isOff("byEar") { byEar.first = .never }
            if isOff(old["heard"] == nil ? "byEar" : "heard") { heard.first = .never }
            solo.writes = false
        }
        // Who had chosen all kinds of question has those that came since, too; the questions on real pieces came before this was kept.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
            // The kinds that there were at first: who still has just these never chose, and has all when new ones come.
            let first: [String: Set<Quiz.Kind>] = ["theory": [.signature, .above, .place, .numeral, .scale, .cadence, .tones, .figures, .tune, .far, .clef], "heard": [.interval, .degree, .chord, .bass, .progression]]
            for (name, quiz) in [("heard", \.heard), ("byEar", \.byEar), ("theory", \.theory)] as [(String, WritableKeyPath<Settings, Quiz>)] {
                let all = Set(Quiz.Kind.all(in: self[keyPath: quiz].place)), met = (old[name] as? [String: Any])?["met"] == nil ? all.filter { !$0.isExample && $0 != .circle } : self[keyPath: quiz].met
                if self[keyPath: quiz].kinds.isSuperset(of: met) || met != all && self[keyPath: quiz].kinds == first[name] { self[keyPath: quiz].kinds = all }
                self[keyPath: quiz].met = all
            }
        }
        // In songs the app played the singer before, unasked.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], old["saysWhy"] == nil {
            self.options.sings = false
            // Two were what the app came with; they leave the page empty below the music.
            if autoAhead == 2 { autoAhead = Settings().autoAhead }
        }
        // The first colours of the notes, brighter than those of now.
        if rightColor == [0.45, 0.78, 0.53] { rightColor = first.rightColor }
        if offColor == [0.96, 0.79, 0.40] { offColor = first.offColor }
        if wrongColor == [0.95, 0.52, 0.52] { wrongColor = first.wrongColor }
        // The options of reading stood by themselves before version 10; the pedal beside them was the number of the one that starts, and is none of them.
        if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any], old["options"] == nil, let standard = standard as? [String: Any], let options = standard["options"] as? [String: Any] {
            self.options = try JSONDecoder().decode(Options.self, from: JSONSerialization.data(withJSONObject: options.merging(old.filter { options[$0.key] != nil && $0.key != "pedal" }) { $1 }))
        }
    }

    /// Until version 34 Playing by ear had the kinds of question that Notes and chords by ear asks now: what was set for them goes with them.
    private mutating func part(hasQuiz: Bool) {
        let short = Set(Quiz.Kind.all(in: .notes)), tunes = Set(Quiz.Kind.all(in: .byEar))
        func area(_ kind: Quiz.Kind) -> String { "\(kind.place.rawValue).\(kind.rawValue)" }
        if hasQuiz {
            let old = byEar
            (heard, heardRule) = (old, byEarRule)
            (heard.place, heard.kinds, heard.chosen) = (.notes, old.kinds.intersection(short), old.chosen.filter { Quiz.kind($0)?.place == .notes })
            (byEar.kinds, byEar.chosen) = (tunes, old.chosen.subtracting(heard.chosen))
            if heard.kinds.isEmpty { heard.kinds = short }
            // Only some kinds: of these none is in the one or in the other.
            if old.limited { for all in [short, tunes] where all.isDisjoint(with: old.kinds) { practiceWithoutAreas.formUnion(all.map(area)) } }
        }
        practiceWithoutAreas = Set(practiceWithoutAreas.map { id in id.hasPrefix("byEar.") ? Quiz.Kind(rawValue: String(id.dropFirst(6))).map(area) ?? id : id })
        // One of the two was left out of Automatic practice, or did not stand on the home screen.
        switch (practiceWithout.contains("notes"), practiceWithout.contains("byEar")) {
        case (false, true): practiceWithoutAreas.formUnion(short.map(area))
        case (true, false):
            practiceWithout.remove("notes")
            practiceWithoutAreas.insert("notes")
        default: break
        }
        if !hidden.contains("byEar") { hidden.remove("notes") }
        if !noteOrder.isEmpty || !byEarOrder.isEmpty {
            let own = byEarOrder.filter { Quiz.kind($0)?.place == .notes }
            noteOrder = Self.woven(noteOrder.isEmpty ? noteItems : noteOrder, own.isEmpty ? heard.all : own)
            byEarOrder.removeAll { Quiz.kind($0)?.place == .notes }
        }
    }

    /// White keys of the middle octave, its black ones, two in a row, the octaves below and above, then more in a row.
    var noteItems: [String] {
        let octaves = [60, 48, 72, 36, 84, 24, 96, 12, 108].map { first in
            [0, 4, 7, 2, 9, 5, 11, 6, 10, 3, 8, 1].map { first + $0 }.filter { $0 >= autoLow && $0 <= autoHigh && (room.isWhole || room.range.contains($0)) }
        }.filter { !$0.isEmpty }
        func rows(_ counts: ClosedRange<Int>) -> [String] { counts.filter { $0 <= autoCount }.map { "x\($0)" } }
        // Notes that are set higher or lower than the keys there are wait for a keyboard that has them.
        guard let first = octaves.first else { return [] }
        return first.map(String.init) + rows(2...2) + octaves.dropFirst().joined().map(String.init) + rows(3...99)
    }

    /// One of the one and one of the other in turns, until one of them ends.
    static func woven(_ one: [String], _ other: [String]) -> [String] {
        (0..<max(one.count, other.count)).flatMap { index in [one, other].compactMap { $0.indices.contains(index) ? $0[index] : nil } }
    }

    func save() {
        Kept.set(self, "settings")
    }

    /// The pedals and keys of an act, at least one.
    subscript(act act: Act) -> [Int] {
        get { switch act { case .confirm: [pedal] + alsoPedal; case .left: [leftButton] + alsoLeft; case .right: [rightButton] + alsoRight } }
        set {
            guard let first = newValue.first else { return }
            let more = Array(newValue.dropFirst())
            switch act { case .confirm: (pedal, alsoPedal) = (first, more); case .left: (leftButton, alsoLeft) = (first, more); case .right: (rightButton, alsoRight) = (first, more) }
        }
    }

    /// Gives an act one more pedal or key, or takes it away again. The only one of another act changes places with the first one of this.
    mutating func turn(_ number: Int, for act: Act) {
        let own = self[act: act]
        if own.contains(number) {
            if own.count > 1 { self[act: act] = own.filter { $0 != number } }
            return
        }
        guard let other = acts[number] else { return self[act: act].append(number) }
        if self[act: other].count > 1 {
            self[act: other].removeAll { $0 == number }
            self[act: act].append(number)
        } else {
            self[act: other] = [self[act: act][0]]
            self[act: act][0] = number
        }
    }

    var acts: [Int: Act] { Dictionary(Act.allCases.flatMap { act in self[act: act].map { ($0, act) } }) { first, _ in first } }
}

/// A random question in which no note follows itself, also not the last note of the previous question, and which is
/// not the previous question. With too few notes to choose from, the rules give way in that order.
func nextQuestion(from notes: [Int], count: Int, after previous: [Int]) -> [Int] {
    func draw(after last: Int?) -> [Int] {
        var question: [Int] = []
        for _ in 0..<count {
            let before = question.last ?? last
            question.append(notes.filter { $0 != before }.randomElement() ?? notes[0])
        }
        return question
    }
    for _ in 0..<20 {
        let question = draw(after: previous.last)
        if question != previous { return question }
    }
    // Of two notes in turn there is only the other way round.
    return draw(after: previous.first)
}
