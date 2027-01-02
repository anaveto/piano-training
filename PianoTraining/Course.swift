import Foundation
import Observation

/// The automatic mode of one training. An item is a note, a number of notes in a row, a chord, or a key at a grade.
/// It waits, is being learned, or is known. Notes and chords have to be known without a miss: only right answers in a row,
/// each farther from the last one, up to one on the next day, make them known, and a single miss starts them again. A key
/// is known when its exercises are right at the tempo that is set; sight reading is kept where about 80 % are right.
/// These numbers are the first values of `Rule` and `Settings`; the user sets them.
@MainActor @Observable
final class Course {
    enum Stage: String, Codable { case waiting, learning, known }

    struct Item: Codable, Equatable {
        var stage = Stage.waiting
        /// Steps done on the way to being known: right and quick answers in a row, each at its time.
        var steps = 0
        /// Being learned: the question from which on the next right answer is a step.
        var when = 0
        /// Known, or one step from it: the day from which on the next right answer counts, and the days to the one after.
        var due = 0, gap = 0
        /// Misses in a row.
        var misses = 0
        /// Being learned: since which question.
        var since = 0
        /// It was answered, or shown with its notes.
        var shown = false
        /// Sight reading: the staff that comes alone the next time.
        var hand: Int?
        /// The check-up took it as learned, and it was not asked since.
        var isTaken: Bool?
        /// When it became firm, in questions as `since`.
        var firm: Int?

        init() {}

        /// What an earlier version did not save keeps its first value.
        init(from decoder: Decoder) throws {
            let saved = try decoder.container(keyedBy: CodingKeys.self)
            stage = try saved.decodeIfPresent(Stage.self, forKey: .stage) ?? stage
            steps = try saved.decodeIfPresent(Int.self, forKey: .steps) ?? steps
            when = try saved.decodeIfPresent(Int.self, forKey: .when) ?? when
            due = try saved.decodeIfPresent(Int.self, forKey: .due) ?? due
            gap = try saved.decodeIfPresent(Int.self, forKey: .gap) ?? gap
            misses = try saved.decodeIfPresent(Int.self, forKey: .misses) ?? misses
            since = try saved.decodeIfPresent(Int.self, forKey: .since) ?? since
            shown = try saved.decodeIfPresent(Bool.self, forKey: .shown) ?? shown
            hand = try saved.decodeIfPresent(Int.self, forKey: .hand)
            isTaken = try saved.decodeIfPresent(Bool.self, forKey: .isTaken)
            firm = try saved.decodeIfPresent(Int.self, forKey: .firm)
        }
    }

    private struct Saved: Codable {
        /// The first files had no number; one right answer made a chord known there. Since the third the kinds of question besides single notes stand in
        /// Notes and chords by ear.
        var version: Int? = 3
        var items: [String: Item] = [:]
        /// Questions answered.
        var asked = 0
        /// Seconds that the last right answers took.
        var times: [Double] = []
        /// Chords: the other ways of writing that were asked, as "maj7 Δ".
        var writings: [String]?
        /// Sight reading: beats a minute, and the exercises played.
        var tempo: Int?
        var seen: Set<String> = []
        /// The level at which extracts of each style are read, and how many were.
        var levels: [String: Double]?
        var read: [String: Int]?
        /// The tempos that the player set by hand, by the same names as in `levels`: each holds although the app would not go so slowly or so fast by itself.
        var byHand: [String: Double]?
        /// How often each tempo in them was too fast: until the first time it grows in large steps.
        var fails: [String: Int]?
        /// The day on which it was too fast last.
        var fellOn: [String: Int]?
        /// How the last extracts went against their levels, and the levels on each day of reading.
        var results: [Fit.Result]?
        var curve: [Reached]?
        /// The day on which each part (Areas.swift) was trained last, and on which it was begun.
        var trained: [String: Int]?
        /// And the one on which a turn of it was broken off after its least time.
        var broken: [String: Int]?
        var began: [String: Int]?
        var day: Day?
        /// The check-up that runs (Placement.swift), and whether there was one.
        var placement: Placement?
        var isPlaced: Bool?
        /// Which of the check-ups it was: they begin with the easiest since the second one, and go by kinds since the third.
        var ladder: Int?
        /// Of the leaps: so many of the next ones are taken as clean enough when one was so at once.
        var strides: Int?
        /// The leaps that go ahead now, and whether those did that were put away last.
        var lead: String?, wentAhead: Bool?
        /// Kinds that the check-up took as learned and that went wrong since: how often.
        var doubts: [String: Int]?
        /// Whole tunes by ear: the key of each, and how far it was built up.
        var walks: [String: Walk]?
        /// Of Lead sheets the whole tunes by their name and signature, "ID:3": how often one went well from memory, and on which day it was played last.
        var learnt: [String: Learnt]?
        /// Of Scales and exercises: how hard the real pieces with a pattern are, 1 to 10, and how many came; and the exercises whose piece is still to come.
        var pieces: [String: Double]?
        var piecesPlayed: [String: Int]?
        var owed: [String]?
        /// In the key of the day: on which day each pattern had its real piece last.
        var owedOn: [String: Int]?
        /// Lead sheets: the tune that each firm progression has, by its name and key.
        var sung: [String: Sung]?
        /// Playing by ear: a phrase was right, or the check-up was passed. Since then the rhythm counts everywhere.
        var phrased: Bool?
        /// The check-up waits for a keyboard with more keys.
        var postponed: Bool?
        /// The keys at work in Technique (KeyOfTheDay.swift), and the last days on which one had a turn.
        var visits: [KeyVisit]?
        var keyDays: [Int]?
        /// By the key the day of its last turn.
        var keyTurns: [Int: Int]?
        /// "Too easy" and "Too hard" (Levels.swift): what comes next, and what waits until another one is known.
        var wanted: String?
        var held: [String: String]?
        /// The things whose level was too easy.
        var passed: Set<String>?
    }
    struct Learnt: Codable { var turns = 0, day = 0 }
    /// Eight bars of a tune in which a progression stands, `shift` half steps above the key of the tune: 1 when they went well, 2 when all of the tune did.
    struct Sung: Codable {
        let place: String, sharps: Int, shift: Int
        var turns = 0
        var isDone: Bool { turns > 1 }
    }

    struct Walk: Codable, Equatable { var key: Int, step = 0 }

    /// What was played today: how often each part and each exercise, and the exercises that are put away until tomorrow.
    struct Day: Codable { var day: Int, parts: [String: Int] = [:], tries: [String: Int] = [:], done: Set<String> = [] }
    struct Reached: Codable { var day: Int, levels: [String: Double], reader: Double? = nil }

    let subject: Subject
    /// All items in the order in which they come in.
    private(set) var path: [String] = []
    /// Where each item stands in it.
    @ObservationIgnored private(set) var place: [String: Int] = [:]
    /// The path in its parts, in their order, and for Technique the patterns of each, and their keys.
    private(set) var parts: [String] = []
    private(set) var members: [String: [String]] = [:]
    private(set) var patterns: [String: [String]] = [:]
    private(set) var keysOf: [String: [Int]] = [:]
    /// Of Technique what each pattern is measured by, next to the others (NoteValues.swift).
    @ObservationIgnored private(set) var peers: [String: Peer] = [:]
    @ObservationIgnored var gathered: Others?
    /// The items of a progression and a way in all keys, or of a way of playing lead sheets.
    private var inKeys: [String: [String]] = [:]
    /// What one press on "Too easy" or "Too hard" speaks of, from the easiest to the hardest, and the items of each (Levels.swift).
    @ObservationIgnored private(set) var ladder: [String] = []
    @ObservationIgnored private(set) var things: [String: [String]] = [:]
    /// The level of each of them (Heights.swift).
    @ObservationIgnored private(set) var levelOf: [String: Int] = [:]
    /// The level from which on all waits that is not known: the easiest one that was too hard.
    @ObservationIgnored var wall: Int?
    /// What took the place of what is chosen by hand, in this session.
    @ObservationIgnored var swaps = Swaps()
    /// What is wanted stands on the page.
    @ObservationIgnored private(set) var isBrought = false
    /// Automatic practice goes on to this part, as nothing harder is left in its own; no: it cannot.
    @ObservationIgnored var turnTo: ((String) -> Bool)?
    /// Nothing easier or harder is left here: Automatic practice goes on in this training, which has it. What leads back; nil: that one does not come today, or no session runs.
    @ObservationIgnored var passTo: ((Subject, Level) -> (() -> Void)?)?
    /// Items that do not come yet, because others have to come before them (Together.swift). Automatic practice sets them, anew before anything is brought in, and leaves none behind.
    @ObservationIgnored var later: Set<String> = []
    /// What the player went past: it does not come again in this session.
    @ObservationIgnored var skipped: Set<String> = []
    /// "Play it anyway": what had its turn today comes all the same.
    @ObservationIgnored var anyway = false
    @ObservationIgnored var arrange: (() -> Void)?
    /// Of Performing: whether the music for a step is there, and its time is now (Takes.swift).
    @ObservationIgnored var isThere: ((Performing.Step, Performing) -> Bool)?
    /// Of Lead sheets in Automatic practice: whether a chord is firm in Chord notation. Without it tunes come with all chords.
    @ObservationIgnored var knows: ((String) -> Bool)?
    /// Of Improvisation: tunes that were met, and songs whose progressions are firm. They come before the others of their area.
    @ObservationIgnored var sooner: Set<String> = []
    @ObservationIgnored private var ownKnown: Bool?
    /// The progressions that are firm, the newest first. Without it no tune comes for them.
    @ObservationIgnored var sequences: (() -> [Together.Sequence])?
    /// Each exercise has one key a day. Automatic practice sets it, and leaves it with no training.
    @ObservationIgnored var hasOneKey = false
    /// Automatic practice trains one part at a time.
    private(set) var focus: String?
    /// Of Sight reading the areas in free tempo.
    private(set) var readsFree = false
    /// Those with whole pieces.
    private(set) var readsWhole = false
    /// Exercises that were put away since the app began.
    @ObservationIgnored var turnsDone = 0
    /// For the loudness: one exercise in one key with one loudness, until it was right twice, or wrong as often in a row as ends an exercise.
    struct Loudness { let group: String, key: Int, shade: Shade?; var right = 0, misses = 0, seconds = 0.0 }
    static let twice = 2
    @ObservationIgnored var loudness: Loudness?
    @ObservationIgnored var easyKeys: [Int] = []
    private(set) var settings = Settings()
    private var saved = Saved()
    /// Transposing by ear: the tunes that Playing by ear knows, each with its key.
    @ObservationIgnored private(set) var learned: [String: MusicKey] = [:]
    /// Notes that were played for others, with the question at which they come back.
    @ObservationIgnored private var back: [String: Int] = [:]
    @ObservationIgnored private var last: String? { didSet { if let last { mixing.add(last) } } }
    /// The last questions, also those of the round before: what may come next goes by them.
    @ObservationIgnored private var mixing = Mixing()
    /// Of Leaving notes out: Sight reading, whose level its pages go by; the last page came to a stop; and what stood before the last page was counted.
    @ObservationIgnored var reading: Course?
    @ObservationIgnored private(set) var hasStopped = false
    @ObservationIgnored private var judged: (ids: [String], saved: Saved)?
    /// The last one came because it is much like the one before it: a third of that kind would be a row of one thing.
    @ObservationIgnored private var isTwin = false
    /// Automatic practice keeps the share of right answers in here; nothing in a training by itself.
    @ObservationIgnored private var band: ClosedRange<Double>?
    /// The last answers since then, 1 for a right one.
    @ObservationIgnored private var recent: [Double] = []
    @ObservationIgnored private var fitted: Fit?
    /// Questions that still go to what is firm, at the beginning of a session.
    @ObservationIgnored private var gentle = 0
    @ObservationIgnored private let file: URL
    @ObservationIgnored private let queue = DispatchQueue(label: "course")
    /// The number of today; the checks set another.
    @ObservationIgnored var today: () -> Int = { Date.days(since: 2026) }

    init(_ subject: Subject, _ settings: Settings, _ folder: URL = .applicationSupportDirectory.appending(path: "course")) {
        self.subject = subject
        file = folder.appending(path: subject.rawValue + ".json")
        if [.notes, .byEar].contains(subject) { Self.part(folder) }
        if let old = Kept.read(Saved.self, file, "the progress in " + subject.title) {
            saved = old
            if saved.version == nil { (saved.version, saved.items) = (2, [:]) }
        }
        if subject == .shift { learned = Self.learned(folder) }
        adopt(settings)
    }

    /// Until version 34 Playing by ear had the kinds of question that Notes and chords by ear asks now: what is learned in them goes with them. The minutes
    /// and the record of each answer stay.
    private static func part(_ folder: URL) {
        let files = [Subject.notes, .byEar].map { folder.appending(path: $0.rawValue + ".json") }
        let old = files.map { file in (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } }
        guard old.contains(where: { $0.map { $0.version ?? 1 < 3 } ?? false }) else { return }
        var (notes, byEar) = (old[0] ?? Saved(), old[1] ?? Saved())
        if notes.version == nil { notes.items = [:] }
        if byEar.version == nil { byEar.items = [:] }
        func isShort(_ kind: String) -> Bool { Quiz.Kind(rawValue: kind)?.place == .notes }
        /// Takes what belongs to these kinds out of one of the lists.
        func take<Value>(_ list: WritableKeyPath<Saved, [String: Value]?>) {
            guard let all = byEar[keyPath: list] else { return }
            notes[keyPath: list] = (notes[keyPath: list] ?? [:]).merging(all.filter { isShort($0.key) }) { own, _ in own }
            byEar[keyPath: list] = all.filter { !isShort($0.key) }
        }
        // Where one of the two had no check-up, there is one for all of it: it comes where nothing was asked.
        let isPlaced = notes.isPlaced == true && byEar.isPlaced == true, asked = isPlaced ? max(notes.asked, byEar.asked) : 0
        /// The questions are counted on from the greater number, each item as far from its next one as it was.
        func moved(_ items: [String: Item], by count: Int) -> [String: Item] {
            items.mapValues {
                var item = $0
                (item.when, item.since) = (item.when + count, item.since + count)
                return item
            }
        }
        let short = byEar.items.filter { Quiz.kind($0.key)?.place == .notes }
        notes.items = moved(notes.items, by: asked - notes.asked).merging(moved(short, by: asked - byEar.asked)) { own, _ in own }
        byEar.items = byEar.items.filter { short[$0.key] == nil }
        (notes.asked, notes.isPlaced, notes.ladder) = (asked, isPlaced ? true : nil, isPlaced ? min(notes.ladder ?? 0, byEar.ladder ?? 0) : nil)
        take(\.trained)
        take(\.began)
        take(\.broken)
        take(\.doubts)
        if let day = byEar.day, day.day >= notes.day?.day ?? 0 {
            notes.day = Day(day: day.day, parts: (notes.day?.day == day.day ? notes.day!.parts : [:]).merging(day.parts.filter { isShort($0.key) }) { own, _ in own })
            byEar.day!.parts = day.parts.filter { !isShort($0.key) }
        }
        // A check-up that runs asks for the kinds as they were: it begins anew.
        (notes.placement, byEar.placement, notes.version, byEar.version) = (nil, nil, 3, 3)
        do {
            // This one first: broken off between the two, it is done once more and nothing is lost.
            try Kept.write(JSONEncoder().encode(notes), to: files[0])
            if old[1] != nil { try Kept.write(JSONEncoder().encode(byEar), to: files[1]) }
            log.notice("\(short.count) questions by ear moved to \(Subject.notes.title, privacy: .public)")
        } catch { log.error("questions by ear not moved: \(error, privacy: .public)") }
    }

    /// Bars of pieces come from the extracts.
    private var hasPieces: Bool { Library.isThere || EarMusic.shared.library != nil }

    /// Goes on by these settings. Items that they leave out keep what they have.
    /// The settings ask for it; in Automatic practice what stands open of an area that was just switched off is still played.
    func asks(_ item: String) -> Bool { path.contains(item) || isOff(item) }
    func isOff(_ item: String) -> Bool { settings.leavesAreas && Area(subject: subject, part: part(of: item)).isOff(settings) }

    /// The keyboard in use has too few keys for all of it, and another paired one has more: a check-up waits for that one.
    private(set) var waitsForKeys = false
    /// Some of what is chosen does not lie on the keys that there are.
    private var isCut = false
    /// Nothing of it can be played on the keyboard in use.
    var lacksKeys: Bool { (waitsForKeys || isCut) && isEmpty }

    func adopt(_ settings: Settings) {
        ownKnown = nil
        Speeds.shared.room = settings.room
        Returning.shared.share = settings.practiceBack
        // A page takes them over as it opens, and all trainings as the settings open and close: thousands of items are listed only where that makes others. Passages, and the chords that the player found, come in beside the settings.
        let wanted = subject == .technique ? Pieces.shared.wanted : [], own = listed(settings)
        if self.settings != settings { self.settings = settings }
        if subject == .passages || subject == .transposing || made.map({ $0.settings == own && $0.wanted == wanted }) != true {
            made = (own, wanted)
            list(settings, wanted: Set(wanted))
        }
        settleCheckUp()
        if [.harmony, .technique, .passages].contains(subject) { reopen() }
        fill()
    }

    /// What the items were listed from: the settings, and of Technique the patterns that a passage asks for.
    @ObservationIgnored private var made: (settings: Settings, wanted: [String])?

    /// As far as the items are made from them: a single area that is off goes from the list in Automatic practice alone, and from its own training. Each switch on the page "Areas" had all trainings listed anew.
    private func listed(_ settings: Settings) -> Settings {
        var own = settings
        own.practiceWithoutAreas = off(settings)
        return own
    }
    private func off(_ settings: Settings) -> Set<String> { settings.leavesAreas ? settings.practiceWithoutAreas.filter { $0 == subject.rawValue || $0.hasPrefix(subject.rawValue + ".") } : [] }

    private func list(_ settings: Settings, wanted: Set<String>) {
        let (all, order) = switch subject {
        case .notes: (Settings.woven(settings.noteItems.filter { hasPieces || !$0.hasPrefix("r:") }, settings.heard.path), settings.noteOrder)
        case .chords: (Self.chords(settings), settings.chordOrder)
        case .byEar: (settings.byEar.path, settings.byEarOrder)
        case .shift: (knownFirst(settings.shifted.path), settings.shiftOrder)
        case .theory: (settings.theory.path, settings.theoryOrder)
        case .mistakes: (Finding.all, settings.findingOrder)
        case .rapid: (Rapid.items(on: settings.room), settings.rapidOrder)
        case .keys: (Self.keys(settings), settings.keyOrder)
        case .technique: (settings.technique.items, settings.techniqueOrder)
        case .harmony: (settings.harmony.items(settings.chordSource), settings.harmonyOrder)
        case .solo: (settings.solo.items(settings.chordSource), settings.soloOrder)
        case .leads: (settings.leads.items, settings.leadsOrder)
        case .spare: (SpareStep.allCases.map(\.rawValue), settings.spareOrder)
        case .transposing: (settings.transposing.items, settings.transposingOrder)
        case .others: (settings.others.path, settings.othersOrder)
        case .rhythm: (settings.rhythm.items, settings.rhythmOrder)
        case .fingers: (settings.fingering.items, settings.fingerOrder)
        case .passages: (Pieces.shared.items(on: settings.room).filter(settings.playing.takes), settings.passageOrder)
        case .performing: (Performing.items(hasExtracts: !Library.shared.extracts.isEmpty, hasPieces: !Pieces.shared.listed.isEmpty), settings.performOrder)
        }
        let lying = Lying.of(subject)
        lying?.measure(all, on: settings.room) { [weak self] in
            guard let self else { return }
            made = nil
            adopt(self.settings)
        }
        // What needs more keys than there are waits for a keyboard that has them.
        let there = settings.room.isWhole ? all : all.filter { lying?.lies($0, on: settings.room) ?? settings.room.takes($0, of: subject) }
        waitsForKeys = settings.room.keys < settings.mostKeys && (subject == .keys || subject == .technique && lying?.knows(all, on: settings.room) == false ? settings.room.keys < 61 : subject == .harmony ? settings.room.keys < 37
            : subject == .notes ? !settings.room.range.contains(settings.autoLow) || !settings.room.range.contains(settings.autoHigh) : 10 * there.count < 9 * all.count)
        isCut = subject == .passages ? !settings.room.isWhole && there.isEmpty && Pieces.shared.items(on: .whole).contains(where: settings.playing.takes) : there.count < all.count
        // In automatic practice areas that are off do not come, not even in the check-up.
        let off = off(settings), left = off.isEmpty ? there : there.filter { !off.contains(Area(subject: subject, part: part(of: $0)).id) }
        // What the user's order does not name comes after it.
        let places = Dictionary(order.enumerated().map { ($1, $0) }) { first, _ in first }
        path = (left.isEmpty ? there : left).enumerated().sorted { (places[$0.element] ?? order.count + $0.offset) < (places[$1.element] ?? order.count + $1.offset) }.map(\.element)
        place = Dictionary(uniqueKeysWithValues: path.enumerated().map { ($1, $0) })
        divide(wanted: wanted)
    }

    private func divide(wanted: Set<String>) {
        (parts, members, patterns, keysOf, peers, gathered) = ([], [:], [:], [:], [:], nil)
        inKeys = [.harmony, .solo, .leads].contains(subject) ? Dictionary(grouping: path, by: group) : [:]
        if subject == .technique {
            // All keys of a pattern stand in one part; those of a passage that is practised come first.
            for item in path { if let (group, key) = Drill.split(item) { keysOf[group, default: []].append(key.rawValue) } }
            let ranks = Dictionary(uniqueKeysWithValues: keysOf.keys.map { ($0, Self.rank($0) - (wanted.contains($0) ? 100 : 0)) })
            for group in keysOf.keys.sorted(by: { (ranks[$0]!, $0) < (ranks[$1]!, $1) }) {
                peers[group] = peer(group)
                patterns[peers[group]!.family.rawValue, default: []].append(group)
            }
            // The technical tests have their place where nothing is chosen by hand.
            parts = (settings.technique.chosen ? [] : [Area.keys]) + Drill.Family.allCases.map(\.rawValue).filter { patterns[$0] != nil } + [Area.dynamics]
        } else {
            for item in path {
                let part = part(of: item)
                if members[part] == nil { parts.append(part) }
                members[part, default: []].append(item)
            }
            // Whole songs after every other way, wherever the first one stands in the path.
            if subject == .solo { parts = parts.filter { SoloWay(rawValue: $0)?.isOnSongs != true } + SoloWay.onSongs.map(\.rawValue).filter { members[$0] != nil } }
        }
        if !climbs {
            // One's own playing has the mistakes that were made in it: it is no harder or easier step.
            things = Dictionary(grouping: path.filter { $0 != Finding.own }, by: thing)
            ladder = things.keys.sorted { place[things[$0]![0]]! < place[things[$1]![0]]! }
            levelOf = graded
        }
        // Only extracts can come once more, bar by bar.
        if subject == .keys, Library.isThere, settings.reading.chosen?.contains(where: { $0 != Reading.book }) ?? true { parts += [Area.free] + (Library.hasWholes ? [Area.pieces, Area.freePieces] : []) }
        if let own = focus, !parts.contains(own) { focus = nil }
    }

    /// Only this part from now on, or all of them.
    func focus(on part: String?) {
        let area = Area(subject: subject, part: part ?? "")
        (readsFree, readsWhole) = (area.readsFree, area.readsWhole)
        focus = area.isReading ? nil : part
        fill()
    }

    /// No whole piece can come, of what is chosen or on these keys: it goes on with extracts, and the time is theirs.
    func takeExtracts() { readsWhole = false }
    /// Of Sight reading the area that is read now.
    var readingArea: String? { subject != .keys ? nil : readsWhole ? readsFree ? Area.freePieces : Area.pieces : readsFree ? Area.free : "" }

    // MARK: Once a day

    /// The parts and the day on which each was trained last.
    var trained: [String: Int] { saved.trained ?? [:] }
    func isTrained(_ part: String) -> Bool { trained[part] == today() }
    /// On which the first area had its turn.
    var firstDay: Int? { saved.began?.values.min() }
    /// The last day on which an area was begun.
    var lastNew: Int { saved.began?.filter { !isOwn($0.key) && $0.key != Area.keys }.values.max() ?? 0 }
    var begunToday: Int { (saved.began ?? [:]).filter { $0.value == today() && !isOwn($0.key) && $0.key != Area.keys }.count }
    func isOwn(_ part: String) -> Bool { subject == .passages && Pieces.shared.isOwn(part) }
    /// The last day on which an area of it was at work.
    var lastDay: Int? { trained.merging(saved.broken ?? [:]) { max($0, $1) }.filter { !isOwn($0.key) }.values.max() }
    /// It has had its turn today.
    func train(_ part: String) {
        if !isAtWork(part) || trained[part] == nil { saved.began = (saved.began ?? [:]).merging([part: today()]) { old, _ in old } }
        saved.trained = (saved.trained ?? [:]).merging([part: today()]) { $1 }
        save()
    }

    /// Its turn was broken off: today it can go on, but tomorrow it does not go before those that had none.
    func breakOff(_ part: String) {
        saved.began = (saved.began ?? [:]).merging([part: today()]) { old, _ in old }
        saved.broken = (saved.broken ?? [:]).merging([part: today()]) { $1 }
        save()
    }
    /// The last day on which it was at work.
    func last(_ part: String) -> Int? { [trained[part], saved.broken?[part]].compactMap { $0 }.max() }

    /// The keys at work, each until nothing of it is left and its day is over.
    var visits: [KeyVisit] { saved.visits ?? [] }
    /// The days of practice that an area waited for its turn.
    func waited(_ part: String) -> Int { (saved.keyDays ?? []).count { $0 > last(part) ?? -1 } }
    func lastTurn(ofKey key: Int) -> Int? { saved.keyTurns?[key] }
    func begin(_ visit: KeyVisit) {
        saved.visits = visits + [visit]
        save()
    }
    /// A line had its turn in a key.
    func putAway(_ line: Syllabus.Line, ofKey key: Int) {
        saved.visits = visits.map { visit in
            var own = visit
            if own.key == key { own.left.removeAll { $0 == line.rawValue } }
            return own
        }.filter { !$0.left.isEmpty || $0.day == today() }
        saved.keyTurns = (saved.keyTurns ?? [:]).merging([key: today()]) { $1 }
        if saved.keyDays?.last != today() { saved.keyDays = ((saved.keyDays ?? []) + [today()]).suffix(200) }
        train(Area.keys)
    }
    /// A line that rests is not left any more in these of the keys that were begun.
    func leave(_ line: Syllabus.Line, in isMeant: (_ key: Int) -> Bool) {
        saved.visits = visits.map { visit in
            var own = visit
            if isMeant(own.key) { own.left.removeAll { $0 == line.rawValue } }
            return own
        }.filter { !$0.left.isEmpty || $0.day == today() }
        save()
    }
    /// What a check-up found of the scale in all keys, notes a minute.
    var scale: Double { saved.levels?["major:run"] ?? 0 }

    private var day: Day { saved.day.flatMap { $0.day == today() ? $0 : nil } ?? Day(day: today()) }

    /// Progressions, improvisations, rhythms and fingerings: clean once, or tried so many times, and it rests until tomorrow.
    private var isDaily: Bool { [.harmony, .solo, .rhythm, .fingers, .performing].contains(subject) }
    /// So does a whole tune by ear.
    private func isDaily(_ item: String) -> Bool { isDaily || hasWholes && Quiz.isWhole(item) }
    var hasWholes: Bool { subject == .byEar || subject == .shift }
    private var isAtWholes: Bool { hasWholes && focus.map(Quiz.isWhole) == true }
    func isPutAway(_ item: String) -> Bool {
        // Something of today that went a little wrong has to be there.
        if subject == .mistakes, item == Finding.own { return OwnPlaying.shared.next(settings.finding, besides: seen) == nil }
        guard isDaily(item), !isPlacing else { return false }
        // It rests in all keys once it had its time; what is stuck or at a wall rests for some days.
        let isFree = subject == .harmony && settings.harmony.isFree(item)
        if !isFree, let id = pushed(subject == .harmony ? Harmony.group(item) : item), let due = Speeds.shared.records[id]?.due, due > today() { return true }
        // One that was skipped, or worked to its end for today, has nothing to play before tomorrow.
        if subject == .rhythm, Speeds.shared.rests(Self.id(rhythm: item), 0) { return true }
        if subject == .performing, let step = Performing.Step(rawValue: item), isThere?(step, settings.performing) == false { return true }
        // In free tempo it rests by its own days once it is known, in this key: between new ones it would be as easy as before.
        if isFree, case let own = self[item], own.stage == .known, own.due > today() { return true }
        return day.done.contains(item) || day.tries[item] ?? 0 >= settings.tries
    }

    /// Nothing that could still come today; of what is asked again and again nothing that the player did not go past in this session.
    var isSpent: Bool {
        if subject == .mistakes, focus == Finding.Step.own.rawValue, isPutAway(Finding.own) { return true }
        guard !climbs, !isPlacing else { return false }
        return isDaily || isAtWholes ? !path.contains { isInTurn($0) && (self[$0].stage != .known || self[$0].due <= today()) } : !skipped.isEmpty && !path.contains(where: isInTurn)
    }

    /// Counts what was played or answered of an item. A part that was trained by itself for a while has had its turn, too.
    func count(of item: String, isClean: Bool? = nil) {
        if let own = saved.wanted, climbs ? isBrought : own == item || thing(own) == thing(item) { (saved.wanted, isBrought) = (nil, false) }
        if !climbs { Returning.shared.count(isBack: isBack(item)) }
        saved.asked += 1
        let part = part(of: item)
        var day = day
        day.parts[part, default: 0] += 1
        if isDaily(item), let isClean {
            day.tries[item, default: 0] += 1
            if isClean { day.done.insert(item) }
        }
        saved.day = day
        if focus == nil, !climbs, day.parts[part] == (subject.isPlayed ? 5 : 30) { train(part) }
        save()
    }

    /// It was learned and comes back. A known question between new ones, before its day, is no more than that: nobody can tell then what comes.
    private func isBack(_ item: String) -> Bool { !isPlacing && self[item].stage == .known && (subject.isPlayed || self[item].due <= today()) }

    private func isInTurn(_ item: String) -> Bool { (focus.map { part(of: item) == $0 } ?? !isElsewhere(part(of: item))) && !isPutAway(item) && !isLater(item) && isReached(item) && !skipped.contains(item) && !isPast(item) && !isHeld(item) }

    /// Others have to come before it: chords, or in Lead sheets the way of playing that it begins with.
    func isLater(_ item: String) -> Bool {
        if later.contains(item) { return true }
        guard subject == .leads, self[item].stage == .waiting, let before = Leads.before(item) else { return false }
        return place[before] != nil && !isFirm(before)
    }

    /// An exercise that was made in Technique: Pieces leaves it out, on its page and in a session of its own.
    func isElsewhere(_ part: String) -> Bool { subject == .passages && Pieces.shared.isExercise(part) }
    var own: [String] { parts.filter { !isElsewhere($0) } }

    var rule: Rule {
        switch subject {
        case .notes: focus?.isEmpty == false ? settings.heardRule : settings.noteRule
        case .chords: settings.chordRule
        case .byEar: settings.byEarRule
        case .shift: settings.shiftRule
        case .theory: settings.theoryRule
        case .mistakes: settings.findingRule
        case .rapid: settings.rapidRule
        case .keys: settings.keyRule
        case .technique: settings.techniqueRule
        case .harmony: settings.harmonyRule
        case .solo: settings.soloRule
        case .leads: settings.leadsRule
        case .spare: settings.spareRule
        case .transposing: settings.transposingRule
        case .others: settings.othersRule
        case .rhythm: settings.rhythmRule
        case .fingers: settings.fingerRule
        case .passages: settings.passageRule
        case .performing: settings.performRule
        }
    }

    /// The same for one item: single notes, and what is asked beside them, each have their own.
    func rule(_ item: String) -> Rule { subject != .notes ? rule : Quiz.kind(item) == nil ? settings.noteRule : settings.heardRule }

    /// The most frequent chords, or all that are chosen, those that are never written last.
    private static func chords(_ settings: Settings) -> [String] {
        let all = settings.frequent, chosen = settings.autoChosen ? all.filter { settings.roots.contains($0.root) && settings.chords.contains($0.type) }.map(\.id) : [], there = Set(chosen)
        let rest = settings.autoChosen ? ChordType.allCases.filter(settings.chords.contains).flatMap { type in settings.roots.sorted().map { "\($0):\(type.rawValue)" } }.filter { !there.contains($0) } : []
        return chosen.isEmpty && rest.isEmpty ? all.prefix(settings.autoFrequent).map(\.id) : chosen + rest
    }

    // MARK: What stands where

    subscript(_ item: String) -> Item { saved.items[item] ?? Item() }

    func items(_ stage: Stage) -> [String] {
        // Few of a long path have been met.
        stage == .waiting ? path.filter { self[$0].stage == stage } : inPath(saved.items.filter { $0.value.stage == stage }.keys)
    }

    private func inPath(_ items: some Sequence<String>) -> [String] {
        items.compactMap { item in place[item].map { ($0, item) } }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// Steps that make an item known.
    var needed: Int { rule.known }
    func needed(_ item: String) -> Int { rule(item).known }

    /// The drilled ones first, those that have been at it longest before the others.
    var learning: [String] { drilled + items(.learning).filter { !isDrilled($0) && isInTurn($0) }.sorted { self[$0].since < self[$1].since } }
    var drilled: [String] { items(.learning).filter { isDrilled($0) && isInTurn($0) }.sorted { self[$0].since < self[$1].since } }
    private func isDrilled(_ item: String) -> Bool {
        let rule = self.rule(item)
        return self[item].isTaken != true && self[item].steps < min(rule.firm, rule.known)
    }
    var due: [String] { items(.known).filter { self[$0].due <= today() && isInTurn($0) } }
    var upcoming: String? {
        // A kind of chord that goes wrong in lead sheets comes before the more frequent ones.
        let called = subject == .chords ? SkillMap.shared.called(.chords) : [:]
        return (called.isEmpty ? nil : path.first { self[$0].stage == .waiting && isOpen($0) && called[Chord(id: $0)?.type.rawValue ?? ""] != nil }) ?? sooner(path.first { self[$0].stage == .waiting && isOpen($0) })
    }
    private func sooner(_ item: String?) -> String? {
        guard !sooner.isEmpty, let item, let way = SoloWay(rawValue: part(of: item)), way.isOnSongs else { return item }
        return members[way.rawValue]?.first { sooner.contains($0) && self[$0].stage == .waiting && isOpen($0) } ?? item
    }

    /// A passage is learnt by heart once it is known in its own key, which stands before it in the list of its piece.
    private func isOpen(_ item: String) -> Bool {
        guard isInTurn(item), hasKey(item), !waits(item), !isTooSoon(item) else { return false }
        guard item.hasSuffix(":heart"), let (piece, excerpt, _) = Pieces.shared.find(item) else { return true }
        return self[Pieces.shared.items(of: excerpt, piece)[0]].stage == .known
    }

    /// All of a tune is changed once its second half was in that key, and that is firm, unless only this was chosen.
    func isTooSoon(_ item: String) -> Bool {
        guard subject == .solo, let (song, way) = Songs.split(item) else { return false }
        let half = song.item(.half, in: Harmony.key(item))
        return !hasOwn || way == .varied && place[half] != nil && !isFirm(half)
    }

    // MARK: Improvisation: from copying to one's own

    /// What is done with an idea over this progression: copied, changed, then one like it. One's own comes once these went well there, in this key and this way of playing.
    /// Always the same where the player says so.
    func step(solo item: String) -> SoloStep {
        guard let way = Solo.way(item), !way.isOnSongs else { return .own }
        let own = self[item]
        if isPlacing { return .manner }
        if let always = settings.solo.always { return always }
        if own.stage != .known { return own.steps == 0 ? .copy : own.steps == 1 ? .change : .manner }
        return way == .few ? .manner : .own
    }

    /// How many notes of each chord: over new chords one, then two, then all of them; 0 for all.
    func notes(solo item: String) -> Int {
        let own = self[item]
        return isPlacing || own.stage == .known || Solo.way(item) != .tones || own.steps > 1 ? 0 : own.steps + 1
    }

    /// Before whole songs one's own ideas have opened over one progression at least. Where nothing was chosen that leads there, nothing holds them up.
    private var hasOwn: Bool {
        if let known = ownKnown { return known }
        func leads(_ item: String) -> Bool { Solo.way(item).map { $0 != .few && !$0.isOnSongs } ?? false }
        let known = saved.items.contains { $0.value.stage == .known && leads($0.key) } || !path.contains(where: leads)
        ownKnown = known
        return known
    }

    /// A further key of an improvisation or of a way of playing lead sheets waits until one of its keys went clean at the first tempo, that of a progression until one of them was right in free tempo,
    /// unless "One key first" is off; with the metronome those of a progression that was begun come by its ladder (Climbing.swift).
    func hasKey(_ item: String) -> Bool {
        guard isOneKey, !isPlacing, let all = inKeys[group(item)], item != all.first(where: { !isLater($0) && isReached($0) }) else { return true }
        if subject == .harmony, !settings.harmony.isFree(item) { return false }
        let own = beat, group = group(item)
        return all.contains { self[$0].stage == .known || self[$0].steps > 0 } && (subject == .harmony || tempo(harmony: group) >= 0.95 * Double(min(own.first, own.most)) * own.pace(group))
    }
    private var isOneKey: Bool { switch subject { case .harmony: settings.harmony.oneKey; case .solo: settings.solo.oneKey; case .leads: settings.leads.oneKey; default: false } }
    func group(_ item: String) -> String { subject == .leads ? Leads.group(item) : subject == .transposing ? item : Harmony.group(item) }

    /// For someone to whom the next ones are too easy: the first chord of a kind that was not met yet, on whatever root; in turns with
    /// the next one, or the frequent chords would wait behind rare kinds.
    private var further: String? {
        guard subject == .chords, Bool.random() else { return upcoming }
        func kind(_ item: String) -> Substring { item.drop { $0 != ":" } }
        let met = Set(saved.items.filter { $0.value.stage != .waiting }.keys.map(kind))
        return path.first { self[$0].stage == .waiting && !met.contains(kind($0)) && !isLater($0) } ?? upcoming
    }

    /// The drill of it is over, or it is known.
    func isFirm(_ item: String) -> Bool { self[item].stage == .known || self[item].stage == .learning && !isDrilled(item) }

    /// Another way of writing a chord that has not been asked yet.
    func isUnseen(writing: String) -> Bool { !(saved.writings ?? []).contains(writing) }

    func see(writing: String) {
        guard isUnseen(writing: writing) else { return }
        saved.writings = (saved.writings ?? []) + [writing]
        save()
    }

    func isNew(_ item: String) -> Bool { self[item].stage == .learning && !self[item].shown && !isPlacing }

    /// Longer than this is no quick answer.
    func limit(_ item: String) -> Double? {
        let rule = self.rule(item)
        return !rule.judgeSlow || saved.times.count < rule.timesLeast ? nil : max(rule.quick, rule.slow * saved.times.sorted()[saved.times.count / 2])
    }

    // MARK: The band

    enum Pace { case easier, level, harder }

    /// `gently`: a session begins with a few things that are firm.
    func steer(_ band: ClosedRange<Double>?, gently: Bool = false) { (self.band, recent, gentle) = (band, [], gently ? 5 : 0) }

    /// What the question at hand is, for the last answers to stay in the band.
    @ObservationIgnored private var pace = Pace.level

    /// The farther the last answers are from the middle of the band, the more questions are harder or easier: at its ends all.
    private func setPace() {
        pace = .level
        guard let band, !subject.isPlayed else { return }
        if gentle > 0 { return pace = .easier }
        guard recent.count >= 6 else { return }
        let middle = (band.lowerBound + band.upperBound) / 2, off = (recent.reduce(0, +) / Double(recent.count) - middle) / (band.upperBound - middle)
        if Double.random(in: 0..<1) < abs(off) { pace = off > 0 ? .harder : .easier }
    }

    private func note(_ right: Bool) {
        gentle = max(0, gentle - 1)
        if band != nil { recent = (recent + [right ? 1 : 0]).suffix(16) }
    }

    // MARK: Questions and answers

    /// What goes clearly worse than the rest: known things that train it are asked more often.
    @ObservationIgnored private(set) var gaps: [Ability] = []

    /// A new session.
    func begin(_ gaps: [Ability] = []) {
        (back, loudness, isBrought, swaps, skipped, self.gaps) = ([:], nil, false, Swaps(), [], gaps)
        putAwayLeft(until: today() - 1)
        look()
        if subject == .shift {
            let now = Self.learned(file.deletingLastPathComponent())
            if now != learned {
                (learned, made) = (now, nil)
                adopt(settings)
            }
        }
        // The steps with chords of one's own are there once some were found.
        if subject == .transposing { adopt(settings) }
        // Left before it counted, a new one comes again at once.
        if [.rhythm, .harmony].contains(subject), let own = last, isUnplayed(unit(own)) { last = nil }
        // Begun without its check-up it would not come any more.
        if waitsForKeys, isUntouched, Self.checksUp, subject != .passages { isPostponed = true }
        if focus == nil, isUntouched || isOutdated || lacksSpeeds || lacksLeaps || isPostponed, awaitsPlacement, placement == nil {
            // The tempo is found anew, too.
            if isOutdated || lacksSpeeds { saved.levels = nil }
            startCheckUp()
        }
    }

    // MARK: The check-up

    var isUntouched: Bool { saved.asked == 0 && saved.levels == nil && saved.isPlaced == nil }
    /// Its check-up began too high, or never began: it comes once more.
    var isOutdated: Bool { hasKinds && subject != .keys && !isUntouched && (saved.ladder ?? 0) < 3 }

    /// The check-up of Technique was before there were leaps, and none was played: it asks these.
    var lacksLeaps: Bool {
        subject == .technique && saved.isPlaced == true && (saved.ladder ?? 0) < 4 && patterns[Drill.Family.leaps.rawValue]?.contains { Speeds.shared.records[$0] != nil } == false
    }
    /// The first check-ups of Technique did not ask how fast a scale, an arpeggio, chords and octaves go: they come once more.
    var lacksSpeeds: Bool { subject == .technique && saved.isPlaced == true && (saved.ladder ?? 0) < 5 && !probes.contains { saved.levels?[$0] != nil } }
    /// The leaps have had their turn in it.
    var askedLeaps: Bool { (saved.ladder ?? 0) >= 4 }

    /// It was begun on a keyboard with too few keys for its check-up, which is still to come.
    var isPostponed: Bool {
        get { saved.postponed == true }
        set { saved.postponed = newValue ? true : nil }
    }

    var strides: Int {
        get { saved.strides ?? 0 }
        set { saved.strides = newValue }
    }
    var lead: String? {
        get { saved.lead }
        set { saved.lead = newValue }
    }
    var wentAhead: Bool {
        get { saved.wentAhead ?? false }
        set { saved.wentAhead = newValue }
    }

    var placement: Placement? {
        get { saved.placement }
        set {
            saved.placement = newValue
            save()
        }
    }

    /// What it passed comes back on another day, `first` before the others and then the hardest, and is known when it is right then and on a day after that. What is known already stays so.
    /// `isWhole`: it came to its end, and what an earlier check-up took as learned and this one did not is to be learned.
    func settled(_ passed: [String], first: [String] = [], isWhole: Bool = false) {
        if isWhole {
            let taken = Set(passed), isOld = isOutdated
            for item in path where !taken.contains(item) && self[item].stage == .learning && isFirm(item) && (isOld || self[item].isTaken == true) { saved.items[item] = nil }
        }
        saved.ladder = subject == .technique ? 5 : 3
        if subject == .byEar, !passed.isEmpty { saved.phrased = true }
        if climbs {
            saved.isPlaced = true
            return save()
        }
        let few = subject.isPlayed ? 6 : 20
        for (index, item) in (first + passed.reversed().filter { !first.contains($0) }).filter({ self[$0].stage != .known }).enumerated() {
            var state = self[item]
            (state.stage, state.shown, state.steps) = (.learning, true, max(state.steps, needed(item) - 1))
            (state.gap, state.due, state.since, state.isTaken) = (1, today() + 1 + index / few, saved.asked, true)
            saved.items[item] = state
        }
        saved.isPlaced = true
        fill()
        save()
    }

    /// Extracts of every style come at this level.
    func reach(level: Double) {
        saved.levels = (saved.levels ?? [:]).filter { !$0.key.hasPrefix("~by:") }.merging(Library.shared.styles.keys.map { ($0, level) } + [("~reader", level)]) { $1 }
        saved.read = saved.read?.filter { !$0.key.hasPrefix("~by:") }
    }

    /// What stands on the page and was not played yet: it does not come a second time before that.
    @ObservationIgnored var pending: Set<String> = []
    /// Of a check-up: the questions that stand on the page without an answer, the one that was asked last, and the one whose answer counts now.
    @ObservationIgnored var waiting: [Placement.Question] = []
    @ObservationIgnored var asks: Placement.Question?
    /// So many seconds the exercise takes that it asked last, as it is written.
    @ObservationIgnored var expects: Double?
    @ObservationIgnored var answers: Placement.Question?

    /// Another pattern than the one that was just put away, if there is one.
    func next(after kind: Substring) -> String? {
        func isOther(_ item: String) -> Bool { item.split(separator: ":").first != kind }
        if comesFirst != nil { return next() }
        for _ in 0..<10 {
            let item = next()
            if isOther(item), isInTurn(item) { return item }
        }
        return path.first { isOther($0) && isInTurn($0) }
    }
    /// The item to ask next, never the last one again, nor the one that `other` names. Most questions go to what is being
    /// learned: to an item whose time has come, else to a new one. The others go to a known one, first to those that are
    /// due, so that nobody can tell what comes. While none is known they go to old ones; an exercise takes too long for that, and a new one goes first.
    /// Nothing where nothing is left: no training knows that one, and each leaves it out as it does one without music.
    func next(not other: String? = nil) -> String {
        guard !path.isEmpty else { return "" }
        func mayCome(_ item: String) -> Bool { item != other && !pending.contains(item) && isInTurn(item) }
        func met() -> [String] { subject.isPlayed ? [] : (items(.learning) + items(.known)).filter(mayCome) }
        // With three notes the same row would come for ever.
        if [.notes, .rapid].contains(subject), placement == nil { while met().count < 4, let item = upcoming, mayCome(item) { bring(item) } }
        let all = met(), barred = Set(all).subtracting(mixing.fresh(all))
        func free(_ items: [String]) -> [String] { items.filter { $0 != last && mayCome($0) && !barred.contains($0) } }
        // The most overdue for its distance: a missed one after three questions goes before one that is to rest for thirty.
        func urgency(_ item: String) -> Double {
            Double(saved.asked - self[item].when + 1) / max(1, rule(item).questions(after: self[item].steps))
        }
        // What the check-up took as learned is equally overdue, and comes in the order of its days.
        func longest(_ items: [String]) -> String? { items.max { (urgency($0), self[$1].due) < (urgency($1), self[$0].due) } }
        // Of questions the most overdue one comes most often, not always: else the next one could be told.
        func pick(_ items: [String]) -> String? { subject.isPlayed ? longest(items) : Steps.draw(items) { max(0.2, min(4, urgency($0))) } }
        func take(_ item: String, _ why: String) -> String {
            log.notice("next \(self.name(item), privacy: .public): \(why, privacy: .public); pace \("\(self.pace)", privacy: .public), \(barred.count) of \(all.count) came too lately, the last was \(self.last ?? "none", privacy: .public)")
            (back[item], isTwin, last) = (nil, false, item)
            return item
        }
        if let item = nextPlaced(last) {
            last = item
            return item
        }
        if let item = comesFirst {
            log.notice("next \(self.name(item), privacy: .public): the player asked for it")
            (back[item], last, isBrought) = (nil, item, true)
            return item
        }
        // One step is worked on until it is firm, and only then comes the next; what was learned before comes when its day has come.
        if subject == .spare, let item = (Int.random(in: 0..<100) < rule.fresh ? due.first : nil) ?? drilled.first ?? due.first ?? learning.first {
            last = item
            return item
        }
        setPace()
        let known = free(items(.known)), due = free(due), comesBack = Returning.shared.isOpen, overdue = !comesBack ? nil : band == nil ? due.randomElement() : due.min { self[$0].due < self[$1].due }
        // Too easy: what is new comes at once, more of it than otherwise. Too hard: nothing new, mostly what is firm.
        if pace == .harder, drilled.count < 2 * rule.most, !learning.contains(where: isNew), let item = further, item != other { bring(item) }
        // A missed one comes back often, with changing ones between.
        if !subject.isPlayed, gentle == 0 {
            let all = items(.learning).filter { self[$0].steps == 0 && !isNew($0) }
            let often = all.filter { self[$0].misses > 0 }.sorted { (min(3, self[$0].misses), self[$0].when) > (min(3, self[$1].misses), self[$1].when) }.prefix(Mixing.hand.often)
            let waiting = all.filter { !often.contains($0) }.sorted { self[$0].when < self[$1].when }.prefix(Mixing.hand.waiting), missed = free(Array(often + waiting)).filter { saved.asked >= self[$0].when }
            if let item = longest(missed.filter { saved.asked >= self[$0].when + (often.contains($0) ? Mixing.patience() : Mixing.patience(all.count)) }) ?? (Int.random(in: 0..<100) < (pace == .easier ? Mixing.share.easier : Mixing.share.usual) ? pick(missed) : nil) {
                return take(item, "it was missed")
            }
        }
        if pace == .easier {
            let firm = free(due.isEmpty ? items(.learning).filter { !isDrilled($0) } + known : due), begun = free(drilled).filter { self[$0].steps > 0 }
            if let item = (gentle > 0 ? firm.randomElement() : nil) ?? Steps.draw(firm + begun, { 1 + Double(self[$0].stage == .known ? needed($0) : self[$0].steps) }) {
                return take(item, "a firm one, as it was too hard")
            }
        }
        // Of progressions with the metronome all that are at work take turns.
        let learning = free(Array(drilled.prefix(subject == .harmony && !settings.harmony.isFree ? .max : pace == .harder ? 2 * rule.most : rule.most)) + items(.learning).filter { !isDrilled($0) }).filter { pace != .easier || !isNew($0) }
        let old = learning.filter { !isNew($0) }, ready = old.filter { isStep(self[$0], after: saved.asked, rule($0)) }
        let taken = free(inPath(back.filter { $0.value <= saved.asked && self[$0.key].stage != .waiting }.keys))
        // Once what comes back has had its share of the day, none of it comes between the others.
        let fitting = known.filter { comesBack || !isBack($0) }
        let weak = gaps.isEmpty || Bool.random() ? [] : (fitting + old).filter { item in gaps.contains { $0.trains(item) } }
        let mixed = Int.random(in: 0..<100) < rule.fresh ? overdue ?? (pace == .harder ? nil : weak.randomElement() ?? (comesBack || !subject.isPlayed ? fitting.randomElement() : nil) ?? (subject.isPlayed && learning.contains(where: isNew) ? nil : old.randomElement())) : nil
        // What is easily taken for the one before comes right after it, when its turn is near: side by side the difference shows.
        let twin = subject != .theory || isTwin ? nil : last.flatMap { last in (ready + (comesBack ? due : []) + (Int.random(in: 0..<3) == 0 ? fitting + old : [])).first { Quiz.isAlike($0, last) } }
        // Progressions in free tempo are done so quickly that new ones would never end: every other one is one whose day has come, as long as there is time left for what comes back.
        let between = comesBack && subject == .harmony && settings.harmony.isFree && saved.asked % 2 == 1 ? due.min { self[$0].due < self[$1].due } : nil
        // With the metronome one at work comes in its turn alone, and is not drawn between the others.
        let turn = inTurn(learning), drawn = turn != nil && mixed.map(learning.contains) == true ? nil : mixed
        let item = taken.first ?? twin ?? drawn ?? between ?? (pace == .harder ? learning.first(where: isNew) : nil) ?? turn ?? pick(ready) ?? learning.first(where: isNew) ?? due.randomElement() ?? known.randomElement()
            ?? pick(old) ?? free(all).randomElement() ?? self.any
        let why = item == taken.first ? "it comes back" : item == twin ? "much like the one before" : item == drawn ? "one that is known, between the others" : ready.contains(item) ? "its turn" : learning.contains { $0 == item && isNew($0) } ? "new" : due.contains(item) ? "due" : known.contains(item) ? "known, as nothing waits" : old.contains(item) ? "before its turn, as nothing waits" : "nothing else is left"   // no fault: these are words of the log
        log.notice("next \(self.name(item), privacy: .public): \(why, privacy: .public); \(ready.count) of \(learning.count) being learned have their turn, \(due.count) due, \(known.count) known, \(self.pending.count) on the page, pace \("\(self.pace)", privacy: .public), the last was \(self.last ?? "none", privacy: .public)")
        (back[item], isTwin, last) = (nil, item == twin, item)
        return item
    }

    /// With the metronome progressions at work take turns from day to day, as each is worked to its end for the day: a new one goes first, then the one whose last day is longest ago.
    /// What the check-up took as learned has its turn on the day for which it is due. One at work of which no day is known goes with those of yesterday.
    private func inTurn(_ items: [String]) -> String? {
        guard subject == .harmony, !settings.harmony.isFree, !isPlacing else { return nil }
        let days = Speeds.shared.days
        return items.filter { self[$0].isTaken != true || self[$0].due <= today() }
            .map { (item: $0, day: self[$0].isTaken == true ? self[$0].due - 1 : days[Self.id(harmony: unit($0))] ?? (isNew($0) ? 0 : today() - 1)) }.min { $0.day < $1.day }?.item
    }

    /// By hand, and out of what was chosen elsewhere: one of these, mixed in the same way.
    func another(of items: [String]) -> String? {
        let item = mixing.fresh(items).randomElement()
        if let item { mixing.add(item) }
        return item
    }

    /// The next one of a part of them: the others wait, and new ones of these come in.
    func next(not other: String?, of fits: (String) -> Bool) -> String {
        later = Set(path.filter { !fits($0) })
        defer { later = [] }
        fill()
        let item = next(not: other)
        return fits(item) ? item : path.filter(fits).randomElement() ?? item
    }

    /// Nothing else is left: the one that is drilled, the last one again, any of the area; where the player went past all of it the hardest.
    private var any: String {
        if let item = drilled.first { return item }
        if let last, isInTurn(last) { return last }
        return path.first(where: isInTurn) ?? path.last { skipped.contains($0) && self[$0].stage != .waiting && (focus == nil || part(of: $0) == focus) } ?? path.first { part(of: $0) == focus } ?? path[0]
    }

    /// A right answer after so many questions is a step: the item has been away for long enough.
    private func isStep(_ state: Item, after asked: Int, _ rule: Rule) -> Bool {
        (isDaily || asked >= state.when) && (!rule.nextDay && state.isTaken != true || state.steps < rule.known - 1 || state.due <= today())
    }

    /// Counts an answer. A right one that was slow is no step, but no miss either. `steps`: two for a key that was too easy.
    private func answer(_ item: String, right: Bool, quick: Bool, steps: Int = 1) {
        guard place[item] != nil else { return log.notice("not counted: \(item, privacy: .public) is not in what \(self.subject.rawValue, privacy: .public) trains now") }
        let rule = self.rule(item), needed = rule.known, wasFirm = isFirm(item)
        var state = self[item]
        state.shown = true
        // One right answer can be luck: what the check-up took as learned needs a second one, on another day.
        let isFirst = state.isTaken == true && needed > 1
        if state.isTaken == true {
            state.isTaken = nil
            doubt(item, right)
        }
        if state.stage == .known {
            state.misses = right ? 0 : state.misses + 1
            if right {
                if state.due <= today() {
                    if quick { state.gap = rule.gap(after: state.gap, late: today() - state.due) }
                    state.due = today() + (quick ? state.gap : rule.soonDays)
                }
            } else if state.misses < rule.slips {
                (state.gap, state.due) = (rule.days, today() + rule.soonDays)
                back[item] = saved.asked + distance(1, rule)
            } else {
                (state.stage, state.steps, state.misses, state.since) = (.learning, needed, 0, saved.asked)
            }
        }
        if state.stage == .learning { state.misses = right ? 0 : state.misses + 1 }
        if state.stage == .learning, !right {
            state.steps = rule.loss == 0 ? 0 : max(0, state.steps - rule.loss)
            state.when = saved.asked + distance(1, rule)
            state.due = today() + (needed > 1 && state.steps == needed - 1 ? 1 : 0)
        } else if state.stage == .learning, !quick {
            state.when = max(state.when, saved.asked + distance(1, rule))
        } else if isFirst, state.stage == .learning, state.steps >= needed - 1 {
            (state.steps, state.due, state.when) = (needed - 1, today() + 1, saved.asked + distance(needed - 1, rule))
        } else if state.stage == .learning, isStep(state, after: saved.asked - 1, rule) {
            state.steps += steps
            if state.steps >= needed {
                state.gap = rule.days
                (state.stage, state.steps, state.due) = (.known, needed, today() + state.gap)
            } else if rule.nextDay, state.steps == needed - 1 {
                state.due = today() + 1
            } else {
                state.when = saved.asked + distance(state.steps, rule)
            }
        }
        saved.items[item] = state
        if !wasFirm, isFirm(item) { saved.items[item]!.firm = saved.asked }
        fill()
        save()
        log.notice("course \(self.name(item), privacy: .public) \(right ? quick ? "right" : "slow" : "wrong", privacy: .public): \(state.stage.rawValue, privacy: .public) \(state.steps); learning \(self.learning.map(self.name), privacy: .public) known \(self.items(.known).count)")
    }

    /// What the check-up took as learned is asked for the first time. Wrong: another one of its kind, not the same in another key, is asked today, before all that is due; that one wrong, too,
    /// and the whole kind is to be learned.
    private func doubt(_ item: String, _ right: Bool) {
        let own = kind(of: item), before = saved.doubts?[own] ?? 0
        saved.doubts = (saved.doubts ?? [:]).merging([own: right ? 0 : before + 1]) { $1 }
        guard !right, hasKinds else { return }
        let rest = path.filter { $0 != item && self[$0].isTaken == true && kind(of: $0) == own }
        if before == 0 { (rest.first { unit($0) != unit(item) } ?? rest.first).map { saved.items[$0]!.due = 0 } } else {
            rest.forEach { saved.items[$0] = nil }
            log.notice("course \(own, privacy: .public) is not known after all: \(rest.count) to learn")
        }
    }

    /// Questions until the step after this one. Not always the same number, or it could be told when an item comes.
    private func distance(_ steps: Int, _ rule: Rule) -> Int {
        let least = Int(rule.questions(after: steps).rounded())
        return least + Int.random(in: 0...least * rule.chance / 100)
    }

    /// The same by the seconds that the answer took. `usual`: they tell how long one takes for an answer.
    private func answer(_ item: String, right: Bool, seconds: Double, usual: Bool) {
        let limit = limit(item)
        log.notice("answer after \(seconds) s, \(limit.map { "quick up to \($0) s" } ?? "any time is quick", privacy: .public)")
        answer(item, right: right, quick: limit.map { seconds <= $0 } ?? true)
        if right, usual, seconds.isFinite {
            let rule = self.rule(item)
            saved.times = (saved.times + [seconds]).suffix(max(rule.times, rule.timesLeast))
            save()
        }
    }

    /// Counts the first answer to a chord; nothing for one that did not come.
    func answer(chord: String, right: Bool, seconds: Double?) {
        if isPlacing { return placed(chord, right && (seconds ?? 0) <= 10 ? 1 : 0) }
        count(of: chord)
        note(right)
        answer(chord, right: right, seconds: seconds ?? .infinity, usual: true)
    }

    /// Of the easiest phrases only the notes count, until one of any level was right.
    func countsNotesAlone(_ item: String) -> Bool { item == "melody:1" && saved.phrased != true }
    /// Nothing of its kind was right yet; of phrases the easiest ones alone.
    func isBeginning(_ item: String) -> Bool {
        let kind = Quiz.kind(item)
        return kind == .melody ? countsNotesAlone(item) : !saved.items.contains { Quiz.kind($0.key) == kind && ($0.value.steps > 0 || $0.value.stage == .known) }
    }
    func phraseWasRight() {
        guard saved.phrased != true else { return }
        saved.phrased = true
        save()
    }

    /// Counts the first answer to something that was heard, or asked in words.
    func answer(heard item: String, right: Bool, seconds: Double) {
        if isPlacing { return placed(item, right ? 1 : 0) }
        count(of: item)
        note(right)
        answer(item, right: right, seconds: seconds, usual: false)
    }

    /// The keys with few signs first: more of them with each step.
    func signs(for item: String) -> Int {
        // A tune keeps its key: here they come with the tunes that are known.
        if Quiz.isWhole(item) { return min(7, 2 + items(.known).filter(Quiz.isWhole).count / 3) }
        // Whoever learns to read the staff has no signs before that.
        let isFirst = Quiz.kind(item) == .staff
        return isPlacing && isFirst ? 0 : isPlacing || self[item].stage == .known ? 7 : min(7, (isFirst ? 0 : 2) + 2 * self[item].steps)
    }

    /// It is known in all its keys, whatever was played of it, and comes back after some days.
    func know(harmony item: String) {
        let group = Harmony.group(item)
        for own in path where Harmony.group(own) == group {
            keep(own, isKnown: true, steps: needed, due: today() + rule.days)
            saved.items[own]?.gap = rule.days
        }
        fill()
        save()
        log.notice("known as it was said: \(group, privacy: .public)")
    }

    /// Brings in new items while few are drilled.
    private func fill() {
        // There the exercises are chosen in Climbing.swift.
        if climbs { return }
        ownKnown = nil
        look()
        arrange?()
        // What is put away until tomorrow is still being learned; when nothing else is left, a new one comes all the same.
        // A progression is one, in however many keys it is at work.
        func open() -> Int { Set(items(.learning).filter { isDrilled($0) && (focus == nil || part(of: $0) == focus) && !isLater($0) }.map(unit)).count }
        while open() < rule.few || isRoundOver || (isDaily || isAtWholes) && learning.isEmpty && due.isEmpty || path.count - items(.waiting).count < rule.start, let item = upcoming { bring(item) }
    }

    /// Each progression at work with the metronome had its turn since the last new one had its first: a further one comes, however slow they still are. One that rests keeps none back.
    private var isRoundOver: Bool {
        guard subject == .harmony, !settings.harmony.isFree, !isPlacing else { return false }
        let own = items(.learning).filter { self[$0].isTaken != true && !later.contains($0) && (focus == nil || part(of: $0) == focus) }, days = Speeds.shared.days
        guard let newest = own.max(by: { self[$0].since < self[$1].since }), let first = days[Self.id(harmony: unit(newest))] else { return false }
        return own.allSatisfy { isPutAway($0) || days[Self.id(harmony: unit($0))] ?? -1 >= first }
    }

    private func bring(_ item: String) {
        saved.items[item, default: Item()].stage = .learning
        saved.items[item]!.since = saved.asked
    }

    // MARK: Too easy, too hard (Levels.swift)

    var held: [String: String] {
        get { saved.held ?? [:] }
        set { saved.held = newValue.isEmpty ? nil : newValue }
    }
    var passed: Set<String> {
        get { saved.passed ?? [] }
        set { saved.passed = newValue.isEmpty ? nil : newValue }
    }
    /// What comes next, whatever else has its turn. It is kept until it was answered or played.
    var wanted: String? {
        get { saved.wanted }
        set { (saved.wanted, isBrought) = (newValue, false) }
    }
    /// The same, as long as it does not stand on the page.
    private var comesFirst: String? { climbs || isBrought || isPlacing ? nil : saved.wanted.flatMap { place[$0] != nil && isInTurn($0) ? $0 : nil } }
    /// It stands there now.
    func bring() { isBrought = true }

    func set(_ item: String, _ state: Item?) { if place[item] != nil { saved.items[item] = state } }
    /// What was asked is counted on from here.
    var asked: Int { saved.asked }
    func level(named name: String) -> Double? { saved.levels?[name] }
    func set(level: Double, of name: String) { saved.levels = (saved.levels ?? [:]).merging([name: level]) { $1 } }
    /// It rests today, or comes again today.
    func rest(_ items: [String], _ isOver: Bool) {
        guard isDaily else { return }
        var day = day
        for item in items {
            day.tries[item] = nil
            if isOver { day.done.insert(item) } else { day.done.remove(item) }
        }
        saved.day = day
    }
    /// A step began, or the thing itself anew.
    func work(on item: String) {
        guard place[item] != nil else { return }
        var state = self[item]
        if state.stage != .waiting { let isMet = isMet(state); state = Item(); state.shown = isMet }
        (state.stage, state.since, state.when, state.due) = (.learning, saved.asked, saved.asked, today())
        saved.items[item] = state
    }
    /// What a press on "Too easy" or "Too hard" brings has still to come: the next step, or, taken back, what stood there before.
    enum Call { case next, back }
    @ObservationIgnored private var call: Call?
    func call(_ own: Call) { call = own }
    /// Told once, to whoever asks whether the time is over.
    func takeCall() -> Call? { defer { call = nil }; return call }

    /// The way back to how all of it stood.
    func remember() -> () -> Void {
        let old = saved, before = (skipped, turnsDone, loudness, swaps), area = focus
        return { [weak self] in
            guard let self else { return }
            call = .back
            (saved, fitted, (skipped, turnsDone, loudness, swaps)) = (old, nil, before)
            if let area, focus != area { _ = turnTo?(area) }
            look()
            save()
        }
    }
    /// Brings in what there is room for, and writes it down.
    func settleDown() {
        fill()
        save()
    }

    func save() {
        ownKnown = nil
        queue.async { [saved, file] in
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Kept.write(JSONEncoder().encode(saved), to: file)
            } catch {
                log.error("course not written: \(error, privacy: .public)")
            }
        }
    }

    /// Waits until all is on the disk.
    func flush() { queue.sync {} }

    /// Its name where several stand in one line.
    func short(_ item: String) -> String { subject == .keys ? Self.key(item).map { "\($0.key.name), level \(Self.title($0.grade))" } ?? item : name(item) }

    func name(_ item: String) -> String {
        switch subject {
        case .notes: return Quiz.name(item) ?? EarRow.name(item)
        case .chords: return subject.name(item) ?? item
        case .keys: return Self.key(item).map { "\($0.key.name), \(Self.words($0.grade))" } ?? item
        case .byEar, .shift, .theory: return Quiz.name(item) ?? item
        case .harmony: return Harmony.name(item) ?? item
        case .solo: return Solo.name(item) ?? item
        case .leads: return Leads.name(item) ?? item
        case .spare: return SpareStep(rawValue: item)?.name ?? item
        case .transposing: return Transposing.name(item) ?? item
        case .others: return OthersStep.split(item).map { "\($0.step.name), stage \($0.stage)" } ?? item
        case .rhythm: return Rhythm.name(item) ?? item
        case .fingers: return Fingering.name(item) ?? item
        case .technique: return Drill.split(item).flatMap { group, key in Drill(group)?.title(in: key) } ?? item
        case .passages: return Pieces.shared.name(item) ?? item
        case .performing, .rapid: return subject.name(item) ?? item
        case .mistakes: return Finding.name(item) ?? item
        }
    }

    /// Notes and chords by ear: how much of the chords of tunes stands in the progressions that are known.
    var tuneChords: String { Numeral.share(of: items(.known).filter { $0.hasPrefix("progression:") }.compactMap { Progression.named[String($0.dropFirst(12))] }).formatted(.percent.precision(.fractionLength(0))) }

    /// How far it is, in words.
    var standing: String {
        let all = items(.known), known = all.count
        if subject == .passages { return "\(items(.known).count { !isElsewhere(part(of: $0)) }) of \(path.count { !isElsewhere(part(of: $0)) })" }
        if subject == .chords, known > 0 { return "\(known) of \(path.count), \(settings.coverage(of: items(.known)).formatted(.percent.precision(.fractionLength(0)))) of all written ones" }
        // The tunes have no end.
        let tunes = hasWholes ? path.filter(Quiz.isWhole).count : 0
        if tunes > 0 {
            let whole = items(.known).filter(Quiz.isWhole).count
            return "\(known - whole) of \(path.count - tunes), \(whole) whole tune\(whole == 1 ? "" : "s")"
        }
        guard subject == .notes else { return "\(known) of \(path.count)" }
        // The octaves below and above count when the first one is through.
        let notes = path.compactMap { Int($0) }, first = firstNotes, more = all.filter(EarRow.isTogether).count
        let reached = notes.contains { !first.contains($0) && self["\($0)"].stage != .waiting }
        let others = path.filter { Quiz.kind($0) != nil }.count
        return [notes.isEmpty ? nil : "\(notes.filter { self["\($0)"].stage == .known }.count) of \(reached ? notes.count : first.count) notes" + (longest > 1 ? ", \(longest) in a row" : "") + (more > 0 ? ", \(more) with more at once" : ""),
                others == 0 ? nil : "\(all.filter { Quiz.kind($0) != nil }.count) of \(others)" + (notes.isEmpty ? "" : " others")].compactMap { $0 }.joined(separator: ", ")
    }
}

// MARK: Whole tunes by ear

extension Course {
    /// The key in which it is learned, and the steps of `WholeTune.walk` that are done.
    func walk(_ item: String) -> Walk? { saved.walks?[item] }
    func walk(_ item: String, _ walk: Walk) {
        saved.walks = (saved.walks ?? [:]).merging([item: walk]) { $1 }
        save()
    }

    /// It was built up and played once: from now on it comes from memory.
    func isBuilt(_ item: String) -> Bool { self[item].stage == .known || self[item].steps > 0 }

    /// A tune comes when phrases go well that are not much easier than its own, its bass when the tune itself was right once, and its chords after that. What the settings leave out holds nothing up.
    func isReached(_ item: String) -> Bool {
        // Each step on the way to a recital opens the next one.
        if subject == .performing {
            guard self[item].stage == .waiting, let before = opener(of: item) else { return true }
            return isFirm(before)
        }
        // A stage of Fingering opens when enough passages of the one before were found.
        if subject == .fingers, self[item].stage == .waiting, let place = parts.firstIndex(of: part(of: item)), place > 0 {
            let before = members[parts[place - 1]] ?? []
            return before.filter { self[$0].shown }.count >= min(before.count, settings.fingering.opens)
        }
        // Of Leaving notes out a new step comes once the one before it is firm: each takes help away.
        if subject == .spare { return self[item].stage != .waiting || place[item].map { $0 == 0 || isFirm(path[$0 - 1]) } ?? false }
        guard hasWholes, self[item].stage == .waiting, let kind = Quiz.kind(item), kind.isWhole else { return true }
        let id = Quiz.rest(item)
        if subject == .shift {
            // Here the chords come after the bass, songs after the first eight bars with chords, and all of them when phrases go well in another key.
            if kind == .chorded, place["bassed:\(id)"] != nil { return isBuilt("bassed:\(id)") }
            if kind == .song, let own = members[Quiz.Kind.chorded.rawValue], !own.contains(where: isBuilt) { return false }
            let levels = (1...Phrase.levels).filter { place["phrase:\($0)"] != nil }, tune = String(id.prefix { $0 != "/" })
            return levels.isEmpty || kind == .memory && learned[tune] != nil || (levels.last { isFirm("phrase:\($0)") }).map { WholeTunes.phrases[tune] ?? Phrase.levels <= $0 + 4 } == true
        }
        for before in [Quiz.Kind.roots, .whole] where kind != .whole && before != kind && place["\(before.rawValue):\(id)"] != nil { return isBuilt("\(before.rawValue):\(id)") }
        let levels = (1...Phrase.levels).filter { place["melody:\($0)"] != nil }
        return levels.isEmpty || (levels.last { isFirm("melody:\($0)") }).map { WholeTunes.phrases[id] ?? Phrase.levels <= $0 + 4 } == true
    }

    /// The step of Performing that opens another one. The cold start holds nothing up where it is not wanted.
    func opener(of step: String) -> String? { path[..<(place[step] ?? 0)].last { $0 != Performing.Step.cold.rawValue || settings.performing.isShown || settings.performing.isFirst } }

    /// Counts the whole tune, played from memory. Right is enough for today: it comes back on another day, and is known when it is right then. `isAlone`: without hearing it before.
    func answer(whole item: String, right: Bool, isAlone: Bool) {
        count(of: item, isClean: right)
        note(right)
        // Chosen by hand before its turn in Automatic practice it has begun, too: else it was heard again each time, and never came from memory.
        if right, self[item].stage == .waiting, place[item] != nil { bring(item) }
        // Its first time through is worth all the steps but the last one.
        answer(item, right: right, quick: isAlone || !isBuilt(item), steps: isBuilt(item) ? 1 : max(1, needed - 1))
    }

    /// Counts a take of Performing. Only the first right one of a day is a step: it is known when it went well on so many days.
    func answer(step item: String, right: Bool) {
        let isDone = day.done.contains(item)
        if self[item].stage == .waiting, place[item] != nil { bring(item) }
        count(of: item, isClean: right)
        if !right || !isDone { answer(item, right: right, quick: true) }
    }
}

// MARK: Transposing by ear

extension Course {
    /// The tunes that Playing by ear knows, each in its key: read from its file, nothing is written there.
    private static func learned(_ folder: URL) -> [String: MusicKey] {
        let file = folder.appending(path: Subject.byEar.rawValue + ".json")
        guard let own = (try? Data(contentsOf: file)).flatMap({ try? JSONDecoder().decode(Saved.self, from: $0) }) else { return [:] }
        return own.items.reduce(into: [:]) { out, item in
            guard Quiz.kind(item.key) == .whole, item.value.stage == .known || item.value.steps > 0, let walk = own.walks?[item.key] else { return }
            out[Quiz.rest(item.key)] = MusicKey(rawValue: walk.key)
        }
    }

    /// How fast this player's scales and pieces go by now, as Scales and exercises and Learn a piece found it: Fingering asks for no more than that.
    func fastness() -> Fingering.Speed {
        let folder = file.deletingLastPathComponent().appending(path: Subject.technique.rawValue + ".json"), speeds = Speeds.shared
        let levels = (try? Data(contentsOf: folder)).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }?.levels ?? [:]
        // "3f2a91bc/1:7": one that was begun yesterday says how it begins, not how fast it goes.
        let played = Dictionary(grouping: speeds.last.filter { !$0.key.contains("~") }) { String($0.key.prefix { $0 != ":" }) }.compactMap { id, own -> Double? in
            guard let record = speeds.records[id], record.isDone || record.count ?? 0 > 2, let (piece, excerpt, _) = Pieces.shared.find(id + ":heart"), let tempo = own.map(\.value.tempo).max() else { return nil }
            return Double(tempo) * Fingering.density(piece.sheet.excerpt(excerpt.bars))
        }
        return .init(patterns: levels.filter { Drill($0.key) != nil }, passages: played, found: Fingering.Shelf.shared.all.values.compactMap(\.notes), first: Double(settings.technique.first))
    }

    /// The key in which it is played, and the one in which it is heard. A tune that begins within five fingers comes in one more key after the other, by their use, and is heard where Playing by ear
    /// learned it, or in C. So is a whole tune, or in its own key; once it was built up it is played in another one each time, and its chords come in the key of its bass.
    func keys(shifted item: String, among keys: [MusicKey], _ deck: inout KeyDeck, isAutomatic: Bool) -> (key: MusicKey, heard: MusicKey)? {
        guard let kind = Quiz.kind(item), kind.isShift else { return nil }
        if let pairs = pairs(item, kind, among: keys, isAutomatic: isAutomatic) {
            var open = Shift.used(Set(pairs.map(\.key)))
            let last = kind.isWhole ? begun(item, kind) : nil
            if let last, !isBuilt(item), open.contains(last) { open = [last] } else if let last, open.contains(where: { !Shift.isSame($0, last) }) { open.removeAll { Shift.isSame($0, last) } }
            if kind == .familiar, isAutomatic, self[item].stage != .known { open = Array(open.prefix(1 + 2 * self[item].steps)) }
            let key = deck.next(kind.rawValue, from: open)
            return (key, Shift.other(than: key, among: pairs.filter { $0.key == key }.map(\.heard)))
        }
        guard kind == .familiar || kind.isWhole else {
            let key = deck.next(kind.rawValue, from: keys)
            return (key, Shift.other(than: key, among: keys))
        }
        guard let tune = Shift.tune(item) else { return nil }
        let heard = heard(tune, item, kind)
        if kind == .familiar {
            let others = Shift.others(than: [heard], among: keys)
            return (deck.next(kind.rawValue, from: isAutomatic && self[item].stage != .known ? Array(others.prefix(1 + 2 * self[item].steps)) : others), heard)
        }
        let last = walk(item).map { MusicKey(rawValue: $0.key) }
        if !isBuilt(item), let own = begun(item, kind), !Shift.isSame(own, heard), keeps(own, item, heard: heard) { return (own, heard) }
        return (deck.next(kind.rawValue, from: Shift.others(than: [heard] + (last.map { [$0] } ?? []), among: keys)), heard)
    }

    /// Where a tune is heard: in the key in which it was learned, or in its own one.
    private func heard(_ tune: Tune, _ item: String, _ kind: Quiz.Kind) -> MusicKey {
        learned[tune.id] ?? MusicKey(rawValue: (kind == .familiar ? 0 : Shift.song(item)?.sharps ?? 0) + (tune.minor ? 22 : 7))
    }

    /// The key in which a whole tune was begun, or its bass.
    private func begun(_ item: String, _ kind: Quiz.Kind) -> MusicKey? {
        (walk(item) ?? (kind == .chorded ? walk("\(Quiz.Kind.bassed.rawValue):\(Quiz.rest(item))") : nil)).map { MusicKey(rawValue: $0.key) }
    }

    /// The keys that go with the chosen keys to hear it in and the chosen distances; nothing where neither is chosen, or no two keys fit. The key in which it is heard comes before the distance.
    private func pairs(_ item: String, _ kind: Quiz.Kind, among keys: [MusicKey], isAutomatic: Bool) -> [(key: MusicKey, heard: MusicKey)]? {
        let own = settings.shifted, chosen = Shift.used(own.heardKeys)
        guard !isAutomatic || own.limited, !own.far.isEmpty || !chosen.isEmpty else { return nil }
        let usual = kind == .familiar || kind.isWhole ? Shift.tune(item).map { [heard($0, item, kind)] } : nil
        let none: Set<Int> = [], every: [MusicKey] = (0..<30).map { MusicKey(rawValue: $0) }
        let tries: [(heard: [MusicKey], far: Set<Int>)] = chosen.isEmpty ? [(usual ?? keys, own.far), (every, own.far)] : [(chosen, own.far), (chosen, none)]
        return tries.lazy.map { Shift.pairs($0.heard, keys, $0.far) }.first { !$0.isEmpty }
    }

    /// The key in which a tune was begun stays as long as it is among the chosen ones, or none of these can take its place.
    func keeps(_ key: MusicKey, _ item: String, heard: MusicKey? = nil) -> Bool {
        let (own, isAutomatic) = subject == .shift ? (settings.shifted, settings.autoShift) : (settings.byEar, settings.autoByEar), all = own.keys(for: item, all: isAutomatic && !own.limited)
        if let heard, let kind = Quiz.kind(item), let pairs = pairs(item, kind, among: all, isAutomatic: isAutomatic) { return pairs.contains { $0.key == key && $0.heard == heard } }
        return all.contains(key) || !all.contains { open in heard.map { !Shift.isSame($0, open) } ?? true }
    }

    /// Tunes that are known by ear come before the others of their kind; one that begins within five fingers is asked with them, though it is not among the first forty.
    private func knownFirst(_ all: [String]) -> [String] {
        guard !learned.isEmpty else { return all }
        let names = Set(all), hasFirst = all.contains { Quiz.kind($0) == .familiar }
        let more = hasFirst ? learned.keys.sorted().filter { id in !names.contains("familiar:\(id)") && LeadBook.shared.named[id].flatMap(Shift.opening) != nil } : []
        var out = all
        for kind in [Quiz.Kind.familiar, .memory] {
            let places = out.indices.filter { Quiz.kind(out[$0]) == kind }, own = places.map { out[$0] }, known = own.filter { learned[Quiz.rest($0)] != nil }
            for (place, item) in zip(places, known + own.filter { learned[Quiz.rest($0)] == nil }) { out[place] = item }
        }
        return more.map { "familiar:\($0)" } + out
    }
}

// MARK: Ear training

extension Course {
    /// Those that come first: C4 to C5, or the octave where this range begins.
    private var firstNotes: [Int] {
        let notes = path.compactMap { Int($0) }, first = notes.filter((60...72).contains)
        return first.isEmpty ? notes.filter { $0 / 12 == notes[0] / 12 } : first
    }

    /// Nothing of this comes in yet: what it is made of is not firm. What was begun goes on, and a kind that is switched off holds nothing up.
    func waits(_ item: String) -> Bool {
        guard subject == .notes, !isPlacing, self[item].stage == .waiting else { return false }
        let needs = EarRow.needs(item), notes = path.filter { Int($0) != nil }
        if needs.notes > 0, notes.filter(isFirm).count < min(needs.notes, notes.count) { return true }
        return needs.items.contains { place[$0] != nil && !isFirm($0) }
    }

    private func inRow(_ fits: (Item) -> Bool) -> Int { path.filter { $0.hasPrefix("x") && fits(self[$0]) }.compactMap { Int($0.dropFirst()) }.max() ?? 1 }

    /// The most notes in a row that are known.
    var longest: Int { inRow { $0.stage == .known } }

    /// All that can be asked now, for the staves. Never less than one octave.
    var room: [Int] {
        let notes = path.compactMap { Int($0) }, first = firstNotes
        // The check-up asks for any of them.
        return isPlacing ? notes : notes.filter { first.contains($0) || self["\($0)"].stage != .waiting }
    }

    /// Something with several notes at once is being learned, or comes next: it takes extracts of pieces.
    var wantsPieces: Bool { subject == .notes && (!settings.autoNotes ? !settings.rowItems.isEmpty : isPlacing || upcoming.map(EarRow.isTogether) == true || saved.items.contains { EarRow.isTogether($0.key) && $0.value.stage != .waiting }) }

    /// Looks for extracts for those that are learned now, the next one, and some that are known.
    func lookAhead() {
        if !settings.autoNotes { return EarMusic.shared.refill(settings.rowItems.shuffled().prefix(6).map { ($0, most($0)) }, from: settings.notes) }
        let some = { (items: [String]) in items.filter(EarRow.isTogether) }, next = some(upcoming.map { [$0] } ?? [])
        EarMusic.shared.refill((some(learning).prefix(5) + next + some(items(.known)).shuffled().prefix(2)).map { ($0, most($0)) }, from: pool)
    }

    /// Before the first question: a bar of a piece can only come from the extracts. Two seconds at most.
    func readAhead() async throws {
        guard EarMusic.shared.library == nil, wantsPieces, Library.isThere else { return }
        EarMusic.shared.prepare(pieces: true)
        let end = Clock.now + 2
        while EarMusic.shared.library == nil, Clock.now < end { try await pause(0.05) }
        lookAhead()
        guard (settings.autoNotes ? learning : settings.rowItems).contains(where: { $0.hasPrefix("r:") }) else { return }
        while EarMusic.shared.isLooking, Clock.now < end { try await pause(0.05) }
    }

    /// By hand: one of the chosen kinds by chance; notes one after the other where the chosen notes give none of them.
    func row(after previous: [Int]) -> EarRow {
        // After "Too easy" and "Too hard" so many more or fewer at once.
        var chosen = settings
        (chosen.count, chosen.rowBars) = (swaps.count(settings.count), swaps.count(settings.rowBars))
        for kind in chosen.rowKinds.shuffled() {
            if kind == EarRow.single { break }
            var items = chosen.rowItems.filter { $0.hasPrefix(kind) }
            while let item = another(of: items) {
                if let own = EarMusic.shared.row(item, from: swaps.of(settings.notes), most: most(item)) { return own }
                items.removeAll { $0 == item }
            }
        }
        if chosen.count == 1, let note = another(of: swaps.of(settings.notes).map(String.init)).flatMap({ Int($0) }) { return EarRow([note]) }
        return EarRow(nextQuestion(from: swaps.of(settings.notes), count: chosen.count, after: previous))
    }

    /// Bars of a piece have more notes with each step.
    private func most(_ item: String) -> Int {
        let count = Int(item.dropFirst(2)) ?? 1
        return 4 + 4 * count + (isPlacing ? 4 : (1 + count) * self[item].steps)
    }

    /// The question for an item, the next one if none is given. A new note is seen and heard first. A note stands alone while it is being learned; known ones come in as many in a row as are known.
    /// What is made of several notes is at first heard twice, and its first note stands there.
    func question(_ own: String? = nil, after previous: [Int]) -> EarRow {
        let item = own ?? next(not: previous.last.map { "\($0)" }), state = self[item]
        guard let note = Int(item) else {
            var row = EarRow.isTogether(item) ? EarMusic.shared.row(item, from: pool, most: most(item)) ?? sequence(2, with: nil, after: previous) : sequence(Int(item.dropFirst())!, with: nil, after: previous)
            row.item = item
            if !isPlacing, state.stage == .learning { (row.isGiven, row.isTwice) = (state.steps == 0, state.steps < 2) }
            return row
        }
        if isPlacing { return EarRow([note], item: item) }
        if isNew(item), settings.showNew { return EarRow([note], item: item, isNew: true) }
        // Too easy: the longest row that was begun, as soon as the note was right once. Else the longest that is known, or as good as.
        let row = pace == .harder ? stretch() : pace == .easier ? 1 : inRow { $0.stage == .known || $0.steps >= max(1, settings.noteRule.known - 1) }
        var own = row > 1 && (state.stage == .known || pace == .harder && state.steps > 0) ? sequence(row, with: note, after: previous) : EarRow([note])
        own.item = item
        return own
    }

    /// The longest row that was begun, and one more note once that one is firm.
    private func stretch() -> Int {
        let rows = path.filter { $0.hasPrefix("x") }, begun = rows.filter { self[$0].stage != .waiting }
        if begun.allSatisfy(isFirm), let next = rows.first(where: { self[$0].stage == .waiting && !waits($0) }), path.filter({ Int($0) != nil && isFirm($0) }).count > 2 { bring(next) }
        return inRow { $0.stage != .waiting }
    }

    func shown(_ item: String) {
        saved.items[item, default: Item()].shown = true
        save()
    }

    /// Counts the first answer to a question: each note for itself, and a sequence also as a whole. In a sequence a note
    /// takes less time than alone, so that only single notes tell the usual time. `isGiven`: the first one stood there.
    /// `right`: of a row that is played in time, where the keys alone do not tell.
    func answer(_ question: [Int], _ played: [Int], seconds: Double, right: Bool? = nil, isGiven: Bool = false) {
        let count = question.count, each = seconds / Double(count), right = right ?? (question == played)
        if isPlacing { return placed(count > 1 ? "x\(count)" : "\(question[0])", right && each <= 5 ? 1 : 0) }
        self.count(of: "\(question[0])")
        self.note(right)
        for (note, key) in zip(question, played).dropFirst(isGiven && count > 1 ? 1 : 0) {
            answer("\(note)", right: note == key, seconds: each, usual: count == 1)
            // The note that it was taken for comes back beside it.
            if settings.askMistaken, note != key, self["\(key)"].stage != .waiting { back["\(key)"] = saved.asked + Int.random(in: 1...max(1, settings.mistakenWithin)) }
        }
        if count > 1 { answer("x\(count)", right: right, seconds: each, usual: false) }
    }

    /// The same for what was no row of single notes: it counts as a whole.
    func answer(_ row: EarRow, _ played: [Int], isRight: Bool, seconds: Double) {
        guard !row.isLine || EarRow.isTogether(row.item) else { return answer(row.notes, played, seconds: seconds, isGiven: row.isGiven) }
        let each = seconds / Double(max(1, row.notes.count))
        if isPlacing { return placed(row.item, isRight && each <= 5 ? 1 : 0) }
        count(of: row.item)
        note(isRight)
        answer(row.item, right: isRight, seconds: each, usual: false)
    }

    /// The notes that rows are made of: known or nearly so, else those that were met. In the check-up those of the octaves that went well.
    private var pool: [Int] {
        let notes = path.filter { Int($0) != nil }, met = notes.filter { self[$0].shown }, firm = met.filter { !isDrilled($0) }, begun = notes.filter { self[$0].stage != .waiting }
        let placed = isPlacing ? notes.filter { placement?.kinds?[kind(of: $0)]?.verdict ?? 0 > 0 } : []
        return ([placed, firm, met, begun].first { $0.count > 2 } ?? notes.filter { firstNotes.contains(Int($0)!) }).compactMap { Int($0) }
    }

    /// From a tune where one has the note, else made up; notes that are due come more often.
    private func sequence(_ count: Int, with note: Int?, after previous: [Int]) -> EarRow {
        let pool = pool, due = due.compactMap { Int($0) }
        if let own = EarMusic.shared.row(count, from: pool, with: note ?? due.randomElement(), after: previous.last) { return own }
        return EarRow(Steps.row(count, from: pool, with: note ?? due.randomElement(), after: previous.last, favoured: Set(due)))
    }
}

// MARK: Sight reading

extension Course {
    static let grades = [2, 4, 6, 8, 10]
    /// "8-54": the book prints three exercises in grade 8 and in grade 10; who has played the one has played the other.
    static func twin(_ exercise: String) -> String? {
        let parts = exercise.split(separator: "-")
        guard parts.count == 2, ["54", "128", "133"].contains(parts[1]) else { return nil }
        return ["8": "10-", "10": "8-"][parts[0]].map { $0 + parts[1] }
    }
    /// The mean level of the book's exercises of each grade, by the measure of the extracts.
    static let bookLevels = [2: 1.7, 4: 2.3, 6: 3.5, 8: 4.7, 10: 5.4]
    /// The book has grades of its own, which stand beside the level.
    static func words(_ grade: Int) -> String { "\(Scale.reading.words(bookLevels[grade] ?? 1.7)) (the book's grade \(grade))" }
    static func title(_ grade: Int) -> String { "\(Scale.reading.number(bookLevels[grade] ?? 1.7)) (grade \(grade))" }
    /// Under the one share an exercise was too hard, over the other too easy, as is one without a mistake in any case.
    var hard: Double { aim.lowerBound }
    private var easy: Double { band?.upperBound ?? min(0.999, aim.upperBound) }
    /// The check-up of Technique: from this share on an exercise is clean.
    var clean: Double { Double(settings.clean) / 100 }
    private func steps(_ share: Double) -> Int { share > (band == nil ? easy : 0.998) ? settings.easySteps : 1 }
    /// The hand to play alone the next time: where one was too hard and the other was not.
    private func weakHand(_ staves: [Double]) -> Int? { settings.weakHand ? staves.firstIndex { $0 < hard }.flatMap { staves[1 - $0] >= easy ? $0 : nil } : nil }
    private var aim: ClosedRange<Double> { band ?? Double(settings.practiceLow) / 100...Double(settings.practiceHigh) / 100 }
    private var middle: Double { (aim.lowerBound + aim.upperBound) / 2 }

    /// The keys that occur most first; a harder grade begins in them while the one before goes on to the next six, see `MusicKey.place`. All keys
    /// where none was chosen.
    private static func keys(_ settings: Settings) -> [String] {
        var all: [(level: Double, item: String)] = []
        let chosen = grades.filter { settings.autoGrades.contains($0) }
        for (index, grade) in (chosen.isEmpty ? grades : chosen).enumerated() {
            for signs in 0...7 {
                for sharps in signs == 0 ? [0] : [signs, -signs] {
                    for first in [7, 22] where !settings.autoKeysChosen || settings.sightKeys.isEmpty || settings.sightKeys.contains(MusicKey(rawValue: first + sharps)) {
                        all.append((MusicKey(rawValue: first + sharps).place + Double(settings.gradeSigns * index), "\(grade):\(first + sharps)"))
                    }
                }
            }
        }
        return all.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }.map(\.element.item)
    }

    static func key(_ item: String) -> (grade: Int, key: MusicKey)? {
        let parts = item.split(separator: ":").compactMap { Int($0) }
        return parts.count == 2 ? (parts[0], MusicKey(rawValue: parts[1])) : nil
    }

    /// The tempo of the next exercise: at most the one that is set.
    func tempo(_ goal: Int) -> Int { min(max(saved.tempo ?? goal, min(least, saved.byHand?["~tempo"].map { Int($0) } ?? least)), goal) }
    /// The player set the tempo of an exercise: from there it goes on, also below the slowest tempo and above the fastest.
    func set(tempo: Double, for item: String) {
        let name = subject == .keys ? "~tempo" : subject == .rhythm ? item : group(item)
        if subject == .keys { saved.tempo = Int(tempo) } else { saved.levels = (saved.levels ?? [:]).merging([name: tempo]) { $1 } }
        saved.byHand = (saved.byHand ?? [:]).merging([name: tempo]) { $1 }
        log.notice("tempo of \(name, privacy: .public) set to \(tempo) by hand")
        save()
    }
    /// Not slower than the first and not faster than the second, but for what was set by hand.
    private func within(_ least: Double, _ most: Double, _ tempo: Double, _ name: String) -> Double {
        let own = saved.byHand?[name]
        return min(max(most, own ?? most), max(min(least, own ?? least), tempo))
    }
    /// Beats a minute below which the app does not go by itself.
    var least: Int { max(Climb.slowest, settings[slowest: subject]) }

    /// The staff to play alone in the next exercise: once.
    func takeHand(_ item: String) -> Int? {
        defer { saved.items[item]?.hand = nil }
        return self[item].hand
    }

    func isSeen(_ exercise: String) -> Bool { saved.seen.contains(exercise) }
    var seen: Set<String> { saved.seen }
    func see(_ exercise: String) { see([exercise]) }
    func see(_ exercises: [String]) {
        saved.seen.formUnion(exercises)
        save()
    }

    /// The level at which the reader reads: one for all styles, since the same eyes and hands read them. Each first round with the beat moves it. Before there was one, each style had
    /// its own: the mean of these by how often they were read.
    var reader: Double? {
        if let own = saved.levels?["~reader"] { return own }
        let styles = (saved.levels ?? [:]).filter { !$0.key.hasPrefix("~") }, counts = styles.keys.map { Double(saved.read?[$0] ?? 0) + 1 }
        return styles.isEmpty ? nil : zip(styles.values, counts).reduce(0) { $0 + $1.0 * $1.1 } / counts.reduce(0, +)
    }
    /// The level that extracts of a style come at: the reader's, and what the style is easier or harder than others for this reader. Without any, that of the book's grade that is being learned.
    /// `whole`: that of whole pieces, which are easier or harder for this reader than extracts are.
    func level(_ style: String, whole: Bool = false) -> Double {
        if let placedLevel { return placedLevel }
        if let reader { return min(10, max(lowest, reader + (saved.levels?["~by:\(style)"] ?? 0) + (whole ? saved.levels?[Self.whole] ?? 0 : 0))) }
        let grades = path.filter { self[$0].stage == .known || self[$0].steps > 0 }.compactMap { Self.key($0)?.grade }
        return Self.bookLevels[grades.max() ?? 2] ?? 1.7
    }
    /// Around the level of a style; where that begins below the extracts, the easiest of them.
    func range(_ style: String, whole: Bool = false) -> ClosedRange<Double> { let own = level(style, whole: whole); return own - 0.5...max(isPlacing ? 1.5 : 1.25, own + 0.5) }
    /// Where the levels begin: with the first steps, which are easier than all extracts.
    var lowest: Double { settings.firstSteps ? 0 : 1 }
    /// The level of a first step that comes next, or nothing where an extract does: of the range around the reader's level the share that lies below the extracts.
    func firstStep() -> Double? {
        guard settings.firstSteps, let own = placedLevel ?? reader.map({ .random(in: $0 - 0.5...$0 + 0.5) }), own < FirstSteps.end else { return nil }
        return max(0, own)
    }
    /// By how many levels something would have to be harder to be right in the middle of the band: 20 points of the share are a level (83 readings, December 2026).
    private func room(_ share: Double) -> Double { max(-2, min(2, (share - middle) / 0.2)) }
    /// The level that a reading speaks for. All right says "at least so high", however easy it was: it never takes anything from the level.
    private func atLeast(_ seems: Double, _ old: Double, _ share: Double) -> Double { share >= 1 ? max(old, seems) : seems }

    /// Counts one of the first steps. They are so easy that a good round only says "at least so high": one below the reader's level lifts it to where the
    /// extracts begin and no further. Without that, one hard extract left the reader with what was too easy: half of the steps that came then counted for nothing.
    func played(first level: Double, _ item: String, share: Double) {
        if isPlacing { return placed(item, share, level: level) }
        let old = reader ?? level, own = atLeast(level + room(share), old, share), seems = level < old ? min(own, max(old, FirstSteps.end)) : own
        note(share >= hard)
        move(to: max(lowest, old + 0.3 * (seems - old)))
        log.notice("level of the first steps \(old) to \(self.reader ?? old): \(share) at \(level)")
        count(of: item)
        save()
    }
    /// The reader's level, with that of each style beside it and in the curve.
    func move(to reader: Double) {
        saved.levels = (saved.levels ?? [:]).merging(["~reader": min(10, max(lowest, reader))]) { $1 }
        saved.curve = (saved.curve ?? []).filter { $0.day != today() } + [Reached(day: today(), levels: levels, reader: self.reader)]
    }
    var levels: [String: Double] {
        let own = (saved.levels ?? [:]).filter { !$0.key.hasPrefix("~") }
        guard subject == .keys, let reader = saved.levels?["~reader"] else { return own }
        return Dictionary(uniqueKeysWithValues: own.keys.map { ($0, min(10, max(lowest, reader + (saved.levels?["~by:\($0)"] ?? 0)))) })
    }
    /// The level of extracts that are played in another key than written: a skill of its own, which begins at the easiest ones.
    var shiftedLevel: Double { min(saved.levels?["~shifted"] ?? 1, levels.values.max() ?? 10) }
    /// The level of extracts that are read in free tempo, a skill of its own: it begins one above what is read in time.
    var freeLevel: Double { min(10, max(1, saved.levels?["~free"] ?? 1 + (reader ?? 1.7))) }
    func freeLevel(whole: Bool) -> Double { whole ? min(10, max(1, freeLevel + (saved.levels?[Self.freeWhole] ?? 0))) : freeLevel }
    /// Under these names stands how much higher or lower than extracts whole pieces are read, in time and in free tempo.
    private static let whole = "~by:~whole", freeWhole = "~free:whole"
    /// What is their own comes out the more, the more of them were read: half after four, as for a style.
    private func learn(_ name: String, _ seems: Double) {
        let own = saved.levels?[name] ?? 0, count = saved.read?[name] ?? 0
        saved.levels = (saved.levels ?? [:]).merging([name: own + (seems - own) / Double(count + 5)]) { $1 }
        saved.read = (saved.read ?? [:]).merging([name: count + 1]) { $1 }
    }
    /// Exercises that Sight reading made today of what went wrong twice.
    var madeToday: Int { day.tries["~made"] ?? 0 }
    func countMade() {
        var day = day
        day.tries["~made", default: 0] += 1
        saved.day = day
        save()
    }

    /// Counts an extract that was read in free tempo, by how much of it was right; on the average the middle of the band is.
    func played(free id: String, level given: Double, marks: Int, sharps: Int, share: Double, whole: Bool = false) {
        saved.seen.insert(id)
        let level = whole ? given : min(10, max(1, given + (fit?.off(marks, sharps: sharps, id: id) ?? 0))), old = freeLevel(whole: whole), count = saved.read?["~free"] ?? 0
        let seems = atLeast(level + room(share), old, share)
        if isOnlyEasier(level, old, seems) { return save() }
        let base = freeLevel + (seems - old) * (count < 10 ? 0.3 : 0.15)
        saved.levels = (saved.levels ?? [:]).merging(["~free": min(10, max(1, base))]) { $1 }
        saved.read = (saved.read ?? [:]).merging(["~free": count + 1]) { $1 }
        if whole { learn(Self.freeWhole, seems - base) }
        log.notice("level in free tempo \(old) to \(self.freeLevel(whole: whole)): \(share) at \(level)")
        save()
    }

    /// On a keyboard with few keys music comes that is far easier than the reader's level, because only that lies on it: it says no more than "at least so high", as the first steps do.
    private func isOnlyEasier(_ level: Double, _ old: Double, _ seems: Double) -> Bool { !settings.room.isWhole && level < old - 1 && seems <= old }

    /// The book's exercises of this grade are about as hard as the extracts that are read now.
    func isNear(grade: Int) -> Bool {
        reader.map { abs(Self.bookLevels[grade]! - $0) <= 1 } ?? true
    }

    /// What the reader's own results say against the levels of the extracts.
    var fit: Fit? {
        guard settings.fitsLevels, let results = saved.results else { return nil }
        if fitted == nil { fitted = Fit(results, size: Library.difficulties.count) }
        return fitted
    }
    /// The reader's levels by day.
    var curve: [Reached] { saved.curve ?? [] }
    var extractsRead: Int { saved.results?.count ?? 0 }

    /// Counts an extract. How much of it was right tells the reader's level: 20 points less are about one level
    /// more. It is also a step for its key, if it was no easier than the key's grade, or a miss, if it was no harder.
    /// `level`: that of the library; `marks`: its difficulties.
    /// `whole`: a whole piece. All that is hard in it stands in its marks, so it tells nothing of any one of them.
    func played(extract id: String, style: String, level given: Double, marks: Int = 0, _ item: String, share: Double, staves: [Double], alone: Bool, shifted: Bool = false, whole: Bool = false) {
        saved.seen.insert(id)
        if alone { return save() }
        let sharps = Self.key(item)?.key.sharps ?? 0, level = whole ? given : min(10, max(1, given + (fit?.off(marks, sharps: sharps, id: id) ?? 0)))
        if shifted {
            let old = shiftedLevel
            if isOnlyEasier(level, old, level + off(share) / 2) { return save() }
            saved.levels = (saved.levels ?? [:]).merging(["~shifted": min(10, max(1, old + (atLeast(level + off(share) / 2, old, share) - old) * 0.3))]) { $1 }
            log.notice("level in another key \(old) to \(self.shiftedLevel): \(share) at \(level)")
            return save()
        }
        if isPlacing { return placed(item, share, level: level) }
        saved.items[item, default: Item()].hand = weakHand(staves)
        let old = self.level(style, whole: whole), seems = atLeast(level + room(share), old, share), more = seems - level
        if isOnlyEasier(level, old, seems) {
            note(share >= hard)
            log.notice("level \(style, privacy: .public) stays \(old): \(share) at \(level), the easiest that lies on \(self.settings.room.name, privacy: .public)")
            count(of: item)
            return save()
        }
        if !whole { saved.results = ((saved.results ?? []) + [Fit.Result(id: id, marks: marks, sharps: sharps, off: old - given - more)]).suffix(Fit.kept) }
        fitted = nil
        note(share >= hard)
        // The first ones move the reader's level faster. The more of a style were read, the more what is its own counts: half after four.
        let counts = saved.read ?? [:], by = "~by:\(style)", own = saved.levels?[by] ?? 0, base = (reader ?? old) + (seems - old) * (counts["~reader"] ?? 0 < 10 ? 0.3 : 0.15)
        // What lies in its being a whole piece is no mark of its style.
        let wholly = whole ? saved.levels?[Self.whole] ?? 0 : 0
        saved.levels = (saved.levels ?? [:]).merging([by: own + (seems - base - wholly - own) / Double((counts[by] ?? 0) + 5), "~reader": base]) { $1 }
        set(level: self.level(style), of: style)
        saved.read = counts.merging([style: (counts[style] ?? 0) + 1, by: (counts[by] ?? 0) + 1, "~reader": (counts["~reader"] ?? 0) + 1]) { $1 }
        if whole { learn(Self.whole, seems - base - own) }
        move(to: base)
        log.notice("level \(style, privacy: .public) \(old) to \(self.level(style, whole: whole)): \(share) at \(level)")
        let grade = Self.key(item).flatMap { Self.bookLevels[$0.grade] } ?? 1.7
        self.count(of: item)
        if share >= hard ? level >= grade - 0.5 : level <= grade + 0.5 {
            answer(item, right: share >= hard, quick: true, steps: level > grade + 1 ? settings.easySteps : steps(share))
        } else { save() }
    }

    /// Notes or chords a minute at which an exercise of Technique was clean in all keys, "major:run"; of one that was not played yet, somewhat less than those
    /// that were let expect.
    func speed(_ group: String) -> Double { speed(group, by: saved.levels ?? [:]) }
    /// The check-up said it of these groups, which were not played since.
    func placed(without clean: [String: Int]) -> [String: Double] { (saved.levels ?? [:]).filter { clean[$0.key] == nil } }
    func speed(_ group: String, by levels: [String: Double]) -> Double {
        // How fast the fingers run says little about leaps that have to be read, and the other way round.
        func isLeap(_ group: String) -> Bool { Drill(group)?.form == .reach }
        let own = settings.technique, near = levels.filter { isLeap($0.key) == isLeap(group) }, isFar = near.isEmpty && !levels.isEmpty
        // Chords go as other chords do, and only without any as all else does.
        let family = Drill(group)?.family, same = near.filter { Drill($0.key)?.family == family }
        let others = (isFar ? levels : same.isEmpty ? near : same).map { $1 / Self.ease($0) }.sorted()
        let speed = levels[group] ?? Self.ease(group) * (others.isEmpty ? Double(own.first) : (isFar ? 0.5 : 0.9) * others[others.count / 2])
        return min(Double(max(own.first, own.most)), max(slowest(group), speed))
    }

    /// Notes a minute below which the app does not go by itself: of the pattern as it is played when it is slow.
    func slowest(_ group: String) -> Double { settings.technique.slowest > Climb.slowest ? Double(settings.technique.slowest * Drill(group, speed: 0, hand: nil, variation: nil).figure) : 20 }

    /// The check-up, or an exercise, told how fast it goes.
    var knowsSpeed: Bool { saved.levels?.isEmpty == false }

    /// The speed of a pattern, or the share of the piece's tempo of a passage, at which all keys are clean.
    func reach(_ group: String, _ speed: Double) {
        saved.levels = (saved.levels ?? [:]).merging([group: speed]) { $1 }
        save()
    }

    // MARK: Leaving notes out

    /// The level that is read now, on average over the styles.
    var ownLevel: Double? { levels.isEmpty ? nil : levels.values.reduce(0, +) / Double(levels.count) }

    /// How hard the pages of a step are: as far above what goes in Sight reading as the step says, more after good pages, less after a stop. A check-up asks each step where it begins.
    func pageLevel(_ step: SpareStep) -> Double {
        let own = max(1, reading?.ownLevel ?? 2), more = isPlacing ? 0 : saved.levels?["~more"] ?? 0
        return max(1, min(SpareStep.hardest(for: own), own + step.above(self[step.rawValue].steps) + more))
    }

    /// A page is good, by what is set.
    func isGood(_ result: Spare.Result) -> Bool { result.isGood(settings.spare, least: hard) }

    /// The last page came to a stop: that is asked once.
    func takeStop() -> Bool {
        defer { hasStopped = false }
        return hasStopped
    }

    /// Every page is a new one, in Sight reading too.
    func see(pages ids: [String]) {
        saved.seen.formUnion(ids)
        reading?.see(ids)
        save()
    }

    /// Counts a page. Three good ones in a row, or as many as are set, are firm: then comes the next step, with less help, and the pages get harder. After a stop come the
    /// strong beats alone, on an easier page, if that is set; `isLow`: this was such a one, and says nothing about its step.
    func played(spare item: String, ids: [String], _ result: Spare.Result, isLow: Bool) {
        // One that is judged once more counts anew.
        if let before = judged, before.ids == ids { (saved, hasStopped) = (before.saved, false) }
        judged = (ids, saved)
        see(pages: ids)
        let isGood = isGood(result)
        if isPlacing { return placed(item, isGood ? 1 : min(0.6, result.share)) }
        note(isGood)
        let isEased = result.isStopped && settings.spare.easier
        if isEased { hasStopped = true }
        count(of: item, isClean: isGood)
        let old = saved.levels?["~more"] ?? 0, step = isEased ? -1 : !isGood ? -0.25 : isLow ? 0 : result.share > easy ? 0.25 : 0.1
        saved.levels = (saved.levels ?? [:]).merging(["~more": max(-2, min(1, old + step))]) { $1 }
        log.notice("page of \(item, privacy: .public)\(isLow ? ", strong beats alone" : "", privacy: .public) \(isGood ? "good" : result.isStopped ? "stopped" : "not good", privacy: .public): \(result.words, privacy: .public); level \(old) to \(max(-2, min(1, old + step)))")
        if isLow { save() } else { answer(item, right: isGood, quick: true) }
    }

    // MARK: Playing with others

    /// How hard the music with a partner is: at the beginning a level easier than what is read at sight, since the ears have to be with the other one.
    func duetLevel(_ step: OthersStep) -> Double {
        let own = saved.levels?["~others"] ?? min(6, max(1.5, (reading?.ownLevel ?? 2.5) - 1))
        // A whole song in one try is easier music, and so is what the user has to lead.
        return max(1, own - (step == .trouble ? 0.5 : 0))
    }

    /// Counts what was played with a partner. `isGood`: near enough together, with enough of the notes, and back after each slip. Two good ones in a row, or as
    /// many as are set, are firm. `notes`: how much of the user's part came in time, by which the music gets harder or easier. `isSlow`: at a tempo that the user
    /// set and that is slower than the one that the step has by itself, which the last step to being known needs. `isInstead`: the tune, on keys on which the piano part
    /// does not lie: it says nothing about how hard that part may be.
    func played(others item: String, mark: String, level given: Double, isGood: Bool, notes: Double, together: Double, isSlow: Bool = false, isInstead: Bool = false) {
        see(pages: [mark])
        if isPlacing { return placed(item, isGood ? 1 : min(0.6, notes * together)) }
        note(isGood)
        count(of: item, isClean: isGood)
        if isInstead { return answer(item, right: isGood, quick: !isSlow || self[item].steps + 1 < needed - 1) }
        // Music that is easier or harder than the level asked for says less about it.
        let own = saved.levels?["~others"] ?? duetLevel(.strict), step = notes < 0.6 ? -0.4 : notes < 0.75 ? -0.15 : isGood ? 0.2 : notes > 0.9 ? 0.05 : 0
        let new = min(10, max(1, own + (step > 0 && given < own - 1 || step < 0 && given > own + 1 ? step / 2 : step)))
        saved.levels = (saved.levels ?? [:]).merging(["~others": new]) { $1 }
        log.notice("with others \(item, privacy: .public) \(isGood ? "good" : "not good", privacy: .public) at level \(given); level \(own) to \(new)")
        answer(item, right: isGood, quick: !isSlow || self[item].steps + 1 < needed - 1)
    }

    // MARK: The first time

    /// What is new by itself: a rhythm, a progression with a way to play it, a pattern of Technique, a passage in one hand or in both.
    private func unit(_ item: String) -> String {
        switch subject { case .harmony: Harmony.group(item); case .technique: Drill.split(item)?.group ?? item; case .passages: item.split(separator: ":").dropLast().joined(separator: ":"); default: item }
    }

    /// It was never played but in a check-up. What one took as learned without asking for it was not played either.
    func isUnplayed(_ id: String) -> Bool {
        let whole = String(id.prefix { $0 != "~" })
        return !Speeds.shared.knows(pushed(id) ?? id) && !saved.items.contains { isMet($0.value) && unit($0.key) == whole }
    }

    /// Where an item stands whose speed is pushed.
    func keep(_ item: String, isKnown: Bool, isClean: Bool = true, steps: Int, due: Int) {
        guard place[item] != nil else { return }
        var state = self[item]
        if state.isTaken == true {
            state.isTaken = nil
            doubt(item, isClean)
        }
        (state.stage, state.shown, state.due) = (isKnown ? .known : .learning, true, due)
        state.steps = isKnown ? needed : min(needed - 1, steps)
        saved.items[item] = state
        ownKnown = nil
    }

    /// The tempo at the very start and at the most, per cent by which it changes, and how much slower a harder one begins.
    private var beat: (first: Int, most: Int, step: Int, pace: (String) -> Double) {
        switch subject {
        case .solo: (settings.solo.first, settings.solo.most, settings.solo.step, Solo.pace)
        case .leads: (settings.leads.first, settings.leads.most, settings.leads.step, Leads.pace)
        case .transposing: (settings.transposing.first, settings.transposing.most, settings.transposing.step, { _ in 1 })
        default: (settings.push.firstTempo, settings.harmony.most, settings.harmony.step, Harmony.pace)
        }
    }

    /// Of Lead sheets and Transposition: how hard the music is, 1 to 10. It goes up and down with what is right, as the tempo does.
    var tuneLevel: Double { saved.levels?["~tune"] ?? 1 }
    var hasTuneLevel: Bool { saved.levels?["~tune"] != nil }
    /// Where the left hand is free it begins anew with the easiest tunes, and a whole tune in a new key is easier than its parts would be.
    func tuneLevel(for item: String) -> Double {
        guard let way = Leads.split(item)?.way, way.group == .yours else { return tuneLevel }
        return max(1, (saved.levels?["~yours"] ?? 1) - (!way.isWhole || isPlacing || self[item].stage == .known ? 0 : max(0, 1.5 - 0.5 * Double(self[item].steps))))
    }

    /// The share of a tune that is hidden the next time that it comes from memory: a step more after each time that went well, until it is all of it.
    /// `ahead`: so many times stand on the page already.
    func hidden(tune: String, _ sharps: Int, ahead: Int = 0) -> Double {
        min(1, Double((saved.learnt?["\(tune):\(sharps)"]?.turns ?? 0) + ahead + 1) / Double(max(1, needed)))
    }

    /// The tune that comes next from memory in a key: the one that is furthest, or was played as a whole; and when the key comes back after days, one that
    /// is known by heart, that which rested longest. None where a new one has its turn.
    func tuneByHeart(_ sharps: Int, among all: Set<String>) -> String? {
        let own = (saved.learnt ?? [:]).compactMap { name, state in name.hasSuffix(":\(sharps)") && all.contains(String(name.dropLast("\(sharps)".count + 1))) ? (id: String(name.dropLast("\(sharps)".count + 1)), state: state) : nil }
        let state = self["\(LeadWay.heart.rawValue):\(sharps)"], isBack = state.stage == .known && state.due <= today()
        let known = own.filter { $0.state.turns >= needed }.min { ($0.state.day, $0.id) < ($1.state.day, $1.id) }
        return (isBack ? known : nil)?.id ?? own.filter { $0.state.turns < needed }.max { ($0.state.turns, $0.state.day, $0.id) < ($1.state.turns, $1.state.day, $1.id) }?.id
    }

    /// The key of the next number chart: the first one until a chart went well, then for each another one, the most frequent first, of those in which the chords of a song are known.
    func chartKey(_ fits: (Int) -> Bool) -> Int {
        let own = settings.leads, all = (own.chosen && !own.keys.isEmpty ? Array(own.keys) : Array(-7...7)).sorted { MusicKey.place(signs: $0) < MusicKey.place(signs: $1) }, open = all.filter(fits)
        return open.isEmpty ? all[0] : open[(saved.read?[LeadWay.chart.rawValue] ?? 0) % open.count]
    }

    /// Counts a whole tune that was played: from the page it is one to learn by heart when it went well, from memory a step further.
    func learn(_ tune: String, _ item: String, share: Double) {
        guard let (way, sharps) = Leads.split(item), way.isWhole, way.group == .yours else { return }
        let name = "\(tune):\(sharps)", old = saved.learnt?[name]
        guard old != nil || way == .heart || share >= hard else { return }
        saved.learnt = (saved.learnt ?? [:]).merging([name: Learnt(turns: (old?.turns ?? 0) + (way == .heart && share >= hard ? 1 : 0), day: today())]) { $1 }
        save()
    }

    func sung(_ sequence: String) -> Sung? { saved.sung?[sequence] }

    /// Counts a tune that was played for a firm progression; what else stands in it has had its tune then, too.
    func sing(_ turn: Together.Turn, share: Double) {
        let name = LeadBook.shared.id(turn.place), new = Sung(place: name, sharps: turn.sharps, shift: turn.shift)
        var all = saved.sung ?? [:]
        if !turn.goesOn || all[turn.id] == nil, all[turn.id]?.place != name { all[turn.id] = new }
        if share >= hard {
            all[turn.id]!.turns = max(all[turn.id]!.turns, turn.isLast ? 2 : 1)
            for other in turn.others where all[other] == nil { all[other] = Sung(place: name, sharps: turn.sharps, shift: turn.shift, turns: 2) }
        }
        saved.sung = all
        save()
    }

    /// A rhythm has a tempo of its own once it was played.
    func wasPlayed(rhythm item: String) -> Bool { saved.levels?[item] != nil }

    /// Quarter notes a minute at which a progression comes, "I-V-vi-IV:close", or a way of playing a lead sheet, in all keys the same, or a step of Transposition: at first
    /// somewhat slower than those played before. A progression at the first tempo that is set, whatever a check-up found, or below what was clean in others where that was slower.
    func tempo(harmony group: String) -> Double {
        let own = beat, others = (saved.levels ?? [:]).filter { !$0.key.hasPrefix("~") }.map { $1 / own.pace($0) }.sorted()
        // A style gets no faster than its songs are.
        let style = subject == .harmony ? Harmony.style(group) : subject == .leads ? Style.named[group] : nil, most = max(least, min(max(own.first, own.most), style?.tempo.upperBound ?? .max))
        if subject == .harmony, !isPlacing, isUnplayed(group), saved.byHand?[group] == nil {
            let clean = (saved.levels ?? [:]).filter { !$0.key.hasPrefix("~") && !isUnplayed($0.key) }.map { $1 / own.pace($0) }.sorted(), first = Double(min(own.first, own.most, most))
            return clean.isEmpty ? first : min(first, max(Double(least), Double(settings.push.known) / 100 * own.pace(group) * clean[clean.count / 2]))
        }
        let tempo = saved.levels?[group] ?? own.pace(group) * (others.isEmpty ? Double(own.first) : 0.9 * others[others.count / 2])
        return within(Double(least), Double(most), tempo, group)
    }

    /// Counts a progression, whose tempo changes as the speed in Technique does. The last steps to being known need the tempo of the very start.
    /// In Automatic practice a progression with the metronome is worked on the ladder (Climbing.swift), `climb`: how far that is. In free tempo it has none, and only the chords count.
    /// `at`: the tempo at which it was played, where that was not the one from here, which stays then.
    func played(harmony item: String, _ variation: String? = nil, share: Double, at own: Double? = nil, climb: Climb? = nil) {
        guard place[item] != nil else {
            log.notice("not counted: \(item, privacy: .public) is not in what \(self.subject.rawValue, privacy: .public) trains now")
            return
        }
        if let climb {
            count(of: item, isClean: climb.isOver ? true : nil)
            if climb.isOver { climbed(harmony: Harmony.group(item) + (variation.map { "~" + $0 } ?? ""), climb) }
            fill()
            return save()
        }
        let group = group(item), isFree = subject == .harmony && settings.harmony.isFree(item), old = tempo(harmony: group)
        // What had a tempo before this was counted is not tried for the first time.
        let fails = fails(group), steps = settings.push.steps, most = Double(fails == 0 ? steps.first : fails == 1 ? steps.second : steps.third) * beat.pace(group)
        let gradual = old * pow(1 + Double(beat.step) / 100, (isPlacing ? 2 : 1) * off(share))
        // Up in the steps of a climb, in the small ones by how much of it was right; down by that alone.
        let new = isPlacing || share <= middle ? gradual : fell(group) ? old : fails < 2 ? old + most : min(old + most, gradual)
        if !isFree, own == nil {
            saved.levels = (saved.levels ?? [:]).merging([group: new]) { $1 }
            if !isPlacing { saved.fails = (saved.fails ?? [:]).merging([group: fails + (share < hard ? 1 : 0)]) { $1 } }
            if !isPlacing, share < hard { fall(group) }
        }
        if subject == .leads {
            let charts = LeadWay.chart.rawValue
            if group == charts, share >= hard || saved.read?[charts] != nil { saved.read = (saved.read ?? [:]).merging([charts: 1], uniquingKeysWith: +) }
            let own = LeadWay(rawValue: group)?.group == .yours ? "~yours" : "~tune"
            set(level: min(10, max(1, (saved.levels?[own] ?? 1) + (isPlacing ? 0.6 : 0.2) * off(share))), of: own)
        } else if subject == .transposing { set(level: min(10, max(1, tuneLevel + (isPlacing ? 0.6 : 0.2) * off(share))), of: "~tune") }
        log.notice("tempo of \(item, privacy: .public) \(old) to \(self.tempo(harmony: group)): \(share)")
        if isPlacing {
            placed(item, share)
            return
        }
        note(share >= hard)
        count(of: item, isClean: share >= hard)
        // An idea is copied and changed before one like it is played: none of these is left out.
        let gained = subject == .solo && self[item].steps < 2 && Songs.split(item) == nil ? 1 : self.steps(share)
        answer(item, right: share >= hard, quick: isFree || own ?? old >= 0.95 * beat.pace(group) * Double(beat.first) || self[item].steps + gained < needed - 1, steps: gained)
    }

    /// How often this tempo was too fast.
    private func fails(_ group: String) -> Int { saved.fails?[group] ?? (saved.levels?[group] == nil ? 0 : 2) }
    /// It went wrong: today it gets no faster any more.
    private func fall(_ group: String) { saved.fellOn = (saved.fellOn ?? [:]).filter { $0.value == today() }.merging([group: today()]) { $1 } }
    private func fell(_ group: String) -> Bool { saved.fellOn?[group] == today() }

    /// How far a share is off the middle of the band: 1 at its ends, 3 at the most.
    func off(_ share: Double) -> Double {
        max(-3, min(3, (share - middle) / max(0.01, (aim.upperBound - aim.lowerBound) / 2)))
    }

    /// How fast a rhythm goes beside quarter notes, by the beats over which it is written.
    private func pace(rhythm item: String) -> Double { min(1, Double(beats(rhythm: item)) * Rhythm.pace(item)) }

    /// Beats a minute at which a rhythm comes: at first somewhat slower than those played before.
    func tempo(rhythm item: String) -> Double {
        let first = settings.push.firstTempo, others = (saved.levels ?? [:]).filter { !$0.key.hasPrefix("~") }.map { $1 / pace(rhythm: $0) }.sorted()
        let tempo = saved.levels?[item] ?? pace(rhythm: item) * (others.isEmpty ? Double(first) : 0.9 * others[others.count / 2])
        return within(Double(least), max(Double(first), most(rhythm: item), Double(least)), tempo, item)
    }

    /// Of Scales and exercises: how hard the extracts with a pattern are, 1 to 10. The first ones find the level in large steps.
    func pieceLevel(figure: String) -> Double { saved.pieces?[figure] ?? 1 }
    /// The exercises after which a real piece is still to come.
    var owed: [String] { saved.owed ?? [] }

    /// An extract with the pattern of a group was played. `item`: in the automatic mode, what it counts for; how fast the exercise could be it does not say.
    func played(piece group: String, _ item: String? = nil, share: Double) {
        if let item {
            Returning.shared.count(isBack: false)
            count(of: item)
        }
        guard let figure = Figures.name(group) else { return }
        let old = pieceLevel(figure: figure), count = saved.piecesPlayed?[figure] ?? 0
        saved.pieces = (saved.pieces ?? [:]).merging([figure: min(10, max(1, old + (count < 4 ? 0.6 : 0.25) * off(share)))]) { $1 }
        saved.piecesPlayed = (saved.piecesPlayed ?? [:]).merging([figure: 1], uniquingKeysWith: +)
        log.notice("pieces with \(figure, privacy: .public): \(share) at level \(old), now \(self.pieceLevel(figure: figure))")
        save()
    }

    /// The keys in which an exercise goes well enough for a real piece with its pattern: one is enough, and the piece stands in one of them where there is such a piece.
    /// What rests at 120 in quarter notes, before that share of its goal, has them from there on.
    func fast(_ group: String) -> Set<MusicKey> {
        if Syllabus.lines[group] != nil { return reached(inKeys: group).keys }
        let share = settings.technique.piecesFrom * goal(group), ends = peer(group).map { 100 * end($0, $0.values[0]) } ?? share
        return Set((keysOf[group] ?? []).filter { 100 * (Speeds.shared.last["\(group):\($0)"]?.tempo ?? 0) >= min(share, ends) }.map { MusicKey(rawValue: $0) })
    }
    /// After an exercise that goes well enough one real piece with its pattern comes.
    func owe(_ exercise: Exercise) {
        guard subject == .technique, settings.technique.pieces, !owed.contains(exercise.group), let figure = Figures.name(exercise.group), !fast(exercise.group).isEmpty else { return }
        // Several exercises of a key have the same pattern: one piece a day is enough for it.
        if Syllabus.lines[exercise.group] != nil {
            guard saved.owedOn?[figure] != today() else { return }
            saved.owedOn = (saved.owedOn ?? [:]).filter { $0.value == today() }.merging([figure: today()]) { $1 }
        }
        saved.owed = owed + [exercise.group]
        save()
    }
    /// The next one of an area, or of all. One whose pieces all need more keys than there are waits for a keyboard that has them.
    func owedPiece(in part: String?) -> String? {
        guard settings.technique.pieces else { return nil }
        // One that was begun today goes on until it is put away.
        let open = Speeds.shared.climbs.filter { $0.key.hasPrefix("extract/") && $0.value.day == today() && !$0.value.isOver }.keys.sorted().compactMap { Figures.extract(Speeds.name($0))?.group }
        return (open + owed).first { group in (part == nil || patterns[part!]?.contains(group) == true || part == Area.keys && Syllabus.lines[group] != nil) && Figures.isThere(group, on: settings.room) }
    }
    /// The extract with the pattern of a group that is at work: it has its turn whenever one with this pattern comes, as an exercise has, until it is done, or got no faster for so many turns. Else another one, about as hard as what
    /// went well. None of them twice on a day.
    func extract(_ group: String, not last: String?) -> String? {
        guard let figure = Figures.name(group) else { return nil }
        let speeds = Speeds.shared, room = settings.room
        func isOpen(_ id: String, _ row: RhythmBook.Row) -> Bool { speeds.records[id].map { !$0.isDone && $0.gap == 0 } != false && !speeds.rests(id, row.key.rawValue) }
        let begun = Set((Array(speeds.last.keys) + speeds.climbs.keys).filter { $0.hasPrefix("extract/") }.map(Speeds.name)).sorted().filter { id in
            Figures.extract(id).map { Figures.name($0.group) == figure && isOpen(id, $0.row) && (room.isWhole || Library.shared.reach($0.row.extract).fits(room, sharps: $0.row.key.sharps)) } == true
        }
        func order(_ id: String) -> (Int, Int) { (speeds.climbs(today: id).isEmpty ? 0 : 1, speeds.days[id] ?? 0) }
        return begun.max { order($0) < order($1) }
            ?? Figures.row(group, pieceLevel(figure: figure), in: fast(group), not: last, on: room) { isOpen(Figures.id($0, group), $0) }.map { Figures.id($0, group) }
    }
    /// It is worked as an exercise is, by itself and chosen by hand: from the tempo of the piece on faster while it is clean, up to a fifth more. Nothing if it had its turn today.
    func climb(extract id: String, _ push: Push) -> Climb? {
        guard let (group, row) = Figures.extract(id) else { return nil }
        let tempo = Figures.own(row) ?? Figures.tempo(Syllabus.lines[group] == nil ? speed(group) : Double(reached(inKeys: group).speed), row)
        return Speeds.shared.climb(id, [row.key.rawValue], start: tempo, most: Figures.goal(tempo), limit: Climb.unlimited, least: least, reads: settings[practice: subject] != .off, from: tempo, push)
    }
    /// It was put away for today.
    func climbed(extract id: String, _ climb: Climb) {
        let rule = rule
        Speeds.shared.settle(id, [climb.key], goal: Int((0.99 * Double(climb.end)).rounded(.down)), days: settings.goalDays, gaps: (rule.days, rule.gap), stuck: (settings.stuckTurns, settings.stuckDays))
        log.notice("put away \(id, privacy: .public): \(Speeds.shared.records[id]!.account(self.today()), privacy: .public)")
    }

    /// Takes the next one, of the area that is trained.
    func takePiece() -> String? {
        guard let next = owedPiece(in: focus) else { return nil }
        saved.owed = owed.filter { $0 != next }
        save()
        return Figures.name(next) == nil ? nil : next
    }

    /// Of Rhythm: how hard the extracts of real pieces are, 1 to 10. It goes up and down with what is right, as in Lead sheets; a rhythm begins in easier ones.
    var pieceLevel: Double { saved.levels?["~piece"] ?? 1 }
    func pieceLevel(for item: String) -> Double { max(1, pieceLevel - (isPlacing || self[item].stage == .known ? 0 : max(0, 1.5 - 0.5 * Double(self[item].steps)))) }

    /// Counts an exercise of Rhythm; with one hand `alone` only the step for one hand and real pieces. In the check-up its tempo follows the result; else it is pushed (Climbing.swift),
    /// `climb`: how far that is, and `variation` the form in which it came.
    func played(rhythm item: String, _ variation: String? = nil, share: Double, staves: [Double], alone: Bool, climb: Climb? = nil) {
        guard let (_, _, way) = Rhythm.split(item), place[item] != nil, way == 1 || way == Rhythm.piece || !alone else { return log.notice("not counted: \(item, privacy: .public)\(alone ? " with one hand" : " is not in what is trained now", privacy: .public)") }
        if let climb {
            count(of: item, isClean: climb.isOver ? true : nil)
            if climb.isOver { climbed(rhythm: item + (variation.map { "~" + $0 } ?? ""), climb) }
            fill()
            return save()
        }
        let old = tempo(rhythm: item), new = !isPlacing && fell(item) && share > middle ? old : old * pow(1 + Double(settings.rhythm.step) / 100, (isPlacing ? 2 : 1) * off(share))
        if !isPlacing, share < hard { fall(item) }
        saved.levels = (saved.levels ?? [:]).merging([item: new]) { $1 }
        if way == Rhythm.piece, !alone { set(level: min(10, max(1, pieceLevel + (isPlacing ? 0.6 : 0.2) * off(share))), of: "~piece") }
        log.notice("tempo of \(item, privacy: .public) \(old) to \(self.tempo(rhythm: item)): \(share)")
        let steps = steps(share)
        if isPlacing { return placed(item, share) }
        note(share >= hard)
        count(of: item, isClean: share >= easy)
        answer(item, right: share >= hard, quick: old >= 0.95 * pace(rhythm: item) * Double(settings.push.firstTempo) || self[item].steps + steps < needed - 1, steps: steps)
    }

    /// The fingers of a passage were found, and were clean at this tempo.
    func found(_ item: String, tempo: Int, goal: Int) {
        count(of: item, isClean: true)
        keep(item, isKnown: false, steps: max(1, Int(Double(tempo) / Double(goal) * Double(needed))), due: today() + 1)
        fill()
        save()
    }

    /// One whose fingers were found before was played at speed.
    func played(fingers item: String, climb: Climb, goal: Int) {
        count(of: item, isClean: climb.isOver ? true : nil)
        if climb.isOver { climbed(fingers: item, goal: goal) }
        fill()
        save()
    }
    /// The player left out its beat: nothing of it counts, and tomorrow it comes as it would have today.
    func left(fingers item: String) {
        rest(item, until: today() + 1)
        fill()
        save()
    }

    /// The share of the piece's tempo at which a passage was clean in all keys.
    func pace(of excerpt: String) -> Double {
        min(1, saved.levels?[excerpt] ?? 0)
    }

    /// The passages with these beginnings of their names are deleted: a new one of the same name begins from the start.
    func forget(passages: [String]) {
        func stays(_ name: String) -> Bool { !passages.contains { name.hasPrefix($0) } }
        saved.items = saved.items.filter { stays($0.key) }
        // The tempo and the times played are kept by the passage, without a key.
        saved.levels = saved.levels?.filter { stays($0.key + ":") }
        saved.read = saved.read?.filter { stays($0.key + ":") }
        for part in Set((saved.trained ?? [:]).keys).union((saved.began ?? [:]).keys).union((saved.broken ?? [:]).keys) where !stays(part + ":") {
            saved.trained?[part] = nil
            saved.broken?[part] = nil
            saved.began?[part] = nil
        }
        Speeds.shared.forget { !stays($0 + ":") }
        save()
    }

    /// All of a grade were played: they may come again.
    func forget(grade: Int) { saved.seen = saved.seen.filter { !$0.hasPrefix("\(grade)-") } }

    /// Counts an exercise by the share that was right, of all and of each staff. Too hard: the next one is slower, or for the
    /// weak hand alone. Too easy: faster, up to the tempo that is set; at that tempo it is worth more steps (`easySteps`).
    /// In between it stays, and is one step. One staff alone is practice: it counts neither way.
    func played(_ item: String, _ exercise: String, share: Double, staves: [Double], alone: Bool, tempo: Int, goal: Int, automatic: Bool) {
        saved.seen.insert(exercise)
        if alone {
            log.notice("not counted: \(item, privacy: .public) with one hand")
            return save()
        }
        if automatic {
            saved.items[item, default: Item()].hand = weakHand(staves)
            let far = band == nil ? 1 : max(1, abs(off(share))), step = max(1, Int((far * Double(settings.tempoStep)).rounded()))
            saved.tempo = share < hard ? max(min(least, goal), tempo - step) : share > easy ? min(goal, tempo + step) : tempo
            log.notice("tempo of reading \(tempo) to \(self.saved.tempo ?? goal): \(share), slower below \(self.hard), faster above \(self.easy); next \(self.saved.items[item]?.hand.map { $0 == 0 ? "the right hand alone" : "the left hand alone" } ?? "both hands", privacy: .public)")
        }
        if isPlacing { return placed(item, share, level: Self.key(item).flatMap { Self.bookLevels[$0.grade] }) }
        note(share >= hard)
        count(of: item)
        answer(item, right: share >= hard, quick: tempo >= goal, steps: steps(share))
    }
}

extension Quiz {
    /// The first note is shown. At the very beginning: until the first answer of this kind was right, since the note after it is then found by the same ear; in a check-up never.
    @MainActor func gives(_ item: String, _ course: Course, isCheckUp: Bool) -> Bool { first == .always || first == .start && !isCheckUp && course.isBeginning(item) }
}
