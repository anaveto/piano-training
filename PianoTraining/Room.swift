import Foundation

/// The keys that the keyboard in use has. A small one has buttons that move them by octaves: whether something lies on it is asked of the tones from which to which it goes, in whichever octave.
struct Room: Equatable, Hashable {
    let keys: Int

    /// All 88: nothing is left out, and each octave counts as it is written.
    static let whole = Room(keys: 88)
    var isWhole: Bool { keys >= 88 }
    /// Four octaves have a place for a line and for another hand below it.
    var holdsBoth: Bool { keys >= 49 }

    /// The lowest key as such keyboards are built, before a button moves them: C3 up to 37 keys.
    private static let lows = [(25, 48), (44, 41), (49, 36), (64, 33), (73, 28), (85, 21)]
    var low: Int { Self.lows.last { $0.0 <= keys }?.1 ?? 48 }
    /// The keys, as they lie without the buttons.
    var range: ClosedRange<Int> { low...min(108, low + keys - 1) }

    /// All keys from the lowest to the highest one are there, in one of the octaves.
    func fits(_ lowest: Int, _ highest: Int) -> Bool { isWhole || ((lowest - low) % 12 + 12) % 12 + highest - lowest < keys }
    func fits(_ all: some Sequence<Int>) -> Bool { isWhole || Self.ends(all).map { fits($0.low, $0.high) } ?? true }
    private static func ends(_ all: some Sequence<Int>) -> (low: Int, high: Int)? {
        var ends: (low: Int, high: Int)?
        for key in all { ends = (min(key, ends?.low ?? key), max(key, ends?.high ?? key)) }
        return ends
    }
    /// So many keys a keyboard that begins with the same note would have to have for these, where this one has too few.
    func lacks(_ all: some Sequence<Int>) -> Int? { fits(all) ? nil : Self.ends(all).map { (($0.low - low) % 12 + 12) % 12 + $0.high - $0.low + 1 } }

    /// The places that its keys can have, the usual one first.
    var places: [ClosedRange<Int>] { [0, 1, -1, 2, -2, 3].map { low + 12 * $0 }.filter { $0 >= 21 && $0 + keys <= 109 }.map { $0...$0 + keys - 1 } }

    /// Whether each note keeps its own octave: not on so few keys that the buttons are a part of playing.
    func hasOctaves(_ all: some Sequence<Int>) -> Bool { isWhole || keys >= 49 && all.allSatisfy(range.contains) }
    /// The note itself, or in the nearest octave in which its key is there.
    func near(_ key: Int) -> Int {
        if isWhole || range.contains(key) { return key }
        return key < range.lowerBound ? key + 12 * ((range.lowerBound - key + 11) / 12) : key - 12 * ((key - range.upperBound + 11) / 12)
    }

    /// So many half steps the buttons have moved the keys of the keyboard in use, as far as its keys have told.
    @MainActor static var moved = 0
    /// A key was struck that would not be there: a button has moved them.
    @MainActor func hear(_ key: Int) {
        guard !isWhole else { return Self.moved = 0 }
        while key < range.lowerBound + Self.moved { Self.moved -= 12 }
        while key > range.upperBound + Self.moved { Self.moved += 12 }
    }
    /// So far, in octaves, something has to be moved to lie on the keys as they are now; none where it does not fit at all.
    @MainActor func lift(_ lowest: Int, _ highest: Int) -> Int {
        let (low, high) = (range.lowerBound + Self.moved, range.upperBound + Self.moved)
        return isWhole ? 0 : [0, -1, 1, -2, 2, -3, 3, -4, 4].map { 12 * $0 }.first { lowest + $0 >= low && highest + $0 <= high } ?? 0
    }
    /// What the player is told where something lies so many half steps above the page, or below it.
    static func octaves(_ lift: Int) -> String? {
        let own = lift / 12, far = abs(own)
        return own == 0 ? nil : "Play it \(far == 1 ? "one octave" : "\(["two", "three", "four"][min(far, 4) - 2]) octaves") \(own > 0 ? "higher" : "lower") than written"
    }
    /// And where bars need so many keys.
    func needs(_ needed: Int) -> String { "These bars need \(needed) keys, and the keyboard in use has \(keys)." }
    /// Nothing is there for what is chosen.
    var nothing: String { "Nothing of this lies on the \(keys) keys of the keyboard in use" }
    var none: String { "None of your pieces lies on the \(keys) keys of the keyboard in use." }
    /// Where any key counts, and the right hand's keys begin at this one: with a place for both hands on the keys as they are now.
    @MainActor func split(_ key: Int) -> Int {
        let own = (range.lowerBound + 5...range.upperBound - 5).contains(key) ? key : range.lowerBound + keys / 2
        return own + Self.moved
    }
}

extension Room {
    /// Whether an item can be played on these keys. Of what is drawn anew each time – a phrase, a voicing, bars of a piece – it is looked at when it comes.
    @MainActor func takes(_ item: String, of subject: Subject) -> Bool {
        if isWhole { return true }
        switch subject {
        case .technique: return Drill.split(item).map { Drill.lies($0.group, in: $0.key, on: self) } ?? true
        case .harmony: return Voiced.lies(item, on: self)
        case .leads: return (Leads.style(item)?.least ?? LeadWay(rawValue: Leads.group(item))?.least).map { $0 <= keys } ?? true
        case .transposing: return Transposing.least(item) <= keys
        case .byEar, .shift, .solo: return Self.least(tune: item, subject) <= keys
        // Of 916 pages for a choir one in sixty lies on 25 keys, and one in four on 32 (31 December 2026).
        case .spare: return item != SpareStep.choir.rawValue || keys >= 29
        // Of 13,066 short pieces of 8 to 24 bars 285 lie on 25 keys, and 3,068 on 37 (31 December 2026).
        case .performing: return item == Performing.Step.take.rawValue || Pieces.shared.listed.contains { Takes.shared.lacks($0, on: self) == nil }
        // One that was found on more keys waits for them. Of 148 bars of hard pieces none lies on 25 keys (31 December 2026).
        case .fingers: return Fingering.Shelf.shared[item]?.ends.map { fits($0) } ?? (keys >= 29 || Fingering.split(item)?.stage != .page)
        default: return true
        }
    }
}

extension Room {
    @MainActor private static var tunes: [String: Int] = [:]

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

/// Which progressions lie on fewer than 37 keys; on 37 all do, but in a style some go up to a tenth over the bass: these all lie on 61. Found once beside everything else, because there are thousands.
@MainActor enum Voiced {
    private static var found: [Int: [String: Bool]] = [:]
    private static var isAtWork = false
    /// Those that asked while it was at work: they hear of it, too, and ask anew for another keyboard.
    private static var waiting: [@MainActor () -> Void] = []

    /// Until it is known an item counts as one that does: the exercise itself is looked at when it comes.
    static func lies(_ item: String, on room: Room) -> Bool { isSure(item, room) || found[room.keys]?[item] != false }
    private static func isSure(_ item: String, _ room: Room) -> Bool { room.keys >= 61 || room.keys >= 37 && Harmony.style(item) == nil }

    /// Nothing is left to be looked at.
    static func knows(_ items: [String], on room: Room) -> Bool { room.keys >= 61 || items.allSatisfy { isSure($0, room) || found[room.keys]?[$0] != nil } }

    /// `done`: not where all is known already.
    static func measure(_ items: [String], on room: Room, then done: @escaping @MainActor () -> Void) {
        guard !knows(items, on: room) else { return }
        waiting.append(done)
        guard !isAtWork else { return }
        isAtWork = true
        let known = found[room.keys] ?? [:], left = items.filter { known[$0] == nil && !isSure($0, room) }
        DispatchQueue.global(qos: .utility).async {
            let began = ProcessInfo.processInfo.systemUptime, lock = NSLock(), size = 200
            var own: [String: Bool] = [:]
            DispatchQueue.concurrentPerform(iterations: (left.count + size - 1) / size) { part in
                let some = left[part * size..<min(left.count, (part + 1) * size)].map { ($0, isLying($0, room)) }
                lock.withLock { for (item, lies) in some { own[item] = lies } }
            }
            log.notice("\(own.count { $0.value }) of \(own.count) progressions lie on \(room.keys) keys, found in \(Int(1000 * (ProcessInfo.processInfo.systemUptime - began))) ms")
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    found[room.keys, default: [:]].merge(own) { $1 }
                    isAtWork = false
                    let all = waiting
                    waiting = []
                    all.forEach { $0() }
                }
            }
        }
    }

    /// From one of the places in which its first chord can lie.
    nonisolated static func isLying(_ item: String, _ room: Room) -> Bool {
        guard let (progression, voicing) = Harmony.split(item), let key = Harmony.key(item) else { return true }
        return (0..<4).contains { HarmonyExercise.lying(progression, voicing, Harmony.style(item), in: key, tempo: 60, rounds: 1, start: $0, on: room) != nil }
    }
}

/// What an exercise asks for goes farther than the keys that there are: it waits for a keyboard that has them.
struct Lacks: Error, CustomStringConvertible {
    let room: Room
    var description: String { "not on \(room.keys) keys" }
}

extension Settings {
    /// Of the keyboard in use.
    var room: Room { Room(keys: keyCount) }
}
