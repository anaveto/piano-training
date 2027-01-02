import Foundation
import Observation

/// Notes and chords by ear, and Playing by ear: single notes, which `Trainer` asks, intervals, chords and so on, which `Asker` does, and what has a beat, rows of notes, scales, bass
/// lines, two voices, progressions and melodies, which `SightReader` plays and judges. Whole tunes and what is played in one's own way are asked by `Asker`. The course says which question comes, and the trainer that it belongs to asks it.
@MainActor @Observable
final class EarTrainer: Asking {
    enum Part { case notes, short, rows }
    let notes: Trainer, short: Asker, rows: SightReader
    /// Whose question is at hand, and who drew the row.
    private(set) var part = Part.notes
    @ObservationIgnored private var drew = Part.notes
    @ObservationIgnored private var row: Question?
    @ObservationIgnored private var hands = KeysDown()
    /// A row was played: what it brought stands there until the next question.
    @ObservationIgnored private var next: Task<Void, Never>?
    var isNotes: Bool { part == .notes }
    /// Asked before each question: automatic practice goes on to another training.
    @ObservationIgnored var isOver: (() -> Bool)? {
        didSet { (notes.isOver, short.isOver) = (isOver, isOver) }
    }
    @ObservationIgnored var onEmpty: (() -> Void)? { didSet { (notes.onEmpty, short.onEmpty) = (onEmpty, onEmpty) } }
    @ObservationIgnored private var settings = Settings()

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (notes, short, rows) = (Trainer(player, statistics, course), Asker(player, statistics, course), SightReader(player, statistics, course))
        (short.verdict, rows.verdict) = (notes.verdict, notes.verdict)
        if !hasNotes { (part, drew) = (.short, .short) }
        // Each of the three may be at work a moment longer than this one: once it is gone nobody asks any more.
        notes.isOther = { [weak self] in
            guard let self else { return true }
            guard Quiz.kind($0) != nil else { return false }
            part = .short
            short.isUnplayed = notes.isUnplayed
            short.ask($0, settings)
            return true
        }
        short.isOther = { [weak self] in
            guard let self else { return true }
            guard Quiz.kind($0) == nil else { return false }
            part = .notes
            notes.isUnplayed = short.isUnplayed
            notes.ask($0, settings)
            return true
        }
        (notes.onRow, short.onRow) = ({ [weak self] in self?.take($0, $1) ?? true }, { [weak self] in self?.take($0, $1) ?? true })
        rows.onEnd = { [weak self] in
            guard let self, part == .rows else { return }
            next?.cancel()
            next = Task { [weak self] in
                guard let self else { return }
                if !self.rows.isLeft {
                    // Its last key often goes up before its last beat is over: what it brought stands there as long all the same.
                    if self.hasNotes { try? await restAfterKeys(self.settings.nextAfter, from: now) { self.hands } } else { try? await pause(self.settings[quiz: self.course.subject].spacing) }
                }
                guard !Task.isCancelled else { return }
                self.next = nil
                self.part = self.drew
                self.drew == .notes ? self.notes.goOn(self.settings) : self.short.goOn(self.settings)
            }
        }
    }

    private func take(_ row: Question, _ isNew: Bool) -> Bool {
        (drew, part, self.row) = (part, .rows, row)
        rows.ask(row, settings, isNew: isNew)
        return true
    }

    func skip(_ level: Level?) {
        switch part {
        case .notes: notes.skip(level)
        case .short: short.skip(level)
        case .rows: rows.skip(level)
        }
    }

    var course: Course { notes.course }
    /// Playing by ear has no single notes.
    private var hasNotes: Bool { course.subject == .notes }
    var score: Score { notes.score + short.score + rows.score }
    /// One for all: it stays the same whichever asks.
    var verdict: OwnVerdict { notes.verdict }
    var isAttended: Bool { switch part { case .notes: notes.isAttended; case .short: short.isAttended; case .rows: rows.isAttended } }
    var hasBeat: Bool { part == .rows }
    var turn: Turn? { switch part { case .notes: notes.turn; case .short: short.turn; case .rows: rows.turn } }
    var takesTurns: Bool { true }
    var asksDone: Bool { part == .rows && rows.asksDone }
    var awaitsNotes: Bool { part == .rows && rows.awaitsNotes }
    func done() { rows.done() }
    var asksAgain: Bool { part == .rows && rows.asksAgain }
    /// A whole tune, and what is played in one's own way, is heard again after a mistake, and not when the pedal asks for it.
    var willAskAgain: Bool? { switch part { case .notes: nil; case .short: short.question == nil ? nil : false; case .rows: rows.willAskAgain } }
    func replay() { rows.replay() }
    var strays: Int { notes.strays + short.strays + rows.strays }
    /// In a pause, unless the question that waits there was missed.
    var isTold: Bool { notes.phase == .stopped && short.phase == .stopped && !notes.isMissed && !short.isMissed && (part != .rows || rows.phase != .playing && next == nil && !rows.isMissed) }

    func enter() {
        notes.enter()
        short.enter()
        rows.enter()
    }

    func start(_ settings: Settings) {
        let isSame = settings == self.settings
        self.settings = settings
        halt()
        if part == .rows {
            if isSame, [.ready, .paused].contains(rows.phase) { return rows.resume() }
            // With other settings another question comes.
            part = drew
            rows.stop()
        }
        // By hand it is one of the two.
        if hasNotes, !settings.autoNotes, isNotes != settings.asksNotes {
            stop()
            part = settings.asksNotes ? .notes : .short
        }
        isNotes ? notes.start(settings) : short.start(settings)
    }

    /// The settings were changed: the open question stays, unless they no longer ask for it. One with a beat comes again whole where it is heard or judged by other rules.
    func adopt(_ new: Settings) {
        guard new != settings else { return }
        settings = new
        let side = part == .rows ? drew : part, runs = part == .rows ? rows.phase == .playing || next != nil : (isNotes ? notes.phase != .stopped : short.phase != .stopped)
        if hasNotes, !new.autoNotes, (side == .notes) != new.asksNotes { course.adopt(new) } else {
            switch part {
            case .notes: return notes.adopt(new)
            case .short: return short.adopt(new)
            case .rows: if let row, side == .notes ? notes.keeps(row, new) : short.keeps(row, new) { return rows.adopt(new) }
            }
        }
        stop()
        part = side
        rows.stop()
        if runs { start(new) }
    }

    var gone: String? { notes.gone ?? short.gone }
    var isOut: Bool { isNotes ? notes.isOut : part == .short && short.isOut }
    func stop() {
        halt()
        // Left before the player's verdict: a row counts all the same, as the others do.
        switch part { case .notes: notes.stop(); case .short: short.stop(); case .rows: rows.atVerdict == nil ? rows.pause() : rows.stop() }
    }
    private func halt() {
        next?.cancel()
        next = nil
    }
    func key(_ note: Int, _ down: Bool) {
        hands.key(note, down)
        if down, gone != nil, !isOut, turn != .listen { (notes.gone, short.gone) = (nil, nil) }
        // A key may go up when another one asks already.
        if !down, part != .short { short.key(note, false) }
        switch part { case .notes: notes.key(note, down); case .short: short.key(note, down); case .rows: break }
    }
    func key(_ note: Int, _ down: Bool, at time: Double, velocity: Int) {
        key(note, down)
        if part == .rows { rows.key(note, down, time) }
    }
    func sustain(_ down: Bool, _ time: Double) { if part == .rows { rows.pedal(down, time) } }
    func guide(_ settings: Settings) -> Guide? { switch part { case .notes: notes.guide(settings); case .short: short.guide(settings); case .rows: rows.guide } }
}
