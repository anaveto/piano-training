import Foundation
import Testing

/// Whole pieces within Automatic practice: the steps of a cycle come by themselves, and pieces take turns. "you do cycle 1 on piece A, then cycle 1 on piece B, then cycle 2 on piece A"
@MainActor struct PiecePracticeTests {
    private final class Day { var now = 100 }
    private let day = Day(), home = scratch.appending(path: UUID().uuidString)

    init() {
        begin()
        let day = day
        (PieceTurns.shared.today, Speeds.shared.today) = ({ day.now }, { day.now })
        PieceTurns.shared.rules = { PieceRules() }
        (Returning.shared, Turns.shared) = (Returning(isKept: false), Turns(isKept: false))
        UserDefaults.standard.removeObject(forKey: "openBlock")
    }

    /// Eight bars, both hands within two octaves, or over five.
    @discardableResult private func piece(_ id: String, isWide: Bool = false) -> Work {
        func bars(_ text: String) -> String { Array(repeating: text, count: 8).joined(separator: " | ") }
        var own = sheet([(0, bars(isWide ? "C7:4 D7:4 E7:4 C7:4" : "C4:4 D4:4 E4:4 C4:4")), (1, bars(isWide ? "C2:1" : "C3:1"))], title: id)
        own.tempo = 100
        let work = Work(id: id, sheet: own, source: .hand)
        Pieces.shared.save(work)
        return work
    }
    private func offer(_ ids: String..., isOwn: Bool = true, isWide: Bool = false) {
        PieceTurns.shared.offers = { ids.map { id in .init(id: id, isOwn: isOwn, read: 1, play: 1, bars: 8, work: { Pieces.shared[id] ?? piece(id, isWide: isWide) }, open: { piece(id, isWide: isWide) }) } }
    }

    /// Automatic practice with nothing but pieces.
    private func practice(_ change: (inout Settings) -> Void = { _ in }) -> Practice {
        var settings = Settings()
        settings.practiceWithout = Set(Subject.allCases.filter { $0 != .passages }.map(\.rawValue))
        change(&settings)
        let own = Practice([.passages: Course(.passages, settings, home.appending(path: "course"))], Statistics(home.appending(path: "statistics")), settings)
        own.now = { Date(timeIntervalSince1970: Clock.now) }
        own.start()
        return own
    }
    private func name(_ step: PieceTurns.Step) -> String { "\(step.id) " + (step.kind == .free ? "free" : step.kind == .metronome ? "metronome" : "bars \(step.kind.bars!.lowerBound + 1) to \(step.kind.bars!.upperBound)") }

    /// What the card names is played to its end, so much of it right.
    private func play(_ practice: Practice, _ share: Double = 1) throws -> String {
        let step = try #require(practice.block?.piece), work = try #require(Pieces.shared[step.id])
        practice.begin(started: true)
        #expect(practice.part != nil)
        if let bars = step.kind.bars {
            let id = PieceTurns.shared.part(bars, of: work).speed
            var climb = try #require(Speeds.shared.climb(id, [0], start: step.tempo, most: step.tempo, limit: Climb.unlimited, reads: false, Push()))
            while !climb.isOver { _ = climb.count(climb.round == .graded(climb.tempo) ? .clean : .free, Push()) }
            _ = Speeds.shared.keep(climb, of: id, clean: climb.fastest)
        } else {
            if step.kind == .free { Pieces.shared.freely = (step.id, 0, Array(repeating: 70, count: 8)) }
            Pieces.shared.played(step.id, Dictionary(uniqueKeysWithValues: (0..<8).map { ($0, Work.Play(share: share, isWrong: share < 1)) }))
        }
        practice.finish(share: share)
        return name(step)
    }
    /// All of a day.
    private func all(_ practice: Practice, _ share: Double = 1) throws -> [String] {
        var out: [String] = []
        while practice.stage == .card, out.count < 30 { out.append(try play(practice, share)) }
        return out
    }

    /// The first cycle of one piece, then the first of the other; the whole comes once a day. The next day the second cycle: freely, with the metronome, and what went wrong on the day after.
    @Test func piecesTakeTurns() throws {
        offer("a", "b")
        #expect(try all(practice()) == ["a free", "a bars 1 to 4", "a bars 5 to 8", "b free", "b bars 1 to 4", "b bars 5 to 8"])
        day.now += 1
        #expect(try all(practice(), 0.9).prefix(2) == ["a free", "a metronome"])
        day.now += 1
        #expect(try all(practice(), 0.9).prefix(2) == ["a bars 1 to 4", "a bars 5 to 8"])
    }

    /// The run with the metronome belongs to the same session, as the sections after the first reading do.
    @Test func oneStepFollowsTheOther() throws {
        offer("a")
        let practice = practice()
        #expect(practice.block?.goesOn == false && practice.block?.title == "\(Subject.passages.title): a")
        _ = try play(practice)
        #expect(practice.block?.goesOn == true && practice.block?.title == "\(Subject.passages.title): a, bars 1 to 4", "\(practice.block?.title ?? "nothing")")
    }

    /// Right for more than 95 %: put away, for a week.
    @Test func putAway() throws {
        offer("a")
        _ = try all(practice()); day.now += 1
        #expect(try all(practice()) == ["a free", "a metronome"])
        for _ in 1..<7 { day.now += 1; #expect(practice().block == nil) }
        day.now += 1
        #expect(practice().block?.piece?.id == "a")
    }

    /// Left before its end a step has not had its turn; another piece comes.
    @Test func skipped() throws {
        offer("a", "b")
        let practice = practice()
        practice.begin(started: true)
        practice.finish(share: nil, isSkipped: true)
        #expect(practice.block?.piece.map(name) == "b free")
        #expect(PieceTurns.shared.turns["a"]?.read == nil)
        #expect(self.practice().block?.piece.map(name) == "a free")
    }

    /// The app is closed in the middle of a section: it goes on with that.
    @Test func closedInTheMiddle() throws {
        offer("a", "b")
        let practice = practice()
        _ = try play(practice)
        practice.begin(started: true)
        let again = self.practice()
        #expect(again.block?.piece.map(name) == "a bars 1 to 4" && again.block?.goesOn == true)
    }

    /// Before the check-up of reading the app knows no level: it chooses none, and the player's own come.
    @Test(arguments: [true, false]) func withoutALevel(_ isOwn: Bool) {
        offer("a", isOwn: isOwn)
        #expect((practice().block?.piece?.id == "a") == isOwn)
    }

    /// Switched off in the settings, one piece or the whole training.
    @Test func switchedOff() {
        offer("a", "b")
        #expect(practice { $0.practiceWithoutAreas = [Area(subject: .passages, part: Area.whole + "a").id] }.block?.piece?.id == "b")
        #expect(practice { $0.practiceWithout.insert(Subject.passages.rawValue) }.block == nil)
    }

    /// On 25 keys a piece over five octaves waits for the larger keyboard, one within two does not.
    @Test(arguments: [true, false]) func onFewerKeys(_ isWide: Bool) {
        offer("a", isWide: isWide)
        #expect((practice { ($0.keyCount, $0.mostKeys) = (25, 88) }.block?.piece?.id == "a") == !isWide)
    }
}
