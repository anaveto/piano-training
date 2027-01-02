import Foundation

/// Every answer and every note played, one line each, in a file for each day: what weaknesses are found in later.
@MainActor
final class NoteLog {
    /// An answer of ear training or chord notation.
    struct Answer: Encodable {
        var at = Date.now.timeIntervalSince1970
        let kind: String
        /// The notes or the chord asked, and the chord as it was written.
        var notes: [Int]?
        var chord: String?
        var symbol: String?
        let played: [Int]
        let velocities: [Int]
        let right: Bool
        /// Seconds; nothing where it was not the first answer.
        let seconds: Double?
        let automatic: Bool
        /// By ear: the tune that it was from, as LeadBook names its extracts, and what was said of it at the end (since there is a history, History.swift).
        var source: String?, says: String?
    }

    /// An exercise of sight reading. `notes`: for each key that was due its beginning in ticks, its number, its staff, 2 for
    /// right, 1 for off, 0 for wrong, the milliseconds that it came late (-9999: it did not come) and was held, and how hard it
    /// was struck (-1: not known); of "spare" also what it was, 0 the bass, 1 of the tune, 2 of the chord. `wrong`: the tick, the number and the staff of each key that was not asked for.
    struct Exercise: Encodable {
        var at = Date.now.timeIntervalSince1970
        /// Or "technique", "progression", "lead", "fingers", "spare" ("spare, no beat" in free tempo), "transposed"; "practice round" for one that was only read, without a share.
        var kind = "reading"
        let exercise: String
        let key: Int, tempo: Int, beat: Int
        let hand: Int?
        let share: Double?
        let notes: [[Int]]
        let wrong: [[Int]]
        /// What was uneven, in words; nothing where that is not judged.
        var uneven: [String]?
        /// The part of its notes that stood even beside their neighbours.
        var even: Double?
        /// What stood in the bars of an extract or a lead sheet, with the share that was right and the number of notes (Stumbles.swift).
        var figures: [String: [Double]]?
        /// The loudness that was asked for, and which part of it was right.
        var shade: String?
        var shaded: Double?
        /// The fingers with which it was to be played: right hand, left hand, each note from the lowest up.
        var fingers: String?
        let automatic: Bool
        /// The same music once more, no longer at sight.
        var again: Bool?
        /// Where beats of another length begin: [[0, 720]] in 6/8 (Ticks.swift).
        var beats: [[Int]]?
        /// What stood above it, where each of its notes ends, and its metre: beats, unit, the ticks of an upbeat. With them it can be written again when its files are gone, or when it was made up (since there is a history, History.swift).
        var title: String?, ends: [Int]?, metre: [Int]?
    }

    /// What was asked or stood there and was not played to its end (since there is a history, History.swift). `how`: "skipped", "too easy", "too hard", "could not play it" in a check-up, "broken off", "not played", "not answered".
    struct Left: Encodable {
        var at = Date.now.timeIntervalSince1970
        var kind = "left"
        let training: String, how: String
        /// Of an exercise, as there.
        var exercise: String?, key: Int?, tempo: Int?, hand: Int?
        /// Of a question, as in its answer: the notes, the item, the key.
        var notes: [Int]?, chord: String?, symbol: String?
        var title: String?, source: String?, says: String?
        let automatic: Bool
    }

    /// A step of automatic practice. `needs`: at a choice all that waited, by the training or its area, with the number it was chosen by.
    struct Step: Encodable {
        var at = Date.now.timeIntervalSince1970
        var kind = "practice"
        /// "choice", "begin", "more", "not today", "turn" to the next area, "end", and "over" for the whole session; "too easy", "too hard" and "undone", also outside of a session: of what is `title`, and what came next is `reason`.
        let event: String
        var training: String?
        var area: String?
        var title: String?
        var reason: String?
        var seconds: Double?
        var share: Double?
        var learned: [String]?
        /// What the choice goes by: "need" up to version 19, "weakest" up to 34, "waited" up to 35: weak ones take turns, "turns" after it: one a day for each training.
        var rule: String?
        var needs: [String: Double]?
        /// How firm each area at work is, at the beginning and at the end of a session.
        var strengths: [String: Double]?
    }

    /// The player's own verdict, before the app's: how many places were marked, and how many of the app's mistakes were among them.
    struct OwnVerdict: Encodable {
        var at = Date.now.timeIntervalSince1970
        var kind = "own verdict"
        let training: String
        let own: Bool, app: Bool
        let marked: Int, found: Int, mistakes: Int
        /// The app was wrong, said the player then: it counted as `own`.
        var overruled: Bool?
    }

    /// How hard each key was struck the last time.
    private(set) var struck: [Int: Int] = [:]
    /// How often something was left before its end.
    private(set) var lefts = 0
    private let folder: URL
    private let queue = DispatchQueue(label: "notes")

    init(_ folder: URL) { self.folder = folder }

    func strike(_ key: Int, _ velocity: Int) { struck[key] = velocity }

    func velocities(_ keys: [Int]) -> [Int] { keys.map { struck[$0] ?? -1 } }

    func add(_ entry: some Encodable & Sendable) {
        if entry is Left { lefts += 1 }
        let file = folder.appending(path: Statistics.name(.practice) + ".jsonl")
        queue.async { [folder] in
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let line = try JSONEncoder().encode(entry) + Data("\n".utf8)
                guard let handle = try? FileHandle(forWritingTo: file) else { return try line.write(to: file) }
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: line)
            } catch {
                log.error("notes not written: \(error, privacy: .public)")
            }
        }
    }

    /// Waits until all is on the disk.
    func flush() { queue.sync {} }
}

extension Level? {
    /// How something was left, for the record.
    var how: String { self?.rawValue.lowercased() ?? "skipped" }
}
