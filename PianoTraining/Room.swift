import Foundation
import os

/// The keys that the keyboard in use has. A small one has buttons that move them by octaves: whether something lies on it is asked of the tones from which to which it goes, in whichever octave.
struct Room: Equatable, Hashable {
    let keys: Int
    /// The lowest key of a part of them that is set by hand, which no button moves, and how many the keyboard itself has.
    private let own: Int?, built: Int

    /// No fewer than the smallest keyboard has.
    init(keys: Int) { (self.keys, own, built) = (max(Paired.sizes[0], keys), nil, max(Paired.sizes[0], keys)) }
    /// `only`: nothing beyond these keys either.
    init(keys: Int, only: ClosedRange<Int>?) {
        let all = Room(keys: keys)
        guard let only, only.lowerBound > all.range.lowerBound || only.upperBound < all.range.upperBound else { self = all; return }
        (self.keys, own, built) = (min(only.count, keys), only.lowerBound, keys)
    }

    /// All 88: nothing is left out, and each octave counts as it is written.
    static let whole = Room(keys: 88)
    var isWhole: Bool { own == nil && keys >= 88 }
    var isPart: Bool { own != nil }
    /// "25 keys", "the keys from C3 to C5".
    var name: String { isPart ? "the keys from \(Self.name(range.lowerBound)) to \(Self.name(range.upperBound))" : "\(keys) keys" }
    private static func name(_ key: Int) -> String { "\(keyNames[key % 12])\(key / 12 - 1)" }
    /// Four octaves have a place for a line and for another hand below it.
    var holdsBoth: Bool { keys >= 49 }

    /// The lowest key as such keyboards are built, before a button moves them: C3 up to 37 keys.
    private static let lows = [(25, 48), (44, 41), (49, 36), (64, 33), (73, 28), (85, 21)]
    var low: Int { own ?? Self.lows.last { $0.0 <= keys }?.1 ?? 48 }
    /// The keys, as they lie without the buttons.
    var range: ClosedRange<Int> { low...min(108, low + keys - 1) }

    /// All keys from the lowest to the highest one are there, in one of the octaves.
    func fits(_ lowest: Int, _ highest: Int) -> Bool { isWhole || ((lowest - low) % 12 + 12) % 12 + highest - lowest < keys }
    func fits(_ all: some Sequence<Int>) -> Bool { isWhole || Self.ends(all).map { fits($0.low, $0.high) } ?? true }
    static func ends(_ all: some Sequence<Int>) -> (low: Int, high: Int)? {
        var ends: (low: Int, high: Int)?
        for key in all { ends = (min(key, ends?.low ?? key), max(key, ends?.high ?? key)) }
        return ends
    }
    /// So many keys a keyboard that begins with the same note would have to have for these, where this one has too few.
    func lacks(_ all: some Sequence<Int>) -> Int? { fits(all) ? nil : Self.ends(all).map { (($0.low - low) % 12 + 12) % 12 + $0.high - $0.low + 1 } }

    /// The places that its keys can have, the usual one first.
    var places: [ClosedRange<Int>] { isPart ? [range] : [0, 1, -1, 2, -2, 3].map { low + 12 * $0 }.filter { $0 >= 21 && $0 + keys <= 109 }.map { $0...$0 + keys - 1 } }

    /// Whether each note keeps its own octave: not on so few keys that the buttons are a part of playing.
    func hasOctaves(_ all: some Sequence<Int>) -> Bool { isWhole || built >= 49 && all.allSatisfy(range.contains) }
    /// The note itself, or in the nearest octave in which its key is there.
    func near(_ key: Int) -> Int {
        if isWhole || range.contains(key) { return key }
        return key < range.lowerBound ? key + 12 * ((range.lowerBound - key + 11) / 12) : key - 12 * ((key - range.upperBound + 11) / 12)
    }

    /// So many half steps the buttons have moved the keys of the keyboard in use, as far as its keys have told.
    @MainActor static var moved = 0
    /// A key was struck that would not be there: a button has moved them.
    @MainActor func hear(_ key: Int) {
        guard !isWhole, !isPart else { return Self.moved = 0 }
        while key < range.lowerBound + Self.moved { Self.moved -= 12 }
        while key > range.upperBound + Self.moved { Self.moved += 12 }
    }
    /// So far, in octaves, something has to be moved to lie on the keys as they are now; none where it does not fit at all.
    @MainActor func lift(_ lowest: Int, _ highest: Int) -> Int {
        let (low, high) = (range.lowerBound + Self.moved, range.upperBound + Self.moved)
        return isWhole ? 0 : [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5].map { 12 * $0 }.first { lowest + $0 >= low && highest + $0 <= high } ?? 0
    }
    /// Where each of these lies on the keys as they are now: all so many octaves away, or where together they go farther than the keys, each in the nearest octave that has its key.
    @MainActor func lying(_ all: some Sequence<Int>) -> (Int) -> Int {
        guard !isWhole, let ends = Self.ends(all) else { return { $0 } }
        let (by, moved) = (lift(ends.low, ends.high), Self.moved)
        return fits(ends.low, ends.high) ? { $0 + by } : { near($0 - moved) + moved }
    }
    @MainActor func lying(_ all: [Written]) -> [Written] {
        guard !isWhole, let low = all.map(\.key).min() else { return all }
        // A wide chord comes together above its lowest note, which stays the lowest.
        let near = fits(all.map(\.key)) ? all : all.map { $0.up(-(($0.key - low) / 12)) }.sorted { $0.key < $1.key }, place = lying(near.map(\.key))
        return near.map { $0.up((place($0.key) - $0.key) / 12) }
    }
    /// So many keys in a row for a line, as near to where it usually lies as a part of the keys that is set by hand lets it be. `under`, `over`: how far it may go beyond.
    func window(_ usual: ClosedRange<Int>, under: Int = 0, over: Int = 0) -> ClosedRange<Int> {
        guard isPart else { return usual }
        let isWide = keys >= 12 + under + over, (low, high) = isWide ? (range.lowerBound + under, range.upperBound - over) : (range.lowerBound, range.upperBound)
        let first = max(low, min(usual.lowerBound, high - usual.count + 1))
        return first...min(high, first + usual.count - 1)
    }
    /// What the player is told where something lies so many half steps above the page, or below it.
    static func octaves(_ lift: Int) -> String? {
        let own = lift / 12, far = abs(own)
        return own == 0 ? nil : "Play it \(far == 1 ? "one octave" : "\(["two", "three", "four", "five"][min(far, 5) - 2]) octaves") \(own > 0 ? "higher" : "lower") than written"
    }
    /// And where bars need so many keys.
    func needs(_ needed: Int) -> String { "These bars need \(needed) keys, and \(isPart ? "\(keys) are set for the keyboard in use" : "the keyboard in use has \(keys)")." }
    /// The keys that there are.
    var there: String { isPart ? "\(name), which are set for the keyboard in use" : "the \(keys) keys of the keyboard in use" }
    /// Nothing is there for what is chosen.
    var nothing: String { "Nothing of this lies on \(there)" }
    var none: String { "None of your pieces lies on \(there)." }
    /// Where any key counts, and the right hand's keys begin at this one: with a place for both hands on the keys as they are now.
    @MainActor func split(_ key: Int) -> Int {
        let edge = min(5, (keys - 1) / 2), own = (range.lowerBound + edge...range.upperBound - edge).contains(key) ? key : range.lowerBound + keys / 2
        return own + Self.moved
    }
}

extension SoloExercise {
    /// Every note of a chord is there once.
    static func lies(on room: Room) -> Bool { room.keys >= 12 }
}

extension Chord {
    /// Its lowest note, and the others as near above it as they can be.
    static func lies(_ item: String, on room: Room) -> Bool { room.keys >= 24 || Chord(id: item).map { $0.lies(on: room) } ?? true }
    func lies(on room: Room) -> Bool {
        let keys = notes.map(\.key), low = keys.min() ?? 0
        return room.keys >= 24 || room.fits(keys.map { low + ($0 - low) % 12 })
    }
}

extension Piece {
    /// What the player has to strike of it lies on these keys, moved as it is set: by chance, where it does by one of the distances.
    func lies(on room: Room, _ options: Options) -> Bool {
        // In the rhythm alone any key counts.
        if options.rhythmOnly { return true }
        let own = notes.filter { $0.key > 0 && (options.hands > 1 || $0.staff == options.hands) }.map(\.key)
        return (!options.transposes ? [0] : options.shift != 0 ? [options.shift] : Options.drawn).contains { by in room.fits(own.map { $0 + by }) }
    }
}

extension Question {
    @MainActor private static var found: [Room: [String: Bool]] = [:]
    /// Something of this kind lies on a part of the keys that is set by hand, in one key at least. What is drawn anew each time is looked at some times.
    @MainActor static func lies(_ item: String, on room: Room) -> Bool {
        // Of a whole tune its notes tell it, and bars of real pieces are looked for when they come.
        guard let kind = Quiz.kind(item), !kind.isWhole, kind.base != .hands else { return true }
        // What is answered in words takes no keys; to look for it reads a whole piece each time, on the page that is open.
        if Quiz.sort(item) != nil { return true }   // no fault: only longer without it
        // The root that comes next, or three or four notes out of a real piece.
        if kind == .carry { return room.keys >= 12 }
        if let known = found[room]?[item] { return known }
        let draws = [.melody: 40, .phrase: 40, .voices: 20, .side: 20][kind] ?? (kind.isTheory || kind.isShift ? 4 : 1), keys = Quiz().keys(for: item, all: true)
        var made = false, lies = false
        search: for key in keys {
            for draw in 0..<draws {
                guard let own = kind.isTheory ? Question.theory(item, in: key, tempo: 60, most: 10) : kind.isShift ? .shifted(item, in: key, heard: Shift.other(than: key, among: keys), tempo: 60, given: true, on: room)
                    : Question(item, in: key, tempo: 60, given: true, phrase: draw) else { continue }
                made = true
                if own.fits(room) { lies = true; break search }
            }
        }
        found[room, default: [:]][item] = lies || !made
        return lies || !made
    }
}

extension Room {
    /// So often something is drawn until it lies on these keys.
    var draws: Int { isWhole ? 30 : isPart ? 1000 : 60 }
    /// Whether an item can be played on these keys. Of what is drawn anew each time – a phrase, a voicing, bars of a piece – it is looked at when it comes.
    @MainActor func takes(_ item: String, of subject: Subject) -> Bool {
        if isWhole { return true }
        switch subject {
        case .technique: return Lying.technique.looked(item, on: self)
        case .harmony: return Lying.harmony.lies(item, on: self)
        case .leads: return (Leads.style(item)?.least ?? LeadWay(rawValue: Leads.group(item))?.least).map { $0 <= keys } ?? true
        case .transposing: return Transposing.least(item) <= keys
        case .chords: return Chord.lies(item, on: self)
        // The chords that tell the key before a note need each of the twelve.
        case .notes where Quiz.kind(item) == .degree && keys < 12: return false
        case .notes, .theory: return !isPart || Question.lies(item, on: self)   // no fault: on a whole keyboard, 25 keys and more, all of it lies, and nothing is looked for
        case .byEar, .shift: return max(Self.least(tune: item, subject), Self.least(hands: item)) <= keys && (!isPart || Question.lies(item, on: self))
        case .solo: return Self.least(tune: item, subject) <= keys && (!isPart || SoloExercise.lies(on: self))
        // Of 916 pages for a choir one in sixty lies on 25 keys, and one in four on 32 (31 December 2026).
        case .spare: return item != SpareStep.choir.rawValue || keys >= 29
        // Of 13,066 short pieces of 8 to 24 bars 285 lie on 25 keys, and 3,068 on 37 (31 December 2026).
        case .performing: return item == Performing.Step.take.rawValue || Pieces.shared.listed.contains { Takes.shared.lacks($0, on: self) == nil }
        // One that was found on more keys waits for them. Of 148 bars of hard pieces none lies on 25 keys (31 December 2026).
        case .fingers: return Fingering.Shelf.shared[item]?.ends.map { fits($0) } ?? (keys >= 29 || Fingering.split(item)?.stage != .page)
        // A mistake is marked by its key, and the beat is played as it is written: each of the twelve has to be there.
        case .mistakes: return keys >= 12
        default: return true
        }
    }
}

extension Room {
    @MainActor private static var tunes: [String: Int] = [:]

    /// With so many keys at least one try in twenty finds bars of a real piece as hard as this, over all keys: from level 9 on fewer do on 25 keys, and from 11 on on 32 (1 January 2027). In another key all levels are easier than that.
    private static func least(hands item: String) -> Int {
        guard Quiz.kind(item) == .hands, let level = Int(Quiz.rest(item)) else { return 0 }
        return level <= 8 ? 25 : level <= 10 ? 32 : 37
    }

    /// With so many keys a whole tune lies there in every key; under it, where that is asked for, an octave for the bass. All else is drawn anew each time.
    @MainActor private static func least(tune item: String, _ subject: Subject) -> Int {
        let tune: (id: String, song: Song?, more: Int)
        if subject == .solo {
            guard let (own, _) = Songs.split(item) else { return 0 }
            tune = (own.id, LeadBook.shared.named[own.id]?.song, 0)
        } else {
            guard let kind = Quiz.kind(item), kind.isWhole else { return 0 }
            // At the end a tune in another key goes up in its middle.
            tune = (Quiz.rest(item), kind.isShift ? Shift.song(item) : LeadBook.shared.named[Quiz.rest(item)]?.song, (kind.base == .whole ? 0 : 12) + (kind.isShift ? 2 : 0))
        }
        if let keys = tunes[tune.id] { return keys + tune.more }
        let notes = tune.song?.written.map(\.note.key) ?? [], keys = notes.isEmpty ? 0 : notes.max()! - notes.min()! + 12
        tunes[tune.id] = keys
        return keys + tune.more
    }
}

/// Which items of a training lie on few keys, where only the notes of each tell it. Found once beside everything else, because there are thousands.
@MainActor final class Lying {
    /// On three octaves from C to C all progressions do, and in a style, where some go up to a tenth over the bass, on five.
    static let harmony = Lying("progressions", from: Harmony.isLying) { item, room in
        let above = room.keys - 1 - (12 - room.low % 12) % 12   // the half steps above its lowest C
        return above >= 60 || above >= 36 && Harmony.style(item) == nil
    }
    /// Leaps and patterns of the left hand do not lie in each key as they do in C: one key does not tell it for the others.
    static let technique = Lying("exercises", from: Drill.isLying) { $1.isWhole }
    static func of(_ subject: Subject) -> Lying? { subject == .harmony ? harmony : subject == .technique ? technique : nil }

    private let name: String, look: @Sendable (String, Room) -> Bool, isSure: (String, Room) -> Bool
    private var found: [Room: [String: Bool]] = [:]
    private var isAtWork = false
    /// Those that asked while it was at work: they hear of it, too, and ask anew for another keyboard.
    private var waiting: [@MainActor () -> Void] = []

    private init(_ name: String, from look: @escaping @Sendable (String, Room) -> Bool, isSure: @escaping (String, Room) -> Bool) { (self.name, self.look, self.isSure) = (name, look, isSure) }

    /// Until it is known an item counts as one that does: the exercise itself is looked at when it comes.
    func lies(_ item: String, on room: Room) -> Bool { isSure(item, room) || found[room]?[item] != false }
    /// Of one item, looked at now where it is not known.
    func looked(_ item: String, on room: Room) -> Bool {
        if isSure(item, room) { return true }
        let own = found[room]?[item] ?? look(item, room)
        found[room, default: [:]][item] = own
        return own
    }

    /// Nothing is left to be looked at.
    func knows(_ items: [String], on room: Room) -> Bool { items.allSatisfy { found[room]?[$0] != nil || isSure($0, room) } }

    /// `done`: not where all is known already.
    func measure(_ items: [String], on room: Room, then done: @escaping @MainActor () -> Void) {
        guard !knows(items, on: room) else { return }
        waiting.append(done)
        guard !isAtWork else { return }
        isAtWork = true  // no fault: without it the same is found twice at the same time, and told as often
        let known = found[room] ?? [:], left = items.filter { known[$0] == nil && !isSure($0, room) }, look = look, name = name
        DispatchQueue.global(qos: .utility).async {
            let began = ProcessInfo.processInfo.systemUptime, lock = NSLock(), size = 200
            var own: [String: Bool] = [:]
            DispatchQueue.concurrentPerform(iterations: (left.count + size - 1) / size) { part in
                let some = left[part * size..<min(left.count, (part + 1) * size)].map { ($0, look($0, room)) }
                lock.withLock { for (item, lies) in some { own[item] = lies } }
            }
            log.notice("\(own.count { $0.value }) of \(own.count) \(name, privacy: .public) lie on \(room.name, privacy: .public), found in \(Int(1000 * (ProcessInfo.processInfo.systemUptime - began))) ms")
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.found[room, default: [:]].merge(own) { $1 }
                    self.isAtWork = false
                    let all = self.waiting
                    self.waiting = []
                    all.forEach { $0() }
                }
            }
        }
    }
}

extension Harmony {
    /// From one of the places in which its first chord can lie.
    static func isLying(_ item: String, _ room: Room) -> Bool {
        guard let (progression, voicing) = split(item), let key = key(item) else { return true }
        return (0..<4).contains { HarmonyExercise.lying(progression, voicing, style(item), in: key, tempo: 60, rounds: 1, start: $0, on: room) != nil }
    }
}

extension Drill {
    /// With both hands, if need be over one octave: what goes too far then does so over more of them. A test is played over all of its octaves. Of a leap one of its passages has to.
    static func isLying(_ item: String, _ room: Room) -> Bool {
        guard let own = ends(item) else { return true }
        return own.contains { room.fits($0.low, $0.high) }
    }
    /// The lowest and the highest key of it, of a leap those of each of its passages: the same for every keyboard. Nothing where it has no keys.
    private static func ends(_ item: String) -> [(low: Int, high: Int)]? {
        if let own = known.withLock({ $0[item] }) { return own }
        guard let (group, key) = split(item), var own = Drill(group) else { return nil }
        if own.exam == nil { own.octaves = 1 }
        func here() -> (low: Int, high: Int)? { Room.ends(own.hands(in: key).joined().joined().map(\.key)) }
        let all = own.form == .reach ? (0..<own.leap.passages).map { own.seed = $0; return here() } : [here()]
        guard !all.contains(where: { $0 == nil }) else { return nil }
        known.withLock { $0[item] = all.compactMap(\.self) }
        return all.compactMap(\.self)
    }
    private static let known = OSAllocatedUnfairLock<[String: [(low: Int, high: Int)]]>(initialState: [:])
    /// The numbers of the passages of a leap that lie there.
    private func passages(in key: MusicKey, _ room: Room) -> [Int] {
        (0..<leap.passages).filter { number in
            var own = self
            own.seed = number
            return room.fits(own.hands(in: key).joined().joined().map(\.key))
        }
    }
    /// The exercise with this number. Of a leap only those passages are counted that lie on the keys that there are.
    func numbered(_ number: Int, in key: MusicKey, _ room: Room) -> Drill {
        var own = self
        own.seed = number
        guard form == .reach, !room.isWhole else { return own }
        let there = passages(in: key, room)
        if !there.isEmpty { own.seed = there[number % there.count] }
        return own
    }
}

/// What an exercise asks for goes farther than the keys that there are: it waits for a keyboard that has them.
struct Lacks: Error, CustomStringConvertible {
    let room: Room
    var description: String { "not on \(room.name)" }
}

extension Settings {
    /// Of the keyboard in use.
    var room: Room { Room(keys: keyCount, only: keyRange) }
}
