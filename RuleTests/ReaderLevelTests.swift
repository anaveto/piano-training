import Foundation
import Testing

/// The level that Sight reading comes at, by what was read with the beat.
@MainActor struct ReaderLevelTests {
    init() { begin() }

    private func reader(at level: Double, more: String = "") throws -> Course {
        let folder = scratch.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"version":3,"asked":0,"isPlaced":true,"items":{},"seen":[],"times":[],"levels":{"~reader":\#(level)\#(more)}}"#.utf8).write(to: folder.appending(path: "keys.json"))
        return Course(.keys, Settings(), folder)
    }
    /// The level after each of these first steps.
    private func levels(_ course: Course, after steps: [Double], share: Double = 1) throws -> [Double] {
        try steps.map { course.played(first: $0, course.path[0], share: share); return try #require(course.reader) }
    }

    /// 31 December 2026: after one passage of which a quarter was right, three perfect ones lifted nothing, and what came stayed too easy.
    @Test func perfectStepsBringTheLevelBackAfterOneHardPassage() throws {
        let course = try reader(at: 0.79)
        course.played(extract: "1", style: "Early modern", level: 1.27, course.path[0], share: 0.25, staves: [1, 1], alone: false)
        let low = try #require(course.reader), after = try levels(course, after: [0.02, 0.33, 0.31])
        #expect(low < 0.4)
        #expect(zip([low] + after, after).allSatisfy { $0 + 0.05 < $1 } && after[2] >= 0.7, "\(low), then \(after)")
    }

    /// Five easy rounds had lifted levels above them by 0.9, and of the music that came then 59 % was right (28 December 2026).
    @Test(arguments: [1, 1.11, 1.31, 1.49]) func stepsLiftNoLevelThatStandsAboveThem(_ level: Double) throws {
        #expect(try levels(reader(at: level), after: [level - 0.5, 0.66, 0.72, 0.9, 0.99]) == Array(repeating: level, count: 5))
    }

    /// However many of them are perfect: those below the level lead to where the extracts begin, those at the level a little into them.
    @Test func stepsLeadToTheExtracts() throws {
        let below = try levels(reader(at: 0.34), after: Array(repeating: 0.3, count: 40)), at = try levels(reader(at: 0.84), after: [0.98])
        #expect(below.allSatisfy { $0 <= 1 } && below[39] > 0.95, "\(below)")
        #expect(at[0] > 1 && at[0] < 1.25, "\(at)")
    }

    /// 31 December 2026, in free tempo: 2.76 became 2.73 by a passage of level 1.91 that was all right. In time, in free tempo and in another key.
    @Test(arguments: [(2.76, 1.91, false), (3.1, 2.27, false), (4, 1, false), (2.76, 1.1, true)]) func aPerfectPassageNeverLowersTheLevel(_ level: Double, _ passage: Double, _ isShifted: Bool) throws {
        let course = try reader(at: level, more: #","Bach":\#(level),"~free":\#(level),"~shifted":\#(level)"#)
        course.played(free: "1", level: passage, marks: 0, sharps: 0, share: 1)
        course.played(extract: "2", style: "Bach", level: passage, course.path[0], share: 1, staves: [1, 1], alone: false, shifted: isShifted)
        #expect([course.freeLevel, course.shiftedLevel, course.level("Bach")].allSatisfy { $0 > level - 1e-9 }, "\(course.freeLevel), \(course.shiftedLevel), \(course.level("Bach"))")
    }

    @Test(arguments: [(0.8, 0.5), (0.8, 0.8), (0.8, 1), (1.3, 0.9)]) func aStepThatWentBadlyBringsEasierOnes(_ level: Double, _ step: Double) throws {
        #expect(try levels(reader(at: level), after: [step], share: 0.5)[0] < level - 0.2)
    }
}
