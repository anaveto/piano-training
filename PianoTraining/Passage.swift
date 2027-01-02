import Foundation
import Observation

/// An exercise in the course of a session: when it sounds, and what the keyboard did with it. Times are seconds of the
/// Mac or iPad's own clock, as Core MIDI gives them to each key.
@MainActor @Observable
final class Passage {
    /// A key that was not asked for. `rest`: the note number of the rest that it was pressed in, which is red for it.
    /// `after`: ticks after the beginning at the tempo itself; `tick`: where that is in the music.
    struct Extra { let key: Int, staff: Int, tick: Double, after: Double, rest: Int?
        /// The note in whose ornament it was pressed.
        var ornament: Int?
    }

    let piece: Piece
    /// Of the book; nothing for an extract, which has a style and a level.
    let grade: Int?
    let style: String?
    let level: Double?
    /// The difficulties of an extract, see `Library.difficulties`.
    var difficulties = 0
    /// Automatic: what the course counts it for.
    let item: String?
    /// The exercise in the record, the same in every version of the app.
    let id: String
    /// Reads its bars, once it is needed.
    @ObservationIgnored var source: (() -> Score?)?
    @ObservationIgnored private(set) lazy var music = source?()
    /// The bars of it that became an exercise in Pieces.
    var made: String?
    /// Beats a minute; of an extract, quarter notes.
    private(set) var tempo: Int
    /// Where the metronome beats, and its beat; the shortest where they differ.
    @ObservationIgnored let beats: Beats
    var beat: Int { beats.shortest }
    private let pulses: Pulses
    /// So far reaches one mistake: a note as the metre is written in, three where they go in threes, and of an extract no more than a quarter.
    private let lapse: Int
    /// Of Rhythm and Progressions: how it is played, and what is right.
    struct Tapping {
        /// Any key counts, from this one on for the right hand.
        var split: Int?
        /// Green is at most so many per cent of the time to the next note.
        var share = 100
        /// The app plays it, or the other hand.
        var isHeard = false, isAccompanied = false
        /// Of a progression: what stands above the staves, from which tick on, a second line under it; the notes that the app plays with it, and their name.
        var symbols: [(tick: Int, name: String, more: String)] = [], bass: [(key: Int, start: Int, end: Int)] = [], plays: String?
        /// In a style: what a bass plays, with a sound of its own.
        var bassist: [(key: Int, start: Int, end: Int)] = []
        /// A chord may lie in any octave. Hidden notes are shown up to this tick from the beginning.
        var isAnywhere = false, shown = 0
        /// All of it may lie in another octave: the first right key tells in which.
        var isMovable = false
        /// It is asked by ear: nothing of it is shown but the notes given at first (`shown`), never more; what was struck stands there instead (`presses`).
        var isByEar = false
        /// It is played after what was heard, and no page says how long a note is: held half as long it sounds as the next shorter value.
        var isCopied = false
        /// Only the notes of this staff are shown from the beginning; the symbols are hidden until their notes are scored; how loud the app plays each staff.
        var shownHand: Int?, hidesSymbols = false, levels: [Int]?
        /// The notes that are hidden until they are scored: of an echo or a progression all, of a lead sheet those of the chords. Only they may lie in any octave.
        var secret: Set<Int> = []
        /// From each tick on the tones, 0 to 11, that are neither asked for nor wrong: those of the symbol that the form leaves out.
        var tensions: [(tick: Int, keys: Set<Int>)] = []
        /// Where only the bass note of each symbol is asked for: from each tick on the symbol and the tones of its chord. A key that is one of them is wrong, and it is said why.
        var chordal: [(tick: Int, name: String, keys: Set<Int>)] = []
        /// A left hand that is free: what it has to play to each symbol. The notes on its staff only show how it could.
        var unders: [Under] = []
        /// In a style each stroke has its place: a tone of the chord at another moment is wrong. Below this key, where the app has the bass, it is not.
        var isRhythm = false, low = 0
        /// The drums that the app plays with it, and how loud.
        var drums: [Style.Beat] = [], drumming = 60
        /// Where the rhythm is free: the style that it has to have, from tick to tick; and of "One song, three styles" all of them.
        var feels: [Feel] = [], round: Style.Round?
        /// A page of numbers in place of the staves (ChartView.swift): each bar with its chords, also by their names.
        var chart: [(tick: Int, names: [String], chords: [String], strokes: [Int])] = []
        /// From memory: the ticks of the symbols that are hidden until their chord was due.
        var hidden: Set<Int> = []
        /// Where any octave is right, the one with the least way from the chord before is.
        var positions: [Positions] = []
        /// Where any octave is right, a bass note in the left hand still has its place.
        var basses: BassLine.Left?
        /// The part of a beat that the first of two eighths has.
        var swing = 0.5
        /// Where the tempo changes, in order; the metronome counts only strong beats there if `isSparse`.
        var bends: [Bend] = [], isSparse = false
        /// The ticks of the notes with an accent, by staff.
        var accents: [Set<Int>] = []
    }
    private(set) var tapping: Tapping?
    /// Of Leaving notes out: what counts, and what may be left out (Sparing.swift).
    private(set) var spare: Spare?
    /// Its first beat has come: whoever chooses alone gets no more help.
    private(set) var hasBegun = false
    /// It goes on from the one before as one piece, whatever is set for the wait.
    var follows = false
    /// The same of a piece, where its page asks for another tempo; in free tempo the player has it.
    @ObservationIgnored var bends: [Bend] = []
    /// Where a piece goes back or over to another place of its page.
    @ObservationIgnored var ways: [Way] = []
    var turns: [Bend] { tapping.map(\.bends) ?? (isFree ? [] : bends) }
    /// Notes that are played from memory: each is hidden until it is played or was due.
    let secret: Set<Int>
    /// The part of the notes that is hidden to be played by heart.
    private let heart: Double
    /// Each hidden note comes up when the one before it was struck, or its time is over.
    let isStepwise: Bool
    /// Technique without a pedal of its own: the fingers hold what they can reach, the pedal only the rest.
    let isByHand: Bool
    /// Half steps that it is played above what is written.
    let shift: Int
    /// Where the notes are swung, at its tempo.
    @ObservationIgnored private(set) var swung: Swung
    /// The same page swung, where that is as right as even.
    @ObservationIgnored private var other: Swung?
    /// The part of a pair that Rhythm or Technique asks for: a half where the page says it, and the tempo.
    private let share: Double
    /// Even and swung eighths are both right.
    var isEither: Bool { other != nil }
    /// The part of the first pair that its first note has: a half where the notes are even.
    var swing: Double { swung.pairs.first?.share ?? 0.5 }
    /// Seconds of a tick by the tempo.
    var pace: Double { 60 / Double(tempo) / Double(grade == nil ? Piece.quarter : piece.beat) }
    /// The staff that is played alone; the other one is not judged.
    let hand: Int?
    /// What stands above it; nothing where the music goes on from the one before without a count-off.
    private(set) var caption: String?
    private let words: [String]
    var goesOn = false
    /// The first time with an exercise it is only read: nothing of it is graded, shown in colours or counted. In a check-up what is hidden stays so: it is asked next.
    @ObservationIgnored private(set) var isPractice = false
    @ObservationIgnored private var keepsSecret = false
    /// It has no beat, whatever comes before and after.
    @ObservationIgnored private(set) var isFree = false
    /// Each of its notes is looked for in its order, where it has no beat.
    @ObservationIgnored private var isSearch = false
    /// The player left it: nothing of it counts.
    @ObservationIgnored var isSkipped = false
    /// The same music once more: what it was at sight counted the first time.
    @ObservationIgnored var isAgain = false
    /// When that one is over: the player says so.
    @ObservationIgnored private var over: Double?
    /// It was not there yet when the one before was over: that one is judged in the first beats of the wait.
    var comesLate = false
    /// The first beat before it sounded as the one before was over, when it was not known yet what comes.
    var isRung = false
    /// When it was put where the user looks, because nothing stood ready below the one before: then it comes in from below like a page that scrolls.
    @ObservationIgnored var cameIn: Double?
    /// The page shows it for the first time.
    var comesIn: Bool { cameIn.map { ProcessInfo.processInfo.systemUptime < $0 + 0.5 } ?? false }
    /// Its speed is pushed (Push.swift): it never goes on from the one before as one piece.
    @ObservationIgnored var isPushed = false
    /// Those it was made with: it is judged by them to its end.
    let settings: Settings
    /// When its colours come is only shown: that holds at once.
    private var scoresBars: Bool
    func show(_ settings: Settings) { if settings.scoresBars != scoresBars { scoresBars = settings.scoresBars } }
    /// A press counts for a note up to so many seconds before or after its time.
    /// In Rhythm twice as far off as is green, at the most.
    var reach: Double { Double(tapping == nil ? settings.reach : min(settings.reach, 2 * settings.timing)) / 1000 }
    private(set) var marks: [Mark?]
    private(set) var extras: [Extra] = []
    /// Of what is asked by ear, a key as it was struck: `key` as it stands on the page, `tick` when it came up. `note`: what it was right for, which says how right. Of the others `mark`,
    /// nothing where a key is neither right nor wrong.
    struct Press { let pressed: Int, key: Int, staff: Int, tick: Double, time: Double; var end: Double?; let note: Int?; var mark: Mark? }
    private(set) var presses: [Press] = []
    /// Up to this tick the bars are scored: they are over, and nothing in them waits any more.
    private(set) var scored = 0
    /// Where its bars begin, and its end.
    @ObservationIgnored var bars: [Int] = []
    @ObservationIgnored private(set) var start = 0.0
    @ObservationIgnored private(set) var tick = 0.0
    @ObservationIgnored private var dues: [Due] = []
    @ObservationIgnored private var rests: [Rest] = []
    /// Keys to press that may be left out: in time they turn green, and nothing else comes of them. How many did, and how many keys were struck at all.
    @ObservationIgnored private var spares: [Due] = []
    @ObservationIgnored private var besides = 0
    @ObservationIgnored private var pressed = 0
    /// Up to here, in ticks from the beginning, it was judged.
    @ObservationIgnored private var clock = 0.0
    /// The ornaments as they are played, and the grace notes.
    @ObservationIgnored private var ornaments: [Carried] = []
    @ObservationIgnored private var graces: [(key: Int, staff: Int, start: Int, on: Double)] = []
    /// What has to be heard of them, and the notes that were played without it.
    @ObservationIgnored private var asks: [Ask] = []
    @ObservationIgnored private var alone: [Int: Ask] = [:]
    /// The key halfway between the notes of the two staves.
    @ObservationIgnored private let border: Double

    /// One key to press: the notes that begin on it at the same moment, in all voices.
    private struct Due {
        /// `again`: played before a break, and sounding still where the music goes on.
        enum State { case waiting, held, done, missed, passed, again }
        let key: Int, notes: [Int], staff: Int, voices: Set<Int>
        var on: Double, off: Double
        let early: Double, late: Double
        /// Green up to so many seconds off.
        let exact: Double
        /// Where even and swung are both right: how much later it comes when it is swung, and up to how late it is green.
        let lag: Double, last: Double
        /// The notes of a rolled chord follow each other: any time in reach is right.
        let rolled: Bool
        /// How long the key may be down for a green note, and where a long grace note puts it `by` so many seconds later; whether it came there.
        let full: ClosedRange<Double>, leans: (by: Double, held: ClosedRange<Double>)?
        var hasLeant = false
        var held: ClosedRange<Double> { hasLeant ? leans!.held : full }
        /// Its length from where it began.
        var length: Double { off - on - (hasLeant ? leans!.by : 0) }
        /// So many seconds from the nearer one of its places.
        func far(_ late: Double) -> Double { min(abs(late), leans.map { abs(late - $0.by) } ?? .infinity) }
        var pressed = 0.0
        /// The key that was struck for it, in whichever octave.
        var struck: Int?
        /// It came while this ornament of another note went on, which has its key, too: it may have been a stroke of that.
        var stroke: Int?
        /// Seconds that it came late.
        var came = 0.0
        /// Milliseconds that it came late and was held, and how hard it was struck.
        var after: Int?, lasted: Int?, velocity = -1
        var state = State.waiting
        /// The key is up and the pedal holds the note. It has to come up at the note's end, too: a rest follows, or the harmony of another bar.
        var isRinging = false
        /// So many seconds after the note's end; nothing where it may ring on.
        let ringsFor: Double?
        /// The hand has to leave it, or what it holds with it, for a key more than a tenth away, before its end or at it.
        let isLeft: Bool
        /// The hand strikes other keys while it holds this one.
        let isUnder: Bool
        /// What the pedal did wrong for this note, and how long the note sounded with it, in seconds.
        var pedal: Slip?, sounded = 0.0
        /// It was let go too soon, or held too long; into a rest: that counts for it.
        var isShort = false, isLong = false, isResting = false
        /// Of a free left hand: any key below the tune with one of these tones will do, until the next symbol; `isLow`: as the lowest one.
        var tones: Set<Int> = [], isLow = false, top = 128
    }

    private struct Carried {
        let due: Int, sign: Piece.Ornament
        /// So far: -1 the key below, 0 the note, 1 the key above; when it began, and when the last one was struck.
        var strokes: [Int] = [], began: Double?, last = -Double.infinity
        /// A key below in a trill: right if it is its ending, which shows by what comes after it.
        var ending: (key: Int, time: Double)?
        /// The keys that do not belong to it.
        var wrong: Set<Int> = []
        /// Its ending was played.
        var isOver: Bool { ending != nil && strokes.last == 0 }
    }

    /// The least of an ornament, or of the grace notes before a note: one of these keys, so many times. Without it the note alone is not what the page asks for.
    private struct Ask {
        let due: Int, keys: Set<Int>, needs: Int, isGrace: Bool
        var strokes = 0, isOver = false
        var name: String { isGrace ? "grace note" : needs > 1 ? "tremolo" : "ornament" }
    }

    private struct Rest {
        let note: Int, staff: Int, voice: Int
        var on: Double, off: Double
        let slack: Double
        /// After a fermata: the note may sound on into it.
        let isOpen: Bool
        var checked = false, done = false
    }

    var end: Double { isFree ? over ?? .infinity : isScheduled ? min(cut ?? .infinity, start + sounds(closes ?? piece.ticks) * tick) : .infinity }
    /// Of what the app plays before it is looked for: the tick at which its last note ends, whatever rests there are after it; and when the player began before that.
    @ObservationIgnored private var closes: Int?
    @ObservationIgnored private var cut: Double?
    func closeWithSound() { closes = piece.notes.filter { $0.key > 0 }.map(\.end).max() }
    func cut(at time: Double) { cut = time }
    /// When its last note begins: from there on all of it was heard.
    var lastSound: Double { isScheduled ? start + sounds(piece.notes.filter { $0.key > 0 && $0.end > $0.start }.map(\.start).max() ?? 0) * tick : .infinity }
    /// Another one comes after it that is graded: it is heard first, or read.
    var isBefore: Bool { isPractice || tapping?.isHeard == true }
    /// Its time stands.
    var isScheduled: Bool { tick > 0 }
    /// It is not known any more when it begins.
    func loseTime() { tick = 0 }

    /// The caption without the words that a passage adds to it by itself.
    private var bare: String? { caption.map { $0.components(separatedBy: " · ").dropLast(words.count).joined(separator: " · ") }.flatMap { $0.isEmpty ? nil : $0 } }

    /// The same music to be read before it counts: with the metronome, or in free tempo; then the app plays nothing with it. `isByHeart`: the notes that are hidden are so here, too, until they are struck.
    func practice(isFree: Bool, keepsSecret: Bool, isByHeart: Bool = false, round: String? = nil, without words: String? = nil) -> Passage {
        var settings = settings, plays = tapping
        (settings.options.transposes, settings.options.shift) = (shift != 0, shift)
        if isFree {
            (settings.options.accompanied, settings.options.sings, settings.options.rhythmOnly) = (false, false, false)
            plays?.bass = []
            plays?.plays = nil
            plays?.isAccompanied = false
            plays?.bends = []
            plays?.drums = []
        }
        var lines = (bare ?? "").components(separatedBy: "\n")
        lines[lines.count - 1] = lines.last!.components(separatedBy: " · ").filter { $0 != words }.map { isFree && $0.contains(" a minute") ? round ?? "in free tempo" : $0 }.joined(separator: " · ")
        let head = lines.joined(separator: "\n")
        let own = Passage(piece, settings, grade: grade, tempo: tempo, hand: hand, caption: head.isEmpty ? nil : head, item: item, extract: grade == nil ? (id, style ?? "", level ?? 0) : nil, accent: accent, tapping: plays, heart: isStepwise ? 1 : isByHeart ? heart : 0, isStepwise: isStepwise, isByHand: isByHand, swing: share, spare: spare)
        (own.isPractice, own.isFree, own.keepsSecret, own.bars, own.source, own.bends, own.ways) = (true, isFree, keepsSecret, bars, source, bends, ways)
        return own
    }

    /// The player asked for it: it is judged as the first time was, and changes nothing of what comes next.
    @ObservationIgnored private(set) var isRepeated = false
    /// What the app plays with it as it is written: with the same music it is moved to the other key anew.
    var plain: Tapping? {
        var plays = tapping
        if let bass = plays?.bass { plays!.bass = bass.map { ($0.key - shift, $0.start, $0.end) } }
        return plays
    }

    /// The same music as it was, not played yet. `isRepeated`: once more, below the first time, as the player asked for it.
    func again(isRepeated: Bool = false) -> Passage {
        var settings = settings
        (settings.options.transposes, settings.options.shift) = (shift != 0, shift)
        let own = Passage(piece, settings, grade: grade, tempo: tempo, hand: hand, caption: bare, item: item,
                          extract: grade == nil ? (id, style ?? "", level ?? 0) : nil, strict: strict, accent: accent, shade: shade, tapping: plain, heart: heart, isStepwise: isStepwise, isByHand: isByHand, swing: share, spare: spare)
        (own.isRepeated, own.isPractice, own.isFree, own.isSearch, own.closes, own.keepsSecret, own.isPushed, own.bars, own.source, own.difficulties, own.bends, own.ways) = (isRepeated, isPractice, isFree, isSearch, closes, keepsSecret, isPushed, bars, source, difficulties, bends, ways)
        return own
    }

    /// The same music at another tempo, not played yet. `words` stood above it of how the climb goes on, and `now` takes their place; `share`: the per cent of the piece's tempo.
    func at(_ tempo: Int, _ words: String? = nil, _ now: String? = nil, share: Int? = nil, symbols: [(tick: Int, name: String, more: String)]? = nil) -> Passage {
        var settings = settings, plays = plain
        (settings.options.transposes, settings.options.shift) = (shift != 0, shift)
        if let symbols { plays?.symbols = symbols }
        var lines = (bare ?? "").components(separatedBy: "\n")
        lines[lines.count - 1] = lines.last!.components(separatedBy: " · ").map { $0 == words ? now ?? $0 : $0.contains(" a minute") ? piece.tempo(tempo) + (share.map { ", \($0)% of the piece's" } ?? "") : $0 }.joined(separator: " · ")
        let head = lines.joined(separator: "\n")
        let own = Passage(piece, settings, grade: grade, tempo: tempo, hand: hand, caption: head.isEmpty ? nil : head, item: item,
                          extract: grade == nil ? (id, style ?? "", level ?? 0) : nil, strict: strict, accent: accent, shade: shade, tapping: plays, heart: heart, isStepwise: isStepwise, isByHand: isByHand, swing: self.share, spare: spare)
        (own.isRepeated, own.isPractice, own.isFree, own.follows, own.closes, own.keepsSecret, own.isPushed, own.isAgain) = (isRepeated, isPractice, isFree, follows, closes, keepsSecret, isPushed, isAgain)
        (own.bars, own.source, own.difficulties, own.bends, own.ways) = (bars, source, difficulties, bends, ways)
        return own
    }
    /// Beats a minute as they stand above the music: of a real metre those that it counts.
    var beatsAMinute: Int { grade == nil ? piece.metre.count(tempo) : tempo }
    /// The tempo that has so many of them.
    func tempo(of beats: Int) -> Int { grade == nil ? max(1, Int((Double(beats) * piece.metre.quarters).rounded())) : beats }

    /// The same by other rules, as if nothing of it had been played.
    func again(_ settings: Settings, _ strict: Strict?, _ tapping: Tapping?) -> Passage {
        var settings = settings
        (settings.options.transposes, settings.options.shift, settings.options.into) = (shift != 0, shift, self.settings.options.into)
        let head = caption.map { $0.components(separatedBy: " · ").dropLast(words.count).joined(separator: " · ") }
        let own = Passage(piece, settings, grade: grade, tempo: tempo, hand: hand, caption: head, item: item, extract: style.map { (id, $0, level ?? 0) }, strict: strict, accent: accent, shade: shade, tapping: tapping,
                          heart: heart, isStepwise: isStepwise, isByHand: isByHand, swing: tapping?.swing ?? share, spare: spare)
        (own.isFree, own.follows, own.closes) = (isFree && !isPractice, follows, closes)
        (own.isRepeated, own.isAgain, own.keepsSecret, own.isPushed, own.bars, own.source, own.difficulties, own.bends, own.ways, own.goesOn) = (isRepeated, isAgain, keepsSecret, isPushed, bars, source, difficulties, bends, ways, goesOn)
        if isSought { own.waitForNotes() }
        return own
    }
    /// The same in free tempo, and it counts.
    func freed() -> Passage {
        let own = practice(isFree: true, keepsSecret: false)
        own.isPractice = false
        return own
    }
    /// The same as the app plays it, with nothing hidden.
    func model() -> Passage {
        var plays = plain ?? Tapping()
        (plays.isHeard, plays.secret) = (true, [])
        return again(settings, strict, plays)
    }
    /// A page to leave notes out of, as the app plays it first: all of it, with both hands. `sings`: and the singer.
    func example(sings: Bool) -> Passage {
        var settings = settings, plays = Tapping(isHeard: true)
        (settings.options.hands, settings.options.transposes, settings.options.shift) = (2, shift != 0, shift)
        if sings { plays.bass = piece.sung }
        let own = Passage(piece, settings, tempo: tempo, caption: bare, item: item, extract: (id, style ?? "", level ?? 0), tapping: plays, spare: spare)
        (own.bars, own.source) = (bars, source)
        return own
    }

    init(_ piece: Piece, _ settings: Settings, grade: Int? = nil, tempo: Int? = nil, hand: Int? = nil, caption: String? = nil, item: String? = nil, extract: (id: String, style: String, level: Double)? = nil, strict: Strict? = nil, accent: Int = 0, shade: Shade? = nil, tapping: Tapping? = nil, heart: Double = 0, isStepwise: Bool = false, isByHand: Bool = false, swing: Double = 0.5, spare: Spare? = nil) {
        let options = settings.options, shift = options.moved(piece)
        var tapping = tapping
        // What the app plays of a tune goes to the other key as well.
        if shift != 0, let own = tapping { (tapping!.bass, tapping!.bassist) = (own.bass.map { ($0.key + shift, $0.start, $0.end) }, own.bassist.map { ($0.key + shift, $0.start, $0.end) }) }
        (self.piece, self.shift, beats, pulses) = (piece, shift, Beats(piece), Pulses(piece))
        (self.tapping, self.strict, self.accent, self.shade, self.isStepwise, self.isByHand, self.spare) = (tapping, strict, accent, shade, isStepwise, isByHand, spare)
        self.heart = heart
        secret = heart > 0 ? piece.secret(heart, hand, rests: settings.judgeRests) : tapping?.secret ?? []
        (self.settings, scoresBars) = (settings, settings.scoresBars)
        self.grade = extract == nil ? grade ?? settings.grade : nil
        let units = tapping == nil && extract == nil || piece.counted.isEmpty ? [(piece.beats, piece.unit)] : piece.counted.map { ($0.metre.beats, $0.metre.unit) }
        let written = Set(units.map { Piece.isCompound($0, $1) ? 5760 / $1 : tapping == nil && extract != nil ? min(Piece.quarter, 1920 / $1) : 1920 / $1 })
        lapse = written.count == 1 ? written.first! : Piece.quarter / 2
        id = extract?.id ?? "\(grade ?? settings.grade)-\(piece.exercise)"
        (style, level, self.item) = (extract?.style, extract?.level, item)
        let tempo = tempo ?? settings.tempo
        self.tempo = tempo
        self.hand = hand ?? (settings.options.hands < 2 ? settings.options.hands : nil)
        share = piece.unit < 8 ? max(swing, tapping?.swing ?? 0.5) : 0.5
        let sung = options.sings && tapping == nil ? piece.sung : []
        swung = Swung(piece.swings, share: share, upbeat: piece.upbeat, pace: 60 / Double(tempo) / Double(self.grade == nil ? Piece.quarter : piece.beat),
                      times: piece.notes.flatMap { [$0.start, $0.end] } + ((tapping?.bass ?? []) + (tapping?.bassist ?? []) + sung).flatMap { [$0.start, $0.end] })
        other = piece.isEither && piece.swings.isEmpty && share == 0.5 && piece.unit < 8
            ? Swung([Piece.Swing(tick: 0, unit: 8)], upbeat: piece.upbeat, pace: 60 / Double(tempo) / Double(Piece.quarter), times: piece.notes.flatMap { [$0.start, $0.end] }) : nil
        let words = [caption, share > 0.5 && caption?.contains("swing") != true ? "swing" : nil].compactMap { $0 }
        self.caption = words.isEmpty ? nil : words.joined(separator: " · ")
        self.words = Array(words.dropFirst(caption == nil ? 0 : 1))
        marks = Array(repeating: nil, count: piece.notes.count)
        let means = (0..<2).map { staff in
            let keys = piece.notes.filter { $0.staff == staff && $0.key > 0 }.map(\.key)
            return keys.isEmpty ? [72.0, 48.0][staff] : Double(keys.reduce(0, +)) / Double(keys.count)
        }
        border = (means[0] + means[1]) / 2
        bars = piece.begins
    }

    /// Played in another key than written, with something wrong: the same music in the key that was to be played, with the marks of its notes.
    func moved(with engraver: Engraver) -> Passage? {
        guard let target, scored > 0, !isWithheld, marks.contains(.wrong) || !extras.isEmpty else { return nil }
        if let last = answer, last.marks == marks, last.count == extras.count { return last.passage }
        guard let sheet = music?.sheet.moved(by: target.sharps - piece.key.sharps, shift), let own = try? sheet.engraved(engraver, tolerant: true).piece else { return nil }
        var plain = settings
        plain.options = Options()
        let next = Passage(own, plain, tempo: tempo, hand: hand, extract: (id, style ?? "", level ?? 1), spare: spare.map { Spare(own, $0.step, line: $0.line) })
        func place(_ note: Piece.Note, _ shift: Int) -> [Int] { [note.staff, note.voice, note.start, note.key == 0 ? 0 : note.key + shift] }
        let marked = Dictionary(zip(piece.notes, marks).map { (place($0, shift), $1) }) { $0 ?? $1 }
        next.marks = own.notes.map { marked[place($0, 0)] ?? nil }
        next.extras = extras.map { Extra(key: $0.key + shift, staff: $0.staff, tick: $0.tick, after: $0.after, rest: nil) }
        next.scored = piece.ticks
        answer = (marks, extras.count, next)
        return next
    }
    @ObservationIgnored private var answer: (marks: [Mark?], count: Int, passage: Passage)?

    /// Clears the marks and sets the time of the first note and the length of a tick.
    func schedule(start: Double, tick: Double) {
        self.start = start
        self.tick = tick
        (isJudged, isOverruled, others) = (false, false, [])
        cut = nil
        marks = Array(repeating: nil, count: piece.notes.count)
        (extras, presses) = ([], [])
        scored = 0
        (hasBegun, spares, besides, pressed) = (false, [], 0, 0)
        (octave, told, meant) = (nil, [], nil)
        (heard, pedals, expressed, faults, evenly, straight, signed) = ([], [], Expression.Result(), [:], nil, [], [:])
        (chords, astray, doubled, looked, crossed) = ([], [:], [:], -1, [:])
        func time(_ ticks: Int) -> Double { start + sounds(ticks) * tick }
        /// Seconds between two moments.
        func between(_ a: Int, _ b: Int) -> Double { (sounds(b) - sounds(a)) * tick }
        func swungBetween(_ a: Int, _ b: Int) -> Double { between(a, b) + lag(b) - lag(a) }
        /// Where the page wants it swung, the second note of a slow pair may be so many seconds off, and lies near enough to be known.
        func pair(_ ticks: Int) -> Swung.Pairs? { piece.swings.isEmpty ? nil : swung.offBeat(ticks) }
        func far(_ ticks: Int) -> Double { max(reach, pair(ticks).map { ($0.share - Piece.Swing.least) * Double($0.length) * tick } ?? 0) }
        func more(_ ticks: Int) -> Double { max(0, room(ticks) - Double(settings.timing) / 1000) }

        if tapping?.isHeard == true { return }
        // The moments at which either hand strikes: in Rhythm what is right depends on the one next to it.
        let struck = tapping == nil ? [] : Set(piece.notes.indices.filter { piece.notes[$0].key > 0 && piece.notes[$0].end > piece.notes[$0].start && isPlayed($0) }.map { piece.notes[$0].start }).sorted()
        let played = Dictionary(grouping: piece.notes.indices.filter { piece.notes[$0].key > 0 && piece.notes[$0].touch != .grace && piece.notes[$0].end > piece.notes[$0].start && isPlayed($0) }.map { piece.notes[$0] }, by: \.staff)
        let keys = Dictionary(grouping: piece.notes.indices.filter { piece.notes[$0].key > 0 && piece.notes[$0].touch != .grace && isPlayed($0) && !isModel($0) }) { piece.notes[$0].key }
        under = []
        graces = piece.notes.indices.filter { piece.notes[$0].touch == .grace && isPlayed($0) }.map { (piece.notes[$0].key, piece.notes[$0].staff, piece.notes[$0].start, time(piece.notes[$0].start)) }
        // When each key is struck on the page, by either hand, also where one plays alone: a small note right before its own, the keys beside the note of an ornament and those of a tremolo all the time.
        var needs: [Int: [(from: Int, to: Int)]] = [:]
        for note in piece.notes where note.key > 0 && (note.touch != .grace || note.end == note.start) {
            needs[note.key, default: []].append((note.touch == .grace ? note.start - 1 : note.start, note.start))
            for key in note.touch == .ornament ? note.ornament.map({ $0.above.union($0.below) }) ?? [] : [] { needs[key, default: []].append((note.start, note.end)) }
        }
        for sign in piece.extras { for key in sign.keys { needs[key, default: []].append((sign.start, sign.end)) } }
        // The lengths that stand in the exercise, in ticks.
        let values = Set(piece.notes.filter { $0.key > 0 && $0.end > $0.start && $0.touch != .grace && $0.touch != .ornament }.flatMap { note in let length = note.end - note.start; return tapping?.isCopied == true ? [length / 2, length] : [length] }).sorted()
        // Where fermatas end, and the next key after each: for that the beat waits.
        let ends = settings.fermatas && tapping == nil && !isStepwise && !isPerformed ? Set(piece.notes.filter { $0.marks.contains(.fermata) && $0.end > $0.start }.map(\.end)) : []
        let strikes = ends.isEmpty ? [] : Set(played.values.joined().map(\.start)).sorted(), waits = ends.map { end in (end: end, next: strikes.first { $0 >= end }) }
        (fermatas, stood) = (Set(waits.compactMap(\.next)).sorted(), 0)
        let written = keys.flatMap { key, notes in
            // A note without a length, a fault of the file, cannot be played.
            let moments = Dictionary(grouping: notes) { piece.notes[$0].start }.filter { $0.value.contains { piece.notes[$0].end > piece.notes[$0].start } }.sorted { $0.key < $1.key }
            var longest = 0
            func leaning(_ index: Int) -> Int { moments[index].value.compactMap { piece.notes[$0].leans }.max() ?? 0 }
            return moments.indices.map { index in
                let (on, group) = moments[index], lean = leaning(index)
                let before = index > 0 ? between(moments[index - 1].key + leaning(index - 1), on) / 2 : .infinity
                let next = index + 1 < moments.count ? moments[index + 1].key : .max
                let after = next < .max ? between(on, next) / 2 : .infinity
                // Where another voice strikes the key again, the note before ends.
                let end = group.map { piece.notes[$0].end }.max()!, off = min(end, next)
                // Whichever hand or voice strikes the key before its end, it has to be free in time, and only a short note leaves the time: none is too short there.
                let isNeeded = needs[key]?.contains { $0.from < end && on < $0.to } == true
                // Voices that end together may be marked differently: as any of them is meant. An ornament strikes the key again and again, also where a longer note stands on it.
                @MainActor func ranges(from on: Int) -> [ClosedRange<Double>] { (other == nil ? [between] : [between, swungBetween]).flatMap { between in group.filter { piece.notes[$0].end == end }.map { note in
                    let tied = piece.notes[note].last.flatMap { $0 < off ? off - $0 : nil }, touch = piece.notes[note].touch
                    let least = max(least(off - on, at: on, among: values), touch == .tenuto ? Double(settings.leastShare) / 100 * Double(off - on) : 0)
                    // Where it is swung the ticks of a note do not last alike: what is enough up to one beat is a part of its time.
                    let enough = off - on > pulses[on].length ? .infinity : Double(settings.leastShare) / 100 * between(on, off)
                    let own = held(between(on, off), least: min(between(on, on + Int(least.rounded())), enough), tied: tied.map { between(on, off - $0) + Double(settings.nextShare) / 100 * between(off - $0, off) } ?? 0, touch, again: off == next, isLast: off >= piece.ticks || ends.contains { on < $0 && $0 <= off }), more = more(on) + more(off)
                    return max(0, own.lowerBound - more)...own.upperBound + more
                } } }
                // A longer note of another voice on the same key goes on under it.
                longest = max(longest, end)
                // The note of a broken chord may be struck from the beat on that the chord belongs to.
                let opens: Double = group.compactMap { spare?.opens[$0] }.min().map { between($0, on) } ?? 0, early: Double = min(far(on), before) + opens
                let isRolled = opens > 0 || group.contains { piece.notes[$0].touch == .rolled }
                @MainActor func under(from on: Int) -> Double { longest > end ? held(between(on, min(longest, next)), least: 0, .plain, again: false, isLast: min(longest, next) >= piece.ticks).upperBound : 0 }
                @MainActor func whole(from on: Int) -> ClosedRange<Double> {
                    let own = ranges(from: on)
                    return (isNeeded || group.contains { piece.notes[$0].touch == .ornament } ? 0 : own.map(\.lowerBound).min()!)...max(under(from: on), own.map(\.upperBound).max()!)
                }
                let by = between(on, on + lean), staff = piece.notes[group[0]].staff
                let strikes = tapping == nil ? played[staff, default: []].map(\.start) : struck, exact = exact(on, own: min(before, after) * 2, strikes), lag = lag(on)
                // Swung, it lies nearer to the next note.
                let room = strikes.filter { $0 > on }.min().map { (between(on, $0) - lag) * 0.6 } ?? .infinity
                return Due(key: key, notes: group, staff: staff, voices: Set(group.map { piece.notes[$0].voice }),
                           on: time(on), off: time(off), early: early, late: max(min(far(on) + lag, after), lean > 0 ? by + min(far(on), after - by / 2) : 0),
                           exact: exact, lag: lag, last: lag > 0 ? lag + min(exact, max(0.02, room)) : exact, rolled: isRolled || piece.extras.contains { $0.start < on && on < $0.end && $0.keys.contains(key) },
                           full: whole(from: on), leans: lean > 0 && on + lean < off ? (by, whole(from: on + lean)) : nil, ringsFor: ends.contains(off) ? nil : rings(staff, at: off, among: played),
                           isLeft: leaves(played[staff] ?? [], from: on, to: off), isUnder: played[staff]?.contains { $0.start > on && $0.start < off } == true)
            }
        }
        let model = Dictionary(grouping: piece.notes.indices.filter { isModel($0) && piece.notes[$0].key > 0 }) { piece.notes[$0].start }
        let free = (tapping?.unders ?? []).flatMap { under -> [Due] in
            // Tied over a bar line one key has several notes.
            let own = (model[under.from] ?? []).sorted { piece.notes[$0].key < piece.notes[$1].key }, low = own.prefix { piece.notes[$0].key == piece.notes[own[0]].key }
            let hands: [(notes: [Int], tones: Set<Int>, isLow: Bool)] = [(Array(low), [under.bass], true), (Array(own.dropFirst(low.count)), under.others, false)]
            return hands.filter { !$0.notes.isEmpty }.map { notes, tones, isLow -> Due in
                let first = piece.notes[notes[0]]
                return Due(key: first.key, notes: notes, staff: 1, voices: [first.voice], on: time(under.from), off: time(under.to), early: reach, late: between(under.from, under.to),
                           exact: .infinity, lag: 0, last: .infinity, rolled: false, full: 0...(.infinity), leans: nil, ringsFor: nil, isLeft: false, isUnder: false, tones: tones, isLow: isLow, top: under.top)
            }
        }
        dues = (written + free).sorted { ($0.on, $0.key) < ($1.on, $1.key) }
        if let spare {
            spares = dues.filter { !$0.notes.contains(where: spare.counts) }
            dues.removeAll { !$0.notes.contains(where: spare.counts) }
        }
        chords = grouped()
        ornaments = dues.indices.compactMap { index in dues[index].notes.map { piece.notes[$0] }.first { $0.touch == .ornament }.map { Carried(due: index, sign: $0.ornament ?? .any($0.key)) } }
        (asks, alone) = (asked(), [:])
        rests = piece.notes.indices.filter { settings.judgeRests && piece.notes[$0].key == 0 && isPlayed($0) }.map {
            let rest = piece.notes[$0]
            // The note before may last into the rest as far as its own green reaches, but at least half of the rest is heard.
            let before = piece.notes.filter { $0.key > 0 && $0.staff == rest.staff && $0.voice == rest.voice && $0.end == rest.start }
            return Rest(note: $0, staff: rest.staff, voice: rest.voice, on: time(rest.start), off: time(rest.end),
                        slack: min(([rest] + before).map { spread(between($0.start, $0.end)) }.max()!, max(Self.joined, between(rest.start, rest.end) / 2)) + lag(rest.start),
                        isOpen: waits.contains { $0.end <= rest.start && rest.start < $0.next ?? .max })
        }
    }

    /// Nothing where every key of it is down for another note at that time.
    private func asked() -> [Ask] {
        // Of a page to leave notes out of they may be left out, too.
        guard tapping == nil, spare == nil, !settings.options.rhythmOnly else { return [] }
        func open(_ keys: Set<Int>, _ due: Due, until end: Double) -> Set<Int> { keys.filter { key in !dues.contains { $0.key == key && $0.on < end && $0.off > due.on + 0.001 && $0.on != due.on || $0.key == key && $0.on == due.on } } }
        let signs = ornaments.filter(\.sign.isKnown).compactMap { own -> Ask? in
            let due = dues[own.due], at = begin(due)
            let turned = piece.extras.filter { $0.keys.contains(due.key) && $0.start <= at && at < $0.end }.reduce(into: Set<Int>()) { $0.formUnion($1.keys) }.subtracting([due.key])
            let all = own.sign.above.union(own.sign.below).union(turned)
            if all.isEmpty { return Ask(due: own.due, keys: [due.key], needs: 2, isGrace: false) }
            // Which of the two comes first is a part of some.
            let first = own.sign.order == .above || own.sign.order == .ending ? own.sign.above : own.sign.order == .below ? own.sign.below : all, keys = open(first, due, until: due.off - 0.001)
            return keys.isEmpty ? nil : Ask(due: own.due, keys: keys.union(open(all, due, until: due.off - 0.001)), needs: 1, isGrace: false)
        }
        let small = piece.notes.indices.filter { piece.notes[$0].touch == .grace && piece.notes[$0].end == piece.notes[$0].start && isPlayed($0) }.map { piece.notes[$0] }
        return signs + dues.indices.compactMap { index in
            let due = dues[index], at = begin(due), own = small.filter { $0.start == at && $0.staff == due.staff && $0.key != due.key }
            // Those that close a trill are its ending, and of a chord one note is enough to say it.
            guard !own.isEmpty, dues.firstIndex(where: { $0.staff == due.staff && $0.on == due.on }) == index, !ornaments.contains(where: { dues[$0.due].staff == due.staff && abs(dues[$0.due].off - due.on) < 0.001 }) else { return nil }
            let keys = Set(own.map(\.key)).filter { key in !dues.contains { $0.key == key && $0.on < due.on && $0.off > due.on + 0.001 || $0.key == key && $0.on == due.on } }
            return keys.isEmpty ? nil : Ask(due: index, keys: keys, needs: 1, isGrace: true)
        }
    }

    /// A key that was struck, for whatever it was taken: of a later note only where it came long before that.
    private func hear(_ key: Int, at time: Double, for other: Int? = nil) {
        let slack = Double(settings.timing) / 1000
        for index in asks.indices where !asks[index].isOver && asks[index].keys.contains(key) {
            let due = dues[asks[index].due]
            let isIn = asks[index].isGrace ? abs(time - due.on) < (other == nil ? 2 : 0.5) * reach : other == asks[index].due || time > due.on - (other == nil ? reach : 0) && time < due.off + (other == nil ? slack : -slack / 2)
            if isIn { asks[index].strokes += 1 }
        }
    }

    /// For a test keyboard, which plays each note alone: with the least of the ornaments and one grace note before its note. `asked`: only those of these notes, by key and beginning.
    func adorned(_ strokes: [(key: Int, on: Double, off: Double)], asked: (_ key: Int, _ start: Int, _ isGrace: Bool) -> Bool = { _, _, _ in true }) -> [(key: Int, on: Double, off: Double)] {
        var out = strokes
        let above = shift + lift
        for ask in asks {
            let due = dues[ask.due]
            guard asked(due.key, begin(due), ask.isGrace) else { continue }
            guard let place = out.firstIndex(where: { $0.key == due.key + above && (abs($0.on - due.on) < 0.001 || due.rolled && (due.on..<due.off).contains($0.on)) }) else { continue }
            let own = out[place]
            if ask.isGrace {
                let key = ask.keys.min { abs($0 - due.key) < abs($1 - due.key) }! + above, on = own.on - 0.06
                // The note before may be the same key: it has to come up first.
                for other in out.indices where out[other].key == key && out[other].on < on && out[other].off > on - 0.02 { out[other].off = max(on - 0.02, (out[other].on + on) / 2) }
                out.append((key, on, own.on - 0.02))
                continue
            }
            let sign = ornaments.first { $0.due == ask.due }!.sign, first = ask.keys.intersection(sign.order == .below ? sign.below : sign.above)
            let keys = ask.needs > 1 ? [due.key, due.key] : [due.key, (first.isEmpty ? ask.keys : first).min { abs($0 - due.key) < abs($1 - due.key) }!, due.key]
            let each = min(0.07, (own.off - own.on) / Double(keys.count + 1))
            out.remove(at: place)
            out += keys.enumerated().map { ($0.element + above, own.on + Double($0.offset) * each, $0.offset == keys.count - 1 ? own.off : own.on + (Double($0.offset) + 0.85) * each) }
        }
        return out
    }

    /// Seconds by which a note comes later when a page that may be swung is.
    private func lag(_ ticks: Int) -> Double { other.map { max(0, $0.sounds(Double(ticks)) - Double(ticks)) * tick } ?? 0 }

    /// Where a tick sounds: with swing the second note of a pair comes later.
    func sounds(_ tick: Int) -> Double {
        let bends = turns
        if !bends.isEmpty {
            var now = 0.0, at = 0
            for bend in bends where tick > bend.start {
                now += Double(bend.start - at) + bend.time(Double(min(tick, bend.end) - bend.start))
                at = min(tick, bend.end)
            }
            return now + Double(tick - at)
        }
        return swung.sounds(Double(tick))
    }

    /// The tick, as it is written, that sounds so many ticks after the beginning.
    func written(_ now: Double) -> Double {
        let bends = turns
        if !bends.isEmpty {
            for bend in bends.reversed() where now > sounds(bend.start) {
                let end = sounds(bend.end)
                return now > end ? Double(bend.end) + now - end : Double(bend.start) + bend.ticks(now - sounds(bend.start))
            }
            return now
        }
        return swung.written(now)
    }

    /// The app plays something: all of it, the other hand, or notes of its own.
    var isPerformed: Bool { tapping.map { $0.isHeard || $0.isAccompanied || !$0.bass.isEmpty || !$0.bassist.isEmpty || !$0.drums.isEmpty || !$0.feels.isEmpty } ?? (settings.options.accompanied && hand != nil || !sung.isEmpty || soundsBeside) }
    /// Of a page to leave notes out of, what is left out.
    private var soundsBeside: Bool { spare?.step.sounds == true && !isFree }
    /// What of it the app plays, in words.
    var plays: String? {
        if tapping?.isHeard == true { return "The app plays it" }
        let other = hand.map { $0 == 0 ? "the left hand" : "the right hand" }
        let parts = [tapping?.isAccompanied ?? settings.options.accompanied ? other : nil, tapping?.plays, sung.isEmpty ? nil : "the singer’s line", soundsBeside ? "the grey notes" : nil].compactMap { $0 }
        return parts.isEmpty ? nil : "The app plays " + parts.joined(separator: " and ")
    }
    /// The singer's notes, as they are to sound.
    var sung: [(key: Int, start: Int, end: Int)] { settings.options.sings && tapping == nil ? piece.sung.map { ($0.key + shift, $0.start, $0.end) } : [] }

    /// The key that it has to be played in, where that is another one than the written one.
    var target: MusicKey? { shift == 0 ? nil : settings.options.into.map { MusicKey(rawValue: $0 + (piece.key.isMinor ? 22 : 7)) } ?? piece.key.moved(by: shift) }

    /// Seconds that the second note of a pair may be off where the page wants it swung: a share of the pair, less where the limit is set closer.
    private func room(_ on: Int) -> Double {
        guard !piece.swings.isEmpty, let own = swung.offBeat(on) else { return 0 }
        return Piece.Swing.room * Double(own.length) * tick * min(1, Double(settings.timing) / 100)
    }

    /// How far off is green: in Rhythm less where the hand's next note is near, and always nearer than the other hand's.
    private func exact(_ on: Int, own: Double, _ struck: [Int]) -> Double {
        let most = max(Double(settings.timing) / 1000, room(on))
        let next = struck.filter { $0 != on }.map { abs(sounds($0) - sounds(on)) }.min().map { $0 * tick } ?? .infinity
        // At speed what is green would reach to the hand's next note.
        guard let tapping else { return max(0.02, min(most, next / 2)) }
        return max(0.02, min(most, own * Double(tapping.share) / 100, next * 0.6, tapping.share < 100 ? apart(on, struck) : .infinity))
    }

    /// Long and short in one beat, 3 : 1 as a dotted eighth and a sixteenth or 2 : 1 as in a triplet, are two rhythms: the second note is green where it is nearer to its own. They lie a twelfth of a beat apart.
    private func apart(_ on: Int, _ struck: [Int]) -> Double {
        let beat = beats[beats.number(at: Double(on))], own = struck.filter { $0 >= beat.tick && $0 < beat.tick + beat.length }
        guard beat.length == Piece.quarter, Set(own) == [beat.tick, on], [120, 160, 320, 360].contains(on - beat.tick) else { return .infinity }
        return Double(beat.length) * tick / 24
    }

    /// The written tone that a key stands for: of the hand it lies on; in a progression of a chord that is due, in whichever octave.
    func own(_ pressed: Int, at time: Double) -> Int {
        let key = pressed - shift
        if spare != nil { return written(isAfloat ? tone(key, at: time) : key, at: time) }
        // The search finds the octave by itself.
        if isSought { return key }
        if tapping?.isAnywhere == true {
            // Without a beat `follow` finds the octave. Below `low` is the player's own bass, which nobody asks for.
            if isOpenEnded || !isAfloat && key < tapping!.low { return key }
            return dues.filter { isAnywhere($0) || isAfloat || $0.key == key }.filter { $0.state == .waiting && ($0.key - key) % 12 == 0 && $0.on - time <= $0.early && time - $0.on <= $0.late }.min { (abs($0.on - time), abs($0.key - key)) < (abs($1.on - time), abs($1.key - key)) }?.key ?? key
        }
        if isAfloat { return tone(key, at: time) }
        if tapping?.isMovable == true { return key - octave(of: key, at: time) }
        guard let split = tapping?.split.map({ settings.room.isWhole ? $0 : settings.room.split($0) }) else { return key }
        let staff = hand ?? (key >= split ? 0 : 1)
        return piece.notes.first { $0.staff == staff && $0.key > 0 }?.key ?? key
    }

    /// Of a page with notes to leave out: a key that stands there is itself; any other one counts for a note of the bass or of a chord in another octave, by either hand.
    private func written(_ key: Int, at time: Double) -> Int {
        // In free tempo the place in the music tells.
        if isFree { return key }
        let near = (dues + spares).filter { isNear($0, time) && ($0.key - key) % 12 == 0 }
        if near.contains(where: { $0.key == key }) { return key }
        return near.filter { $0.notes.contains(where: isLow) }.min { abs($0.on - time) < abs($1.on - time) }?.key ?? key
    }
    /// A note of the bass or of a chord, on such a page.
    private func isLow(_ note: Int) -> Bool { spare?.parts[note].map { $0 != .tune } ?? false }
    private func isNear(_ due: Due, _ time: Double) -> Bool { due.state == .waiting && due.on - time <= due.early && time - due.on <= due.late }
    /// On a keyboard with fewer than all keys the page does not say in which octave it is played: all of it lies where the keys are.
    private var isAfloat: Bool { !settings.room.isWhole && tapping?.split == nil }
    /// So many half steps above the page all of it lies on the keys of such a keyboard, as they are now: none where they are there as it is written.
    var lift: Int {
        guard isAfloat, let ends else { return 0 }
        return settings.room.lift(ends.low + shift, ends.high + shift)
    }
    /// The lowest and the highest note that the player has to strike, grace notes and the keys beside an ornament too; known before it begins.
    @ObservationIgnored private lazy var ends: (low: Int, high: Int)? = {
        let own = piece.notes.indices.filter { piece.notes[$0].key > 0 && isAsked($0) }.flatMap(struck)
        return own.min().map { ($0, own.max()!) }
    }()
    /// The keys that a note takes: with an ornament those beside it, too.
    private func struck(_ note: Int) -> [Int] {
        let own = piece.notes[note], sign = tapping == nil ? own.ornament : nil
        return [own.key] + [sign?.above.min(), sign?.below.max()].compactMap { $0 }
    }
    var lowest: Int? { ends.map { $0.low + shift } }
    /// So many half steps above the page what the app plays beside it sounds, whose keys these are: it goes along only where it would not lie below it any more.
    func along(_ others: [Int]) -> Int { lowest.map { low in others.contains { $0 >= low + lift } } == true ? lift : 0 }
    /// What the player is told of it: not where the app plays, nor by ear, where any octave does.
    var octaves: String? {
        tapping?.isHeard == true || tapping?.isByEar == true || settings.options.rhythmOnly ? nil : Room.octaves(lift)
    }
    /// The keyboard has all that the player has to strike: of what is found by ear in any octave each chord, of all else the whole.
    func fits(_ room: Room) -> Bool {
        if room.isWhole || tapping?.isHeard == true || tapping?.split != nil || settings.options.rhythmOnly { return true }
        let own = piece.notes.indices.filter { piece.notes[$0].key > 0 && isPlayed($0) }
        func lies(_ notes: [Int]) -> Bool { room.fits(notes.flatMap(struck).map { $0 + shift }) }
        return tapping?.isByEar == true && tapping?.isAnywhere == true ? Dictionary(grouping: own) { piece.notes[$0].start }.values.allSatisfy(lies) : lies(own)
    }

    /// On few keys: so many half steps above the page each key of this one may have been played, the likeliest first. All together tell the octave, because one alone can
    /// be wrong, stand in both hands or belong to the music before.
    @ObservationIgnored private var told: [[Int]] = []
    /// What the key that was struck last would say, until it is known that it belongs here.
    @ObservationIgnored private var meant: (key: Int, time: Double, ways: [Int], tone: Int)?
    /// Where the keys of a small keyboard lay for those: a button may have moved them since.
    @ObservationIgnored private var moved = 0
    /// The octave that most of the keys tell; of several the one that lies on the keys, or is the nearest to it.
    private func likeliest(_ told: [[Int]]) -> Int {
        let votes = told.joined().reduce(into: [Int: Int]()) { $0[$1, default: 0] += 1 }, lift = lift
        return votes.max { ($0.value, -abs($0.key - lift), $0.key) < ($1.value, -abs($1.key - lift), $1.key) }?.key ?? lift
    }
    private func tone(_ key: Int, at time: Double) -> Int {
        if moved != Room.moved { (told, meant, moved) = ([], nil, Room.moved) }
        // The same key is asked for more than once.
        if let meant, meant.key == key, meant.time == time { return meant.tone }
        let open = step < steps.count ? steps[step].map { dues[$0] } : dues.filter { $0.on - time <= $0.early && time - $0.on <= $0.late }
        let small = beside(time), ways = Set((open.map(\.key) + small).filter { (key - $0) % 12 == 0 }.map { key - $0 }).sorted(), before = likeliest(told), now = likeliest(told + [ways])
        var tone = key - now
        // Until now it looked like another octave, and the key before was taken for the other hand's note of the same name: that one is still waited for.
        if now != before, !told.isEmpty, !small.contains(tone), !open.contains(where: { $0.key == tone && $0.state == .waiting }), let other = open.first(where: { $0.state == .waiting && (key - $0.key) % 12 == 0 }) { tone = other.key }
        meant = (key, time, ways, tone)
        return tone
    }
    private func keys(_ own: Carried) -> [Int] { [dues[own.due].key] + own.sign.above + own.sign.below }
    /// The keys that are struck beside the notes now: a grace note before its note, and those of an ornament while it lasts. Such a key may have the name of a note in another octave.
    private func beside(_ time: Double) -> [Int] {
        if step < steps.count { return graces.filter { isNext($0.start) }.map(\.key) + ornaments.filter(lasts).flatMap(keys) }
        return graces.filter { time > $0.on - reach && time < $0.on + reach }.map(\.key) + ornaments.filter { time > dues[$0.due].on - reach && time < dues[$0.due].off }.flatMap(keys)
    }
    /// It belongs here.
    private func tell(_ key: Int, at time: Double) {
        guard let meant, meant.key == key, meant.time == time else { return }
        if !meant.ways.isEmpty { told.append(meant.ways) }
        self.meant = nil
    }

    /// So many half steps all of it is played above the page.
    @ObservationIgnored private var octave: Int?
    private func octave(of key: Int, at time: Double) -> Int {
        if let octave { return octave }
        let open = step < steps.count ? steps[step].map { dues[$0] } : dues.filter { $0.state == .waiting && $0.on - time <= $0.early && time - $0.on <= $0.late }
        if let own = open.first(where: { (key - $0.key) % 12 == 0 }).map({ key - $0.key }) {
            octave = own
            return own
        }
        // A wrong key says nothing: it stands as near as it can be.
        let near = open.first ?? dues.min { abs($0.on - time) < abs($1.on - time) }
        return near.map { 12 * Int((Double(key - $0.key) / 12).rounded()) } ?? 0
    }

    /// The music waits in it for the notes, and they are graded: it is looked for on the keys. The app plays nothing with it, as nobody keeps the time.
    func waitForNotes() {
        (isFree, isSearch) = (true, true)
        tapping?.bass = []
        tapping?.plays = nil
        tapping?.isAccompanied = false
        tapping?.bends = []
    }
    /// It is played without a beat, and it counts, but nothing is looked for: the player says when it is over.
    func openEnd() { isFree = true }
    /// What was heard, or stands there as chord symbols, is looked for without a beat: each note in its order, and it is over with the last one.
    var isSought: Bool { isFree && !isPractice && isSearch }
    /// This note is looked for, and a wrong key was struck for it: now the page shows it.
    private func isHelped(_ note: Int) -> Bool { seeking?.isMissed == true && step < steps.count && steps[step].contains { dues[$0].notes.contains(note) } }

    /// It may be played in another octave.
    private func isAnywhere(_ due: Due) -> Bool { tapping?.isAnywhere == true && (tapping!.secret.isEmpty || due.notes.allSatisfy(tapping!.secret.contains)) }

    /// What was played at this tick is shown: with its bar, or at once where that is set and where the music waits for the notes.
    func isScored(at tick: Double) -> Bool { !isWithheld && (tick < Double(scored) || !scoresBars || !steps.isEmpty) }
    /// The player says first how it went: until then nothing of it is shown.
    var isWithheld = false
    /// The colour of a note, as far as it is shown.
    func shown(_ note: Int) -> Mark? {
        // By ear the struck keys tell in a row what they were (`presses`).
        if tapping?.isByEar == true, isOpenEnded || !isSeen(note) { return nil }
        // In free tempo nothing is wrong: green alone, and only where it is certain which note was meant.
        if isOpenEnded, !isSought { return isBlind || told(note) != .right ? nil : .right }
        return isPractice ? nil : told(note)
    }
    /// The wrong keys, as far as they are shown.
    var shownExtras: [Extra] { isPractice || isOpenEnded && !isSought || tapping?.isByEar == true ? [] : extras }
    /// The key that was struck for a note, where the page writes it in another octave than the player took: a chord symbol names none, and the page shows what was played. Nothing for a note that stood there to be read,
    /// nor for a chord whose place was wrong: that one shows where it belongs.
    func elsewhere(_ note: Int) -> Int? {
        guard let tapping, tapping.isAnywhere, !tapping.isByEar, tapping.secret.contains(note), told(note) != nil, let due = dues.firstIndex(where: { $0.notes.contains(note) }), astray[due] == nil, let key = dues[due].struck, key != dues[due].key else { return nil }
        return key
    }
    private func told(_ note: Int) -> Mark? { isScored(at: Double(piece.notes[note].start)) ? marks[note] : nil }
    /// The note is not hidden, or not any longer.
    func isSeen(_ note: Int) -> Bool {
        // Of what a free left hand could play nothing comes up with its bar: its time goes on until the next symbol.
        if isModel(note) { return !secret.contains(note) || told(note) != nil }
        if let own = tapping, own.isByEar { return piece.notes[note].key > 0 && piece.notes[note].start < own.shown && own.shownHand ?? piece.notes[note].staff == piece.notes[note].staff }
        return !secret.contains(note) || isHelped(note) || isOpenEnded && !keepsSecret && astray.keys.contains { dues[$0].notes.contains(note) } || isStepwise && piece.notes[note].start <= shownTo || piece.notes[note].start < max(keepsSecret ? 0 : scored, tapping.map { $0.shownHand ?? piece.notes[note].staff == piece.notes[note].staff ? $0.shown : 0 } ?? 0) || !keepsSecret && told(note) != nil
    }
    /// The same of the chord symbol that stands at a tick.
    func shows(symbol tick: Int) -> Bool {
        guard tapping?.hidden.contains(tick) == true else { return true }
        return piece.notes.indices.contains { isModel($0) && piece.notes[$0].start == tick } && piece.notes.indices.allSatisfy { !isModel($0) || piece.notes[$0].start != tick || told($0) != nil }
    }
    /// A note that only shows how a free left hand could play the chord.
    private func isModel(_ note: Int) -> Bool { tapping?.unders.isEmpty == false && piece.notes[note].staff == 1 }
    /// How right a key was that was struck, as far as it is shown.
    func mark(_ press: Press) -> Mark? {
        if isPractice, !isOpenEnded { return nil }
        guard let note = press.note else { return isScored(at: press.tick) ? press.mark : nil }
        // The rest that it was held into is not seen there: the key tells it.
        return told(note) == .right && dues.contains { $0.isResting && $0.notes[0] == note } ? .off : told(note)
    }

    /// The chord symbols, as far as they may be seen.
    var symbols: [(tick: Int, name: String, more: String)] { tapping.map { own in own.symbols.map { (!own.hidesSymbols || $0.tick < scored && (!own.isByEar || isFound)) && shows(symbol: $0.tick) ? $0 : ($0.tick, " ", "") } } ?? [] }
    /// All of it was played, and nothing else.
    private var isFound: Bool { scored >= piece.ticks && extras.isEmpty && !dues.contains { [nil, .wrong].contains(marks[$0.notes[0]]) } }

    /// Up to the first moment at which something is still to be struck.
    private var shownTo: Int { isWithheld && steps.isEmpty ? reached : dues.filter { marks[$0.notes[0]] == nil }.map(begin).min() ?? piece.ticks }
    /// The same by the beat alone: when the next one appears says nothing of how the last one was struck.
    private var reached = 0

    /// Scores each bar when the next one has begun and nothing in it waits any more: a late note, or a key that is still down.
    func score(at time: Double) {
        guard scored < piece.ticks, tapping?.isHeard != true else { return }
        if isWithheld, isStepwise {
            let next = dues.filter { $0.on > time }.map(begin).min() ?? piece.ticks
            if next > reached { reached = next }
        }
        let now = bars.last { bar in
            guard bar > scored else { return false }
            let end = start + sounds(bar) * tick
            guard time >= end else { return false }
            return time > end + Self.patience || !dues.contains { $0.on < end - 0.001 && ($0.state == .waiting && ($0.tones.isEmpty || $0.off <= end + 0.001) || $0.state == .held && $0.off <= end + 0.001) } && !rests.contains { $0.off <= end + 0.001 && !$0.done }
        }
        if let now { scored = now }
    }
    private static let patience = 0.6
    /// Up to this tick all that was played is shown, as in a break.
    func open(to tick: Int) { if tick > scored { scored = min(tick, piece.ticks) } }

    /// The note stands on a staff that is played.
    func isPlayed(_ note: Int) -> Bool { hand == nil || piece.notes[note].staff == hand }
    /// The player has to strike it, now or after the app has played it.
    func isAsked(_ note: Int) -> Bool { isPlayed(note) && (tapping?.isHeard != true || tapping?.shownHand.map { $0 == piece.notes[note].staff } ?? true) }

    /// How much longer than its note a key may be down: a part of it, but of a long note no more than what is set. However fast, it does not come near to
    /// a note of twice its length, and joined notes may overlap.
    private func spread(_ length: Double) -> Double {
        min(Double(settings.length) / 100 * max(Double(settings.shortest) / 1000, length), Double(settings.longest) / 1000, max(Self.joined, Double(settings.longShare) / 100 * length))
    }
    /// Seconds by which joined notes overlap at any speed (Repp: 50 ms at four notes a second).
    private static let joined = 0.05

    /// The part of a staccato note that may sound at the most, at any speed.
    private static let parted = 0.9

    /// Seconds in which a finger comes up to strike the same key again: 9 of 10 lifts of pianists who do so every 100 to 150 ms.
    private static let lift = 0.1

    /// The beat that one counts in: of a compound metre the dotted one.
    private var counted: Int { piece.isCompound ? 3 * piece.beat : Piece.quarter }

    /// How long a note has to sound, in ticks, so that it is not heard as a shorter one: longer than the next shorter length that stands in the exercise,
    /// and into the last one of its beats.
    private func least(_ length: Int, at tick: Int, among values: [Int]) -> Double {
        let whole = Double(length), beat = Double(pulses[tick].length)
        func past(_ shorter: Double) -> Double { shorter + Double(settings.nextShare) / 100 * (whole - shorter) }
        let least = values.last { $0 < length }.map { min(past(Double($0)), Double(settings.leastShare) / 100 * whole) } ?? 0
        return whole > beat ? max(least, min(past(whole - beat), 0.75 * whole)) : least
    }

    /// `again`: the key is due again at the end of the note, so that it cannot be joined to it. `isLast`: nothing follows, it may be held as long as one likes.
    /// However slow, a note ends no more than so many ms early; however fast, a part of it sounds; and of tied notes the last one does (`tied`),
    /// as long as that leaves the time to lift the finger.
    private func held(_ length: Double, least: Double, tied: Double = 0, _ touch: Piece.Touch, again: Bool, isLast: Bool) -> ClosedRange<Double> {
        guard settings.judgeLength, !settings.options.rhythmOnly else { return 0...(.infinity) }
        let slow = max(least, length - Double(settings.mostEarly) / 1000), lifted = again ? min(slow, length - Double(settings.repeatLift) / 1000) : slow
        let tied = again ? min(tied, length - min(Self.lift, Double(settings.repeatLift) / 1000)) : tied
        let alone = Double(settings.aloneShare) / 100 * length, least = max(lifted, tied, alone), spread = spread(length), tight = spread * Double(settings.legato) / 100, most = isLast ? .infinity : length + spread
        return switch touch {
        // At speed the tolerance is that of a longer note: there, too, the notes have to be joined.
        case .legato where !again: max(least, length - min(tight, length / 3))...(isLast ? .infinity : length + max(tight, min(spread, Self.joined)))
        case .plain, .legato, .tenuto: least...most
        // Shorter than any other note, and not joined to the next one.
        case .portato: max(tied, alone)...(isLast ? .infinity : length + Self.joined)
        // Any shorter is right too. At speed a dot asks for no more than a finger can do, but always for a gap: "separated from the note that may follow by silence" (Wikipedia, "Staccato").
        case .staccato: 0...min(Self.parted * length, max(Double(settings.staccatoLeast) / 1000, length * Double(settings.staccatoMost) / 100))
        case .ornament, .grace: 0...(.infinity)
        case .rolled: max(0, least - reach)...most
        }
    }

    /// Something of it can still change: a note that was not struck may come late, one that is held or rings may be too long.
    var isUnsettled: Bool { dues.contains { $0.state == .waiting || isOpen($0) } }
    private func isOpen(_ due: Due) -> Bool { due.state == .held && due.held.upperBound < .infinity || due.isRinging && due.ringsFor != nil }

    /// Where the next note not played begins, in ticks.
    var next: Int? { dues.first { $0.state == .waiting }.map(begin) }

    func wasMissed(after time: Double) -> Bool { dues.contains { $0.state == .missed && $0.on > time } }

    /// Seconds to the nearest note that is open or was missed.
    func distance(at time: Double) -> Double { dues.filter { $0.state == .waiting || $0.state == .missed }.map { abs($0.on - time) }.min() ?? .infinity }

    /// After a break: all from the tick `next` on is played again, in the times that a new start gives; what was played
    /// before it stays as it was judged. The music goes on at the tick `from`, the beat that `next` belongs to.
    func resume(at next: Int, from: Int, start: Double) {
        under = []
        move(to: start)
        fermatas.removeAll { $0 <= from }
        stood = 0
        // From there on it is played once more.
        heard.removeAll { $0.on >= sounds(from) - 60 }
        presses.removeAll { $0.tick >= Double(from) - 60 }
        pedals.removeAll { $0.tick >= sounds(from) - 60 }
        for index in dues.indices {
            if begin(dues[index]) >= next {
                dues[index].state = .waiting
                (dues[index].isShort, dues[index].isLong, dues[index].isResting, dues[index].isRinging, dues[index].hasLeant, dues[index].pedal) = (false, false, false, false, false, nil)
                dues[index].notes.forEach { (marks[$0], faults[$0]) = (nil, nil) }
                (dues[index].struck, astray[index]) = (nil, nil)
            } else if dues[index].state != .missed {
                dues[index].state = dues[index].off > start + sounds(from) * tick ? .again : .done
            }
        }
        looked = -1
        doubled = doubled.filter { begin(dues[chords[$0.key].dues[0]]) < next }
        for index in ornaments.indices where dues[ornaments[index].due].state == .waiting {
            let note = dues[ornaments[index].due].notes[0]
            extras.removeAll { $0.ornament == note }
            ornaments[index] = Carried(due: ornaments[index].due, sign: ornaments[index].sign)
        }
        for index in spares.indices {
            if begin(spares[index]) >= next {
                spares[index].state = .waiting
                spares[index].notes.forEach { marks[$0] = nil }
            }
        }
        for index in asks.indices where dues[asks[index].due].state == .waiting {
            (asks[index].strokes, asks[index].isOver) = (0, false)
            alone[dues[asks[index].due].notes[0]] = nil
        }
        for index in rests.indices {
            if piece.notes[rests[index].note].start >= next {
                rests[index].checked = false
                rests[index].done = false
                marks[rests[index].note] = nil
            }
        }
    }

    /// From now on all is due that much later; what was played stays at its place in the music.
    func move(to new: Double) {
        let shift = new - start
        start = new
        for index in dues.indices { (dues[index].on, dues[index].off) = (dues[index].on + shift, dues[index].off + shift) }
        for index in spares.indices { (spares[index].on, spares[index].off) = (spares[index].on + shift, spares[index].off + shift) }
        for index in rests.indices { (rests[index].on, rests[index].off) = (rests[index].on + shift, rests[index].off + shift) }
        graces = graces.map { ($0.key, $0.staff, $0.start, $0.on + shift) }
    }

    /// The first notes after a fermata: there the beat waits for a key. Pianists hold one note in two with a fermata for 1.4 to 2.9 times its length, so
    /// none is asked for.
    @ObservationIgnored private(set) var fermatas: [Int] = []
    /// So long it has waited, in seconds, and may: 99 of 100 go on sooner.
    @ObservationIgnored private var stood = 0.0
    private static let stands = 5.0
    /// The cursor stays a little before the next note.
    private static let before = 0.02

    /// Moves the music on with the time while the beat waits; `isStruck`: a key ends that. Whether it was moved.
    func stand(at time: Double, isStruck: Bool) -> Bool {
        guard let next = fermatas.first, isScheduled, !isFree else { return false }
        let late = time - start - sounds(next) * tick
        if isStruck {
            guard stood > 0 else { return false }
            log.notice("fermata: the beat waited \(Int((self.stood * 1000).rounded())) ms at \(next)")
            (fermatas, stood) = (Array(fermatas.dropFirst()), 0)
            move(to: start + late)
            return true
        }
        guard late > -Self.before else { return false }
        // A key that came for it a little before has ended the fermata.
        let last = dues.map(begin).filter { $0 < next }.max() ?? 0, near = sounds(next) - min(reach / tick, (sounds(next) - sounds(last)) / 2)
        guard stood > 0 || !heard.contains(where: { $0.on > near }), stood < Self.stands else { (fermatas, stood) = (Array(fermatas.dropFirst()), 0); return false }
        stood += late + Self.before
        move(to: start + late + Self.before)
        return true
    }

    /// Judges nothing more for the keys that are down.
    func leave() {
        for index in dues.indices where dues[index].state == .held { dues[index].state = .done }
    }

    /// The points (green 1, yellow what is set, red 0) for all that has a colour, and how many that are: each key to press,
    /// each rest that a key was held or pressed in, and each wrong key that is a mistake of its own.
    var score: (points: Double, count: Int) { score(of: nil) }

    /// The same for what is shown.
    var scoreShown: (points: Double, count: Int) { score(of: nil, shown: true) }

    /// The same for one staff.
    func score(of staff: Int?, shown: Bool = false) -> (points: Double, count: Int) {
        if isPractice || isSkipped { return (0, 0) }
        // The notes that the first key found.
        if let seeking { return isDone && staff == nil ? (seeking.share * Double(steps.count), steps.count) : (0, 0) }
        func counts(_ other: Int) -> Bool { staff == nil || other == staff }
        let (additional, excused, spoiled) = mistakes
        let judged = dues.filter { counts($0.staff) && (!shown || isScored(at: Double(begin($0)))) }.compactMap { spoiled[$0.notes[0]] != nil ? .wrong : signed[$0.notes[0]]?.isAlone == true ? .right : marks[$0.notes[0]] }
            // To play nothing is no right answer: only a rest with a key in it counts.
            + rests.filter { counts($0.staff) && !excused.contains($0.note) && (!shown || isScored(at: Double(piece.notes[$0.note].start))) }.compactMap { marks[$0.note] }.filter { $0 != .right }
        let more = staff == nil ? expressed : Expression.Result()
        return (judged.reduce(Double(more.right)) { $0 + ($1 == .right ? 1 : $1 == .off ? Double(settings.yellow) / 100 : 0) }, judged.count + additional.filter { counts($0.staff) && (!shown || isScored(at: $0.tick)) }.count + more.count)
    }

    /// One mistake counts once: the wrong keys that were pressed neither for a missed note nor in a rest, and the rests
    /// that are red only for a key that was pressed for a missed note, as of the other hand. A wrong key
    /// was pressed for the nearest note missed, from a little before it until a beat (or what is set) after it. A note that came late
    /// after a wrong key is such a note, too: it counts as missed, and the key no more.
    /// `spoiled`: the note, and the key in its place.
    private var mistakes: (additional: [Extra], excused: Set<Int>, spoiled: [Int: Extra]) {
        guard !extras.isEmpty, !isOpenEnded else { return (others, [], [:]) }
        var additional = others, excused: Set<Int> = [], spoiled: [Int: Extra] = [:]
        // An ornament with wrong keys is one mistake, however many they are.
        for extra in extras { if let note = extra.ornament, spoiled[note] == nil { spoiled[note] = extra } }
        let far = Set(astray.keys.map { dues[$0].notes[0] })
        var missed = dues.filter { spoiled[$0.notes[0]] == nil && !far.contains($0.notes[0]) && (marks[$0.notes[0]] == .wrong || marks[$0.notes[0]] == .off && ($0.came < -$0.exact || $0.came > $0.last)) }
        /// How long after it a key still stands for a note. One that was struck, and lacks only its grace note, was missed by none but a key at the place of that; one without its ornament by none.
        func most(_ due: Due) -> Double { alone[due.notes[0]].map { $0.isGrace ? reach : -.infinity } ?? settings.mistakeBeats * Double(lapse) * tick }
        for extra in extras where extra.ornament == nil {
            let time = start + extra.after * tick
            let near = missed.indices.map { (index: $0, late: time - missed[$0].on, staff: missed[$0].staff == extra.staff ? 0 : 1) }
                .filter { $0.late >= -reach && $0.late < (missed[$0.index].tones.isEmpty ? most(missed[$0.index]) : missed[$0.index].late) }.min { (abs($0.late), $0.staff) < (abs($1.late), $1.staff) }
            if let near {
                spoiled[missed[near.index].notes[0]] = extra
                missed.remove(at: near.index)
                if let rest = extra.rest { excused.insert(rest) }
            } else if extra.rest == nil {
                additional.append(extra)
            }
        }
        return (additional, excused, spoiled)
    }

    // MARK: Chords close to one another

    /// What was struck of one chord at once, or one note after the other: its notes, and the place of the chord among `Tapping.positions`.
    private struct Chord { let positions: Int, dues: [Int] }
    @ObservationIgnored private var chords: [Chord] = []
    /// Keys that were struck beside those of a chord, in another octave.
    @ObservationIgnored private var doubled: [Int: Set<Int>] = [:]
    /// Notes of one tone in both hands whose keys were each taken for the other's.
    @ObservationIgnored private var crossed: [Int: Int] = [:]
    /// Notes of chords that lie elsewhere: how far the hand moved, in half steps of all fingers, and the nearest position.
    /// Of a bass note: how far it is from the one before, and that one (`from`).
    struct Far: Equatable { let near: [Int], least: Int, keys: [Int], moved: Int, isFirst: Bool, fault: Positions.Fault; let was: Mark?; var from: Int? }
    private(set) var astray: [Int: Far] = [:]
    /// So many notes had come, or were missed, when that was found.
    @ObservationIgnored private var looked = -1

    private func grouped() -> [Chord] {
        guard let tapping, tapping.isAnywhere, !tapping.positions.isEmpty else { return [] }
        let own = tapping.positions
        return own.indices.flatMap { index -> [Chord] in
            let end = index + 1 < own.count ? own[index + 1].tick : .max
            let all = dues.indices.filter { isAnywhere(dues[$0]) && own[index].staves.contains(dues[$0].staff) && begin(dues[$0]) >= own[index].tick && begin(dues[$0]) < end }
            guard let form = own[index].forms.first, !all.isEmpty else { return [] }
            let strikes = Dictionary(grouping: all) { begin(dues[$0]) }.sorted { $0.key < $1.key }.map(\.value)
            // Broken, it is one chord as well.
            return strikes[0].count < form.count ? [Chord(positions: index, dues: all)] : strikes.map { Chord(positions: index, dues: $0) }
        }
    }

    /// A key beside those of its chord: the last one that was begun and has this tone.
    private func double(_ key: Int, at time: Double? = nil) {
        guard let index = chords.lastIndex(where: { chord in chord.dues.contains { dues[$0].struck != nil || time.map { time in time > dues[chord.dues[0]].on - reach } == true } && chord.dues.contains { (dues[$0].key - key) % 12 == 0 } }) else { return }
        doubled[index, default: []].insert(key)
    }

    /// The notes of each chord whose position does not follow from the chord before, as that was played: `Positions.right`. The first one may lie anywhere, unless the page names its lowest note. After one that was not right
    /// the position on the page is right, too, in any octave; and as long as the hands are where the page has them, what it writes next.
    private func apart() -> [Int: Far] {
        guard let own = tapping?.positions else { return [:] }
        var out: [Int: Far] = [:], hands: [Int]?, isRight = true, page: [Int] = [], open: [[Int]] = [], last = -1
        for (index, chord) in chords.enumerated() {
            // In free tempo a chord counts once all of it was struck; with the beat, once nothing of it waits.
            guard isOpenEnded ? chord.dues.allSatisfy({ dues[$0].struck != nil }) : !chord.dues.contains(where: { dues[$0].state == .waiting }) else {
                if isOpenEnded { isRight = false; continue } else { break }
            }
            let struck = chord.dues.filter { dues[$0].struck != nil }, place = own[chord.positions], asked = Array(Set(chord.dues.map { dues[$0].key })).sorted()
            guard !struck.isEmpty else { isRight = false; continue }
            let keys = Set(struck.compactMap { dues[$0].struck }).union(doubled[index] ?? []), left = place.forms[0].count - Set(struck.map { dues[$0].key }).count
            func fits(_ form: [Int]) -> Bool { form.filter { !keys.contains($0) }.count <= left }
            func moved(_ form: [Int]) -> Int { hands.map { Positions.movement($0, form) } ?? 0 }
            var all = place.forms.flatMap { form in (-5...5).map { octave in form.map { $0 + 12 * octave } } }.filter { $0[0] >= 21 && $0.last! <= 108 }
            if let under = place.under, all.contains(where: { $0.last! < under }) { all.removeAll { $0.last! >= under } }
            var right = all
            if hands != nil {
                // The same chord once more, or one after a chord that did not come: only the nearest.
                right = Positions.right(all, after: hands!, last == index - 1 && chords[last].positions != chord.positions ? place.way : nil)
                let whole = asked.count == place.forms[0].count ? asked : place.forms.lazy.flatMap { form in (-5...5).map { octave in form.map { $0 + 12 * octave } } }.first { Set($0).isSuperset(of: asked) } ?? asked
                if !isRight {
                    // The same chord again is no new way.
                    if index > 0, own[chords[index - 1].positions].forms == place.forms { right = open } else { right += (-5...5).map { octave in whole.map { $0 + 12 * octave } } }
                } else if page.count == hands!.count, let by = zip(hands!, page).map({ $0 - $1 }).first, by % 12 == 0, zip(hands!, page).allSatisfy({ $0 - $1 == by }) { right.append(whole.map { $0 + by }) }
                page = whole
            } else {
                page = asked
                let named = place.isNamed ? all.filter { form in form.count == asked.count && (form[0] - asked[0]) % 12 == 0 && zip(form, asked).allSatisfy { $0 - $1 == form[0] - asked[0] } } : []
                if !named.isEmpty { right = named }
            }
            let lies = right.filter(fits).min { moved($0) < moved($1) }
            let sorted = keys.sorted(), before = hands ?? sorted, isBound = hands != nil || place.isNamed
            if lies == nil, isBound, let near = right.min(by: { Positions.movement(before, $0) < Positions.movement(before, $1) }) {
                let isMore = sorted.count > near.count
                let own = isMore ? Array(sorted.prefix(near.count)) : sorted, bass = place.way?.bass ?? 0
                let fault: Positions.Fault = hands == nil ? .start : Positions.movement(before, own) > Positions.movement(before, near) ? .far : bass != 0 && Positions.direction(before, own) == bass ? .along : bass == 0 && Positions.kept(before, own) == Positions.kept(before, near) ? .seventh : .shared
                for (number, due) in struck.enumerated() { out[due] = Far(near: near, least: Positions.movement(before, near), keys: sorted, moved: Positions.movement(before, own), isFirst: number == 0, fault: fault, was: astray[due]?.was ?? marks[dues[due].notes[0]]) }
            }
            (hands, isRight, open, last) = (lies ?? sorted, lies != nil || !isBound, right, index)
        }
        return out
    }

    /// The bass notes of the left hand that do not lie where a bass does (`BassLine`), each measured from the one before as that was played. The first one may begin in any octave up to G3. As the page goes on is right, too, on few keys where the page says that it is to be played, and
    /// after one that was not right also what follows from the last right one, and the key of the page. Where the one before did not come, nothing tells how far it is. By ear the tone alone is asked for.
    private func basses() -> [Int: Far] {
        guard let tapping, let left = tapping.basses, tapping.isAnywhere, !tapping.isByEar else { return [:] }
        let all = Dictionary(grouping: dues.indices.filter { isAnywhere(dues[$0]) }) { begin(dues[$0]) }, room = settings.room, moved = Room.moved
        let keys = room.isWhole ? 21...108 : room.range.lowerBound + moved - shift...room.range.upperBound + moved - shift
        let lift = lift, along = along(tapping.bass.map(\.key))
        var out: [Int: Far] = [:], last: (key: Int, page: Int)?, right: Int?
        for (tick, strokes) in all.sorted(by: { $0.key < $1.key }) {
            let own = strokes.filter { dues[$0].staff == 1 }.sorted { dues[$0].key < dues[$1].key }
            guard let first = own.first, left != .alone || own.count == 1 else { continue }
            guard let key = dues[first].struck else {
                if dues[first].state == .waiting, !isOpenEnded { break }
                (last, right) = (nil, nil)
                continue
            }
            let page = dues[first].key, struck = own.filter { dues[$0].struck != nil }
            // What is struck with it, and the tune that the app plays over it.
            let others = dues.indices.filter { $0 != first && begin(dues[$0]) == tick }.compactMap { dues[$0].struck } + tapping.bass.filter { $0.start <= tick && $0.end > tick && $0.key > page }.map { $0.key + along }
            let most = (others.min() ?? 128) - 1, top = left == .chord ? most : min(max(BassLine.top, page + lift), most)
            var fits = BassLine.right(page, after: last?.key, upTo: top, on: keys) + (lift == 0 ? [] : [page + lift])
            if let last {
                fits += [last.key + page - last.page]
                if last.key != right { fits += [page] + (right.map { BassLine.right(page, after: $0, upTo: top, on: keys) } ?? []) }
            }
            fits = fits.filter { $0 <= top && keys.contains($0) && ($0 - page) % 12 == 0 }
            let from = last?.key ?? key
            // On so few keys that none of them is low enough each octave is right.
            if !fits.isEmpty, !fits.contains(key), let near = fits.min(by: { abs($0 - from) < abs($1 - from) }) {
                let far = abs(key - from), fault: Positions.Fault = key > most ? .over : key > top ? .high : far == 10 || far == 11 ? .leap : .wide
                for (number, due) in struck.enumerated() {
                    out[due] = Far(near: own.map { dues[$0].key + near - page }, least: abs(near - from), keys: struck.compactMap { dues[$0].struck }.sorted(), moved: far, isFirst: number == 0, fault: fault, was: astray[due]?.was ?? marks[dues[due].notes[0]], from: last?.key)
                }
            } else { right = key }
            last = (key, page)
        }
        return out
    }

    /// The notes that are right, but not where they belong: chords that do not follow from the one before, and bass notes.
    private func far() -> [Int: Far] { apart().merging(basses()) { own, _ in own } }

    /// Marks the chords that lie elsewhere; one that was taken for such, before all its keys had come, has its colour again.
    private func lookAtChords() {
        guard !chords.isEmpty || tapping?.basses != nil, !isOpenEnded else { return }
        let old = astray, met = dues.reduce(0) { $0 + ($1.state == .waiting ? 0 : 1) } + doubled.values.reduce(0) { $0 + $1.count }
        // It is asked with every look at the clock.
        if met != looked { (astray, looked) = (far(), met) }
        for (due, own) in old where astray[due] == nil { set(due, dues[due].isShort ? .off : own.was ?? .right) }
        for due in astray.keys.sorted() where marks[dues[due].notes[0]] != .wrong || old[due] == nil {
            set(due, .wrong)
            if let own = astray[due], own.isFirst { log.notice("not in position, \("\(own.fault)", privacy: .public), \(self.place(due), privacy: .public): \(own.keys, privacy: .public), \(own.moved) half steps; \(own.near, privacy: .public) is \(own.least)") }
        }
    }

    // MARK: Expression, and to hear it again

    /// A key as it was played, from tick to tick.
    struct Heard { let key: Int, velocity: Int, on: Double; var off: Double? }
    @ObservationIgnored private(set) var heard: [Heard] = []
    /// The right pedal, in ticks.
    @ObservationIgnored private(set) var pedals: [(tick: Double, down: Bool)] = []
    /// What counts of the loudness and the pedal.
    @ObservationIgnored private(set) var expressed = Expression.Result()
    /// By note, what of it did not come there. `isAlone`: apart from that the note was right; it is yellow, and costs no more than what is counted above.
    @ObservationIgnored private var signed: [Int: (misses: [Expression.Miss], isAlone: Bool)] = [:]

    /// Keeps a key or the pedal as it was moved.
    func keep(_ key: Int, _ down: Bool, _ velocity: Int, at time: Double) {
        let now = (time - start) / tick
        // Struck again, it ends what it still held.
        if let index = heard.lastIndex(where: { $0.key == key && $0.off == nil }) { heard[index].off = now }
        if let index = presses.lastIndex(where: { $0.pressed == key && $0.end == nil }) { presses[index].end = written(now) }
        if down { heard.append(Heard(key: key, velocity: velocity, on: now)) }
    }
    /// Keeps what the page shows of a key where it shows only what was struck: for which note, or else how right it was.
    func add(press pressed: Int, at time: Double, for due: Int? = nil, as mark: Mark? = nil) {
        if isAfloat { tell(pressed - shift, at: time) }
        // After the last note that was looked for no key belongs to it any more.
        guard let tapping, tapping.isByEar, !isSought || !isDone || mark != nil else { return }
        // Any key stands where the rhythm stands.
        let key = tapping.split == nil ? pressed : own(pressed, at: time), staves = hand.map { [$0] } ?? Set(piece.notes.filter { $0.key > 0 }.map(\.staff))
        let staff = staves.count == 1 ? staves.first! : tapping.isAnywhere ? key >= 60 ? 0 : 1 : due.map { dues[$0].staff } ?? (Double(key) >= border ? 0 : 1)
        presses.append(Press(pressed: pressed, key: key, staff: staff, tick: max(0, written((time - start) / tick)), time: time, end: nil, note: due.map { dues[$0].notes[0] }, mark: mark))
    }
    /// The keys that are down sound no longer.
    func letGo(at time: Double) { for index in presses.indices where presses[index].end == nil { presses[index].end = max(presses[index].tick, written((time - start) / tick)) }; for index in heard.indices where heard[index].off == nil { heard[index].off = max(heard[index].on, (time - start) / tick) } }
    func keep(pedal down: Bool, at time: Double) {
        pedals.append(((time - start) / tick, down))
        if !down { for index in under.indices where under[index].isRinging { (under[index].off, under[index].isRinging) = (time, false) } }
        for index in dues.indices {
            let due = dues[index]
            if !down, due.isRinging { end(index, at: time) }
            // After the key came up there is nothing left to hold.
            if down, due.isShort, due.pedal == nil, let lasted = due.lasted, time < due.off, time - due.pressed - Double(lasted) / 1000 < reach { (dues[index].pedal, dues[index].sounded) = (.downLate, time - due.pressed) }
        }
    }

    /// The keys as they sounded, in seconds from the first one: with the pedal, until it came up.
    var recording: [Sheet.Sounding] {
        guard let first = heard.map(\.on).min() else { return [] }
        let last = sounds(piece.ticks)
        return heard.map { key in
            var off = key.off ?? max(last, key.on + 240)
            if pedals.last(where: { $0.tick <= off })?.down == true { off = pedals.first { $0.tick > off && !$0.down }?.tick ?? max(off, last) }
            return Sheet.Sounding(key: key.key, on: (key.on - first) * tick, off: (off - first) * tick, velocity: key.velocity)
        }
    }

    /// The same as it is written, in the key and with the swing that it is played in.
    var written: [Sheet.Sounding] {
        let own = piece.notes.indices.filter { piece.notes[$0].key > 0 && piece.notes[$0].end > piece.notes[$0].start && isPlayed($0) }.map { piece.notes[$0] }
        guard let first = own.map(\.start).min() else { return [] }
        return own.map { Sheet.Sounding(key: $0.key + shift + lift, on: (sounds($0.start) - sounds(first)) * pace, off: (sounds($0.end) - sounds(first)) * pace) }
    }

    /// Its notes for the test keyboard, with the loudness that is asked for; a log line holds about 1,000 characters.
    func tell(_ notes: [Piece.Note], _ asked: ((_ staff: Int, _ tick: Int) -> Double?)? = nil) {
        let lift = lift
        for first in stride(from: 0, to: notes.count, by: 50) {
            let part = notes[first..<min(first + 50, notes.count)].flatMap { note -> [String] in
                let on = sounds(note.start) + rolls(note) / tick, off = sounds(note.end)
                let level = asked?(note.staff, note.start).map { ":\(Int($0.rounded()))" } ?? "", end = note.touch == .staccato ? (on + off) / 2 : off
                @MainActor func time(_ ticks: Double) -> Double { start + ticks * tick }
                @MainActor func ticks(_ time: Double) -> Int { Int(((time - start) / tick).rounded()) }
                guard note.key > 0 else { return ["0:\(ticks(time(on))):\(ticks(time(end))):\(note.staff)" + level] }
                return adorned([(note.key + shift + lift, time(on), time(end))]).map { "\($0.key):\(ticks($0.on)):\(ticks($0.off)):\(note.staff)" + level }
            }.joined(separator: " ")
            log.debug("notes start=\(self.start) tick=\(self.tick) \(part, privacy: .public)")
        }
    }

    /// What is said of the loudness and the pedal when it is over, and how much harder than usual the keys were struck on the whole.
    func express(touch: Double) -> (text: String?, touch: Double?) {
        let options = settings.options
        let accents = tapping?.accents ?? []
        guard options.tells, tapping == nil || !accents.isEmpty, !isOverruled, !isOpenEnded else { return (nil, nil) }
        let strokes = dues.filter { $0.velocity > 0 && $0.after != nil }.map { Expression.Stroke(tick: begin($0), key: $0.key, staff: $0.staff, velocity: $0.velocity, isAccented: $0.notes.contains { piece.notes[$0].marks.contains(.accent) }) }
        var words: [String] = []
        expressed = Expression.Result()
        func say(_ judged: Options.Judged, _ result: @autoclosure () -> Expression.Result) {
            guard judged != .no else { return }
            let result = result()
            words.append(result.text)
            if judged == .counted {
                (expressed.right, expressed.count) = (expressed.right + result.right, expressed.count + result.count)
                result.missed.forEach(show)
            }
        }
        // By the measure of the accents in Scales and exercises.
        if !accents.isEmpty {
            loudness = Expression.accents(strokes, at: accents, least: Double(settings.strict.loudness) / 3)
            say(options.dynamics, loudness)
            return (words.first, nil)
        }
        // Where the piece says nothing of it, nothing is said here.
        if let shade, shade.shape.isVoice {
            loudness = Expression.voice(strokes, top: shade.shape == .top, bar: piece.bar, least: strict?.voice ?? options.melodyLeast)
            say(options.dynamics, loudness)
        } else if piece.hasLevels {
            loudness = Expression.dynamics(piece.signs, strokes, ticks: piece.ticks, touch: touch, strict.map { Expression.Fine(level: Double($0.level) / 10, change: Double($0.change) / 100) } ?? Expression.Fine())
            say(options.dynamics, loudness)
        }
        if options.dynamics != .no, accent == 0, let text = Expression.accents(strokes) { words.append(text) }
        say(options.melody, Expression.melody(strokes, begins: piece.begins, least: options.melodyLeast))
        let struck = Dictionary(grouping: dues.filter { $0.after != nil }, by: begin).mapValues { $0.map(\.came).min()! }
        if strict != nil, piece.signs.contains(where: { $0.kind == .down }) {
            say(options.pedal, Expression.joins(piece.signs, pedals, struck: Dictionary(uniqueKeysWithValues: struck.map { ($0, Double($0) + $1 / tick) }), second: 1 / tick))
        } else { say(options.pedal, Expression.pedal(piece.signs, pedals, notes: piece.notes, second: 1 / tick)) }
        return (words.isEmpty ? nil : words.joined(separator: " · "), options.dynamics == .no ? nil : Expression.touch(piece.signs, strokes, ticks: piece.ticks))
    }

    /// What fails a run is seen on the page: at the first note from there on, or else the last one before.
    private func show(_ miss: Expression.Miss) {
        let own = dues.filter { due in miss.staff.map { $0 == due.staff } ?? true }
        guard let due = own.filter({ begin($0) >= miss.tick }).min(by: { begin($0) < begin($1) }) ?? own.max(by: { begin($0) < begin($1) }), case let note = due.notes[0] else { return }
        signed[note] = ((signed[note]?.misses ?? []) + [miss], signed[note]?.isAlone ?? (marks[note] == .right))
        if marks[note] == .right { due.notes.forEach { marks[$0] = .off } }
    }

    // MARK: Evenness

    /// What is judged of each note against its neighbours, and on which notes the accents are; nothing in reading.
    let strict: Strict?
    let accent: Int
    /// The loudness that the app asks for, and how that went.
    let shade: Shade?
    @ObservationIgnored private(set) var loudness = Expression.Result()
    /// The off-beats of a swung exercise that were played even, by note.
    @ObservationIgnored private var straight: Set<Int> = []
    /// What was uneven, by note.
    private(set) var faults: [Int: [Evenness.Fault]] = [:]
    /// By how much, in words.
    @ObservationIgnored private var amounts: [Int: [Evenness.Fault: String]] = [:]
    /// The whole of it, when it is over.
    @ObservationIgnored private(set) var evenly: Evenness?

    private var strokes: [Evenness.Stroke] {
        let asked = settings.options.dynamics == .no || piece.signs.isEmpty ? nil : Expression.asked(piece.signs, ticks: piece.ticks)
        let every = accent == 0 ? [:] : Dictionary(uniqueKeysWithValues: Set(dues.map(begin)).sorted().enumerated().map { ($1, $0) })
        let struck = dues.indices.filter { dues[$0].after != nil && !dues[$0].rolled && marks[dues[$0].notes[0]] != .wrong && piece.notes[dues[$0].notes[0]].touch != .ornament }
        // Swing is not the same with everyone: what counts is that it stays the same.
        let offs = struck.filter { swung.isOffBeat(begin(dues[$0])) }.map { dues[$0].came }, own = offs.count < 3 ? 0 : Evenness.median(offs)
        return struck.map {
            let due = dues[$0], at = begin(due), beat = pulses[at]
            return Evenness.Stroke(id: $0, staff: due.staff, at: sounds(at) * tick, after: due.came - (swung.isOffBeat(at) ? own : 0), velocity: due.velocity, beat: beat.number, place: Double(at - beat.start) / Double(beat.length),
                                   asked: asked?(due.staff, at), isAccented: accent > 0 && every[at]! % accent == 0, isMarked: accent == 0 && due.notes.contains { piece.notes[$0].marks.contains(.accent) })
        }
    }

    private func blame(_ even: Evenness, at time: Double? = nil, _ strokes: [Evenness.Stroke]) {
        for stroke in strokes where time == nil || stroke.at == time {
            for note in dues[stroke.id].notes {
                (faults[note], amounts[note]) = (even.faults[stroke.id], even.amounts[stroke.id])
                if faults[note] != nil, marks[note] == .right { marks[note] = .off }
            }
        }
    }

    /// A note is compared once so many have followed it in its hand.
    private func compare(_ due: Int) {
        guard let strict else { return }
        let own = strokes.filter { $0.staff == dues[due].staff }, moments = Set(own.map(\.at)).sorted().suffix(2 * Evenness.around + 1)
        guard moments.count > Evenness.around else { return }
        let recent = own.filter { $0.at >= moments.first! }
        blame(Evenness(recent, strict, timing: Double(settings.timing) / 1000, isOver: false, asksLoudness: settings.options.dynamics == .counted), at: moments[moments.endIndex - 1 - Evenness.around], recent)
    }

    /// The part of its pair that a note on the off-beat had before it.
    private func share(_ own: Swung.Pairs, _ late: Double) -> Double { own.share + late / (Double(own.length) * tick) }

    /// Whether the page is swung and it was played even. One off-beat says little, with good pianists, too: the middle one of all does, from so
    /// many on as the tempo asks for, each against the middle one of the notes on the beat.
    private func findStraight() {
        for due in evenOffBeats {
            straight.formUnion(dues[due].notes)
            if marks[dues[due].notes[0]] == .right { set(due, .off) }
        }
    }
    private var evenOffBeats: [Int] {
        guard settings.judgeTiming, !piece.swings.isEmpty else { return [] }
        var all: [Int] = []
        let played = Dictionary(grouping: dues.indices.filter { dues[$0].after != nil && dues[$0].tones.isEmpty && !dues[$0].rolled && marks[dues[$0].notes[0]] != .wrong }) { begin(dues[$0]) }
        for own in Dictionary(swung.pairs.map { ($0.length, $0) }, uniquingKeysWith: { first, _ in first }).values where own.length > 0 {
            var beats: [Double] = [], offs: [(late: Double, dues: [Int])] = []
            for (tick, dues) in played {
                guard let place = swung.place(tick), place.own.length == own.length else { continue }
                let late = Evenness.median(dues.map { self.dues[$0].came })
                if place.isOffBeat { offs.append((late, dues)) } else { beats.append(late) }
            }
            let late = beats.count < 3 ? 0 : Evenness.median(beats)
            offs = offs.map { ($0.late - late, $0.dues) }
            let near = offs.map(\.late).filter { share(own, $0) > Piece.Swing.least }
            guard let border = Piece.Swing.border(60 / (Double(own.length) * tick), of: offs.count), 2 * near.count >= offs.count, share(own, Evenness.median(near)) < border else { continue }
            all += offs.filter { share(own, $0.late) < border }.flatMap(\.dues)
        }
        return all
    }

    /// What follows from an even off-beat is no further mistake: the note before it ends with it, and it lasts longer itself.
    private func excuseLengths() {
        guard !piece.swings.isEmpty else { return }
        for index in dues.indices where dues[index].after != nil && (straight.contains(dues[index].notes[0]) || isStraight(dues[index])) {
            let own = dues[index]
            func excuse(_ due: Int) {
                (dues[due].isShort, dues[due].isLong) = (false, false)
                if marks[dues[due].notes[0]] == .off, isTimely(dues[due]), !straight.contains(dues[due].notes[0]) { set(due, .right) }
            }
            if own.isLong, own.pedal == nil, let lasted = own.lasted, Double(lasted) / 1000 + own.came <= own.held.upperBound { excuse(index) }
            for due in dues.indices where dues[due].isShort && dues[due].pedal == nil && dues[due].staff == own.staff && abs(dues[due].off - own.on) < 0.001 {
                let before = dues[due], gap = before.off - before.on - before.held.lowerBound
                if let lasted = before.lasted, before.pressed + Double(lasted) / 1000 >= own.pressed - gap - 0.001 { excuse(due) }
            }
        }
    }

    /// One off-beat by itself that is too early, nearer to an even one than to a swung one.
    private func isStraight(_ due: Due) -> Bool {
        guard !piece.swings.isEmpty, due.came < 0, let own = swung.offBeat(begin(due)) else { return false }
        return (Piece.Swing.least..<(0.5 + own.share) / 2).contains(share(own, due.came))
    }

    /// It is over: all of it, once, with what shows only on the whole.
    func judge() {
        guard !isJudged else { return }
        isJudged = true
        findStraight()
        excuseLengths()
        feel()
        guard let strict else { return }
        let own = strokes, even = Evenness(own, strict, timing: Double(settings.timing) / 1000, asksLoudness: settings.options.dynamics == .counted)
        blame(even, own)
        evenly = even
    }

    // MARK: The style of a rhythm that is free

    /// `kind`: the style that was asked for; none where the player chooses. Then the song has two parts in turns, one of them `isOther`: each keeps its style, and they are not the same.
    struct Feel { let from: Int, to: Int; var kind: Style.Kind?, isOther = false, metre = Style.Metre.four }
    /// What was heard there: the style that comes nearest, whether it is the one that is right, and the bars that were in it. `kept`: the style that this part had before.
    /// `from`, `to`: its bars, from 1 on.
    struct Felt { let asked: Style.Kind?, heard: Style.Kind?, isRight: Bool, right: Int, count: Int, kept: Style.Kind?, from: Int, to: Int }
    @ObservationIgnored private(set) var felt: [Felt] = []

    /// Each bar in which something is due counts once more for its rhythm, as much as its notes.
    private func feel() {
        guard let feels = tapping?.feels, !feels.isEmpty, tick > 0 else { return }
        (felt, expressed) = ([], Expression.Result())
        let second = 1 / tick, slack = max(60, min(110, Double(settings.timing) / 1000 * second)), swing = Piece.Swing.share(Double(tempo))
        var chosen: [Bool: Style.Kind] = [:]
        for feel in feels {
            let begins = bars.filter { $0 >= feel.from && $0 < feel.to }, ends = begins.map { begin in bars.first { $0 > begin } ?? piece.ticks }
            // A bar has the strokes from a little before it on.
            let struck = zip(begins, ends).map { from, to in
                let own = heard.filter { $0.on >= sounds(from) - slack && $0.on < sounds(to) - slack }.map { (key: $0.key, on: $0.on - sounds(from)) }
                return Style.moments(own, second: second)
            }
            let asked = zip(begins, ends).map { from, to in dues.filter { begin($0) < to && begin($0) >= from }.count }
            // Before the first chord nothing has to be played, and a chord that goes on has a rhythm, too.
            let first = asked.firstIndex { $0 > 0 } ?? 0, open = Array(struck.indices.dropFirst(first)), near = Style.heard(open.map { struck[$0] }, in: feel.metre, swing: swing, slack: slack)
            let best = near.max { $0.value.whole < $1.value.whole }, kept = feel.kind == nil ? chosen[feel.isOther] : nil, asks = feel.kind ?? kept
            let own = asks.flatMap { near[$0] } ?? best?.value, name = asks ?? best?.key
            let isNearest = asks == nil || (best?.value.whole ?? 0) - (own?.whole ?? 0) < Style.margin, isNew = feel.kind != nil || name != chosen[!feel.isOther]
            let isRight = (own?.whole ?? 0) >= Style.least && isNearest && isNew
            let right = isRight ? own!.bars.filter { $0 >= Style.least - 0.1 }.count : 0
            if feel.kind == nil, isRight { chosen[feel.isOther] = name }
            let place = bars.firstIndex { $0 >= feel.from } ?? 0
            felt.append(Felt(asked: feel.kind, heard: best.flatMap { $0.value.whole >= Style.least ? $0.key : nil }, isRight: isRight, right: right, count: open.count, kept: kept, from: place + 1, to: place + begins.count))
            let weight = 2
            (expressed.right, expressed.count) = (expressed.right + weight * right, expressed.count + weight * open.count)
        }
    }

    /// What is said of it: "Rock right · Country: that was more like Rock".
    var feeling: String? {
        guard !felt.isEmpty else { return nil }
        return felt.enumerated().map { number, own in
            if let asked = own.asked { return asked.rawValue + (own.isRight ? own.right == own.count ? " right" : " right in \(own.right) of \(own.count) bars" : own.heard.map { $0 == asked ? ": not steady" : ": more like \($0.rawValue)" } ?? ": not heard") }
            let place = "\(number == 0 ? "Bars" : "bars") \(own.from) to \(own.to)"
            guard let heard = own.heard else { return place + ": no style that the app knows" }
            return place + ": \((own.isRight ? own.kept : nil)?.rawValue ?? heard.rawValue)" + (own.isRight ? "" : own.kept.map { ", it was \($0.rawValue) before" } ?? " again, it has to be another one")
        }.joined(separator: " · ")
    }

    @ObservationIgnored private var isJudged = false
    /// The player said that the app was wrong. `others`: what was marked where no note is, or that something was wrong and not where.
    @ObservationIgnored private var isOverruled = false
    @ObservationIgnored private var others: [Extra] = []

    /// From here on it is as the player says: all of it right, or wrong where the marks are.
    func overrule(_ mine: OwnVerdict.Mine) {
        (isOverruled, evenly, faults) = (true, nil, [:])
        (expressed.right, loudness.right) = (expressed.count, loudness.count)
        if mine.isCorrect {
            extras = []
            for index in dues.indices { set(index, .right) }
            for rest in rests { marks[rest.note] = .right }
            return
        }
        for place in mine.marks {
            if let due = dues.firstIndex(where: { place.note.map($0.notes.contains) == true }) { set(due, .wrong) } else if let rest = rests.first(where: { $0.note == place.note }) { marks[rest.note] = .wrong } else {
                others.append(Extra(key: 0, staff: place.staff, tick: Double(place.tick), after: Double(place.tick), rest: nil))
            }
        }
        // In no bar.
        if mine.marks.isEmpty { others = [Extra(key: 0, staff: 0, tick: -1, after: -1, rest: nil)] }
    }

    /// The part of the notes that were compared and even.
    var evenShare: Double? {
        guard evenly != nil else { return nil }
        let all = strokes.count
        return all < 8 ? nil : Double(all - (evenly?.faults.count ?? 0)) / Double(all)
    }

    /// Nothing wrong, nothing uneven, and the loudness as it is asked for.
    var isClean: Bool { hasAll && evenly?.isClean != false }

    private var hasAll: Bool { next == nil && !dues.isEmpty && wrong == 0 && !isYellow() && expressed.right == expressed.count }

    /// What is certain shortly before its end, whatever becomes of the keys that are still down: that it is clean, and how much of it is right at least. Nothing while a note is still to come.
    var certain: (isClean: Bool, share: Double)? {
        guard next == nil, !dues.isEmpty else { return nil }
        let options = settings.options, score = score, open = dues.filter { isOpen($0) && marks[$0.notes[0]] != .wrong }.count
        // What is counted of loudness and pedal shows only on the whole.
        let isClean = wrong == 0 && !isYellow(withOpen: true) && ![options.dynamics, options.melody, options.pedal].contains(.counted) && evenOffBeats.isEmpty
            && strict.map { Evenness(strokes, $0, timing: Double(settings.timing) / 1000, asksLoudness: false).isClean } != false
        return (isClean, score.count == 0 ? 1 : max(0, score.points - Double(open)) / Double(score.count))
    }

    /// Yellow for its time or its length. A melody stands out of what the same hand plays below it: how loud each note may be is judged there.
    private func isOff(_ note: Int) -> Bool { marks[note] == .off && signed[note]?.isAlone != true && faults[note].map { !Set($0).isSubset(of: [.loud, .soft]) } ?? true }
    /// More of them than may be. `withOpen`: also if each key that is still down comes up at the wrong time.
    private func isYellow(withOpen: Bool = false) -> Bool {
        func areFew(_ dues: [Due]) -> Bool { 100 * dues.filter { isOff($0.notes[0]) || withOpen && isOpen($0) }.count <= settings.strict.offs * dues.count }
        // In Technique what is held while the others play is few among them: it counts by itself, too.
        return !areFew(dues) || isByHand && !areFew(dues.filter(\.isUnder))
    }

    /// What kept it from being clean, in words for the page and the log, wrong notes first; nothing if it was clean. `isPerfect`: all that is not green counts. `bar`: how the bar at a tick is called.
    func flaws(isPerfect: Bool = false, _ bar: (Double) -> String?) -> [String] {
        guard isPerfect || !isClean else { return [] }
        let all = reasons.filter { own in
            guard !isPerfect, own.mark == .off, let note = own.note else { return true }
            return signed[note] != nil || isOff(note) && (isYellow() || evenly?.isClean == false) || faults[note] != nil && evenly?.isClean == false
        }.sorted { ($0.mark == .wrong ? 0 : 1, $0.tick) < ($1.mark == .wrong ? 0 : 1, $1.tick) }
        // The same in both hands is said once.
        // By ear the keys on the page say what was right and wrong. Only what was not struck is not seen there: its number is told, neither its name nor its place.
        if tapping?.isByEar == true {
            let missed = all.filter { $0.note != nil && $0.slips.contains(.missed) }.count
            return missed == 0 ? [] : ["\(missed) note\(missed == 1 ? "" : "s") missed"]
        }
        func said(_ own: Reason) -> String? {
            // Of a key that belongs to the symbol, where only its bass note is asked for, that is the reason.
            if let extra = own.extra, let chord = chordal(extra), let name = own.info.first?.prefix(while: { $0 != " " }) { return "\(name) belongs to \(chord), and only the bass note is asked for" }
            return own.info.first?.components(separatedBy: ", ").prefix(2).joined(separator: ", ")
        }
        let told = all.map { own in [bar(own.tick), said(own)].compactMap { $0 }.joined(separator: ": ") }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return told + (next == nil ? [] : ["not played to its end"]) + (told.isEmpty ? evenly?.problems ?? [] : [])
    }
    /// The same as the page has room for: the first two, or where many were uneven the first one and what they have in common.
    func flaw(isPerfect: Bool = false, _ bar: (Double) -> String?) -> String? {
        let all = flaws(isPerfect: isPerfect, bar), whole = evenly?.problems ?? []
        guard all.count > 2 else { return all.isEmpty ? nil : all.joined(separator: "; ") }
        return whole.isEmpty ? "\(all[0]); \(all[1]); \(all.count - 2) more" : "\(all[0]); in all \(whole.prefix(2).joined(separator: ", "))"
    }
    /// "bar 2 of 4": the page of an exercise has no numbers.
    func bar(at tick: Double) -> String? {
        let count = bars.count - 1
        return count < 2 ? nil : "bar \(min(count, max(1, bars.lastIndex { Double($0) <= tick }.map { $0 + 1 } ?? 1))) of \(count)"
    }

    /// Notes missed or played wrong, and other keys pressed.
    var wrong: Int {
        let (additional, excused, spoiled) = mistakes
        return dues.filter { marks[$0.notes[0]] == .wrong || spoiled[$0.notes[0]] != nil }.count + rests.filter { marks[$0.note] == .wrong && !excused.contains($0.note) }.count + additional.count
    }

    /// What was wrong with a note: what the hand did, for the sign beside it. `isSign`: the written letter, with another sign.
    enum Slip: Hashable {
        case early, late, even, short, long, downLate, upEarly, upLate, key(String, isSign: Bool), missed, bare(String), far(Positions.Fault), rest, apart, loud, soft, extra, wrong

        var words: String {
            switch self {
            case .early: "early"
            case .late: "late"
            case .even: "even, not swung"
            case .short: "short"
            case .long: "long"
            case .downLate: "pedal down late"
            case .upEarly: "pedal up early"
            case .upLate: "pedal up late"
            case .key(let name, _): "played \(name)"
            case .missed: "missed"
            case .bare(let name): "without its \(name)"
            case .far(let fault): switch fault { case .far: "not the nearest position"; case .along: "with the bass, not against it"; case .seventh: "seventh not down"; case .shared: "shared note not kept"; case .start: "not from the note named"; case .leap: "a seventh from the bass note before"; case .wide: "over an octave from the bass note before"; case .high: "too high for the bass"; case .over: "not the lowest note" }
            case .rest: "held into rest"
            case .apart: "not together"
            case .loud: "loud"
            case .soft: "soft"
            case .extra: "extra"
            case .wrong: "wrong key"
            }
        }
    }
    /// `info`: the same in a sentence, with what was measured, for each slip.
    struct Reason {
        let note: Int?, staff: Int, tick: Double, mark: Mark, slips: [Slip], info: [String]
        var extra: Extra?
        var words: [String] { slips.map(\.words) }
    }

    /// A key as the page writes it nearest to there; one that it does not have, as its key writes it.
    func written(_ key: Int, near tick: Double) -> Written {
        paper[key % 12]?.min { (abs($0.tick - tick), abs($0.note.key - key)) < (abs($1.tick - tick), abs($1.note.key - key)) }.flatMap { Written(key: key, letter: $0.note.letter) } ?? piece.key.written(key).note
    }
    @ObservationIgnored private lazy var paper: [Int: [(tick: Double, note: Written)]] = Dictionary(grouping: zip(piece.notes, piece.written).compactMap { note, own in own.map { (tick: Double(note.start), note: $0) } }) { $0.note.key % 12 }

    /// Why each note is yellow or red, each wrong key, and each rest that was not kept.
    var reasons: [Reason] {
        if isPractice { return [] }
        let (additional, _, spoiled) = mistakes
        // A key by the name of what is pressed, also where another key is played than written; a note by its name on the page.
        let played = target ?? piece.key
        func name(_ note: Written, _ other: Written? = nil, in tone: MusicKey) -> String {
            note.name + (note.alter == 0 && (OwnChords.sign(note.step, tone.sharps) != 0 || note.step == other?.step && note != other) ? "♮" : "")
        }
        /// As it is pressed: the page's note, moved along the line of fifths.
        func pressed(_ note: Written) -> Written {
            let (step, _) = Music.along(Music.letters[note.letter], note.alter, played.sharps - piece.key.sharps)
            return shift == 0 ? note : Written(key: note.key + shift, letter: Music.letters.firstIndex(of: step)!) ?? played.written(note.key + shift).note
        }
        func name(_ key: Int, at tick: Double, for wanted: Int? = nil) -> String { name(pressed(written(key, near: tick)), wanted.map { pressed(written($0, near: tick)) }, in: played) }
        /// One that an ornament goes to: on the letter beside its note, or two letters away.
        func beside(_ key: Int, _ wanted: Int, at tick: Double) -> String {
            let own = written(wanted, near: tick), way = (key - wanted).signum() * (abs(key - wanted) > 2 ? 2 : 1)
            return name(pressed(Written(key: key, letter: (own.letter + way + 7) % 7) ?? written(key, near: tick)), pressed(own), in: played)
        }
        func ms(_ seconds: Double) -> String { "\(Int((abs(seconds) * 1000).rounded())) ms" }
        func percent(_ share: Double) -> String { "\(Int((100 * share).rounded()))%" }
        var all: [Reason] = [], told: Set<Double> = []
        for (index, due) in dues.enumerated() {
            let note = due.notes[0], at = Double(piece.notes[note].start), extra = spoiled[note], own = faults[note] ?? [], amounts = amounts[note] ?? [:], whole = due.length
            guard let mark = marks[note], mark != .right else { continue }
            // Where any key counts, its name says nothing.
            var slips: [Slip] = [], info: [String] = [], page = due.tones.isEmpty ? name(written(due.key, near: at), in: piece.key) : Set(due.notes.map { piece.notes[$0].key }).sorted().map { name(written($0, near: at), in: piece.key) }.joined(separator: " or "), before = tapping?.split == nil ? page + " " : ""
            func say(_ slip: Slip, _ words: String) { if !slips.contains(slip) { slips.append(slip); info.append(before.isEmpty ? words.prefix(1).uppercased() + words.dropFirst() : before + words) } }
            if let far = astray[index] {
                slips = [.far(far.fault)]
                // Of the whole chord once.
                func names(_ keys: [Int]) -> String { keys.map { name($0, at: at) }.joined(separator: " ") }
                let own = names(far.keys), by = far.near.count == far.keys.count ? far.keys[0] - far.near[0] : 0, isShifted = by != 0 && zip(far.keys, far.near).allSatisfy { $0 - $1 == by }
                func placed(_ keys: [Int]) -> String { keys.map { name($0, at: at) + "\(written($0, near: at).step / 7)" }.joined(separator: " ") }
                let before = far.from.map { placed([$0]) } ?? ""
                if far.isFirst { info = [(far.keys.count == 1 ? "The right note, but " : "The right notes, but ") + {
                    switch far.fault {
                    case .far: "not the position nearest to the chord before: \(names(far.near)) is \(Self.steps(far.least)) away, \(isShifted ? "\(Self.steps(abs(by) / 12, "octave")) \(by > 0 ? "higher" : "lower") it is" : own) \(far.moved)"
                    case .along: "the hand went with the bass, in octaves or fifths beside it. Against the bass it is \(names(far.near)), not \(own)"
                    case .seventh: "of two equally near positions the one in which the seventh goes down is right: \(names(far.near)), not \(own)"
                    case .shared: "a note that both chords have left its place: \(names(far.near)) keeps it, \(own) does not"
                    case .start: "it begins from \(name(far.near[0], at: at)) up, as the page says: \(names(far.near)), not \(own)"
                    case .leap: "\(placed([far.keys[0]])) is a seventh from the bass note before, \(before). \(placed(far.near)) is \(Self.steps(far.least)) away"
                    case .wide: "\(placed([far.keys[0]])) is more than an octave from the bass note before, \(before). \(placed(far.near)) is \(Self.steps(far.least)) away"
                    case .high: "too high for a bass note: G3 is the highest. \(placed(far.near)) is right"
                    case .over: "the bass note is the lowest of all. \(placed(far.near)) is right, not \(placed(far.keys))"
                    }
                }()] }
            } else if mark == .wrong, let own = alone[note] {
                // The key below only closes a trill.
                let sign = ornaments.first { $0.due == index }?.sign, keys = own.keys.filter { own.isGrace || sign?.order != .ending || sign?.above.contains($0) == true }.sorted().map { own.isGrace ? name($0, at: at, for: due.key) : beside($0, due.key, at: at) }
                say(.bare(own.name), "without its \(own.name)" + (own.needs > 1 ? ", which strikes it again and again" : own.isGrace ? " \(keys.joined(separator: " "))" : ", which goes to \(keys.joined(separator: " or "))"))
            } else if mark == .wrong, extra?.ornament != nil {
                let own = extras.filter { $0.ornament == note }, sign = ornaments.first { dues[$0.due].notes[0] == note }!.sign
                told.formUnion(own.map(\.after))
                let all = [sign.above.sorted(), sign.below.sorted().reversed()].filter { !$0.isEmpty }.map { $0.map { beside($0, due.key, at: at) }.joined(separator: " or ") }
                for key in Set(own.map(\.key)).sorted() {
                    let goal = sign.order == .ending ? all.first.map { "goes to \($0)" + (sign.below.contains(key) ? ", and to \(beside(key, due.key, at: at)) only at its end" : "") } : all.isEmpty ? nil : "goes to \(all.joined(separator: " and "))"
                    say(.key(name(key, at: at, for: due.key), isSign: false), "with \(name(key, at: at)) in its ornament, which \(goal ?? "has no other key")")
                }
                if due.after == nil { say(.missed, "missed") }
            } else if mark == .wrong {
                if let extra { told.insert(extra.after) }
                if let extra, extra.key != due.key {
                    let own = name(extra.key, at: at, for: due.key), octaves = (extra.key - due.key) / 12, isSign = pressed(written(extra.key, near: at)).step == pressed(written(due.key, near: at)).step
                    let how = (extra.key - due.key) % 12 != 0 ? "instead of \(name(due.key, at: at))" : "\(abs(octaves) == 1 ? "an octave" : "\(abs(octaves)) octaves") too \(octaves > 0 ? "high" : "low")"
                    before = own + " "
                    say(.key(own, isSign: isSign), "played \(how)\(shift == 0 ? "" : " (written \(page))")")
                } else if extra != nil || due.state == .passed {
                    let came = extra.map { start + $0.after * tick - due.on } ?? due.came
                    say(came < 0 ? .early : .late, "\(came < 0 ? "early" : "late") by \(ms(came)): too far off to count")
                } else { say(.missed, due.tones.isEmpty ? "missed" : "not played\(due.isLow ? " as the lowest note" : "") before the next symbol") }
            } else {
                if let own = swung.offBeat(begin(due)), straight.contains(note) || !isTimely(due) && isStraight(due) {
                    let least = straight.contains(note) ? Piece.Swing.border(60 / (Double(own.length) * tick), of: .max) : nil
                    say(.even, "even, not swung: \(ms(due.came)) before its place, after \(percent(share(own, due.came))) of the pair instead of \(percent(own.share)), green from \(percent(least ?? share(own, -due.exact)))")
                } else if !isTimely(due) { say(due.came > 0 ? .late : .early, "\(due.came > 0 ? "late" : "early") by \(ms(due.came > 0 ? due.came - due.lag : due.came))") } else if let fault = own.first(where: { [.early, .ahead, .late, .behind].contains($0) }) {
                    let isEarly = [.early, .ahead].contains(fault)
                    say(isEarly ? .early : .late, "\(isEarly ? "early" : "late") \(amounts[fault] ?? "")")
                }
                /// In the unit that suits the note.
                func time(_ seconds: Double, _ unit: Bool = true) -> String { (whole < 1 ? "\(Int((seconds * 1000).rounded()))" : Self.seconds(seconds)) + (unit ? whole < 1 ? " ms" : " s" : "") }
                func lasted(_ seconds: Double) -> String { "\(time(seconds, false)) of \(time(whole))" }
                let touch = due.notes.lazy.map { self.piece.notes[$0].touch }.first { [.tenuto, .portato].contains($0) }.map { " for \($0)" } ?? ""
                if due.isShort {
                    let green = ", green from \(time(due.held.lowerBound))", held = Double(due.lasted ?? 0) / 1000
                    switch due.pedal {
                    case .downLate?: say(.downLate, "short, held \(lasted(held)): the pedal came down \(ms(due.sounded - held)) after the key was up")
                    case .upEarly?: say(.upEarly, "short, it sounds \(lasted(due.sounded)): the pedal came up too soon" + green)
                    default: say(.short, "short\(touch), held \(lasted(due.sounded))\((touch.isEmpty ? shorter(than: due) : nil).map { ", \($0.name) is \(time($0.lasts))" } ?? "")" + green)
                    }
                }
                if due.isLong {
                    if due.pedal == .upLate { say(.upLate, "long: the pedal holds it on past its end") } else {
                        let most = time(due.held.upperBound)
                        // The whole length is too long for a staccato.
                        if due.held.upperBound < whole { say(.long, "long for staccato, " + (due.lasted.map { "held \(time(Double($0) / 1000))" } ?? "still held") + " where up to \(most) is green") } else { say(.long, "long\(touch), " + (due.lasted.map { "held \(time(Double($0) / 1000, false)) instead of \(time(whole)), green up to \(most)" } ?? "still held after \(most) instead of \(time(whole))")) }
                    }
                }
                // What came early or late is apart from the others for that reason.
                if own.contains(.apart), slips.isEmpty { say(.apart, "not together with its chord, \(amounts[.apart] ?? "")") }
                if own.contains(.loud) { say(.loud, "loud, \(amounts[.loud] ?? "")") }
                if own.contains(.soft) { say(.soft, "soft, \(amounts[.soft] ?? "")") }
                for miss in signed[note]?.misses ?? [] {
                    // What the signs ask for is said of the place, not of the note.
                    let slip: Slip = switch miss.kind { case .loud: .loud; case .soft: .soft; case .early: .upEarly; case .late: .upLate; case .missing: .downLate }
                    if !slips.contains(slip) { slips.append(slip) }
                    info.append(miss.text)
                }
            }
            all.append(Reason(note: note, staff: due.staff, tick: Double(begin(due)), mark: mark, slips: slips, info: info))
        }
        for rest in rests where [.wrong, .off].contains(marks[rest.note]) && !extras.contains(where: { $0.rest == rest.note }) {
            let isPedal = marks[rest.note] == .off
            all.append(Reason(note: rest.note, staff: rest.staff, tick: Double(piece.notes[rest.note].start), mark: isPedal ? .off : .wrong, slips: [isPedal ? .upLate : .rest],
                              info: [isPedal ? "The pedal sounds on into the rest" : "A key is still down in the rest"]))
        }
        for extra in extras where !told.contains(extra.after) {
            let isSpare = steps.isEmpty && (extra.rest != nil || additional.contains { $0.after == extra.after }), name = name(extra.key, at: extra.tick)
            // The head of a tied note stands there, and is not struck.
            let isTied = piece.notes.contains { $0.key == extra.key && $0.ties.contains { abs(sounds($0) - extra.after) * tick < reach } }
            all.append(Reason(note: nil, staff: extra.staff, tick: extra.tick, mark: .wrong, slips: [isSpare ? .extra : .wrong],
                              info: [isSpare && isTied && extra.rest == nil ? "\(name) struck again: it is tied to the note before it" : isSpare ? "\(name) extra: \(extra.rest == nil ? "there is no note there" : "there is a rest there")" : "\(name) is not asked for here"] + (chordal(extra).map { ["it belongs to \($0), and only the bass note is asked for here"] } ?? []), extra: extra))
        }
        return all
    }

    /// The symbol to whose chord a wrong key belongs, where only the bass note is asked for.
    func chordal(_ extra: Extra) -> String? { tapping?.chordal.last { Double($0.tick) <= max(0, extra.tick + reach / tick) }.flatMap { $0.keys.contains((extra.key % 12 + 12) % 12) ? $0.name : nil } }
    /// So many of the wrong keys are such.
    var chordals: Int { extras.count { chordal($0) != nil } }

    /// For the log, when it is over: what it was judged by, and each note that is not green with its reason.
    var account: String {
        let all = reasons.sorted { $0.tick < $1.tick }, colors = dues.compactMap { marks[$0.notes[0]] }, options = settings.options
        func count(_ mark: Mark) -> Int { colors.filter { $0 == mark }.count }
        let rules = [!steps.isEmpty ? "no beat" : settings.judgeTiming ? "timing within \(settings.timing) ms" + (tapping.map { ", \($0.share) % of the way to the next note" } ?? "") : "timing not judged", settings.judgeLength ? nil : "length not judged",
                     settings.judgeWrongKeys ? nil : "other keys not counted", options.rhythmOnly ? "any key" : nil, options.transposes ? "\(shift) half steps from the page" : nil].compactMap { $0 }
        let faults = isClean ? ["clean"] : [next == nil ? nil : "not to its end", wrong == 0 ? nil : "\(wrong) wrong", !isYellow() ? nil : "\(dues.filter { isOff($0.notes[0]) }.count) of \(dues.count) yellow for time or length, \(settings.strict.offs) % allowed",
                                            expressed.right == expressed.count ? nil : "\(felt.isEmpty ? "loudness and pedal" : "rhythm") \(expressed.right) of \(expressed.count)", evenly?.isClean == false ? "uneven: " + evenly!.problems.joined(separator: ", ") : nil].compactMap { $0 }
        return "\(count(.right)) green, \(count(.off)) yellow, \(count(.wrong)) red of \(dues.count), \(extras.count) other keys; \(rules.joined(separator: ", ")); \(faults.joined(separator: ", "))"
            + all.map { "; \($0.mark == .off ? "yellow" : "red") at \(Int($0.tick)) staff \($0.staff): \($0.info.joined(separator: ", "))" }.joined()
    }

    private static func steps(_ count: Int, _ step: String = "half step") -> String { "\(count) \(step)\(count == 1 ? "" : "s")" }
    private static func seconds(_ seconds: Double) -> String { seconds.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en"))) }
    /// The next shorter value that stands in the exercise, and how many seconds it lasts here.
    private func shorter(than due: Due) -> (name: String, lasts: Double)? {
        let length = due.notes.map { piece.notes[$0].end - piece.notes[$0].start }.max()!
        let next = piece.notes.filter { $0.key > 0 && $0.touch != .grace && $0.touch != .ornament && $0.end > $0.start }.map { $0.end - $0.start }.filter { $0 < length }.max()
        return next.flatMap { next in [1440: "a dotted half", 960: "a half", 720: "a dotted quarter", 480: "a quarter", 360: "a dotted eighth", 320: "a triplet quarter", 240: "an eighth", 160: "a triplet eighth", 120: "a sixteenth", 80: "a triplet sixteenth", 60: "a thirty-second"][next].map { ($0, Double(next) * tick) } }
    }

    /// What cost most of the points, in words; nil where all was right.
    var loss: String? {
        if tapping?.isByEar == true { return nil }
        let part = 1 - Double(settings.yellow) / 100
        var cost: [String: (points: Double, count: Int)] = [:]
        for reason in reasons {
            let place = reason.slips.compactMap { slip -> String? in if case .far = slip { slip.words } else { nil } }.first
            let word = reason.extra.flatMap(chordal) != nil ? "of the chord" : reason.words == ["held into rest"] ? "held into rest" : place ?? (reason.mark == .wrong ? "wrong" : reason.words.first ?? ""), old = cost[word] ?? (0, 0)
            cost[word] = (old.points + (reason.mark == .wrong ? 1 : part), old.count + (reason.info.isEmpty ? 0 : 1))
        }
        let names = ["wrong": ("wrong note", "wrong notes"), "of the chord": ("note of the chord too many: only the bass note is asked for", "notes of the chords too many: only the bass notes are asked for"), "held into rest": ("rest with a key in it", "rests with a key in them"), "short": ("note let go too soon", "notes let go too soon"),
                     "long": ("note held too long", "notes held too long"), "not the nearest position": ("chord not in the nearest position", "chords not in the nearest position"), "with the bass, not against it": ("chord with the bass, not against it", "chords with the bass, not against it"),
                     "seventh not down": ("chord in which the seventh did not go down", "chords in which the seventh did not go down"), "shared note not kept": ("chord with a shared note moved", "chords with a shared note moved"), "not from the note named": ("first chord not from the note named", "first chords not from the note named"),
                     "a seventh from the bass note before": ("bass note a seventh from the one before", "bass notes a seventh from the one before"), "over an octave from the bass note before": ("bass note more than an octave from the one before", "bass notes more than an octave from the one before"),
                     "too high for the bass": ("bass note too high", "bass notes too high"), "not the lowest note": ("bass note that was not the lowest", "bass notes that were not the lowest"),
                     "pedal up early": ("note let go by the pedal too soon", "notes let go by the pedal too soon"), "pedal up late": ("note held too long by the pedal", "notes held too long by the pedal"),
                     "pedal down late": ("note that the pedal came too late for", "notes that the pedal came too late for"), "not together": ("note not together", "notes not together")]
        guard let most = cost.max(by: { ($0.value.points, $1.key) < ($1.value.points, $0.key) }), most.key != "" else { return nil }
        let name = names[most.key] ?? ("note \(most.key)", "notes \(most.key)")
        return "\(most.value.count) \(most.value.count == 1 ? name.0 : name.1)"
    }

    /// Where something was wrong, uneven or out of time, each note once.
    var faulty: [(tick: Int, staff: Int)] {
        dues.filter { marks[$0.notes[0]] == .wrong || marks[$0.notes[0]] == .off }.map { (begin($0), $0.staff) } + mistakes.additional.map { (Int($0.tick), $0.staff) }
    }

    /// Where that began, by the nearest note: what follows a slip in time is seldom another one. Of both hands where both went wrong.
    var firstFaulty: [(tick: Int, staff: Int)] {
        let all = faulty, starts = dues.map(begin)
        guard let first = all.map(\.tick).min() else { return [] }
        let tick = starts.min { abs($0 - first) < abs($1 - first) } ?? first
        return [0, 1].filter { staff in all.contains { $0.staff == staff && ($0.tick == first || $0.tick == tick) } }.map { (tick, $0) }
    }

    /// The end was not played, more than one chord or note, and up to there nothing was wrong: someone was called away. One that is missing is a mistake, also where there are only two.
    var isBrokenOff: Bool {
        let order = dues.sorted { $0.on < $1.on }
        guard extras.isEmpty, !isOverruled, let last = order.lastIndex(where: { marks[$0.notes[0]] != .wrong }) else { return extras.isEmpty && !isOverruled }
        return 5 * (order.count - 1 - last) > order.count && Set(order[(last + 1)...].map(begin)).count > 1 && !order[...last].contains { marks[$0.notes[0]] == .wrong }
    }

    // MARK: Leaving notes out

    /// How it went: the beat, what counts, and the wrong keys.
    var spared: Spare.Result? {
        guard let spare else { return nil }
        func isHit(_ due: Due) -> Bool { [.right, .off].contains(marks[due.notes[0]]) }
        // In free tempo what was not played at all says nothing.
        var out = Spare.Result(count: dues.filter { !isFree || marks[$0.notes[0]] != nil }.count + expressed.count, keys: pressed, wrong: extras.count + others.count, more: besides)
        // In free tempo there is no beat to keep.
        for span in isFree ? [] : spare.spans {
            // On most strong beats the bass is the first note that counts; where it comes later, that is where the beat is heard.
            let own = dues.filter { span.contains(begin($0)) }
            if let first = own.map(begin).min() { out.beats.append(own.contains { begin($0) == first && isHit($0) }) }
        }
        let low = dues.filter { (!isFree || marks[$0.notes[0]] != nil) && $0.notes.contains { spare.parts[$0] == .bass } }
        (out.bass, out.basses) = (low.filter(isHit).count, low.count)
        out.points = dues.reduce(Double(expressed.right)) { sum, due in sum + (marks[due.notes[0]] == .right ? 1 : marks[due.notes[0]] == .off ? Double(settings.yellow) / 100 : 0) }
        return out
    }

    /// It stands there in grey: it may be left out, and the step says so.
    func isGrey(_ note: Int) -> Bool { spare?.isGrey(note, hasBegun: hasBegun, isOver: piece.notes[note].start < scored) ?? false }

    /// The tune is another line than the rule took. What was played so far is judged once more by that.
    func take(_ line: TuneLine) {
        guard let step = spare?.step else { return }
        spare = Spare(piece, step, line: line)
        guard isScheduled else { return }
        let (keys, moves, wasBegun, before, now, ended) = (heard, pedals, hasBegun, scored, clock, over)
        if isFree { free() } else { schedule(start: start, tick: tick) }
        guard wasBegun else { return }
        if isFree {
            for key in keys.sorted(by: { $0.on < $1.on }) { follow(own(key.key, at: key.on * tick), at: key.on * tick, velocity: key.velocity) }
            (heard, pedals, scored) = (keys, moves, before)
            if let ended { finish(at: ended) }
            return
        }
        for key in keys.sorted(by: { $0.on < $1.on }) {
            let time = start + key.on * tick, own = own(key.key, at: time)
            advance(to: time)
            if let found = match(own, at: time) { press(found.due, late: found.late, velocity: key.velocity) } else { pressWrong(own, at: time) }
        }
        advance(to: start + now * tick)
        leave()
        (heard, pedals, scored) = (keys, moves, before)
    }

    /// What the player's own verdict is held against. Red is a mistake; yellow is one only where nothing is red and it is not clean all the same.
    var judged: OwnVerdict.Judged {
        let all = reasons, red = all.filter { $0.mark == .wrong }, isClean = isClean
        let mistakes = (isClean ? [] : red.isEmpty ? all : red).map { OwnVerdict.Place(note: $0.note, tick: within($0.tick), staff: $0.staff) }
        return OwnVerdict.Judged(isCorrect: isClean, mistakes: mistakes, hasMore: !all.isEmpty) { [bars, beat, piece] tick in
            (Int((Double(tick - piece.upbeat) / Double(beat)).rounded(.down)), bars.lastIndex { $0 <= tick } ?? 0)
        }
    }

    /// Where a key of the piano is written, in order; one that is not, where it was played.
    func places(of key: Int) -> [OwnVerdict.Place] {
        let tone = tapping?.split == nil ? key - shift - (isAfloat ? likeliest(told) : 0) : own(key, at: 0), all = piece.notes.indices.filter { isPlayed($0) && piece.notes[$0].key > 0 && piece.notes[$0].end > piece.notes[$0].start }
        let same = all.filter { piece.notes[$0].key == tone }, written = same.isEmpty && tapping?.isAnywhere == true ? all.filter { (piece.notes[$0].key - tone) % 12 == 0 } : same
        if !written.isEmpty { return written.map { OwnVerdict.Place(note: $0, tick: piece.notes[$0].start, staff: piece.notes[$0].staff) }.sorted { ($0.tick, $0.staff) < ($1.tick, $1.staff) } }
        let wrong = extras.filter { $0.key == tone }.map(\.tick)
        // In free tempo no key has a time of its own.
        return (wrong.isEmpty && start > 0 ? heard.filter { $0.key == key }.map(\.on) : wrong).map { OwnVerdict.Place(note: nil, tick: within($0), staff: Double(tone) >= border ? 0 : 1) }
    }

    /// A key just before the first beat, or after the last bar, is marked in it.
    private func within(_ tick: Double) -> Int { min(piece.ticks - 1, max(0, Int(tick))) }

    /// Someone played, right or wrong: as many keys, at least, as the share that is set.
    var isPlayed: Bool { isOverruled || (seeking != nil ? isDone : 100 * (dues.filter { marks[$0.notes[0]] == .right || marks[$0.notes[0]] == .off }.count + extras.count) >= settings.leastPlayed * dues.count) }

    /// At least one key was struck, right or wrong.
    var isBegun: Bool { !extras.isEmpty || dues.contains { marks[$0.notes[0]] == .right || marks[$0.notes[0]] == .off } }

    /// How each key was played, for the record (NoteLog.swift).
    var played: [[Int]] {
        // The staff and the ledger lines as drawn stand at the end.
        let drawn = piece.drawn
        return dues.map { due in
            let mark = switch marks[due.notes[0]] { case .right: 2; case .off: 1; case .wrong: 0; case nil: -1 }
            return [begin(due), due.key, due.staff, mark, due.after ?? -9999, due.lasted ?? -1, due.velocity] + (spare.map { spare in due.notes.compactMap { spare.parts[$0]?.rawValue }.prefix(1).map { $0 } } ?? drawn[due.notes[0]].map { [$0.staff, $0.ledgers] } ?? [])
        }
    }

    /// Where each of them ends, in ticks, and the metre: beats, unit, upbeat.
    var dueEnds: [Int] { dues.map { due in due.notes.map { piece.notes[$0].end }.max() ?? begin(due) } }
    var metre: [Int] { [piece.beats, piece.unit, piece.upbeat] }
    /// What stands above it, without the key and the tempo.
    var title: String? { caption?.components(separatedBy: "\n").first }

    /// How evenly it was played: milliseconds that a note stands off its neighbours, steps of loudness (of 127) between them, and
    /// milliseconds between the hands. Nothing where too few notes were right. Accents, on every so many notes, are left out.
    func evenness(accent: Int = 0) -> (time: Double?, loudness: Double?, hands: Double?) {
        func spread(_ parts: [[Double]]) -> Double? {
            let steps = parts.flatMap { part in zip(part, part.dropFirst()).map { $1 - $0 } }
            // The difference of two values spreads by the root of 2 more than one of them.
            return steps.count < 6 ? nil : (steps.reduce(0) { $0 + $1 * $1 } / Double(steps.count) / 2).squareRoot()
        }
        let times = Dictionary(grouping: dues.filter { $0.after != nil && marks[$0.notes[0]] != .wrong }, by: \.on)
        // Of keys struck together in one hand the first one.
        let hands = (0...1).map { staff in
            times.sorted { $0.key < $1.key }.compactMap { on, dues in dues.filter { $0.staff == staff }.min { $0.after! < $1.after! }.map { (on: on, due: $0) } }
        }
        let every = Dictionary(uniqueKeysWithValues: Set(dues.map(\.on)).sorted().enumerated().map { ($1, $0) })
        let loud = hands.map { hand in hand.filter { $0.due.velocity > 0 && (accent == 0 || every[$0.on]! % accent != 0) }.map { Double($0.due.velocity) } }
        let left = Dictionary(uniqueKeysWithValues: hands[1].map { ($0.on, $0.due.after!) })
        let apart = hands[0].compactMap { on, due in left[on].map { Double(abs($0 - due.after!)) } }
        return (spread(hands.map { $0.map { Double($0.due.after!) } }), spread(loud), apart.count < 4 ? nil : apart.reduce(0, +) / Double(apart.count))
    }

    /// Milliseconds late on average, early if negative, and how much that changes.
    var lateness: (mean: Double, spread: Double)? {
        let all = isOpenEnded ? [] : dues.filter { $0.after != nil && $0.tones.isEmpty && marks[$0.notes[0]] != .wrong }.map { Double($0.after!) }
        guard all.count > 3 else { return nil }
        let mean = all.reduce(0, +) / Double(all.count)
        return (mean, (all.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(all.count)).squareRoot())
    }

    private func begin(_ due: Due) -> Int { piece.notes[due.notes[0]].start }

    /// The share of each bar that was right; nothing where nothing was due. `bars`: the tick at which each begins, and the last one's end.
    func shares(_ bars: [Int]) -> [Double?] { tallies(bars).map { $0.map { $0.points / Double($0.count) } } }

    /// The same as points, of so many notes.
    func tallies(_ bars: [Int]) -> [Tally?] {
        let (additional, _, spoiled) = mistakes
        return zip(bars, bars.dropFirst()).map { from, to in
            let own = dues.filter { begin($0) >= from && begin($0) < to }.compactMap { spoiled[$0.notes[0]] != nil ? .wrong : marks[$0.notes[0]] }
            let count = own.count + additional.filter { $0.tick >= Double(from) && $0.tick < Double(to) }.count
            return own.isEmpty ? nil : Tally(points: own.reduce(0) { $0 + ($1 == .right ? 1 : $1 == .off ? Double(settings.yellow) / 100 : 0) }, count: count)
        }
    }

    /// Whether in each bar a note was missed or wrong, or another key was pressed; nothing where nothing was due.
    func faults(_ bars: [Int]) -> [Bool?] {
        let (additional, _, spoiled) = mistakes
        return zip(bars, bars.dropFirst()).map { from, to in
            let own = dues.filter { begin($0) >= from && begin($0) < to }
            return own.isEmpty ? nil : own.contains { marks[$0.notes[0]] == .wrong || spoiled[$0.notes[0]] != nil } || additional.contains { $0.tick >= Double(from) && $0.tick < Double(to) }
        }
    }

    // MARK: In free tempo

    /// What is struck together, in order, and where the hands are in it.
    @ObservationIgnored private var steps: [[Int]] = []
    @ObservationIgnored private var hands: Follower?
    /// Notes that the last stroke of an ornament may have been taken for, by their numbers: their own keys are still to come then.
    @ObservationIgnored private var early: Set<Int> = []
    /// The same of what is looked for by ear.
    @ObservationIgnored private(set) var seeking: Seeking?
    /// The keys that were struck in it.
    @ObservationIgnored private var sought: [Int] = []
    /// When each of the steps was struck the last time, and in which run through the music.
    @ObservationIgnored private var struck: [(time: Double, run: Int)?] = []
    /// What was struck in its place at any time, however often it was begun again.
    @ObservationIgnored private var everStruck: Set<Int> = []
    /// How far its notes were struck one after the other, and by which key each one is known.
    @ObservationIgnored private var order = InOrder([])
    /// When a free left hand last struck one of its chords.
    @ObservationIgnored private var stroke = -Double.infinity
    @ObservationIgnored private var names: [Int] = []
    /// All of them were: it can be ended.
    private(set) var isThrough = false
    /// The last note that counted was struck with the key of one before it that may be left out: from this tick on those are still to come.
    @ObservationIgnored private var ahead: Int?
    /// Every place takes the same key, so that no key says where the hands are.
    @ObservationIgnored private var isBlind = false
    /// There is no beat, and what is played is free: only the player ends it, and nothing of it is wrong.
    var isOpenEnded: Bool { !steps.isEmpty }
    /// The player said so, or there is nothing to play.
    var isDone: Bool { isScheduled && over != nil }

    /// No beat, and no end but the player's word: played on, begun again, or one bar three times.
    func free() {
        schedule(start: 0, tick: pace)
        steps = Dictionary(grouping: dues.indices) { begin(dues[$0]) }.sorted { $0.key < $1.key }.map(\.value)
        if isSought {
            seeking = Seeking(steps.map { Set($0.map { dues[$0].key }) }, free: steps.map { step in tapping?.tensions.last { $0.tick <= begin(dues[step[0]]) }?.keys ?? [] },
                              octaves: tapping?.isAnywhere == true ? tapping!.isByEar ? .any : .each : tapping?.isMovable == true || isAfloat ? .one : .same)
            (everStruck, sought, over) = ([], [], steps.isEmpty ? 0 : nil)
            return
        }
        var bar = -1, starts: Set<Int> = []
        for (step, own) in steps.enumerated() {
            let now = (begin(dues[own[0]]) - piece.upbeat + piece.bar) / piece.bar
            if now != bar { starts.insert(step) }
            bar = now
        }
        names = dues.map { isAnywhere($0) || $0.notes.contains(where: isLow) || isAfloat && tapping?.isAnywhere == true ? Follower.anywhere + $0.key % 12 : $0.key }
        (early, ahead) = ([], nil)
        // A free left hand plays any tones of its chord, as many as it likes: not one of them leads on.
        let free = dues.indices.filter { !dues[$0].tones.isEmpty }.map { ($0, Follower.Free(tones: dues[$0].tones, isLow: dues[$0].isLow, top: dues[$0].top)) }
        let chords = (tapping?.unders ?? []).compactMap { under in steps.firstIndex { begin(dues[$0[0]]) >= under.from }.map { Follower.Chord(from: $0, fits: under.fits, top: under.top) } }
        hands = Follower(steps, names: names, sides: dues.map(\.staff), starts: starts, free: Dictionary(uniqueKeysWithValues: free), chords: chords)
        isBlind = steps.count > 1 && Set(steps.map { $0.map { names[$0] }.sorted() }).count == 1
        (struck, everStruck, over) = (Array(repeating: nil, count: steps.count), [], steps.isEmpty ? 0 : nil)
        stroke = -.infinity
        // Of a free left hand nobody asks for all tones: one of them will do where nothing else is struck.
        order = InOrder(steps.map { step in let own = step.filter { dues[$0].tones.isEmpty }; return own.isEmpty ? [step[0]] : own })
        isThrough = order.isThrough
    }

    /// As if it had not begun: it is counted off once more.
    func rewind() {
        free()
        (steps, struck, tick) = ([], [], 0)
    }

    /// The player is done with it: at this time it is over. Between notes that were played, a bar away at the most, those that never were are open: a part that was not
    /// played says nothing.
    func finish(at time: Double) {
        guard isScheduled, over == nil else { return }
        over = time
        guard !isPractice else { return }
        if spare != nil { settle() }
        let played = everStruck.map { begin(dues[$0]) }.sorted()
        for index in dues.indices {
            let at = begin(dues[index]), isIn = played.contains { $0 >= at && $0 - at <= piece.bar } && (at < piece.bar || played.contains { $0 <= at && at - $0 <= piece.bar })
            guard everStruck.contains(index) || isIn else { continue }
            dues[index].state = everStruck.contains(index) ? .done : .missed
            set(index, everStruck.contains(index) ? .right : .wrong)
        }
        if spare != nil { open(to: piece.ticks) }
    }

    /// The note that comes next by what was played; nothing where that is not certain, and at the end.
    var waiting: Int? { !isBlind && hands?.isSure == true && step < steps.count ? begin(dues[steps[step][0]]) : nil }
    private var step: Int { seeking?.next ?? hands?.next ?? 0 }
    /// Where the hands were last, for the page.
    var place: Int { steps.isEmpty ? 0 : begin(dues[steps[min(step, steps.count - 1)][0]]) }

    /// Whether what is written there is played now in free tempo, or was just before. A swung beat of the other hand may sound together with what is written after it.
    private func isNext(_ start: Int) -> Bool { sounds(start) <= sounds(place) + 1 && start >= (step > 0 ? begin(dues[steps[step - 1][0]]) : place) }
    /// An ornament goes on in free tempo as long as its note is written, and then until its hand plays what cannot be a stroke of it: the key above a trill may be the next note, too, and was then
    /// taken for that one.
    private func lasts(_ own: Carried) -> Bool {
        guard let from = steps.firstIndex(where: { $0.contains(own.due) }), from <= step else { return false }
        let end = dues[own.due].notes.map { piece.notes[$0].end }.max()!
        return steps[from..<max(from, step)].dropFirst().joined().allSatisfy { begin(dues[$0]) < end || dues[$0].staff != dues[own.due].staff || isNear(dues[$0].key, own) || early.contains($0) }
    }

    /// What may be left out comes between the notes that counted last and those that count next: before the first of them, and after the last one, too.
    private var here: ClosedRange<Int> {
        let from = step > 0 ? begin(dues[steps[step - 1][0]]) : 0
        return from...max(from, step < steps.count ? place : piece.ticks)
    }
    /// Of what may be left out the notes that are still to come there, in their order.
    private func greys(_ range: ClosedRange<Int>, _ isIt: (Due) -> Bool) -> [Int] {
        spares.indices.filter { spares[$0].state == .waiting && range.contains(begin(spares[$0])) && isIt(spares[$0]) }.sorted { begin(spares[$0]) < begin(spares[$1]) }
    }
    /// The note that may be left out which this key is for. Where the next note that counts has the same key it is that one, unless all shows that everything is played: what stands before it
    /// was, by the same hand if that has anything there, and all that comes after it is still open. Taken for the next one too early, it leaves open what was before.
    private func grey(_ key: Int) -> Int? {
        guard let hands else { return nil }
        func others(_ range: Range<Int>) -> [Due] { spares.filter { $0.key != key && range.contains(begin($0)) } }
        let here = here, own = greys(here) { $0.key == key }.first, isNext = hands.awaits { dues[$0].key == key }
        if let ahead, let old = greys(ahead...here.lowerBound, { $0.key == key }).first, !isNext && own == nil || others(ahead..<here.lowerBound).contains(where: { $0.state == .done }) { return old }
        // Of what is struck together some is still to come, and this is none of it: what counts next has to wait, and what may be left out goes on.
        if hands.lacks({ dues[$0].key == key }) {
            let after = step + 1 < steps.count ? begin(dues[steps[step + 1][0]]) : piece.ticks
            return own ?? (isNext ? nil : greys(here.upperBound...max(here.upperBound, after)) { $0.key == key }.first)
        }
        guard isNext, let own else { return own }
        let at = begin(spares[own]), before = spares.indices.filter { $0 != own && begin(spares[$0]) <= at }.map { spares[$0] }, hand = before.filter { $0.staff == spares[own].staff }
        let near = hand.isEmpty ? before : hand, last = near.map(begin).filter { $0 < at }.max(), after = others(at + 1..<max(at + 1, here.upperBound))
        return near.contains { $0.state == .done && [at, last].contains(begin($0)) } && !after.isEmpty && after.allSatisfy { $0.state == .waiting } ? own : nil
    }
    /// A note that counts never came, and one before it with the same key did, which may be left out: nothing was played between them, and it was the one that counts.
    private func settle() {
        for (number, step) in steps.enumerated() {
            let from = number > 0 ? begin(dues[steps[number - 1][0]]) : 0
            for index in step where !everStruck.contains(index) {
                let to = begin(dues[index]), played = spares.indices.filter { spares[$0].state == .done && (from...max(from, to)).contains(begin(spares[$0])) }
                guard let own = played.filter({ spares[$0].key == dues[index].key }).max(by: { begin(spares[$0]) < begin(spares[$1]) }),
                      !played.contains(where: { begin(spares[$0]) > begin(spares[own]) && begin(spares[$0]) < to }) else { continue }
                everStruck.insert(index)
                (spares[own].state, besides) = (.waiting, besides - 1)
                spares[own].notes.forEach { marks[$0] = nil }
            }
        }
    }

    /// A key in free tempo. What fits turns green, and what is begun again shows from there anew; the rest changes nothing. Whether it fits, where that is certain.
    @discardableResult func follow(_ key: Int, at time: Double, velocity: Int) -> Mark? {
        if seeking != nil { return seek(key, at: time, velocity: velocity) }
        guard isScheduled, over == nil, var hands else { return nil }
        if spare != nil { (hasBegun, pressed) = (true, pressed + 1) }
        let now = Double(place), before = step > 0 ? Double(begin(dues[steps[step - 1][0]])) : now, names = [key, Follower.anywhere + key % 12]
        hear(key, as: names, at: time)
        // The keys of an ornament and those beside its note, and grace notes. Their hand does not go on with them while a note of its own is still to come: the next ones may have the same keys.
        let strokes = ornaments.filter { isNear(key, $0) && lasts($0) }
        let busy = Set(strokes.map { dues[$0.due].staff } + graces.filter { $0.key == key && isNext($0.start) }.map(\.staff))
        // So with the other hand's, if it plays: what it had before this was struck.
        let playing = Set(dues.map(\.staff)).filter { staff in steps[..<min(step, steps.count)].joined().last { dues[$0].staff == staff }.map { dues[$0].state == .done } ?? false }
        if !busy.isEmpty, !hands.expects(names, busy: busy, playing: playing) { return pass(key, "an ornament or a grace note") }
        // The key of such a note itself: it may be the next one of that name only where nothing else is still to come before.
        let again = early.first { dues[$0].key == key && steps[max(0, step - 2)..<min(step + 1, steps.count)].joined().contains($0) }, isBegun = step < steps.count && steps[step].contains { dues[$0].state == .done && !early.contains($0) }
        if let again {
            early.remove(again)
            if !hands.expects(names, busy: [0, 1], playing: [0, 1]) { return pass(key, "the note that a stroke of the ornament was taken for") }
        }
        // What may be left out since the last notes that counted. A key that stands there is itself, also where the next bass note has the same name in another octave.
        let isNext = hands.awaits { dues[$0].key == key }
        if hands.isSure, let own = grey(key) {
            (spares[own].state, besides) = (.done, besides + 1)
            spares[own].notes.forEach { marks[$0] = .right }
            return .right
        }
        if let spare, !hands.expects(names), hands.isSure {
            if spares.contains(where: { isTurned(key, $0) && here.contains(begin($0)) }) { return pass(key, "part of an ornament that may be left out") }
            // A note of a broken chord may come from its strong beat on.
            if let own = dues.indices.first(where: { Double(begin(dues[$0])) > now && dues[$0].key == key && dues[$0].notes.contains { spare.opens[$0].map { Double($0) <= now } ?? false } }) {
                everStruck.insert(own)
                return pass(key, "a note of the broken chord, before its place")
            }
            if [before, now].contains(where: { spare.isThere(key, at: $0) }) { return pass(key, "it is on the page and was to be left out") }
        }
        let last = step, between = here, passed = isNext ? greys(between) { $0.key == key }.first : nil
        hands.hear(names, at: time, velocity: velocity)
        self.hands = hands
        if step != last { ahead = passed == nil ? nil : between.lowerBound }
        guard hands.isSure else { log.notice("free \(key): no place in the music is certain"); return nil }
        // Now it is known what the keys were that were struck while no place was certain.
        if !isBlind, let first = presses.firstIndex(where: { $0.mark == nil }) {
            let times = hands.fitting
            for index in first..<presses.count where presses[index].mark == nil { presses[index].mark = times.contains(presses[index].time) ? .right : .wrong }
        }
        guard hands.fits else {
            // The last beat of a chord may lead to the next one, as in time.
            let at = begin(dues[steps[max(0, hands.now)][0]])
            if let under = tapping?.unders.last(where: { $0.from <= at }), key < under.top, tapping!.tensions.last(where: { $0.tick < under.to })?.keys.contains(key % 12) == true { return pass(key, "a step to the next chord") }
            double(key)
            extras.append(Extra(key: key, staff: Double(key) >= border ? 0 : 1, tick: now, after: now, rest: nil))
            log.notice("free \(key): not what comes at \(Int(now))")
            return .wrong
        }
        let path = hands.path, was = Set(dues.indices.filter { dues[$0].state == .done })
        var marks = marks
        for index in dues.indices where path[index] == nil && was.contains(index) {
            dues[index].state = .waiting
            dues[index].notes.forEach { marks[$0] = nil }
        }
        struck = Array(repeating: nil, count: steps.count)
        for (index, hit) in path {
            (dues[index].state, dues[index].after, dues[index].velocity) = (.done, 0, hit.velocity)
            dues[index].notes.forEach { marks[$0] = .right }
            if struck[hit.step].map({ $0.time > hit.time }) ?? true { struck[hit.step] = (hit.time, hit.run) }
        }
        everStruck.formUnion(path.keys)
        for index in dues.indices { dues[index].struck = path[index]?.key }
        // A chord that lies elsewhere stays without a colour, and its place is shown.
        astray = far()
        for index in astray.keys { dues[index].notes.forEach { marks[$0] = nil } }
        if marks != self.marks { self.marks = marks }
        if let run = hands.begun {
            let from = begin(dues[steps[run][0]])
            log.notice("free: from \(from) on once more")
            for index in spares.indices where spares[index].state == .done && begin(spares[index]) > from {
                spares[index].state = .waiting
                spares[index].notes.forEach { self.marks[$0] = nil }
            }
        }
        let new = path.keys.filter { !was.contains($0) }.sorted()
        if again != nil || !strokes.isEmpty && !isBegun { early.formUnion(new.filter { dues[$0].key == key && !strokes.map(\.due).contains($0) }) }
        for index in new { log.notice("hit \(self.dues[index].key) \(self.place(index), privacy: .public), no beat") }
        return isBlind ? nil : .right
    }

    /// Whether all of it was played now, which opens its end.
    private func hear(_ key: Int, as names: [Int], at time: Double) {
        var isStroke = false
        order.hear { dues[$0].staff } isIt: { note in
            guard !dues[note].tones.isEmpty else { return names.contains(self.names[note]) }
            // The keys of one chord are one stroke, and not the strokes after it as well.
            isStroke = time - stroke > 0.1 && key < dues[note].top && dues.contains { $0.on == dues[note].on && $0.tones.contains(key % 12) }
            return isStroke
        }
        if isStroke { stroke = time }
        if order.isThrough, !isThrough { isThrough = true }
    }

    /// A key in the search for what was heard. Nobody has to say that it is found.
    private func seek(_ key: Int, at time: Double, velocity: Int) -> Mark? {
        guard isScheduled, over == nil else { return nil }
        func mark(_ sort: Seeking.Sort) -> Mark? { sort == .right ? .right : sort == .wrong ? .wrong : nil }
        let before = step, sort = seeking!.hear(key, at: time), sorts = seeking!.sorts
        // What a key was that may have begun the music again shows the next one.
        for index in presses.indices where sorts.indices.contains(index) && presses[index].mark != mark(sorts[index]) { presses[index].mark = mark(sorts[index]) }
        sought.append(key)
        let keys = sought
        extras = sorts.indices.filter { sorts[$0] == .wrong && keys.indices.contains($0) }.map { index in
            let at = Double(begin(dues[steps[min(seeking!.stood[index], steps.count - 1)][0]]))
            return Extra(key: keys[index], staff: Double(keys[index]) >= border ? 0 : 1, tick: at, after: at, rest: nil)
        }
        for number in before..<step {
            // Each note has the nearest key of its tone; the others double it.
            var open = keys.indices.filter { seeking!.stood[$0] == number && sorts[$0] == .right }.map { keys[$0] }
            for index in steps[number] {
                let own = open.indices.filter { (open[$0] - dues[index].key) % 12 == 0 }.min { abs(open[$0] - dues[index].key) < abs(open[$1] - dues[index].key) }.map { open.remove(at: $0) }
                (dues[index].state, dues[index].after, dues[index].velocity, dues[index].struck) = (.done, 0, velocity, own ?? dues[index].key)
                dues[index].notes.forEach { marks[$0] = .right }
            }
            open.forEach { double($0) }
            // The right notes, but not in the position nearest to the chord before: it is found, but not with the first keys.
            astray = far()
            let isFar = steps[number].filter { astray[$0] != nil }
            for index in isFar { dues[index].notes.forEach { marks[$0] = .wrong } }
            if !isFar.isEmpty { seeking!.miss(number) }
        }
        everStruck.formUnion(steps[before..<step].joined())
        log.notice("sought \(key): \(sort == .right ? "right" : sort == .wrong ? "wrong" : "not known yet", privacy: .public), \(self.step) of \(self.steps.count) found")
        if seeking!.isFound {
            over = time
            // What by ear stays hidden is seen here to the last chord.
            if tapping?.isByEar != true { open(to: piece.ticks) }
        }
        return mark(sort)
    }

    /// The search is over, and this key came with its last chord: one of its tones once more, in another octave, too.
    func isWithLast(_ key: Int, at time: Double) -> Bool {
        guard isSought, let over, time - over < Seeking.together, let last = steps.last, last.count > 1 else { return false }
        return last.contains { (dues[$0].key - key) % 12 == 0 }
    }

    /// It was played on to the last note, but one before it was wrong.
    var isPlayedThrough: Bool { !isDone && seeking?.isThrough == true }
    /// It is heard once more, and the search goes on where it stood.
    func hearAgain() { seeking?.rest() }
    /// The key that was struck first for each note of a line that was looked for.
    var firstKeys: [Int]? {
        guard let seeking, isDone else { return nil }
        let keys = presses.map(\.pressed)
        return steps.indices.map { step in keys.indices.first { seeking.stood[$0] == step && seeking.sorts[$0] == .wrong }.map { keys[$0] } ?? dues[steps[step][0]].key }
    }

    /// The steps that were struck, in the order of the music.
    private var struckInOrder: [(tick: Int, time: Double, run: Int)] { zip(steps, struck).compactMap { step, hit in hit.map { (begin(dues[step[0]]), $0.time, $0.run) } } }

    /// The part of it that was played in one go, at the most.
    var longest: Double { steps.isEmpty ? 0 : Double(Dictionary(grouping: struckInOrder, by: \.run).values.map(\.count).max() ?? 0) / Double(steps.count) }

    /// The part of its notes that was struck in free tempo, at whichever time; all of it where the keys do not tell the place.
    var found: Double { dues.isEmpty || isBlind ? 1 : Double(everStruck.count) / Double(dues.count) }

    /// Quarter notes a minute that it was played at, by the longest part that was played through.
    var ownTempo: Int? {
        guard let own = Dictionary(grouping: struckInOrder, by: \.run).values.max(by: { $0.count < $1.count }), let first = own.first, let last = own.last, last.time - first.time > 1 else { return nil }
        return Int((Double(last.tick - first.tick) / Double(Piece.quarter) / (last.time - first.time) * 60).rounded())
    }

    /// The same for each bar, up to the first note of the next one that was played; nothing where too little was.
    func tempos(_ bars: [Int]) -> [Double?] {
        let played = struckInOrder
        return zip(bars, bars.dropFirst()).map { from, to in
            guard let first = played.first(where: { $0.tick >= from && $0.tick < to }), case let own = played.filter({ $0.run == first.run }), let last = own.first(where: { $0.tick >= to }) ?? own.last, last.tick > first.tick, last.time - first.time > 0.1 else { return nil }
            return Double(last.tick - first.tick) / Double(Piece.quarter) / (last.time - first.time) * 60
        }
    }

    /// The due note that a press at this time is for, and how far off it is.
    func match(_ key: Int, at time: Double) -> (due: Int, late: Double)? {
        // Before it is known when it begins no key belongs to it.
        guard isScheduled else { return nil }
        // The keys of an ornament and the grace notes belong there, unless one comes in time for a later note.
        let now = written((time - start) / tick)
        let ornament = turning(key, at: time).map { dues[ornaments[$0].due].on } ?? piece.extras.last { $0.keys.contains(key) && now > Double($0.start) && now < Double($0.end) }.map { start + sounds($0.start) * tick }
            ?? graces.last { (settings.options.rhythmOnly || $0.key == key) && abs(time - $0.on) < reach }?.on
        // What was taken for a note before its time and may have been a stroke of an ornament was one if the key comes again, nearer to that time.
        return dues.indices.filter { (settings.options.rhythmOnly || dues[$0].key == key) && dues[$0].tones.isEmpty && (dues[$0].state == .waiting || dues[$0].stroke != nil && abs(time - dues[$0].on) < abs(dues[$0].came)) }
            .map { (due: $0, late: time - dues[$0].on) }
            .filter { -$0.late <= dues[$0.due].early && $0.late <= latest($0.due) }
            .filter { ornament == nil || dues[$0.due].on <= ornament! || dues[$0.due].far($0.late) <= Double(settings.timing) / 1000 }
            // Where any key counts it may be meant for a note that may be left out.
            .filter { found in !settings.options.rhythmOnly || !spares.contains { $0.state == .waiting && abs(time - $0.on) < abs(found.late) } }
            .min { dues[$0.due].far($0.late) < dues[$1.due].far($1.late) }
    }

    /// Whether a key has to do with an ornament: one of its own, or beside its note.
    private func isNear(_ key: Int, _ own: Carried) -> Bool { settings.options.rhythmOnly || abs(dues[own.due].key - key) <= 2 || own.sign.below.contains(key) || own.sign.above.contains(key) || isTurned(key, own) }
    /// Seconds after its last stroke in which another key is still meant for it.
    private static let stroke = 0.5
    /// A wrong key that was meant for it: beside its note, or beside one of its keys as it begins and while it goes on.
    private func isAmong(_ key: Int, _ own: Carried, at time: Double) -> Bool {
        abs(dues[own.due].key - key) <= 2 || (own.began == nil || time - own.last < Self.stroke) && own.sign.above.union(own.sign.below).contains { abs($0 - key) <= 2 }
    }
    /// The other note of a tremolo between two.
    private func isTurned(_ key: Int, _ own: Carried) -> Bool {
        let at = begin(dues[own.due])
        return piece.extras.contains { $0.keys.contains(key) && $0.keys.contains(dues[own.due].key) && $0.start <= at && at < $0.end }
    }

    /// The ornament that is played at this time and has to do with the key. One that was closed goes no further.
    private func turning(_ key: Int, at time: Double) -> Int? { ornaments.indices.last { isNear(key, ornaments[$0]) && !ornaments[$0].isOver && time > dues[ornaments[$0].due].on && time < dues[ornaments[$0].due].off } }
    /// It takes this key, up to a moment after its end.
    func isTurning(_ key: Int, at time: Double) -> Bool { turning(key, at: time) != nil || turning(key, at: time - Double(settings.timing) / 1000) != nil }

    /// The note of an ornament that began with the key beside it may come later.
    private func latest(_ due: Int) -> Double { ornaments.contains { $0.due == due && $0.began != nil } ? max(dues[due].late, (dues[due].off - dues[due].on) / 2) : dues[due].late }

    private func isRight(_ key: Int, _ own: Carried) -> Bool {
        let side = (key - dues[own.due].key).signum()
        if side == 0 || isTurned(key, own) { return true }
        guard (side > 0 ? own.sign.above : own.sign.below).contains(key) else { return false }
        return switch own.sign.order {
        case .free: true
        case .above, .ending: side > 0 || own.strokes.contains(1)
        case .below: side < 0 || own.strokes.contains(-1)
        }
    }

    /// The ornament among these that the key is a stroke of. Of two trills at once the one that has the key all along, before the one that would end with it.
    private func owner(_ key: Int, among turning: [Int]) -> Int? {
        let right = turning.filter { isNear(key, ornaments[$0]) && (settings.options.rhythmOnly || isRight(key, ornaments[$0])) }
        return right.last { ornaments[$0].sign.order != .ending || key >= dues[ornaments[$0].due].key } ?? right.last
    }

    /// A stroke that belongs to the ornament. `isGrace`: it is printed.
    private func strike(_ own: Int, _ key: Int, at time: Double, isGrace: Bool = false) {
        let side = settings.options.rhythmOnly ? 0 : (key - dues[ornaments[own].due].key).signum()
        if side != 0, let ending = ornaments[own].ending {
            // It goes on: that was no ending.
            ornaments[own].ending = nil
            spoil(own, ending.key, at: ending.time)
        }
        if side < 0, ornaments[own].sign.order == .ending, !isGrace, !isTurned(key, ornaments[own]) { ornaments[own].ending = (key, time) }
        ornaments[own].strokes.append(side)
        ornaments[own].last = time
        if ornaments[own].began == nil { ornaments[own].began = time }
    }

    /// A key that does not belong to the ornament: it is shown, once, and the note is wrong.
    private func spoil(_ own: Int, _ key: Int, at time: Double = 0) {
        // It stands for the one on its side: what comes after it has its place all the same.
        ornaments[own].strokes.append((key - dues[ornaments[own].due].key).signum())
        for ask in asks.indices where asks[ask].due == ornaments[own].due && !asks[ask].isGrace { asks[ask].strokes += asks[ask].needs }
        let due = ornaments[own].due, note = dues[due].notes[0], now = steps.isEmpty ? (time - start) / tick : Double(begin(dues[due]))
        log.notice("wrong \(key) in the ornament of \(self.dues[due].key) \(self.place(due), privacy: .public)\(self.settings.judgeWrongKeys ? "" : "; not counted", privacy: .public)")
        guard settings.judgeWrongKeys, ornaments[own].wrong.insert(key).inserted else { return }
        extras.append(Extra(key: key, staff: dues[due].staff, tick: steps.isEmpty ? written(now) : now, after: now, rest: nil, ornament: note))
        if marks[note] != nil { set(due, .wrong) }
    }

    private func isTimely(_ due: Due) -> Bool { !settings.judgeTiming || due.rolled || due.came >= -due.exact && due.came <= due.last }

    /// The key that was taken for this note was a stroke of the ornament before it.
    private func giveBack(_ due: Int, to own: Int) {
        log.notice("not \(self.dues[due].key) \(self.place(due), privacy: .public) but the ornament before it, \(Int(-self.dues[due].came * 1000)) ms before")
        strike(own, dues[due].key, at: dues[due].pressed)
        for index in dues.indices where index == due || settings.options.rhythmOnly && dues[index].on == dues[due].on && dues[index].state == .done {
            (dues[index].state, dues[index].stroke, dues[index].after, dues[index].lasted, dues[index].pedal) = (.waiting, nil, nil, nil, nil)
            (dues[index].isShort, dues[index].isLong, dues[index].isRinging, dues[index].sounded) = (false, false, false, 0)
        }
    }

    /// `struck`: the key itself, where any octave is right.
    func press(_ due: Int, late: Double, velocity: Int = -1, struck: Int? = nil) {
        if let own = dues[due].stroke { giveBack(due, to: own) }
        dues[due].stroke = late < 0 ? owner(dues[due].key, among: ornaments.indices.filter { ornaments[$0].due != due && dues[due].on + late > dues[ornaments[$0].due].on && dues[due].on + late < dues[ornaments[$0].due].off }) : nil
        dues[due].struck = struck.map { $0 - shift } ?? dues[due].key
        for index in dues.indices where dues[index].isRinging && dues[index].key == dues[due].key { end(index, at: dues[due].on + late) }
        pressed += 1
        dues[due].velocity = velocity
        dues[due].state = .held
        dues[due].pressed = dues[due].on + late
        hear(dues[due].key, at: dues[due].pressed, for: due)
        if tapping?.isAnywhere == true || isAfloat { uncross(due) }
        // An ornament begins with the note or with the key beside it.
        let own = ornaments.firstIndex { $0.due == due }
        var late = [late, own.flatMap { ornaments[$0].began }.map { $0 - dues[due].on } ?? late].min { abs($0) < abs($1) }!
        // After a long grace note it is measured from the nearer one of its two places.
        if let leans = dues[due].leans, abs(late - leans.by) < abs(late) { (late, dues[due].hasLeant) = (late - leans.by, true) }
        if let own { strike(own, dues[due].key, at: dues[due].pressed) }
        (dues[due].came, dues[due].after) = (late, Int(late * 1000))
        set(due, isTimely(dues[due]) ? .right : .off)
        // A wrong key was struck for it first, or in its ornament: it is wrong, also when the right one follows.
        if own.map({ !ornaments[$0].wrong.isEmpty }) == true || marks[dues[due].notes[0]] == .off && mistakes.spoiled[dues[due].notes[0]] != nil { set(due, .wrong) }
        let mark = marks[dues[due].notes[0]]!
        // By the rhythm alone one key stands for everything that begins with it.
        if settings.options.rhythmOnly {
            for other in dues.indices where dues[other].on == dues[due].on && dues[other].state == .waiting {
                (dues[other].state, dues[other].after) = (.done, dues[due].after)
                set(other, mark)
            }
        }
        log.notice("hit \(self.dues[due].key) \(Int(late * 1000)) ms \(self.place(due), privacy: .public), \(mark == .right ? "green" : "yellow", privacy: .public), \(!self.settings.judgeTiming || self.dues[due].rolled ? "any time" : "\(Int(self.dues[due].exact * 1000)) ms", privacy: .public) allowed")
        lookAtChords()
        roll(due)
        compare(due)
    }

    /// Seconds after the first key of its chord, where a player who plays exactly rolls it from the lowest note up.
    func rolls(_ note: Piece.Note) -> Double {
        guard note.touch == .rolled else { return 0 }
        let chord = Set(piece.notes.filter { $0.touch == .rolled && $0.staff == note.staff && $0.start == note.start && $0.end > $0.start }.map(\.key)).sorted()
        return Double(chord.firstIndex(of: note.key) ?? 0) * min(Sheet.Manner().rolled, (sounds(note.end) - sounds(note.start)) * tick / 2 / Double(max(1, chord.count)))
    }

    /// In Scales and exercises a chord is rolled from its lowest note up ("Arpeggio", Wikipedia): a key that came before a lower one is early, and so are all above the lowest where the chord came at once.
    private func roll(_ due: Int) {
        func isRolled(_ due: Int) -> Bool { dues[due].notes.contains { piece.notes[$0].touch == .rolled } }
        guard style == Subject.technique.title, isRolled(due) else { return }
        let all = dues.indices.filter { dues[$0].staff == dues[due].staff && dues[$0].on == dues[due].on && isRolled($0) }, chord = all.filter { dues[$0].after != nil }.sorted { dues[$0].key < dues[$1].key }, times = chord.map { dues[$0].pressed }
        let isStruck = chord.count > 1 && chord.count == all.count && strict.map { $0.judgesHands && times.max()! - times.min()! <= Double($0.hands) / 1000 } == true
        for (place, index) in chord.enumerated() where isStruck ? place > 0 : times[..<place].contains(where: { $0 > times[place] }) {
            for note in dues[index].notes { (faults[note], amounts[note]) = ([.early], [.early: isStruck ? "in its chord: struck together, not rolled from the lowest note up" : "in its chord: not rolled from the lowest note up"]) }
            if marks[dues[index].notes[0]] == .right { set(index, .off) }
        }
    }

    /// Of two keys for a tone that both hands have, the lower one is the lower hand's, whichever came first: each is held as long as its own note. On few keys, too, where the octave
    /// is not known before both are down.
    private func uncross(_ due: Int) {
        if let other = crossed.removeValue(forKey: due) { crossed[other] = nil }
        guard let key = dues[due].struck, let other = dues.indices.first(where: { other in
            let own = dues[other]
            return own.state == .held && own.on == dues[due].on && crossed[other] == nil && (own.key - dues[due].key) % 12 == 0 && own.struck.map { ($0 - key) * (own.key - dues[due].key) < 0 } == true
        }) else { return }
        (dues[due].struck, dues[other].struck) = (dues[other].struck, key)
        (crossed[due], crossed[other]) = (other, due)
    }

    /// A press that no waiting note is for. The right key far too late is no further mistake: its note is red already.
    /// Nor is a key from before a break that is played once more.
    @discardableResult func pressWrong(_ key: Int, at time: Double) -> Mark? {
        if tapping?.isHeard == true { return pass(key, "the app plays") }
        pressed += 1
        if let spare {
            if let own = spares.indices.filter({ (settings.options.rhythmOnly || spares[$0].key == key) && isNear(spares[$0], time) }).min(by: { abs(spares[$0].on - time) < abs(spares[$1].on - time) }) {
                (spares[own].state, besides) = (.done, besides + 1)
                spares[own].notes.forEach { marks[$0] = .right }
                return .right
            }
            if spares.contains(where: { isTurned(key, $0) && time > $0.on - reach && time < $0.off }) { return pass(key, "part of an ornament that may be left out") }
            // On the page at this beat, a little before it too, or in its chord.
            if [time - reach, time + reach].contains(where: { spare.isThere(key, at: written(($0 - start) / tick)) }) { return pass(key, "it is on the page and was to be left out") }
        }
        if tapping?.unders.isEmpty == false { under.append(Struck(key: key, on: time)) }
        // A tone of the chord once more, in another octave, is no mistake.
        if tapping?.isAnywhere == true, dues.contains(where: { isAnywhere($0) && ($0.key - key) % 12 == 0 && time > $0.on - reach && time < $0.off && (tapping?.isRhythm != true || key < tapping!.low || abs(time - $0.on) <= max(0.06, $0.exact)) }) {
            double(key, at: time)
            lookAtChords()
            return pass(key, "a tone of the chord in another octave")
        }
        if let tensions = tapping?.tensions, !tensions.isEmpty {
            // Of the chord that sounds, or of the next one just before it.
            let now = written((time - start) / tick), next = written((time + reach - start) / tick)
            if [now, next].contains(where: { at in tensions.last { Double($0.tick) <= max(0, at) }?.keys.contains(key % 12) == true }) { return pass(key, "a tension of the chord") }
        }
        if let due = dues.firstIndex(where: { $0.key == key && $0.state == .again && time < $0.off }) {
            dues[due].state = .passed
            return pass(key, "played before the break")
        }
        if let due = dues.firstIndex(where: { $0.key == key && $0.state == .missed && $0.tones.isEmpty && time - $0.on < Double(lapse) * tick }) {
            (dues[due].state, dues[due].came) = (.passed, time - dues[due].on)
            log.notice("far too late \(key) \(Int((time - self.dues[due].on) * 1000)) ms \(self.place(due), privacy: .public)")
            return .wrong
        }
        hear(key, at: time)
        let now = (time - start) / tick, isGrace = graces.contains { $0.key == key && abs(time - $0.on) < 2 * reach }, slack = Double(settings.timing) / 1000
        if piece.belongs(key, at: written(now), slack: reach / tick) { return pass(key, "a tremolo or a glissando") }
        let turning = ornaments.indices.filter { time > dues[ornaments[$0].due].on - reach && time < dues[ornaments[$0].due].off + slack }
        if let own = owner(key, among: turning) {
            strike(own, key, at: time, isGrace: isGrace)
            return pass(key, "part of an ornament")
        }
        if isGrace { return pass(key, "a grace note") }
        // Right before it, or at its end, a wrong key may be meant for the note beside it.
        if let own = turning.last(where: { let due = dues[ornaments[$0].due]; return isAmong(key, ornaments[$0], at: time) && time > due.on - slack && time < due.off - min(slack, (due.off - due.on) / 4) }) {
            spoil(own, key, at: time)
            return .wrong
        }
        let near = dues.indices.filter { [.waiting, .missed].contains(dues[$0].state) }.min { abs(dues[$0].on - time) < abs(dues[$1].on - time) }
        log.notice("wrong \(key) at \(Int(self.written((time - self.start) / self.tick)))\(near.map { "; the nearest open note is \(self.dues[$0].key) \(self.place($0)), \(Int((time - self.dues[$0].on) * 1000)) ms" } ?? "; no note is open", privacy: .public)\(self.settings.judgeWrongKeys && !self.settings.options.rhythmOnly ? "" : "; not counted", privacy: .public)")
        guard settings.judgeWrongKeys, !settings.options.rhythmOnly else { return nil }
        let staff = Double(key) >= border ? 0 : 1
        let rest = rests.indices.first {
            rests[$0].staff == staff && !rests[$0].done && time >= rests[$0].on && time < rests[$0].off - reach
        }
        if let rest { fail(rest, "\(key) pressed") }
        extras.append(Extra(key: key, staff: staff, tick: written((time - start) / tick), after: (time - start) / tick, rest: rest.map { rests[$0].note }))
        return .wrong
    }

    // MARK: A left hand that is free

    /// A key that it struck: until when it sounds, by the finger or by the pedal.
    private struct Struck { let key: Int, on: Double; var off: Double?, isRinging = false }
    @ObservationIgnored private var under: [Struck] = []
    /// Keys struck within so many seconds are one chord.
    private static let together = 0.05

    /// A key came up that no written note was for.
    func lift(_ key: Int, at time: Double) {
        guard let index = under.lastIndex(where: { $0.key == key && $0.off == nil && !$0.isRinging }) else { return }
        if pedals.last?.down == true { under[index].isRinging = true } else { under[index].off = time }
    }

    /// Whether a chord has its bass note by now, struck with nothing below it, and one of the others. What sounds on from the chord before counts, too:
    /// where the finger holds it past the moment in which a key comes up late, where the pedal does so for a beat.
    private func hear(at time: Double) {
        let open = dues.indices.filter { dues[$0].state == .waiting && !dues[$0].tones.isEmpty && dues[$0].on - reach <= time }
        guard let first = open.first else { return }
        under.removeAll { ($0.off ?? .infinity) < dues[first].on - reach }
        for index in open {
            let due = dues[index]
            func soundsOn(_ own: Struck) -> Bool { own.on < due.on && (own.off ?? time) > due.on + (own.isRinging ? Double(beat) * tick : reach) }
            let found = under.first { own in
                guard due.tones.contains(own.key % 12), own.key < due.top, own.on < due.off else { return false }
                if own.on > due.on - reach, time - own.on >= Self.together || time >= due.off {
                    return !due.isLow || !under.contains { $0.key < own.key && $0.on >= min(due.on, own.on) - Self.together && $0.on <= own.on + Self.together }
                }
                return soundsOn(own) && !(due.isLow && under.contains { $0.key < own.key && soundsOn($0) })
            }
            guard let found else { continue }
            (dues[index].state, dues[index].after) = (.done, Int(max(0, found.on - due.on) * 1000))
            set(index, .right)
        }
    }

    /// `pedal`: it is down; without that as it moved last.
    func release(_ due: Int, at time: Double, pedal: Bool? = nil) {
        let due = crossed[due] ?? due
        guard dues[due].state == .held else { return }
        dues[due].state = .done
        let held = time - dues[due].pressed
        dues[due].lasted = Int(held * 1000)
        log.notice("released \(self.dues[due].key) after \(Int(held * 1000)) of \(Int((self.dues[due].off - self.dues[due].on) * 1000)) ms, \(Int(self.dues[due].held.lowerBound * 1000)) asked at \(self.piece.notes[self.dues[due].notes[0]].start)")
        dues[due].isRinging = (pedal ?? pedals.last?.down ?? false) && (!isByHand || dues[due].isLeft)
        if !dues[due].isRinging { end(due, at: time) }
    }

    /// The note sounds no longer: its key is up, and the pedal.
    private func end(_ due: Int, at time: Double) {
        let isByPedal = dues[due].isRinging
        dues[due].isRinging = false
        guard time - dues[due].pressed < dues[due].held.lowerBound else { return }
        (dues[due].isShort, dues[due].sounded) = (true, time - dues[due].pressed)
        if isByPedal { dues[due].pedal = .upEarly }
        log.notice("too short \(self.dues[due].key) \(self.place(due), privacy: .public): \(isByPedal ? "the pedal came up" : "the key came up", privacy: .public) after \(Int(self.dues[due].sounded * 1000)) ms, \(Int(self.dues[due].held.lowerBound * 1000)) asked")
        if marks[dues[due].notes[0]] == .right { set(due, .off) }
    }

    /// Whether a hand has to let go what it holds from the first moment on for a key more than a tenth away, until the second one or at it.
    private func leaves(_ own: [Piece.Note], from on: Int, to off: Int) -> Bool {
        let keys = own.filter { $0.start <= on && $0.end > on }.map(\.key), next = own.filter { $0.start > on && $0.start <= off }.map(\.key)
        guard let low = keys.min(), let high = keys.max() else { return false }
        return next.contains { $0 - low > 16 || high - $0 > 16 }
    }

    /// Whether the pedal may not hold a note of this staff on from here: a rest of a beat or more follows in the staff, or a bar with other notes than
    /// those of the bar before. What the score says of the pedal comes first, and what is counted of it by itself.
    /// It comes up a moment after the beat, and before half of the rest, or of the bar's first beat, is over.
    private func rings(_ staff: Int, at end: Int, among played: [Int: [Piece.Note]]) -> Double? {
        guard end < piece.ticks, settings.options.pedal != .counted else { return nil }
        func half(_ ticks: Int) -> Double { min(Expression.latest, Double(ticks) * self.tick / 2) }
        let moves = piece.signs.filter { [.down, .up].contains($0.kind) && $0.start <= end }, last = moves.map(\.start).max()
        if let last, !moves.contains(where: { $0.start == last && $0.kind == .up }) { return nil }
        let own = played[staff] ?? []
        let rest = (own.map(\.start).filter { $0 >= end }.min() ?? piece.ticks) - end
        if rest >= Piece.quarter, !own.contains(where: { $0.start < end && $0.end > end }) { return half(rest) }
        guard let bar = piece.begins.firstIndex(of: end), bar > 0 else { return nil }
        let begin = piece.begins[bar - 1]
        let all = played.values.joined(), new = Set(all.filter { $0.start == end }.map { $0.key % 12 })
        return new.isSubset(of: all.filter { $0.end > begin && $0.start < end }.map { $0.key % 12 }) ? nil : half(Piece.quarter)
    }

    /// Marks what the passing of time decides: missed notes, keys held too long, and rests.
    func advance(to time: Double) {
        if spare != nil {
            clock = (time - start) / tick
            if !hasBegun, time >= start { hasBegun = true }
        }
        if !under.isEmpty { hear(at: time) }
        for index in dues.indices {
            let due = dues[index]
            if due.state == .waiting, time > due.on + latest(index) {
                dues[index].state = .missed
                set(index, .wrong)
                log.notice("missed \(due.key) \(self.place(index), privacy: .public), waited \(Int(due.late * 1000)) ms")
            } else if due.state == .held, !due.isResting, !due.isLong, time > due.pressed + due.held.upperBound {
                if marks[due.notes[0]] == .right { set(index, .off) }
                dues[index].isLong = true
                log.notice("held too long \(due.key) \(self.place(index), privacy: .public), \(Int(due.held.upperBound * 1000)) ms allowed")
            } else if due.isRinging, !due.isLong, let more = due.ringsFor, time > due.off + more {
                dues[index].isLong = true
                log.notice("held too long by the pedal \(due.key) \(self.place(index), privacy: .public), \(Int(more * 1000)) ms past its end allowed")
                // One mistake counts once: a rest that the pedal fills shows it, not the note before.
                if let rest = rests.firstIndex(where: { $0.staff == due.staff && abs($0.on - due.off) < 0.001 && marks[$0.note] != .wrong }) {
                    (rests[rest].done, dues[index].isResting) = (true, true)
                    marks[rests[rest].note] = .off
                } else {
                    dues[index].pedal = .upLate
                    if marks[due.notes[0]] == .right { set(index, .off) }
                }
            }
        }
        lookAtChords()
        for index in rests.indices where !rests[index].done {
            let rest = rests[index]
            if !rest.checked, !rest.isOpen, time > rest.on + rest.slack {
                rests[index].checked = true
                let held = dues.indices.filter { dues[$0].state == .held && dues[$0].staff == rest.staff && dues[$0].voices.contains(rest.voice) && dues[$0].off <= rest.on + 0.001 }
                if !held.isEmpty { fail(index, "\(held.map { dues[$0].key }) still down") }
                // One mistake counts once: the rest is red, the note before it no longer yellow.
                for due in held {
                    dues[due].isResting = true
                    if dues[due].isLong, isTimely(dues[due]), marks[dues[due].notes[0]] == .off { set(due, .right) }
                    dues[due].isLong = false
                }
            }
            if !rests[index].done, time > rest.off {
                rests[index].done = true
                marks[rest.note] = .right
            }
        }
        // The note alone, once its time is over: its ornament or its grace notes were left out.
        for index in asks.indices where !asks[index].isOver && time > dues[asks[index].due].off && dues[asks[index].due].state != .waiting {
            asks[index].isOver = true
            let own = asks[index], due = dues[own.due]
            guard [.held, .done].contains(due.state), own.strokes < own.needs, marks[due.notes[0]] != .wrong else { continue }
            alone[due.notes[0]] = own
            set(own.due, .wrong)
            log.notice("\(due.key) \(self.place(own.due), privacy: .public) without its \(own.name, privacy: .public)")
        }
    }

    private func fail(_ rest: Int, _ why: String) {
        rests[rest].done = true
        marks[rests[rest].note] = .wrong
        log.notice("rest not kept at \(self.piece.notes[self.rests[rest].note].start) staff \(self.rests[rest].staff): \(why, privacy: .public)")
    }

    private func place(_ due: Int) -> String { "at \(begin(dues[due])) staff \(dues[due].staff)" }

    /// Neither right nor wrong.
    /// The key is that of the ornament on this note, or lies beside it.
    private func isTurned(_ key: Int, _ due: Due) -> Bool { abs(due.key - key) <= 2 && due.notes.contains { piece.notes[$0].touch == .ornament } }
    private func pass(_ key: Int, _ why: String) -> Mark? { log.notice("no mistake \(key): \(why, privacy: .public)"); return nil }

    private func set(_ due: Int, _ mark: Mark) { dues[due].notes.forEach { marks[$0] = mark } }
}

/// Where the hands are in music without a beat, whatever they play: on, from the beginning again, one bar three times. Each place is worth as much as the keys that led
/// there say for it. Where another place is worth nearly as much, nothing is certain.
struct Follower {
    /// Added to a tone that may be played in any octave.
    static let anywhere = 1000
    /// What it costs to be somewhere else: at the beginning, there after the last note, where a bar begins, anywhere before, and further on. A key that fits is worth 1, one that does not fit
    /// costs 1: three in a row say that the music went on elsewhere, two that it was begun again.
    private static let start = 2.0, again = 1.0, bar = 3.0, back = 3.5, ahead = 4.0
    private struct Hit { let due: Int, step: Int, key: Int, time: Double, velocity: Int, before: Int?, leaps: Bool }
    /// `left`: what was not struck yet of its step, and of a free left hand all through its chord.
    private struct Place { let worth: Double, left: [Int], last: Int?, hand: Left }
    /// A note of a free left hand: any key below `top` with one of these tones will do; `isLow`: as the lowest one of its chord.
    struct Free { let tones: Set<Int>, isLow: Bool, top: Int }
    /// From this step on all keys below `top` with one of the tones `fits` belong to one chord.
    struct Chord { let from: Int, fits: Set<Int>, top: Int }
    /// What a free left hand struck of a chord: the lowest and the highest key, and when it struck the last one. `bound`: it went on to this chord from a whole one, whose highest key this was.
    /// `lost`: what it left out of the chords before.
    private struct Left { var low = Int.max, high = Int.min, time = -Double.infinity, bound: Int?, lost = 0 }
    /// Keys so many seconds apart are one chord.
    private static let together = 0.05

    private let steps: [[Int]], names: [Int], sides: [Int], starts: Set<Int>, places: [Int: [Int]], free: [Int: Free], chords: [Chord]
    private var hits: [Hit] = []
    /// By the step that was struck last; -1 before the first one.
    private var open: [Int: Place] = [-1: Place(worth: 0, left: [], last: nil, hand: Left())]
    private(set) var now = -1
    private var leap: Int?
    /// One place is clearly worth more than any other; the last key fitted there; and with that key it became certain that the music was begun again from this step on.
    private(set) var isSure = true, fits = false, begun: Int?
    /// The step that comes next, by the last place that was certain.
    private(set) var next = 0

    /// `steps`: what is struck together, by the number of the note; `names`: the key of each note; `sides`: its hand; `starts`: the steps with which a bar begins; `free`: the notes of a free
    /// left hand, and its `chords`.
    init(_ steps: [[Int]], names: [Int], sides: [Int], starts: Set<Int>, free: [Int: Free] = [:], chords: [Chord] = []) {
        (self.steps, self.names, self.sides, self.starts, self.free, self.chords) = (steps, names, sides, starts, free, chords)
        places = Dictionary(grouping: steps.indices.flatMap { step in
            Set(steps[step].flatMap { due in free[due].map { $0.tones.map { Self.anywhere + $0 } } ?? [names[due]] }).map { (name: $0, step: step) }
        }, by: \.name).mapValues { $0.map(\.step) }
    }

    /// The chord that a step belongs to. The first one may be there before its symbol.
    private func chord(_ step: Int) -> Int? { chords.isEmpty ? nil : chords.lastIndex { $0.from <= step } ?? 0 }
    /// What is to be struck there, and of a free left hand what its chord has asked for since it began.
    private func all(_ step: Int) -> [Int] { steps[step] + (chord(step).map { chords[$0].from < step ? steps[chords[$0].from].filter { free[$0] != nil } : [] } ?? []) }
    /// What has to be there before the music goes on: a free left hand has time until the next chord.
    private func owed(_ left: [Int]) -> [Int] { left.filter { free[$0] == nil } }
    /// Something that a free left hand has to play is still to come.
    private func isOpen(_ left: [Int]) -> Bool { left.contains { free[$0] != nil } }
    private func isIn(_ chord: Int?, _ key: Int) -> Bool { chord.map { key < chords[$0].top && chords[$0].fits.contains(key % 12) } ?? false }
    private func isOne(_ due: Int, _ keys: [Int]) -> Bool { free[due].map { $0.tones.contains(keys[0] % 12) } ?? keys.contains(names[due]) }

    /// One of the notes that come next. `busy`: hands that do not go on while one of their notes, or of the hands `playing`, is still to come.
    func expects(_ keys: [Int], busy: Set<Int> = [], playing: Set<Int> = []) -> Bool {
        let left = open[now]?.left ?? [], waiting = left.contains { busy.contains(sides[$0]) || playing.contains(sides[$0]) } ? busy : []
        return (left + (now + 1 < steps.count ? steps[now + 1].filter { !waiting.contains(sides[$0]) } : [])).contains { isOne($0, keys) }
    }
    /// Some of what was struck last is still to come, and none of that is this one.
    func lacks(_ isIt: (_ due: Int) -> Bool) -> Bool { open[now].map { !$0.left.isEmpty && !$0.left.contains(where: isIt) } ?? false }
    func awaits(_ isIt: (_ due: Int) -> Bool) -> Bool { [open[now]?.left ?? [], now + 1 < steps.count ? steps[now + 1] : []].joined().contains(where: isIt) }

    mutating func hear(_ keys: [Int], at time: Double, velocity: Int) {
        var new: [Int: (worth: Double, left: [Int], due: Int?, before: Int?, leaps: Bool, hand: Left, isMore: Bool)] = [:]
        /// `isMore`: one more tone of the chord that is there. Where the left hand is free, of two ways to one place that are worth the same the one that left out less.
        func offer(_ step: Int, _ worth: Double, _ left: [Int], _ due: Int?, _ before: Int?, leaps: Bool = false, hand: Left = Left(), isMore: Bool = false) {
            var worth = worth, hand = hand
            let left = left.filter { $0 != due }
            if isMore || due.map({ free[$0] != nil }) == true {
                // A bass note that comes by itself, below all that is there, begins its chord: those keys belonged to the chord before, too.
                let begins = time - hand.time > Self.together && due.map { free[$0]?.isLow == true } == true
                (hand.low, hand.high, hand.time) = (min(hand.low, keys[0]), begins ? keys[0] : max(hand.high, keys[0]), time)
                // The bass and another tone are there, not above all that was struck before: a new chord began.
                if let bound = hand.bound, hand.low <= bound, !isOpen(left) { (worth, hand.bound) = (worth + 1, nil) }
            }
            if let old = new[step], old.worth > worth || old.worth == worth && (chords.isEmpty || old.hand.lost + old.left.count <= hand.lost + left.count) { return }
            new[step] = (worth, left, due, before, leaps, hand, isMore)
        }
        // The note on this very key before one of the same name that may lie in any octave: the melody has its own, and the chord gets the key that comes for it.
        func due(_ notes: [Int], over low: Int = .max) -> Int? {
            keys.compactMap { key in notes.first { free[$0] == nil && names[$0] == key } }.first ?? notes.first {
                guard let own = free[$0] else { return false }
                return own.tones.contains(keys[0] % 12) && keys[0] < own.top && (!own.isLow || keys[0] < low)
            }
        }
        for (step, place) in open.sorted(by: { $0.key < $1.key }) {
            // The next key of the tune is that, and no tone of a chord.
            let isTune = !chords.isEmpty && steps.dropFirst(step + 1).first { !owed($0).isEmpty }?.contains { free[$0] == nil && names[$0] == keys[0] } == true
            func mine(_ left: [Int]) -> [Int] { isTune ? owed(left) : left }
            let chord = chord(step), fits = !isTune && isIn(chord, keys[0]), owes = !owed(place.left).isEmpty, own = due(mine(place.left), over: place.hand.low)
            if let own { offer(step, place.worth + 1, place.left, own, place.last, hand: place.hand) }
            // The next note of either hand: the other one may rest, or leave out what it has.
            var seen: Set<Int> = [], next = step + 1, stays = fits && own == nil ? 1.0 : -1
            while next < steps.count, seen.count < 2 {
                let isSame = self.chord(next) == chord, found = due(mine(steps[next]).filter { !seen.contains(sides[$0]) }, over: isSame ? place.hand.low : .max)
                // A chord begins with any of its tones.
                if found != nil || next == step + 1 && !owes && !isSame && !isTune && isIn(self.chord(next), keys[0]) {
                    var gain = next == step + 1 && !owes ? 1.0 : 0, hand = isSame ? place.hand : Left(lost: place.hand.lost + place.left.count - owed(place.left).count)
                    if let found, free[found] == nil || isSame && next == step + 1 { stays = min(stays, gain - 1) } else if !isSame {
                        // What is struck together is one chord. A tone that this one lacks does not lead on, and of those that belong to both only a bass note does before this one is complete.
                        let lacks = isOpen(place.left)
                        if time - place.hand.time <= Self.together || own != nil || fits && lacks && found.map({ free[$0]!.isLow }) != true { gain = 0 }
                        if gain > 0, !lacks { hand.bound = place.hand.high }
                    }
                    offer(next, place.worth + gain, isSame ? steps[next] + place.left.filter { free[$0] != nil } : all(next), found, place.last, hand: hand, isMore: found == nil)
                    if found != nil { break }
                }
                seen.formUnion(steps[next].map { sides[$0] })
                next += 1
            }
            offer(step, place.worth + stays, place.left, nil, place.last, hand: place.hand, isMore: fits && own == nil)
        }
        // The hands went somewhere else.
        let from = open.max { ($0.value.worth, $0.key == now ? 1 : 0, $0.key) < ($1.value.worth, $1.key == now ? 1 : 0, $1.key) }!, most = new.values.map(\.worth).max()!
        let isThrough = from.key == steps.count - 1 && owed(from.value.left).isEmpty
        for step in Set(keys.flatMap { places[$0] ?? [] }) {
            let cost = step > from.key ? Self.ahead : step == 0 ? isThrough ? Self.again : Self.start : starts.contains(step) ? Self.bar : Self.back, worth = from.value.worth + 1 - cost
            if worth > most - 3.1, let own = due(steps[step]) { offer(step, worth, all(step), own, from.value.last, leaps: true) }
        }
        let best = new.max { ($0.value.worth, $0.key) < ($1.value.worth, $1.key) }!
        open = [:]
        for (step, own) in new where own.worth > best.value.worth - 6 {
            if let due = own.due { hits.append(Hit(due: due, step: step, key: keys[0], time: time, velocity: velocity, before: own.before, leaps: own.leaps)) }
            open[step] = Place(worth: own.worth, left: own.left, last: own.due == nil ? own.before : hits.count - 1, hand: own.hand)
        }
        (isSure, fits, begun) = (new.allSatisfy { $0.key == best.key || $0.value.worth <= best.value.worth - 1 }, best.value.due != nil || best.value.isMore, nil)
        guard isSure else { return }
        (now, next) = (best.key, owed(best.value.left).isEmpty ? best.key + 1 : best.key)
        var at = open[now]!.last
        while let hit = at, !hits[hit].leaps { at = hits[hit].before }
        if at != leap { (leap, begun) = (at, at.map { hits[$0].step }) }
    }

    /// When each key was struck that fitted where the hands were.
    var fitting: Set<Double> {
        var out: Set<Double> = [], at = open[now]?.last
        while let hit = at { (out, at) = (out.union([hits[hit].time]), hits[hit].before) }
        return out
    }

    /// What shows of all that was played, by the note: of what was begun again only the last time. `run`: the same for all that was played in one go.
    var path: [Int: (step: Int, key: Int, time: Double, velocity: Int, run: Int)] {
        var out: [Int: (step: Int, key: Int, time: Double, velocity: Int, run: Int)] = [:], least = Int.max, run = 0, at = open[now]?.last
        while let hit = at.map({ hits[$0] }) {
            if hit.step < least, out[hit.due] == nil { out[hit.due] = (hit.step, hit.key, hit.time, hit.velocity, run) }
            if hit.leaps { (least, run) = (min(least, hit.step), run + 1) }
            at = hit.before
        }
        return out
    }
}
