import Foundation

/// What stands on the page of Improvisation while a key is played (SoloView.swift): where it is, whose turn it is, and what is told only later.
@MainActor struct SoloLook {
    let trainer: Soloist, settings: Settings, exercise: SoloExercise

    // MARK: Where it is

    /// While it is counted off, where it goes on.
    var beat: Double { max(trainer.beat, trainer.from) }
    /// The beat of the progression, also while the app plays it before the first bar.
    var place: Double { beat >= 0 ? beat : exercise.stage(at: beat) == .listen ? beat + exercise.lead : 0 }
    var isOn: Bool { trainer.phase == .playing && !trainer.asksDone }
    /// Where the chart marks the chord: without a beat nothing marks a place, and in a pause only what was begun.
    var marked: Double? { isOn || trainer.phase == .ready && trainer.from > exercise.first ? place : nil }
    /// The beats that are left; the sign of the turn counts them itself.
    var left: Int? { if case .soon = trainer.turn { nil } else { trainer.left } }

    // MARK: The staff and the keyboard

    /// A line to copy is found by ear: neither the staff nor the keys tell it.
    private var isHidden: Bool { !exercise.line.isEmpty && !settings.solo.writes && exercise.stage(at: trainer.beat) != .own }
    /// The bar of the line that is seen on the staff.
    var bar: Int { Int(place / 4) }
    /// While the user plays a line of their own the one to copy steps back.
    var isPale: Bool { isOn && exercise.stage(at: beat) == .own }

    /// The notes that fit, by their pitch classes: those that are asked for, and the others.
    var fitting: (strong: Set<Int>, light: Set<Int>) {
        guard trainer.shows, !trainer.asksDone, !isHidden else { return ([], []) }
        let own = exercise.moments[exercise.moment(at: place)]
        return (exercise.way == .guide ? own.guide : own.tones, exercise.way == .tones ? [] : exercise.way == .guide ? own.scale : own.scale.subtracting(own.tones))
    }
    var sounding: Set<Int> { isHidden ? [] : trainer.sounding }
    /// Whether a key fits is not said before the player's own verdict. In free tempo nobody is asked.
    var tellsKeys: Bool { !settings.asksVerdict(.solo) || trainer.isFree }

    // MARK: What it says

    /// Which round went with a change of the settings, said in the one that came for it.
    var gone: String? { trainer.phase == .playing ? trainer.gone : nil }
    /// That has a line of its own above what to do.
    var text: String {
        let line = line
        return gone.map { line == " " ? $0 : "\($0)\n\(line)" } ?? line
    }
    private var line: String {
        switch trainer.phase {
        case .stopped, .ready: return " "
        // What it says of the exercise before is not meant for this one.
        case .said: return trainer.verdict.isAsking ? " " : trainer.report ?? " "
        case .playing:
            if trainer.asksDone { return exercise.way == .fours ? "You play, as slowly as you like" : "Copy the line, as slowly as you like" }
            // What the sign of the turn says does not stand here again.
            switch exercise.stage(at: beat) {
            case .count, .listen, .app: return " "
            case .copy: return "Copy the line" + (settings.solo.along ? ", the app plays along" : "")
            case .own: return exercise.way == .fours ? " " : "Your own line now: keep going"
            }
        }
    }

    // MARK: The chords

    /// A chord in a bar of the chart. `id`: its number in the progression.
    struct Cell: Identifiable, Equatable {
        let id: Int, symbol: String
        /// It is the one that sounds; the player has marked it; what the app has found over it.
        let isNow: Bool, isMarked: Bool, fault: Mark?
        let place: OwnVerdict.Place
        var said: String { fault.map { $0 == .wrong ? "red" : "yellow" } ?? "" }
    }

    /// One round of the progression, by its bars. A chord that goes on from the bar before is a slash, as in chord charts.
    var chart: [[Cell]] {
        let count = exercise.progression.chords.count, bars = exercise.progression.bars, first = Array(exercise.moments.prefix(count).enumerated()), at = marked, now = at.map(exercise.moment)
        return (0..<bars).map { bar in
            let from = Double(4 * bar)
            return first.filter { $0.element.from < from + 4 && $0.element.to > from }.map { index, own in
                let mark = exercise.place(of: index)
                return Cell(id: index, symbol: own.from >= from ? own.symbol : "/", isNow: now.map { $0 % count == index } == true && Int(at! / 4) % bars == bar, isMarked: trainer.verdict.marks.contains(mark), fault: trainer.faults[index], place: mark)
            }
        }
    }
    /// The chord that sounds, for VoiceOver.
    var now: String { marked.map { exercise.moments[exercise.moment(at: $0)].symbol } ?? "" }

    // MARK: The buttons

    var canSkip: Bool { trainer.phase != .stopped && !trainer.verdict.isOpen }
    /// The keys and pedals that say that a round in free tempo is over.
    var done: (keys: [Int], isPedal: Bool)? { trainer.asksDone ? (settings[act: .confirm], !trainer.awaitsKey) : nil }
    /// In a pause the next one begins, unless the pedal is waited for (`goOn`).
    func skip(_ level: Level? = nil, _ goOn: () -> Void) { trainer.skip(level); if trainer.phase == .ready { goOn() } }
    func onceMore(_ goOn: () -> Void) { trainer.onceMore(); goOn() }
}

/// Four octaves of a keyboard from C3 on, and what each key of them is just now.
struct KeysLook {
    /// By their pitch classes.
    let strong: Set<Int>, light: Set<Int>
    let pressed: Set<Int>, sounding: Set<Int>

    static let whites = (48...96).filter { [0, 2, 4, 5, 7, 9, 11].contains($0 % 12) }
    /// Each with the number of the white key on its left.
    static let blacks = whites.enumerated().filter { [0, 2, 5, 7, 9].contains($0.element % 12) && $0.element < 96 }.map { (place: $0.offset, key: $0.element + 1) }

    enum Look { case pressed, sounding, strong, light, plain }
    func look(_ key: Int) -> Look { pressed.contains(key) ? .pressed : sounding.contains(key) ? .sounding : strong.contains(key % 12) ? .strong : light.contains(key % 12) ? .light : .plain }
}
