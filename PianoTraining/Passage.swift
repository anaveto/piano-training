import Foundation
import Observation

/// How a note or a rest was played: green, yellow, red.
enum Mark { case right, off, wrong }

/// An exercise in the course of a session: when it sounds, and what the keyboard did with it. Times are seconds of the
/// Mac or iPad's own clock, as Core MIDI gives them to each key.
@MainActor @Observable
final class Passage {
    /// A key that was not asked for. `rest`: the note number of the rest that it was pressed in, which is red for it.
    /// `after`: ticks after the beginning at the tempo itself; `tick`: where that is in the music.
    struct Extra { let key: Int, staff: Int, tick: Double, after: Double, rest: Int? }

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
    /// Not while an exercise that comes before it decides: then the place of the number is empty.
    private(set) var hasTempo = true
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
        /// The notes that are hidden until they are scored: of an echo or a progression all, of a lead sheet those of the chords. Only they may lie in any octave.
        var secret: Set<Int> = []
        /// From each tick on the tones, 0 to 11, that are neither asked for nor wrong: those of the symbol that the form leaves out.
        var tensions: [(tick: Int, keys: Set<Int>)] = []
        /// A left hand that is free: what it has to play to each symbol. The notes on its staff only show how it could.
        var unders: [Under] = []
        /// In a style each stroke has its place: a tone of the chord at another moment is wrong. Below this key, where the app has the bass, it is not.
        var isRhythm = false, low = 0
        /// The drums that the app plays with it, and how loud.
        var drums: [Style.Beat] = [], drumming = 60
        /// Where the rhythm is free: the style that it has to have, from tick to tick.
        var feels: [Feel] = []
        /// A page of numbers in place of the staves (ChartView.swift): each bar with its chords, also by their names.
        var chart: [(tick: Int, names: [String], chords: [String])] = []
        /// From memory: the ticks of the symbols that are hidden until their chord was due.
        var hidden: Set<Int> = []
        /// The part of a beat that the first of two eighths has.
        var swing = 0.5
        /// Where the tempo changes, in order; the metronome counts only strong beats there if `isSparse`.
        var bends: [Bend] = [], isSparse = false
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
    var turns: [Bend] { tapping.map(\.bends) ?? (isFree ? [] : bends) }
    /// Notes that are played from memory: each is hidden until it is played or was due.
    let secret: Set<Int>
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
    /// The music waits in it for the notes, whatever comes before and after.
    @ObservationIgnored var isFree = false
    /// When that one is over: a beat after its last note.
    @ObservationIgnored private var over: Double?
    /// It was not there yet when the one before was over: that one is judged in the first beats of the wait.
    var comesLate = false
    /// It took the place of another one: so many seconds after the end of the one before it begins at the earliest, to be read.
    @ObservationIgnored var breath: Double?
    /// When it was put where the user looks, because nothing stood ready below the one before: then it comes in from below like a page that scrolls.
    @ObservationIgnored var cameIn: Double?
    /// The page shows it for the first time.
    var comesIn: Bool { cameIn.map { ProcessInfo.processInfo.systemUptime < $0 + 0.5 } ?? false }
    /// Its speed is pushed: what its heading says at a tempo, `more` with it. Where its tempo hangs on the one before, `waits`, that one is judged in the first beat of the wait.
    @ObservationIgnored var told: ((_ tempo: Int, _ more: String?, _ isKnown: Bool) -> (tempo: Int, caption: String, symbols: [(tick: Int, name: String, more: String)]))?
    @ObservationIgnored var waits = false
    /// The digits leave their place empty.
    static func blank(_ text: String, unless isKnown: Bool) -> String { isKnown ? text : String(text.map { $0.isNumber ? "\u{2007}" : $0 }) }
    func tell(_ tempo: Int, _ more: String?, _ isKnown: Bool) {
        guard let own = told?(tempo, isKnown ? more : nil, isKnown) else { return }
        (self.tempo, hasTempo, caption) = (own.tempo, isKnown, ([own.caption] + words).joined(separator: " · "))
        if share == 0.5 { (swung, other) = (swung.at(pace), other?.at(pace)) }
        if !own.symbols.isEmpty { tapping?.symbols = own.symbols }
    }
    let settings: Settings
    /// A press counts for a note up to so many seconds before or after its time.
    /// In Rhythm twice as far off as is green, at the most.
    var reach: Double { Double(tapping == nil ? settings.reach : min(settings.reach, 2 * settings.timing)) / 1000 }
    private(set) var marks: [Mark?]
    private(set) var extras: [Extra] = []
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
    /// Where the keys beside a note belong to it, and the grace notes: they are shown and not judged.
    @ObservationIgnored private var ornaments: [(key: Int, on: Double, off: Double)] = []
    @ObservationIgnored private var graces: [(key: Int, on: Double)] = []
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
        /// How long the key may be down for a green note.
        let held: ClosedRange<Double>
        var pressed = 0.0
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

    private struct Rest {
        let note: Int, staff: Int, voice: Int
        var on: Double, off: Double
        let slack: Double
        /// After a fermata: the note may sound on into it.
        let isOpen: Bool
        var checked = false, done = false
    }

    var end: Double { isFree ? over ?? .infinity : isScheduled ? start + sounds(piece.ticks) * tick : .infinity }
    /// Another one comes after it that is graded: it is heard first, or read.
    var isBefore: Bool { isPractice || tapping?.isHeard == true }
    /// Its time stands.
    var isScheduled: Bool { tick > 0 }

    /// The same music to be read before it counts: with the metronome, or in free tempo.
    func practice(isFree: Bool, keepsSecret: Bool) -> Passage {
        let own = again(isFree: isFree)
        (own.isPractice, own.keepsSecret) = (true, keepsSecret)
        return own
    }

    /// "Listen" or "Your turn", before its heading.
    func head(_ word: String) { caption = caption.map { "\(word): \($0)" } }

    /// The same music once more: in free tempo, where the app plays nothing with it, or played by the app, with nothing hidden.
    func again(isFree: Bool = false, isHeard: Bool = false) -> Passage {
        var settings = settings, plays = isHeard ? tapping ?? Tapping() : tapping
        // It goes to the other key anew.
        if let bass = plays?.bass { plays!.bass = bass.map { ($0.key - shift, $0.start, $0.end) } }
        if isHeard { (plays!.isHeard, plays!.secret) = (true, []) }
        (settings.options.transposes, settings.options.shift) = (shift != 0, shift)
        if isFree {
            (settings.options.accompanied, settings.options.sings, settings.options.rhythmOnly) = (false, false, false)
            plays?.bass = []
            plays?.plays = nil
            plays?.isAccompanied = false
            plays?.bends = []
            plays?.drums = []
        }
        // Without the words that it gets anew.
        let head = caption.map { $0.components(separatedBy: " · ").dropLast(words.count).joined(separator: " · ") }
        var lines = (told?(tempo, nil, true).caption ?? head ?? "").components(separatedBy: "\n")
        if isFree { lines[lines.count - 1] = lines.last!.components(separatedBy: " · ").map { $0.contains(" a minute") ? "in free tempo" : $0 }.joined(separator: " · ") }
        let own = Passage(piece, settings, grade: grade, tempo: tempo, hand: hand, caption: lines.joined(separator: "\n"), item: item, extract: (id, style ?? "", level ?? 0), accent: accent, tapping: plays, heart: isStepwise ? 1 : 0, isStepwise: isStepwise, isByHand: isByHand, swing: share)
        (own.isFree, own.bars, own.source, own.bends) = (isFree, bars, source, bends)
        return own
    }

    /// A page to leave notes out of, as the app plays it first: all of it, with both hands. `sings`: and the singer.
    func example(sings: Bool) -> Passage {
        var settings = settings, plays = Tapping(isHeard: true)
        (settings.options.hands, settings.options.transposes, settings.options.shift) = (2, shift != 0, shift)
        if sings { plays.bass = piece.sung }
        let own = Passage(piece, settings, tempo: tempo, caption: caption?.replacingOccurrences(of: Self.turn, with: "Listen"), item: item, extract: (id, style ?? "", level ?? 0), tapping: plays, spare: spare)
        (own.bars, own.source) = (bars, source)
        return own
    }
    /// What stands above it once it was heard.
    static let turn = "Your turn"

    init(_ piece: Piece, _ settings: Settings, grade: Int? = nil, tempo: Int? = nil, hand: Int? = nil, caption: String? = nil, item: String? = nil, extract: (id: String, style: String, level: Double)? = nil, strict: Strict? = nil, accent: Int = 0, shade: Shade? = nil, tapping: Tapping? = nil, heart: Double = 0, isStepwise: Bool = false, isByHand: Bool = false, swing: Double = 0.5, spare: Spare? = nil) {
        let options = settings.options, shift = options.moved(piece)
        var tapping = tapping
        // What the app plays of a tune goes to the other key as well.
        if shift != 0, let own = tapping { (tapping!.bass, tapping!.bassist) = (own.bass.map { ($0.key + shift, $0.start, $0.end) }, own.bassist.map { ($0.key + shift, $0.start, $0.end) }) }
        (self.piece, self.shift, beats, pulses) = (piece, shift, Beats(piece), Pulses(piece))
        (self.tapping, self.strict, self.accent, self.shade, self.isStepwise, self.isByHand, self.spare) = (tapping, strict, accent, shade, isStepwise, isByHand, spare)
        secret = heart > 0 ? piece.secret(heart, hand, rests: settings.judgeRests) : tapping?.secret ?? []
        self.settings = settings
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
        marks = Array(repeating: nil, count: piece.notes.count)
        extras = []
        scored = 0
        (hasBegun, spares, besides, pressed) = (false, [], 0, 0)
        (heard, pedals, expressed, faults, evenly, straight) = ([], [], Expression.Result(), [:], nil, [])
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
        ornaments = piece.notes.indices.filter { piece.notes[$0].touch == .ornament && isPlayed($0) }.map { (piece.notes[$0].key, time(piece.notes[$0].start), time(piece.notes[$0].end)) }
        graces = piece.notes.indices.filter { piece.notes[$0].touch == .grace && isPlayed($0) }.map { (piece.notes[$0].key, time(piece.notes[$0].start)) }
        // The lengths that stand in the exercise, in ticks.
        let values = Set(piece.notes.filter { $0.key > 0 && $0.end > $0.start && $0.touch != .grace && $0.touch != .ornament }.map { $0.end - $0.start }).sorted()
        // Where fermatas end, and the next key after each: for that the beat waits.
        let ends = settings.fermatas && tapping == nil && !isStepwise && !isPerformed ? Set(piece.notes.filter { $0.marks.contains(.fermata) && $0.end > $0.start }.map(\.end)) : []
        let strikes = ends.isEmpty ? [] : Set(played.values.joined().map(\.start)).sorted(), waits = ends.map { end in (end: end, next: strikes.first { $0 >= end }) }
        (fermatas, stood) = (Set(waits.compactMap(\.next)).sorted(), 0)
        let written = keys.flatMap { key, notes in
            // A note without a length, a fault of the file, cannot be played.
            let moments = Dictionary(grouping: notes) { piece.notes[$0].start }.filter { $0.value.contains { piece.notes[$0].end > piece.notes[$0].start } }.sorted { $0.key < $1.key }
            var longest = 0
            return moments.indices.map { index in
                let (on, group) = moments[index]
                let before = index > 0 ? between(moments[index - 1].key, on) / 2 : .infinity
                let next = index + 1 < moments.count ? moments[index + 1].key : .max
                let after = next < .max ? between(on, next) / 2 : .infinity
                // Where another voice strikes the key again, the note before ends.
                let end = group.map { piece.notes[$0].end }.max()!, off = min(end, next)
                // Voices that end together may be marked differently: as any of them is meant.
                let ranges = (other == nil ? [between] : [between, swungBetween]).flatMap { between in group.filter { piece.notes[$0].end == end }.map { note in
                    let tied = piece.notes[note].last.flatMap { $0 < off ? off - $0 : nil }, touch = piece.notes[note].touch
                    let least = max(least(off - on, at: on, among: values), touch == .tenuto ? Double(settings.leastShare) / 100 * Double(off - on) : 0)
                    let own = held(between(on, off), least: between(on, on + Int(least.rounded())), tied: tied.map { between(on, off - $0) + Double(settings.nextShare) / 100 * between(off - $0, off) } ?? 0, touch, again: off == next, isLast: off >= piece.ticks || ends.contains { on < $0 && $0 <= off }), more = more(on) + more(off)
                    return max(0, own.lowerBound - more)...own.upperBound + more
                } }
                // A longer note of another voice on the same key goes on under it.
                longest = max(longest, end)
                // The note of a broken chord may be struck from the beat on that the chord belongs to.
                let opens: Double = group.compactMap { spare?.opens[$0] }.min().map { between($0, on) } ?? 0, early: Double = min(far(on), before) + opens
                let isRolled = opens > 0 || group.contains { piece.notes[$0].touch == .rolled }
                let under = longest > end ? held(between(on, min(longest, next)), least: 0, .plain, again: false, isLast: min(longest, next) >= piece.ticks).upperBound : 0, staff = piece.notes[group[0]].staff
                let strikes = tapping == nil ? played[staff, default: []].map(\.start) : struck, exact = exact(on, own: min(before, after) * 2, strikes), lag = lag(on)
                // Swung, it lies nearer to the next note.
                let room = strikes.filter { $0 > on }.min().map { (between(on, $0) - lag) * 0.6 } ?? .infinity
                return Due(key: key, notes: group, staff: staff, voices: Set(group.map { piece.notes[$0].voice }),
                           on: time(on), off: time(off), early: early, late: min(far(on) + lag, after),
                           exact: exact, lag: lag, last: lag > 0 ? lag + min(exact, max(0.02, room)) : exact, rolled: isRolled,
                           held: ranges.map(\.lowerBound).min()!...max(under, ranges.map(\.upperBound).max()!), ringsFor: ends.contains(off) ? nil : rings(staff, at: off, among: played),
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
                           exact: .infinity, lag: 0, last: .infinity, rolled: false, held: 0...(.infinity), ringsFor: nil, isLeft: false, isUnder: false, tones: tones, isLow: isLow, top: under.top)
            }
        }
        dues = (written + free).sorted { ($0.on, $0.key) < ($1.on, $1.key) }
        if let spare {
            spares = dues.filter { !$0.notes.contains(where: spare.counts) }
            dues.removeAll { !$0.notes.contains(where: spare.counts) }
        }
        rests = piece.notes.indices.filter { settings.judgeRests && piece.notes[$0].key == 0 && isPlayed($0) }.map {
            let rest = piece.notes[$0]
            // The note before may last into the rest as far as its own green reaches, but at least half of the rest is heard.
            let before = piece.notes.filter { $0.key > 0 && $0.staff == rest.staff && $0.voice == rest.voice && $0.end == rest.start }
            return Rest(note: $0, staff: rest.staff, voice: rest.voice, on: time(rest.start), off: time(rest.end),
                        slack: min(([rest] + before).map { spread(between($0.start, $0.end)) }.max()!, max(Self.joined, between(rest.start, rest.end) / 2)) + lag(rest.start),
                        isOpen: waits.contains { $0.end <= rest.start && rest.start < $0.next ?? .max })
        }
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
        return max(0.02, min(most, own * Double(tapping.share) / 100, next * 0.6))
    }

    /// The written tone that a key stands for: of the hand it lies on; in a progression of a chord that is due, in whichever octave.
    func own(_ pressed: Int, at time: Double) -> Int {
        let key = pressed - shift
        if spare != nil { return meant(key, at: time) }
        if tapping?.isAnywhere == true {
            if let low = tapping?.low, key < low, step >= steps.count { return key }
            // Where the music waits it is one of those that are due.
            if step < steps.count { return steps[step].map { dues[$0] }.filter { $0.state == .waiting && isAnywhere($0) && ($0.key - key) % 12 == 0 }.min { abs($0.key - key) < abs($1.key - key) }?.key ?? key }
            return dues.filter { isAnywhere($0) || $0.key == key }.filter { $0.state == .waiting && ($0.key - key) % 12 == 0 && $0.on - time <= $0.early && time - $0.on <= $0.late }.min { (abs($0.on - time), abs($0.key - key)) < (abs($1.on - time), abs($1.key - key)) }?.key ?? key
        }
        guard let split = tapping?.split else { return key }
        let staff = hand ?? (key >= split ? 0 : 1)
        return piece.notes.first { $0.staff == staff && $0.key > 0 }?.key ?? key
    }

    /// Of a page with notes to leave out: a key that stands there is itself; any other one counts for a note of the bass or of a chord in another octave, by either hand.
    private func meant(_ key: Int, at time: Double) -> Int {
        // Where the music waits it is one of those that are due, or that may be left out before them.
        var near: [Due] = []
        if !isFree { near = (dues + spares).filter { isNear($0, time) } } else if let now = waiting {
            near = steps[step].map { dues[$0] }.filter { $0.state == .waiting }
            near += opened(now).map { dues[$0] }
            near += loose(now).map { spares[$0] }
        }
        near.removeAll { ($0.key - key) % 12 != 0 }
        if near.contains(where: { $0.key == key }) { return key }
        return near.filter { $0.notes.contains { spare!.parts[$0].map { $0 != .tune } ?? false } }.min { abs($0.on - time) < abs($1.on - time) }?.key ?? key
    }
    private func isNear(_ due: Due, _ time: Double) -> Bool { due.state == .waiting && due.on - time <= due.early && time - due.on <= due.late }

    /// It may be played in another octave.
    private func isAnywhere(_ due: Due) -> Bool { tapping?.isAnywhere == true && (tapping!.secret.isEmpty || due.notes.allSatisfy(tapping!.secret.contains)) }

    /// What was played at this tick is shown: with its bar, or at once where that is set and where the music waits for the notes.
    func isScored(at tick: Double) -> Bool { !isWithheld && (!settings.scoresBars || !steps.isEmpty || tick < Double(scored)) }
    /// The player says first how it went: until then nothing of it is shown.
    var isWithheld = false
    /// The colour of a note, as far as it is shown.
    func shown(_ note: Int) -> Mark? { isPractice ? nil : told(note) }
    private func told(_ note: Int) -> Mark? { isScored(at: Double(piece.notes[note].start)) ? marks[note] : nil }
    /// The note is not hidden, or not any longer.
    func isSeen(_ note: Int) -> Bool {
        // Of what a free left hand could play nothing comes up with its bar: its time goes on until the next symbol.
        if isModel(note) { return !secret.contains(note) || told(note) != nil }
        return !secret.contains(note) || isStepwise && piece.notes[note].start <= shownTo || piece.notes[note].start < max(keepsSecret ? 0 : scored, tapping?.shown ?? 0) || !keepsSecret && told(note) != nil
    }
    /// The same of the chord symbol that stands at a tick.
    func shows(symbol tick: Int) -> Bool {
        guard tapping?.hidden.contains(tick) == true else { return true }
        return piece.notes.indices.contains { isModel($0) && piece.notes[$0].start == tick } && piece.notes.indices.allSatisfy { !isModel($0) || piece.notes[$0].start != tick || told($0) != nil }
    }
    /// A note that only shows how a free left hand could play the chord.
    private func isModel(_ note: Int) -> Bool { tapping?.unders.isEmpty == false && piece.notes[note].staff == 1 }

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

    /// How much longer than its note a key may be down: a part of it, but of a long note no more than what is set. However fast, it does not come near to
    /// a note of twice its length, and joined notes may overlap.
    private func spread(_ length: Double) -> Double {
        min(Double(settings.length) / 100 * max(Double(settings.shortest) / 1000, length), Double(settings.longest) / 1000, max(Self.joined, Double(settings.longShare) / 100 * length))
    }
    /// Seconds by which joined notes overlap at any speed (Repp: 50 ms at four notes a second).
    private static let joined = 0.05

    /// Seconds in which a finger comes up to strike the same key again: 9 of 10 lifts of pianists who do so every 100 to 150 ms.
    private static let lift = 0.1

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
        // Any shorter is right too. At speed a dot asks for no more than a finger can do, and of the fastest notes what is asked of any note.
        case .staccato: 0...max(min(Double(settings.staccatoLeast) / 1000, length + spread), length * Double(settings.staccatoMost) / 100)
        case .ornament, .grace: 0...(.infinity)
        case .rolled: max(0, least - reach)...most
        }
    }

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
        pedals.removeAll { $0.tick >= sounds(from) - 60 }
        for index in dues.indices {
            if begin(dues[index]) >= next {
                dues[index].state = .waiting
                (dues[index].isShort, dues[index].isLong, dues[index].isResting, dues[index].isRinging, dues[index].pedal) = (false, false, false, false, nil)
                dues[index].notes.forEach { (marks[$0], faults[$0]) = (nil, nil) }
            } else if dues[index].state != .missed {
                dues[index].state = dues[index].off > start + sounds(from) * tick ? .again : .done
            }
        }
        for index in spares.indices {
            if begin(spares[index]) >= next {
                spares[index].state = .waiting
                spares[index].notes.forEach { marks[$0] = nil }
            }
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
        ornaments = ornaments.map { ($0.key, $0.on + shift, $0.off + shift) }
        graces = graces.map { ($0.key, $0.on + shift) }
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
        if isPractice { return (0, 0) }
        func counts(_ other: Int) -> Bool { staff == nil || other == staff }
        let (additional, excused, spoiled) = mistakes
        let judged = dues.filter { counts($0.staff) && (!shown || isScored(at: Double(begin($0)))) }.compactMap { spoiled[$0.notes[0]] != nil ? .wrong : marks[$0.notes[0]] }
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
        guard !extras.isEmpty else { return (others, [], [:]) }
        var additional = others, excused: Set<Int> = [], spoiled: [Int: Extra] = [:]
        var missed = dues.filter { marks[$0.notes[0]] == .wrong || marks[$0.notes[0]] == .off && ($0.came < -$0.exact || $0.came > $0.last) }
        for extra in extras {
            let time = start + extra.after * tick
            let near = missed.indices.map { (index: $0, late: time - missed[$0].on, staff: missed[$0].staff == extra.staff ? 0 : 1) }
                .filter { $0.late >= -reach && $0.late < (missed[$0.index].tones.isEmpty ? settings.mistakeBeats * Double(lapse) * tick : missed[$0.index].late) }.min { (abs($0.late), $0.staff) < (abs($1.late), $1.staff) }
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

    // MARK: Expression, and to hear it again

    /// A key as it was played, from tick to tick.
    struct Heard { let key: Int, velocity: Int, on: Double; var off: Double? }
    @ObservationIgnored private(set) var heard: [Heard] = []
    /// The right pedal, in ticks.
    @ObservationIgnored private(set) var pedals: [(tick: Double, down: Bool)] = []
    /// What counts of the loudness and the pedal.
    @ObservationIgnored private(set) var expressed = Expression.Result()

    /// Keeps a key or the pedal as it was moved.
    func keep(_ key: Int, _ down: Bool, _ velocity: Int, at time: Double) {
        let now = (time - start) / tick
        if down { heard.append(Heard(key: key, velocity: velocity, on: now)) } else if let index = heard.lastIndex(where: { $0.key == key && $0.off == nil }) { heard[index].off = now }
    }
    /// The keys that are down sound no longer.
    func letGo(at time: Double) { for index in heard.indices where heard[index].off == nil { heard[index].off = max(heard[index].on, (time - start) / tick) } }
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
        return own.map { Sheet.Sounding(key: $0.key + shift, on: (sounds($0.start) - sounds(first)) * pace, off: (sounds($0.end) - sounds(first)) * pace) }
    }

    /// Its notes for the test keyboard, with the loudness that is asked for; a log line holds about 1,000 characters.
    func tell(_ notes: [Piece.Note], _ asked: ((_ staff: Int, _ tick: Int) -> Double?)? = nil) {
        for first in stride(from: 0, to: notes.count, by: 50) {
            let part = notes[first..<min(first + 50, notes.count)].map { note -> String in
                let on = sounds(note.start), off = sounds(note.end)
                return "\(note.key == 0 ? 0 : note.key + shift):\(Int(on.rounded())):\(Int((note.touch == .staccato ? (on + off) / 2 : off).rounded())):\(note.staff)" + (asked?(note.staff, note.start).map { ":\(Int($0.rounded()))" } ?? "")
            }.joined(separator: " ")
            log.debug("notes start=\(self.start) tick=\(self.tick) \(part, privacy: .public)")
        }
    }

    /// What is said of the loudness and the pedal when it is over, and how much harder than usual the keys were struck on the whole.
    func express(touch: Double) -> (text: String?, touch: Double?) {
        let options = settings.options
        guard options.tells, tapping == nil, !isOverruled else { return (nil, nil) }
        let strokes = dues.filter { $0.velocity > 0 && $0.after != nil }.map { Expression.Stroke(tick: begin($0), key: $0.key, staff: $0.staff, velocity: $0.velocity, isAccented: $0.notes.contains { piece.notes[$0].marks.contains(.accent) }) }
        var words: [String] = []
        expressed = Expression.Result()
        func say(_ judged: Options.Judged, _ result: @autoclosure () -> Expression.Result) {
            guard judged != .no else { return }
            let result = result()
            words.append(result.text)
            if judged == .counted { (expressed.right, expressed.count) = (expressed.right + result.right, expressed.count + result.count) }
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
        blame(Evenness(recent, strict, timing: Double(settings.timing) / 1000, isOver: false), at: moments[moments.endIndex - 1 - Evenness.around], recent)
    }

    /// The part of its pair that a note on the off-beat had before it.
    private func share(_ own: Swung.Pairs, _ late: Double) -> Double { own.share + late / (Double(own.length) * tick) }

    /// Whether the page is swung and it was played even. One off-beat says little, with good pianists, too: the middle one of all does, from so
    /// many on as the tempo asks for, each against the middle one of the notes on the beat.
    private func findStraight() {
        guard settings.judgeTiming, !piece.swings.isEmpty else { return }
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
            for due in offs.filter({ share(own, $0.late) < border }).flatMap(\.dues) {
                straight.formUnion(dues[due].notes)
                if marks[dues[due].notes[0]] == .right { set(due, .off) }
            }
        }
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
        let own = strokes, even = Evenness(own, strict, timing: Double(settings.timing) / 1000)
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

    private var hasAll: Bool {
        // A melody stands out of what the same hand plays below it: how loud each note may be is judged there.
        func areFew(_ dues: [Due]) -> Bool { 100 * dues.filter { due in marks[due.notes[0]] == .off && faults[due.notes[0]].map { !Set($0).isSubset(of: [.loud, .soft]) } ?? true }.count <= settings.strict.offs * dues.count }
        // In Technique what is held while the others play is few among them: it counts by itself, too.
        return next == nil && !dues.isEmpty && wrong == 0 && areFew(dues) && (!isByHand || areFew(dues.filter(\.isUnder))) && expressed.right == expressed.count
    }

    /// Notes missed or played wrong, and other keys pressed.
    var wrong: Int {
        let (additional, excused, spoiled) = mistakes
        return dues.filter { marks[$0.notes[0]] == .wrong || spoiled[$0.notes[0]] != nil }.count + rests.filter { marks[$0.note] == .wrong && !excused.contains($0.note) }.count + additional.count
    }

    /// What was wrong with a note: what the hand did, for the sign beside it. `isSign`: the written letter, with another sign.
    enum Slip: Hashable {
        case early, late, even, short, long, downLate, upEarly, upLate, key(String, isSign: Bool), missed, rest, apart, loud, soft, extra, wrong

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

    /// Why each note is yellow or red, each wrong key, and each rest that was not kept.
    var reasons: [Reason] {
        if isPractice { return [] }
        let (additional, _, spoiled) = mistakes
        // A key by the name of what is pressed, also where another key is played than written; a note by its name on the page.
        let played = target ?? piece.key
        func name(_ key: Int, for wanted: Int? = nil) -> String { name(key + shift, wanted.map { $0 + shift }, in: played) }
        func name(_ key: Int, _ wanted: Int? = nil, in tone: MusicKey) -> String {
            let (note, sign) = tone.written(key), other = wanted.map { tone.written($0).note.step }
            return Self.letters[note.step % 7] + (note.alter > 0 ? "♯" : note.alter < 0 ? "♭" : sign || note.step == other ? "♮" : "")
        }
        func ms(_ seconds: Double) -> String { "\(Int((abs(seconds) * 1000).rounded())) ms" }
        func percent(_ share: Double) -> String { "\(Int((100 * share).rounded()))%" }
        var all: [Reason] = [], told: Set<Double> = []
        for due in dues {
            let note = due.notes[0], extra = spoiled[note], own = faults[note] ?? [], amounts = amounts[note] ?? [:], whole = due.off - due.on
            guard let mark = marks[note], mark != .right else { continue }
            // Where any key counts, its name says nothing.
            var slips: [Slip] = [], info: [String] = [], page = due.tones.isEmpty ? name(due.key, in: piece.key) : Set(due.notes.map { piece.notes[$0].key }).sorted().map { name($0, in: piece.key) }.joined(separator: " or "), written = tapping?.split == nil ? page + " " : ""
            func say(_ slip: Slip, _ words: String) { if !slips.contains(slip) { slips.append(slip); info.append(written.isEmpty ? words.prefix(1).uppercased() + words.dropFirst() : written + words) } }
            if mark == .wrong {
                if let extra { told.insert(extra.after) }
                if let extra, extra.key != due.key {
                    let own = name(extra.key, for: due.key), octaves = (extra.key - due.key) / 12, isSign = played.written(extra.key + shift).note.step == played.written(due.key + shift).note.step
                    let how = (extra.key - due.key) % 12 != 0 ? "instead of \(name(due.key))" : "\(abs(octaves) == 1 ? "an octave" : "\(abs(octaves)) octaves") too \(octaves > 0 ? "high" : "low")"
                    written = own + " "
                    say(.key(own, isSign: isSign), "played \(how)\(shift == 0 ? "" : " (written \(page))")")
                } else if extra != nil || due.state == .passed {
                    let came = extra.map { start + $0.after * tick - due.on } ?? due.came
                    say(came < 0 ? .early : .late, "\(came < 0 ? "early" : "late") by \(ms(came)): too far off to count")
                } else { say(.missed, due.tones.isEmpty ? "missed" : "not played\(due.isLow ? " as the lowest note" : "") before the next symbol") }
            } else {
                if let own = swung.offBeat(begin(due)), straight.contains(note) || !isTimely(due) && isStraight(due) {
                    say(.even, "even, not swung: \(ms(due.came)) before its place, after \(percent(share(own, due.came))) of the pair instead of \(percent(own.share))")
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
                        say(.long, "long\(touch), " + (due.lasted.map { "held \(time(Double($0) / 1000, false)) instead of \(time(whole)), green up to \(most)" } ?? "still held after \(most) instead of \(time(whole))"))
                    }
                }
                // What came early or late is apart from the others for that reason.
                if own.contains(.apart), slips.isEmpty { say(.apart, "not together with its chord, \(amounts[.apart] ?? "")") }
                if own.contains(.loud) { say(.loud, "loud, \(amounts[.loud] ?? "")") }
                if own.contains(.soft) { say(.soft, "soft, \(amounts[.soft] ?? "")") }
            }
            all.append(Reason(note: note, staff: due.staff, tick: Double(begin(due)), mark: mark, slips: slips, info: info))
        }
        for rest in rests where [.wrong, .off].contains(marks[rest.note]) && !extras.contains(where: { $0.rest == rest.note }) {
            let isPedal = marks[rest.note] == .off
            all.append(Reason(note: rest.note, staff: rest.staff, tick: Double(piece.notes[rest.note].start), mark: isPedal ? .off : .wrong, slips: [isPedal ? .upLate : .rest],
                              info: [isPedal ? "The pedal sounds on into the rest" : "A key is still down in the rest"]))
        }
        for extra in extras where !told.contains(extra.after) {
            let isSpare = steps.isEmpty && (extra.rest != nil || additional.contains { $0.after == extra.after }), name = name(extra.key)
            all.append(Reason(note: nil, staff: extra.staff, tick: extra.tick, mark: .wrong, slips: [isSpare ? .extra : .wrong],
                              info: [isSpare ? "\(name) extra: \(extra.rest == nil ? "there is no note there" : "there is a rest there")" : "\(name) is not asked for here"], extra: extra))
        }
        return all
    }

    /// For the log, when it is over: what it was judged by, and each note that is not green with its reason.
    var account: String {
        let all = reasons.sorted { $0.tick < $1.tick }, colors = dues.compactMap { marks[$0.notes[0]] }, options = settings.options
        func count(_ mark: Mark) -> Int { colors.filter { $0 == mark }.count }
        let rules = [!steps.isEmpty ? "no beat" : settings.judgeTiming ? "timing within \(settings.timing) ms" + (tapping.map { ", \($0.share) % of the way to the next note" } ?? "") : "timing not judged", settings.judgeLength ? nil : "length not judged",
                     settings.judgeWrongKeys ? nil : "other keys not counted", options.rhythmOnly ? "any key" : nil, options.transposes ? "\(shift) half steps from the page" : nil].compactMap { $0 }
        let faults = isClean ? ["clean"] : [next == nil ? nil : "not to its end", wrong == 0 ? nil : "\(wrong) wrong", count(.off) == 0 ? nil : "\(count(.off)) of \(dues.count) yellow, \(settings.strict.offs) % allowed",
                                            expressed.right == expressed.count ? nil : "\(felt.isEmpty ? "loudness and pedal" : "rhythm") \(expressed.right) of \(expressed.count)", evenly?.isClean == false ? "uneven: " + evenly!.problems.joined(separator: ", ") : nil].compactMap { $0 }
        return "\(count(.right)) green, \(count(.off)) yellow, \(count(.wrong)) red of \(dues.count), \(extras.count) other keys; \(rules.joined(separator: ", ")); \(faults.joined(separator: ", "))"
            + all.map { "; \($0.mark == .off ? "yellow" : "red") at \(Int($0.tick)) staff \($0.staff): \($0.info.joined(separator: ", "))" }.joined()
    }

    private static let letters = "CDEFGAB".map(String.init)
    private static func seconds(_ seconds: Double) -> String { seconds.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en"))) }
    /// The next shorter value that stands in the exercise, and how many seconds it lasts here.
    private func shorter(than due: Due) -> (name: String, lasts: Double)? {
        let length = due.notes.map { piece.notes[$0].end - piece.notes[$0].start }.max()!
        let next = piece.notes.filter { $0.key > 0 && $0.touch != .grace && $0.touch != .ornament && $0.end > $0.start }.map { $0.end - $0.start }.filter { $0 < length }.max()
        return next.flatMap { next in [1440: "a dotted half", 960: "a half", 720: "a dotted quarter", 480: "a quarter", 360: "a dotted eighth", 320: "a triplet quarter", 240: "an eighth", 160: "a triplet eighth", 120: "a sixteenth", 80: "a triplet sixteenth", 60: "a thirty-second"][next].map { ($0, Double(next) * tick) } }
    }

    /// What cost most of the points, in words; nil where all was right.
    var loss: String? {
        let part = 1 - Double(settings.yellow) / 100
        var cost: [String: (points: Double, count: Int)] = [:]
        for reason in reasons {
            let word = reason.words == ["held into rest"] ? "held into rest" : reason.mark == .wrong ? "wrong" : reason.words.first ?? "", old = cost[word] ?? (0, 0)
            cost[word] = (old.points + (reason.mark == .wrong ? 1 : part), old.count + 1)
        }
        let names = ["wrong": ("wrong note", "wrong notes"), "held into rest": ("rest with a key in it", "rests with a key in them"), "short": ("note let go too soon", "notes let go too soon"),
                     "long": ("note held too long", "notes held too long"),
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

    /// The end was not played, and up to there nothing was wrong: someone was called away.
    var isBrokenOff: Bool {
        let order = dues.sorted { $0.on < $1.on }
        guard extras.isEmpty, !isOverruled, let last = order.lastIndex(where: { marks[$0.notes[0]] != .wrong }) else { return extras.isEmpty && !isOverruled }
        return 5 * (order.count - 1 - last) > order.count && !order[...last].contains { marks[$0.notes[0]] == .wrong }
    }

    // MARK: Leaving notes out

    /// How it went: the beat, what counts, and the wrong keys.
    var spared: Spare.Result? {
        guard let spare else { return nil }
        func isHit(_ due: Due) -> Bool { [.right, .off].contains(marks[due.notes[0]]) }
        var out = Spare.Result(count: dues.count + expressed.count, keys: pressed, wrong: extras.count + others.count, more: besides)
        // In free tempo there is no beat to keep.
        for span in isFree ? [] : spare.spans {
            // On most strong beats the bass is the first note that counts; where it comes later, that is where the beat is heard.
            let own = dues.filter { span.contains(begin($0)) }
            if let first = own.map(begin).min() { out.beats.append(own.contains { begin($0) == first && isHit($0) }) }
        }
        let low = dues.filter { $0.notes.contains { spare.parts[$0] == .bass } }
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
            (heard, pedals, scored, over) = (keys, moves, max(scored, before), ended)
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
        let tone = tapping?.split == nil ? key - shift : own(key, at: 0), all = piece.notes.indices.filter { isPlayed($0) && piece.notes[$0].key > 0 && piece.notes[$0].end > piece.notes[$0].start }
        let same = all.filter { piece.notes[$0].key == tone }, written = same.isEmpty && tapping?.isAnywhere == true ? all.filter { (piece.notes[$0].key - tone) % 12 == 0 } : same
        if !written.isEmpty { return written.map { OwnVerdict.Place(note: $0, tick: piece.notes[$0].start, staff: piece.notes[$0].staff) }.sorted { ($0.tick, $0.staff) < ($1.tick, $1.staff) } }
        let wrong = extras.filter { $0.key == tone }.map(\.tick)
        // In free tempo no key has a time of its own.
        return (wrong.isEmpty && start > 0 ? heard.filter { $0.key == key }.map(\.on) : wrong).map { OwnVerdict.Place(note: nil, tick: within($0), staff: Double(tone) >= border ? 0 : 1) }
    }

    /// A key just before the first beat, or after the last bar, is marked in it.
    private func within(_ tick: Double) -> Int { min(piece.ticks - 1, max(0, Int(tick))) }

    /// Someone played, right or wrong: as many keys, at least, as the share that is set.
    var isPlayed: Bool { isOverruled || 100 * (dues.filter { marks[$0.notes[0]] == .right || marks[$0.notes[0]] == .off }.count + extras.count) >= settings.leastPlayed * dues.count }

    /// How each key was played, for the record (NoteLog.swift).
    var played: [[Int]] {
        dues.map { due in
            let mark = switch marks[due.notes[0]] { case .right: 2; case .off: 1; case .wrong: 0; case nil: -1 }
            return [begin(due), due.key, due.staff, mark, due.after ?? -9999, due.lasted ?? -1, due.velocity] + (spare.map { spare in due.notes.compactMap { spare.parts[$0]?.rawValue }.prefix(1) } ?? [])
        }
    }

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
        let all = dues.filter { $0.after != nil && $0.tones.isEmpty && marks[$0.notes[0]] != .wrong }.map { Double($0.after!) }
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

    // MARK: In free tempo

    /// What is struck together, in order; which of them is due, and when each one was played.
    @ObservationIgnored private var steps: [[Int]] = []
    @ObservationIgnored private var struck: [Double?] = []
    private(set) var step = 0
    /// The keys pressed last that belong to what comes after it: two in a row, and the music goes on from there.
    @ObservationIgnored private var lead: [(step: Int, due: Int, time: Double, isWrong: Bool)] = []

    /// No beat: the music waits for the notes.
    func free() {
        schedule(start: 0, tick: pace)
        steps = Dictionary(grouping: dues.indices) { begin(dues[$0]) }.sorted { $0.key < $1.key }.map(\.value)
        (struck, step, lead, over) = (Array(repeating: nil, count: steps.count), 0, [], nil)
    }

    /// Its last note was struck: a beat later it is over.
    func close(at time: Double) { if isFree, over == nil, isScheduled, waiting == nil { over = time + pace * Double(beat) } }
    /// All of it had its turn.
    var isThrough: Bool { isScheduled && next == nil }

    /// What may be left out from the last notes that counted to these, and was not played yet.
    private func loose(_ now: Int) -> [Int] {
        let before = step > 0 ? begin(dues[steps[step - 1][0]]) : 0
        return spares.indices.filter { spares[$0].state == .waiting && (before...max(before, now)).contains(begin(spares[$0])) }
    }
    /// The notes of broken chords that come after it and may come from this strong beat on.
    private func opened(_ now: Int) -> [Int] {
        guard let spare, !spare.opens.isEmpty else { return [] }
        return steps.dropFirst(step + 1).joined().filter { dues[$0].state == .waiting && dues[$0].notes.contains { spare.opens[$0].map { $0 <= now } ?? false } }
    }
    private func isThere(_ key: Int, from: Double, to: Double) -> Bool { spare.map { own in [from, to].contains { own.isThere(key, at: $0) } } ?? false }

    /// Where the music waits; nothing at its end.
    var waiting: Int? { step < steps.count ? begin(dues[steps[step][0]]) : nil }

    /// A key in free tempo: right if it is one of those that are due.
    func follow(_ key: Int, at time: Double, velocity: Int) {
        guard step < steps.count else { return }
        if spare != nil { (hasBegun, pressed) = (true, pressed + 1) }
        func due(in step: Int) -> Int? { step < steps.count ? steps[step].first { dues[$0].key == key && dues[$0].state == .waiting } : nil }
        func take(_ due: Int, _ step: Int, _ time: Double) {
            (dues[due].state, dues[due].after, dues[due].velocity) = (.done, 0, velocity)
            set(due, .right)
            log.notice("hit \(self.dues[due].key) \(self.place(due), privacy: .public), no beat")
            if struck[step] == nil { struck[step] = time }
        }
        func goOn() {
            while step < steps.count, steps[step].allSatisfy({ dues[$0].state != .waiting }) { step += 1 }
            // What counted is shown once it was played.
            if spare != nil { open(to: waiting ?? piece.ticks) }
        }
        if let own = due(in: step) {
            take(own, step, time)
            lead = []
            return goOn()
        }
        let now = Double(waiting!), before = step > 0 ? Double(begin(dues[steps[step - 1][0]])) : now
        // Of a trill the keys beside the note, and grace notes.
        if ornaments.contains(where: { abs($0.key - key) <= 2 && $0.on >= before * tick - 0.001 && $0.on <= now * tick + 0.001 }) || graces.contains(where: { $0.key == key && $0.on >= before * tick - 0.001 && $0.on <= now * tick + 0.001 }) { return pass(key, "an ornament or a grace note") }
        // A note of a broken chord may come from its strong beat on; and what may be left out before the next note that counts, or with it.
        if let own = opened(Int(now)).first(where: { dues[$0].key == key }) { return take(own, steps.firstIndex { $0.contains(own) }!, time) }
        if let own = loose(Int(now)).first(where: { spares[$0].key == key }) {
            (spares[own].state, besides) = (.done, besides + 1)
            return spares[own].notes.forEach { marks[$0] = .right }
        }
        let from = lead.last?.step ?? step
        if let next = due(in: from + 1).map({ ($0, from + 1) }) ?? (lead.isEmpty ? nil : due(in: from).map { ($0, from) }) {
            let isThere = isThere(key, from: before, to: now)
            lead.append((next.1, next.0, time, !isThere))
            // Some of what is due was played, or two in a row fit what comes after it: the rest was left out.
            if steps[step].contains(where: { dues[$0].state == .done }) || lead.count > 1 {
                for index in step..<next.1 {
                    for due in steps[index] where dues[due].state == .waiting && !lead.contains(where: { $0.due == due }) {
                        dues[due].state = .missed
                        set(due, .wrong)
                        log.notice("missed \(self.dues[due].key) \(self.place(due), privacy: .public): the music went on without it")
                    }
                }
                lead.forEach { take($0.due, $0.step, $0.time) }
                extras.removeLast(min(extras.count, lead.dropLast().filter(\.isWrong).count))
                lead = []
                return goOn()
            }
            if isThere { return pass(key, "it is on the page and was to be left out") }
        } else { lead = [] }
        if isThere(key, from: before, to: now) { return pass(key, "it is on the page and was to be left out") }
        log.notice("wrong \(key) at \(Int(now)): \(self.steps[self.step].filter { self.dues[$0].state == .waiting }.map { self.dues[$0].key }, privacy: .public) are due\(self.lead.isEmpty ? "" : "; it is what comes after them", privacy: .public)")
        extras.append(Extra(key: key, staff: Double(key) >= border ? 0 : 1, tick: now, after: now, rest: nil))
    }

    /// In free tempo the bars in which the music stood still: a step took more than twice the usual time for its length.
    func hesitations(_ bars: [Int]) -> [Bool] {
        let played = zip(steps, struck).compactMap { step, time in time.map { (tick: begin(dues[step[0]]), time: $0) } }
        let rates = zip(played, played.dropFirst()).map { (tick: $1.tick, rate: ($1.time - $0.time) / Double($1.tick - $0.tick), seconds: $1.time - $0.time) }
        guard rates.count > 3 else { return bars.dropLast().map { _ in false } }
        let usual = rates.map(\.rate).sorted()[rates.count / 2]
        return zip(bars, bars.dropFirst()).map { from, to in rates.contains { $0.tick >= from && $0.tick < to && $0.rate > 2 * usual && $0.seconds > 0.6 } }
    }

    /// Quarter notes a minute that it was played at.
    var ownTempo: Int? {
        let played = zip(steps, struck).compactMap { step, time in time.map { (tick: begin(dues[step[0]]), time: $0) } }
        guard let first = played.first, let last = played.last, last.time - first.time > 1 else { return nil }
        return Int((Double(last.tick - first.tick) / Double(Piece.quarter) / (last.time - first.time) * 60).rounded())
    }

    /// The same for each bar, up to the first note of the next one that was played; nothing where too little was.
    func tempos(_ bars: [Int]) -> [Double?] {
        let played = zip(steps, struck).compactMap { step, time in time.map { (tick: begin(dues[step[0]]), time: $0) } }
        return zip(bars, bars.dropFirst()).map { from, to in
            guard let first = played.first(where: { $0.tick >= from && $0.tick < to }), let last = played.first(where: { $0.tick >= to }) ?? played.last, last.tick > first.tick, last.time - first.time > 0.1 else { return nil }
            return Double(last.tick - first.tick) / Double(Piece.quarter) / (last.time - first.time) * 60
        }
    }

    /// The due note that a press at this time is for, and how far off it is.
    func match(_ key: Int, at time: Double) -> (due: Int, late: Double)? {
        // The keys of an ornament and the grace notes belong there, unless one comes in time for a later note.
        let ornament = ornaments.last { (settings.options.rhythmOnly || abs($0.key - key) <= 2) && time > $0.on && time < $0.off }?.on
            ?? graces.last { (settings.options.rhythmOnly || $0.key == key) && abs(time - $0.on) < reach }?.on
        return dues.indices.filter { (settings.options.rhythmOnly || dues[$0].key == key) && dues[$0].state == .waiting && dues[$0].tones.isEmpty }
            .map { (due: $0, late: time - dues[$0].on) }
            .filter { -$0.late <= dues[$0.due].early && $0.late <= dues[$0.due].late }
            .filter { ornament == nil || dues[$0.due].on <= ornament! || abs($0.late) <= Double(settings.timing) / 1000 }
            // Where any key counts it may be meant for a note that may be left out.
            .filter { found in !settings.options.rhythmOnly || !spares.contains { $0.state == .waiting && abs(time - $0.on) < abs(found.late) } }
            .min { abs($0.late) < abs($1.late) }
    }

    private func isTimely(_ due: Due) -> Bool { !settings.judgeTiming || due.rolled || due.came >= -due.exact && due.came <= due.last }

    func press(_ due: Int, late: Double, velocity: Int = -1) {
        for index in dues.indices where dues[index].isRinging && dues[index].key == dues[due].key { end(index, at: dues[due].on + late) }
        pressed += 1
        (dues[due].after, dues[due].velocity) = (Int(late * 1000), velocity)
        dues[due].state = .held
        dues[due].pressed = dues[due].on + late
        dues[due].came = late
        let mark: Mark = isTimely(dues[due]) ? .right : .off
        set(due, mark)
        // By the rhythm alone one key stands for everything that begins with it.
        if settings.options.rhythmOnly {
            for other in dues.indices where dues[other].on == dues[due].on && dues[other].state == .waiting {
                (dues[other].state, dues[other].after) = (.done, dues[due].after)
                set(other, mark)
            }
        }
        log.notice("hit \(self.dues[due].key) \(Int(late * 1000)) ms \(self.place(due), privacy: .public), \(mark == .right ? "green" : "yellow", privacy: .public), \(!self.settings.judgeTiming || self.dues[due].rolled ? "any time" : "\(Int(self.dues[due].exact * 1000)) ms", privacy: .public) allowed")
        compare(due)
    }

    /// A press that no waiting note is for. The right key far too late is no further mistake: its note is red already.
    /// Nor is a key from before a break that is played once more.
    func pressWrong(_ key: Int, at time: Double) {
        if tapping?.isHeard == true { return pass(key, "the app plays") }
        pressed += 1
        if let spare {
            if let own = spares.indices.filter({ (settings.options.rhythmOnly || spares[$0].key == key) && isNear(spares[$0], time) }).min(by: { abs(spares[$0].on - time) < abs(spares[$1].on - time) }) {
                (spares[own].state, besides) = (.done, besides + 1)
                return spares[own].notes.forEach { marks[$0] = .right }
            }
            // On the page at this beat, a little before it too, or in its chord.
            if [time - reach, time + reach].contains(where: { spare.isThere(key, at: written(($0 - start) / tick)) }) { return pass(key, "it is on the page and was to be left out") }
        }
        if tapping?.unders.isEmpty == false { under.append(Struck(key: key, on: time)) }
        // A tone of the chord once more, in another octave, is no mistake.
        if tapping?.isAnywhere == true, dues.contains(where: { isAnywhere($0) && ($0.key - key) % 12 == 0 && time > $0.on - reach && time < $0.off && (tapping?.isRhythm != true || key < tapping!.low || abs(time - $0.on) <= max(0.06, $0.exact)) }) { return pass(key, "a tone of the chord in another octave") }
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
            return
        }
        // A key beside an ornamented note, or a grace note.
        if ornaments.contains(where: { abs($0.key - key) <= 2 && time > $0.on - reach && time < $0.off + Double(settings.timing) / 1000 }) || graces.contains(where: { $0.key == key && abs(time - $0.on) < 2 * reach }) { return pass(key, "an ornament or a grace note") }
        let near = dues.indices.filter { [.waiting, .missed].contains(dues[$0].state) }.min { abs(dues[$0].on - time) < abs(dues[$1].on - time) }
        log.notice("wrong \(key) at \(Int(self.written((time - self.start) / self.tick)))\(near.map { "; the nearest open note is \(self.dues[$0].key) \(self.place($0)), \(Int((time - self.dues[$0].on) * 1000)) ms" } ?? "; no note is open", privacy: .public)\(self.settings.judgeWrongKeys && !self.settings.options.rhythmOnly ? "" : "; not counted", privacy: .public)")
        guard settings.judgeWrongKeys, !settings.options.rhythmOnly else { return }
        let staff = Double(key) >= border ? 0 : 1
        let rest = rests.indices.first {
            rests[$0].staff == staff && !rests[$0].done && time >= rests[$0].on && time < rests[$0].off - reach
        }
        if let rest { fail(rest, "\(key) pressed") }
        extras.append(Extra(key: key, staff: staff, tick: written((time - start) / tick), after: (time - start) / tick, rest: rest.map { rests[$0].note }))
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
            if due.state == .waiting, time > due.on + due.late {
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
        for index in rests.indices where !rests[index].done {
            let rest = rests[index]
            if !rest.checked, !rest.isOpen, time > rest.on + rest.slack {
                rests[index].checked = true
                let held = dues.indices.filter { dues[$0].state == .held && dues[$0].staff == rest.staff && dues[$0].voices.contains(rest.voice) && dues[$0].off <= rest.on + 0.001 }
                if !held.isEmpty { fail(index, "\(held.map { dues[$0].key }) still down") }
                // One mistake counts once: the rest is red, the note before it no longer yellow.
                for due in held {
                    dues[due].isResting = true
                    if dues[due].isLong, isTimely(dues[due]) { set(due, .right) }
                    dues[due].isLong = false
                }
            }
            if !rests[index].done, time > rest.off {
                rests[index].done = true
                marks[rest.note] = .right
            }
        }
    }

    private func fail(_ rest: Int, _ why: String) {
        rests[rest].done = true
        marks[rests[rest].note] = .wrong
        log.notice("rest not kept at \(self.piece.notes[self.rests[rest].note].start) staff \(self.rests[rest].staff): \(why, privacy: .public)")
    }

    private func place(_ due: Int) -> String { "at \(begin(dues[due])) staff \(dues[due].staff)" }

    private func pass(_ key: Int, _ why: String) { log.notice("no mistake \(key): \(why, privacy: .public)") }

    private func set(_ due: Int, _ mark: Mark) { dues[due].notes.forEach { marks[$0] = mark } }
}
