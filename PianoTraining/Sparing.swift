import Foundation

/// The steps of Leaving notes out at sight, in their order: what has to be there on a page of piano music that is too hard, and how much help it gives.
enum SpareStep: String, Codable, CaseIterable, Identifiable {
    case first, strong, outer, tune, chord, octaves, repeats, figures, inner, own, singer, choir, stage

    var id: Self { self }

    var name: String {
        switch self {
        case .first: "The first beat"
        case .strong: "Every strong beat"
        case .outer: "Bass and tune"
        case .tune: "The whole tune"
        case .chord: "The chord"
        case .octaves: "Without octaves"
        case .repeats: "Without repeated notes"
        case .figures: "Without figures"
        case .inner: "Without inner notes"
        case .own: "Your own choice"
        case .singer: "With a singer"
        case .choir: "With a choir"
        case .stage: "Orchestra and stage"
        }
    }

    /// Between the staves and the keys: what to do, in a line. `isAlone`: the app plays nothing with it. `sings`: it sings the singer's part.
    func task(isAlone: Bool = false, sings: Bool = true) -> String {
        switch self {
        case .first: "Play only the lowest note of each bar, on its first beat." + (isAlone ? "" : " The app plays the grey notes.")
        case .strong: "Play only the lowest note on each strong beat." + (isAlone ? "" : " The app plays the grey notes.")
        case .outer: "Play the lowest note and the tune, but only on the strong beats."
        case .tune: "Play the whole tune, and the lowest note on the strong beats."
        case .chord: "Play the tune, the bass and one more note of each chord."
        case .octaves: "Leave out the grey notes, which double others an octave away. You need the tune, the bass and one note of each chord."
        case .repeats: "Leave out the grey notes, which you have just played. You need the tune, the bass and one note of each chord."
        case .figures: "Leave out the grey notes between the beats. You need the tune, the bass and one note of each chord."
        case .inner: "Leave out the grey notes inside the chords. You need the tune, the bass and one note of each chord."
        case .own: "Choose what to leave out: the grey disappears on the first beat. You need the tune, the bass and one note of each chord."
        case .singer: (sings && !isAlone ? "The app sings. " : "") + "Play the bass and the chords, and the tune only where \(sings && !isAlone ? "nobody sings" : "the singer has a rest")."
        case .choir: "Play the highest and the lowest voice, and as much of the others as you can."
        case .stage: "Play the tune, the bass and one note of each chord, and as much more as you can. In an opera " + (sings && !isAlone ? "the app sings, and you need the tune only where nobody sings." : "you need the tune only where the singers have a rest.")
        }
    }

    /// The app plays what is left out.
    var sounds: Bool { self == .first || self == .strong }
    /// The app sings the singers' part; as long as it does, the tune is theirs.
    var sings: Bool { self == .singer || self == .stage }
    /// The tune counts.
    var hasTune: Bool { !sounds }
    /// From here on what is played beside it, in time, is a plus.
    var isOpen: Bool { [.own, .singer, .choir, .stage].contains(self) }
    /// What it teaches to leave out, of which its music has much.
    var kind: Spare.Kind? { [.octaves: .octave, .repeats: .repeated, .figures: .figure, .inner: .inner][self] }

    /// Levels that its pages stand above the player's own in Sight reading; more of them after some good pages, `steps`.
    func above(_ steps: Int) -> Double {
        switch self {
        case .first, .strong: 0
        case .outer: steps < 2 ? 0 : 1
        case .tune: 1
        case .chord: steps < 2 ? 1 : 2
        case .octaves, .repeats, .figures, .inner, .own, .singer, .choir: 2
        case .stage: steps < 2 ? 2 : 3
        }
    }

    /// No page is harder than this for someone who reads at that level: bass and tune of it are then as hard as what goes in Sight reading.
    static func hardest(for own: Double) -> Double { min(10, own + (own < 5.5 ? 2 : 3)) }
}

/// Which music its pages come from.
enum SpareMusic: String, Codable, CaseIterable {
    case all = "All kinds", theatre = "Opera and musicals"

    var about: String {
        switch self {
        case .all: "Pieces for piano, songs, choirs, symphonies and operas, as each step needs them."
        case .theatre: "Only music from operas, operettas and musicals. There is none for “With a choir”: that step has its hymns and chorales."
        }
    }
}

/// The settings of Leaving notes out at sight.
struct Sparing: Codable, Equatable {
    var music = SpareMusic.all
    /// Without the automatic mode: the step, and the levels of the pages, in tenths of the measure of the extracts.
    var step = SpareStep.first
    var levelLow = 20
    var levelHigh = 40
    /// Per cent of the strong beats on which a note that counts has to come, and of the keys that may be wrong.
    var beats = 90
    var wrong = 5
    /// After a stop comes an easier page, with the strong beats alone.
    var easier = true
    /// The music that its pages come from, and the keys, one drawn for each page.
    var reading = Reading()
    var keys = MusicKey.major.union(MusicKey.minor)
    /// The app plays each page before it is played; and no beat, the music waits for the notes that count.
    var listens = false
    var isFree = false
    /// How loud a note is comes after the beat. The app sings in songs.
    var options: Options = {
        var own = Options()
        (own.dynamics, own.sings) = (.no, true)
        return own
    }()

    /// So many strong beats may be missed: never two in a row.
    func missed(of beats: Int) -> Int { Int((Double(beats * (100 - self.beats)) / 100).rounded()) }
    /// So many keys may be wrong. One slip is no fault on any page.
    func wrong(of keys: Int) -> Int { max(1, Int((Double(keys * wrong) / 100).rounded())) }
}

/// Which line has the tune, where the rule takes the wrong one: said by a tap on one of its notes and kept with the extract.
struct TuneLine: Codable, Equatable {
    let staff: Int, voice: Int
    /// From the top of the voice's chords.
    let place: Int

    private static let file = URL.applicationSupportDirectory.appending(path: "tunes.json")
    @MainActor static var all: [String: TuneLine] = Kept.read([String: TuneLine].self, file, "the lines that you marked as the tune") ?? [:]

    /// The line that goes through a note.
    init(_ note: Int, of piece: Piece) {
        let own = piece.notes[note]
        (staff, voice) = (own.staff, own.voice)
        place = Set(piece.notes.filter { $0.staff == own.staff && $0.voice == own.voice && $0.start == own.start && $0.end > $0.start && $0.key > own.key }.map(\.key)).count
    }

    @MainActor static func keep(_ line: TuneLine, for id: String) {
        all[id] = line
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Kept.write(JSONEncoder().encode(all), to: file)
        } catch { log.error("tunes not written: \(error, privacy: .public)") }
    }
}

/// What counts of a page, by the rule that most accompanists give: the beat goes on, with the bass, the tune and one note more of the chord. All else may go.
/// Which notes these are, in music for piano: work/learning-paths/research/leaving-out.md has the sources and the figures.
struct Spare {
    /// Why a note counts, and what the others are: the same note an octave away, the same key within a beat, a note between the beats, one inside a chord.
    enum Part: Int { case bass, tune, chord }
    enum Kind: String { case octave, repeated, figure, inner }

    private struct Stroke: Hashable { let key: Int, start: Int }

    let step: SpareStep
    /// The line that was named as the tune.
    let line: TuneLine?
    /// By the number of the note: what counts, and what may be left out.
    private(set) var parts: [Int: Part] = [:]
    private(set) var kinds: [Int: Kind] = [:]
    /// From each strong beat to the next one.
    let spans: [Range<Int>]
    /// The beats that are looked at for wrong keys, from which tick on, and the tones 0 to 11 that are never wrong in each: those of the page there, and of its chord.
    private let beat: Int, origin: Int
    private var tones: [Set<Int>] = []
    /// A note of a chord that is broken may come from its strong beat on.
    private(set) var opens: [Int: Int] = [:]

    /// The strong beats of a bar: 1 and 3 in 4/4, both in 6/8, 1 in 2/4 and 3/4.
    static func strong(_ beats: Int, _ unit: Int) -> [Int] {
        let beat = 4 * Piece.quarter / unit, bar = beats * beat, longest = 3 * Piece.quarter
        if Piece.isCompound(beats, unit) {
            let group = 3 * beat
            return Array(stride(from: 0, to: bar, by: group < longest / 2 ? bar : group))
        }
        if bar <= longest || beats < 2 { return [0] }
        // The largest even part of it that is no longer than three quarters; in 5/4 and 7/4 the bar falls into two parts.
        if let parts = (2...beats).first(where: { beats % $0 == 0 && bar / $0 <= longest }), parts < beats || beats < 5 { return Array(stride(from: 0, to: bar, by: bar / parts)) }
        return [0, (beats + 1) / 2 * beat]
    }

    /// `line`: where the tune is, if not at the top of the right hand.
    init(_ piece: Piece, _ step: SpareStep, line: TuneLine? = nil) {
        (self.step, self.line) = (step, line)
        beat = piece.isCompound ? 3 * piece.beat : Piece.quarter
        origin = piece.upbeat % beat == 0 ? 0 : piece.upbeat % beat - beat
        let notes = piece.notes, struck = notes.indices.filter { notes[$0].key > 0 && notes[$0].end > notes[$0].start && notes[$0].touch != .grace }
        let first = piece.upbeat > 0 ? piece.upbeat - piece.bar : 0
        let beats = stride(from: first, to: piece.ticks, by: piece.bar).flatMap { bar in (step == .first ? [0] : Self.strong(piece.beats, piece.unit)).map { bar + $0 } }.filter { $0 >= 0 && $0 < piece.ticks }
        spans = zip(beats, beats.dropFirst() + [piece.ticks]).map { $0..<$1 }
        let left = struck.filter { notes[$0].staff == 1 }

        // The bass: the lowest note of the left hand at each strong beat, or the first after it.
        for span in spans {
            let own = left.filter { span.contains(notes[$0].start) }, at = own.map { notes[$0].start }.min()
            if let low = own.filter({ notes[$0].start == at }).min(by: { notes[$0].key < notes[$1].key }) { parts[low] = .bass }
        }
        if step.hasTune {
            var tune = Self.tune(piece, struck, line)
            if step == .outer { tune = tune.filter { note in spans.contains { $0.lowerBound == notes[note].start } } }
            // Where the singer has it, it is theirs.
            if step.sings { tune = tune.filter { note in !piece.sung.contains { $0.start < notes[note].start + Piece.quarter / 2 && $0.end > notes[note].start } } }
            for note in tune where parts[note] == nil { parts[note] = .tune }
        }
        if ![.first, .strong, .outer, .tune, .choir].contains(step) {
            for span in spans {
                let own = struck.filter { span.contains(notes[$0].start) }
                guard let bass = own.first(where: { parts[$0] == .bass }).map({ notes[$0].key }) else { continue }
                let held = struck.filter { parts[$0] != nil && notes[$0].start < span.lowerBound && notes[$0].end > span.lowerBound }
                let there = Set((own.filter { parts[$0] != nil } + held).map { (notes[$0].key - bass + 120) % 12 })
                if !there.isDisjoint(with: [3, 4]) { continue }
                // The third above the bass, else the seventh, else another one that stands on the beat or in the left hand; the first that comes.
                let rest = own.filter { parts[$0] == nil }.sorted { (notes[$0].start, notes[$0].key) < (notes[$1].start, notes[$1].key) }
                func with(_ steps: Set<Int>) -> Int? { rest.first { steps.contains((notes[$0].key - bass + 120) % 12) } }
                let other = rest.first { !there.contains((notes[$0].key - bass + 120) % 12) && (notes[$0].start == span.lowerBound || notes[$0].staff == 1) }
                guard let chosen = with([3, 4]) ?? (there.isDisjoint(with: [10, 11]) ? with([10, 11]) : nil) ?? other else { continue }
                parts[chosen] = .chord
                if notes[chosen].start > span.lowerBound { opens[chosen] = span.lowerBound }
            }
        }
        // Two voices on one key are one stroke.
        let named = Dictionary(parts.map { (Stroke(key: notes[$0].key, start: notes[$0].start), $1) }) { first, _ in first }
        for note in struck where parts[note] == nil { parts[note] = named[Stroke(key: notes[note].key, start: notes[note].start)] }

        for note in notes.indices where parts[note] == nil && notes[note].key > 0 {
            let own = notes[note], same = struck.filter { $0 != note && (notes[$0].key - own.key) % 12 == 0 }
            let isDoubled = same.contains { notes[$0].start == own.start && notes[$0].key != own.key && (parts[$0] != nil || notes[$0].key < own.key) }
            let isAgain = same.contains { notes[$0].key == own.key && notes[$0].start < own.start && own.start - notes[$0].start <= Piece.quarter }
            kinds[note] = own.end == own.start || own.touch == .grace ? .figure : isDoubled ? .octave : isAgain ? .repeated : (own.start - first) % beat != 0 ? .figure : .inner
        }
        // A note that goes on under a tie looks as the one that it goes on from.
        for note in notes.indices where notes[note].key > 0 && notes[note].end == notes[note].start {
            let before = struck.last { notes[$0].key == notes[note].key && notes[$0].staff == notes[note].staff && notes[$0].start < notes[note].start && notes[$0].end > notes[note].start }
            if let before { (parts[note], kinds[note]) = (nil, kinds[before]) }
        }
        for from in stride(from: origin, to: max(1, piece.ticks), by: beat) {
            let span = spans.last { $0.lowerBound <= from } ?? 0..<beat
            var own: Set<Int> = []
            for note in struck.map({ notes[$0] }) {
                let isHere = note.start < from + beat && note.end > from, isHeld = note.start <= span.lowerBound && note.end > span.lowerBound
                let isUnder = note.staff == 1 && note.start < span.upperBound && note.end > span.lowerBound
                if isHere || isHeld || isUnder { own.insert(note.key % 12) }
            }
            tones.append(own)
        }
    }

    /// Each highest note of the right hand that starts while no higher one is held; of the line that was said, its own. In fast runs only the notes on the beat and
    /// the half beat.
    private static func tune(_ piece: Piece, _ struck: [Int], _ line: TuneLine?) -> [Int] {
        let notes = piece.notes, hand = struck.filter { notes[$0].staff == line?.staff ?? 0 && (line == nil || notes[$0].voice == line!.voice) }
        let moments = Dictionary(grouping: hand) { notes[$0].start }.sorted { $0.key < $1.key }
        let top = moments.compactMap { start, own -> Int? in
            let down = own.sorted { notes[$0].key > notes[$1].key }
            if let line { return down[min(line.place, down.count - 1)] }
            return hand.contains { notes[$0].start < start && notes[$0].end > start && notes[$0].key > notes[down[0]].key } ? nil : down[0]
        }
        let half = Piece.quarter / 2, fast = zip(top, top.dropFirst()).map { notes[$1].start - notes[$0].start < half }
        return top.indices.filter { index in
            if (notes[top[index]].start - piece.upbeat) % half == 0 { return true }
            // A run: three steps and more, one after the other.
            var (from, to) = (index, index)
            while from > 0, fast[from - 1] { from -= 1 }
            while to < fast.count, fast[to] { to += 1 }
            return to - from < 3
        }.map { top[$0] }
    }

    func counts(_ note: Int) -> Bool { parts[note] != nil }
    /// The part of the notes that has to be there.
    var share: Double { Double(parts.count) / Double(max(1, parts.count + kinds.count)) }
    /// The part that this kind has of all.
    func share(of kind: Kind) -> Double { Double(kinds.values.filter { $0 == kind }.count) / Double(max(1, parts.count + kinds.count)) }

    /// It stands there in grey. `hasBegun`: its first beat has come. `isOver`: it was played, and shows what counted.
    func isGrey(_ note: Int, hasBegun: Bool, isOver: Bool) -> Bool {
        guard let kind = kinds[note] else { return false }
        if let own = step.kind { return kind == own || isOver }
        return !step.isOpen || isOver || !hasBegun && step != .stage
    }

    /// A key that is on the page at this beat, in any octave, or in its chord.
    func isThere(_ key: Int, at tick: Double) -> Bool {
        tones[min(tones.count - 1, max(0, Int(tick) - origin) / beat)].contains((key % 12 + 12) % 12)

    }

    /// How a page went. `beats`: whether a note that counts came on each strong beat that has one.
    struct Result: Equatable {
        var beats: [Bool] = []
        /// Of what counts: green 1, yellow what is set.
        var points = 0.0, count = 0
        /// The keys that were struck; those that are neither on the page there nor in its chord; and notes in time that need not have been played.
        var keys = 0, wrong = 0, more = 0
        /// The bass notes that came, and all of them: with the tune alone the beat goes on, but nothing carries it.
        var bass = 0, basses = 0

        static func + (a: Result, b: Result) -> Result {
            Result(beats: a.beats + b.beats, points: a.points + b.points, count: a.count + b.count, keys: a.keys + b.keys, wrong: a.wrong + b.wrong, more: a.more + b.more, bass: a.bass + b.bass, basses: a.basses + b.basses)
        }

        var share: Double { count == 0 ? 0 : points / Double(count) }
        var kept: Int { beats.filter { $0 }.count }
        /// Two strong beats in a row without a note: the music stood still.
        var isStopped: Bool { zip(beats, beats.dropFirst()).contains { !$0 && !$1 } || beats == [false] }

        /// Two bass notes of three.
        var hasBass: Bool { 3 * bass >= 2 * basses }

        /// The beat went on, what counts was there, the bass too, and few keys were wrong. `least`: the share that has to be there.
        func isGood(_ settings: Sparing, least: Double) -> Bool {
            !isStopped && beats.count - kept <= settings.missed(of: beats.count) && share >= least && hasBass && wrong <= settings.wrong(of: keys)
        }

        var words: String {
            [share.formatted(.percent.precision(.fractionLength(0))) + " of what counts", beats.isEmpty ? nil : "\(kept) of \(counted(beats.count, "strong beat"))", hasBass ? nil : "\(bass) of \(counted(basses, "bass note"))",
             wrong == 0 ? nil : counted(wrong, "wrong key"), more == 0 ? nil : "\(counted(more, "note")) more"].compactMap { $0 }.joined(separator: " · ")
        }
    }
}
