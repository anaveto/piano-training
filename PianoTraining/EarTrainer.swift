import Foundation
import Observation

/// Notes and chords by ear: single notes and rows of them, which `Trainer` asks, and intervals, chords, scales and so on, which `Asker` does. The course
/// says which question comes, and the trainer that it belongs to asks it.
@MainActor @Observable
final class EarTrainer: Asking {
    let notes: Trainer, short: Asker
    /// The question at hand is one of single notes.
    private(set) var isNotes = true
    /// Asked before each question: automatic practice goes on to another training.
    @ObservationIgnored var isOver: (() -> Bool)? {
        didSet { (notes.isOver, short.isOver) = (isOver, isOver) }
    }
    @ObservationIgnored private var settings = Settings()

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (notes, short) = (Trainer(player, statistics, course), Asker(player, statistics, course))
        notes.isOther = { [unowned self] in
            guard Quiz.kind($0) != nil else { return false }
            isNotes = false
            short.ask($0, settings)
            return true
        }
        short.isOther = { [unowned self] in
            guard Quiz.kind($0) == nil else { return false }
            isNotes = true
            notes.ask($0, settings)
            return true
        }
    }

    private var current: any Asking { isNotes ? notes : short }
    var course: Course { notes.course }
    var score: Score { notes.score + short.score }
    var isAttended: Bool { current.isAttended }
    var turn: Turn? { current.turn }
    var takesTurns: Bool { true }
    var strays: Int { notes.strays + short.strays }

    func enter() {
        notes.enter()
        short.enter()
    }

    func start(_ settings: Settings) {
        self.settings = settings
        // By hand it is one of the two.
        if !settings.autoNotes, isNotes != settings.asksNotes {
            current.stop()
            isNotes = settings.asksNotes
        }
        current.start(settings)
    }

    func stop() { current.stop() }
    func key(_ note: Int, _ down: Bool) {
        // A key may go up when the other one asks already.
        if !down, isNotes { short.key(note, false) }
        current.key(note, down)
    }
    func guide(_ settings: Settings) -> Guide? { current.guide(settings) }
}
