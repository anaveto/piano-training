import Foundation

/// What stands on the page of Improvisation while a key is played (SoloView.swift): where it is, whose turn it is, and what is told only later.
@MainActor struct SoloLook {
    let trainer: Soloist, settings: Settings, exercise: SoloExercise

    // MARK: Where it is

    /// While it is counted off, where it goes on.
    var beat: Double { max(trainer.beat, trainer.from) }
    private var stage: SoloExercise.Stage { exercise.stage(at: beat) }
    /// The beat of the progression, also while the app plays it before the first bar.
    var place: Double {
        if beat >= 0 { return beat }
        let long = exercise.way == .chorus ? exercise.modelled : exercise.round
        // While it is counted, where it goes on.
        // no fault: trading fours has no round, and its count ends where its first bar begins
        guard stage != .count, long > 0 else { return 0 }
        // Back from the last bar that the app plays: the notes before the first one belong to that.
        let heard = stage == .copy ? beat + exercise.modelled : long + (beat + exercise.modelled + exercise.counted).truncatingRemainder(dividingBy: long)
        return beat < -exercise.modelled - exercise.counted - (exercise.listened / long).rounded(.down) * long ? 0 : heard.truncatingRemainder(dividingBy: long)
    }
    var isOn: Bool { trainer.phase == .playing && !trainer.asksDone }
    /// Where the chart marks the chord: without a beat nothing marks a place, and in a pause only what was begun.
    var marked: Double? { isOn || trainer.phase == .ready && trainer.from > exercise.first ? place : nil }
    /// The beats that are left; the sign of the turn counts them itself.
    var left: Int? { if case .soon = trainer.turn { nil } else { trainer.left } }

    // MARK: The heading

    var title: String { exercise.tune?.title ?? "\(exercise.way.name) in \(exercise.key.full)" }
    var about: String {
        let own = exercise.tune == nil ? [exercise.step == .own ? nil : exercise.step.name, exercise.limit, exercise.progression.label] : [exercise.way.name, exercise.key.full]
        return own.compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: The staff and the keyboard

    /// A line to copy that is not written is found by ear: neither the staff nor the keys tell it.
    private var isByEar: Bool { !exercise.line.isEmpty && !settings.solo.writes && stage != .own }
    private var isPlayed: Bool { isOn && (stage == .copy || stage == .own && exercise.round > 0) }
    /// What is played from memory is not on the staff then. What did not sound before is read from it the first time.
    var isHidden: Bool {
        let isRead = exercise.tune == nil && exercise.listened == 0 && beat < exercise.copied
        return isPlayed && !isRead && (settings.autoSolo || exercise.tune != nil)
    }
    /// The bar of the line that is seen on the staff.
    var bar: Int { Int(place / exercise.bar) }
    /// While the user plays a line of their own the one to copy steps back.
    var isPale: Bool { isOn && stage == .own }

    /// The notes that fit, by their pitch classes: those that are asked for, and the others. They are no help in copying, and would be one where it counts.
    var fitting: (strong: Set<Int>, light: Set<Int>) {
        guard trainer.shows, !trainer.asksDone, !isByEar, !(settings.autoSolo && stage == .copy) else { return ([], []) }
        let own = exercise.moments[exercise.moment(at: place)]
        return (exercise.way == .guide ? own.guide : own.tones, exercise.way == .tones ? [] : exercise.way == .guide ? own.scale : own.scale.subtracting(own.tones))
    }
    var sounding: Set<Int> { isByEar || settings.autoSolo && isPlayed ? [] : trainer.sounding }
    /// Whether a key fits is not said before the player's own verdict. In free tempo nobody is asked.
    var tellsKeys: Bool { !settings.asksVerdict(.solo) || trainer.isFree }

    // MARK: What it says

    /// Which round went with a change of the settings, said in the one that came for it.
    var gone: String? { trainer.phase == .playing ? trainer.gone : nil }
    /// That has a line of its own above what to do.
    var text: String { gone.map { line == " " ? $0 : "\($0)\n\(line)" } ?? line }
    /// So many lines it may need.
    var lines: Int { gone != nil ? 3 : text.contains("\n") ? 2 : 1 }

    private var line: String {
        switch trainer.phase {
        case .stopped, .ready: return " "
        // What it says of the exercise before is not meant for this one.
        case .said: return trainer.verdict.isAsking ? " " : trainer.report ?? " "
        case .playing:
            if trainer.asksDone { return exercise.way == .fours && exercise.step == .own ? "You play, as slowly as you like" : "Copy the line, as slowly as you like" }
            // What the sign of the turn says does not stand here again.
            switch stage {
            case .count, .app: return " "
            case .listen: return exercise.phrases.isEmpty ? "Read the tune over its chords" : exercise.tune == nil ? " " : exercise.way == .chorus ? "Its first bars" : "The tune"
            case .copy where exercise.tune != nil: return exercise.way == .chorus ? "Play its first bars back" : "Play the tune as it is"
            case .copy where exercise.step != .own:
                return beat >= exercise.copied ? "Now alone" : settings.solo.along ? "Play it together with the app" : exercise.listened > 0 ? "Play it back" : "Play it"
            case .copy: return "Copy the line" + (settings.solo.along ? ", the app plays along" : "")
            case .own where exercise.tune != nil:
                return switch exercise.way {
                case .half: beat < exercise.half ? "Play the tune as it is" : "Change it from here on: keep going"
                case .varied: "Now change all of it: keep going"
                default: "Improvise: bar \(Int(beat / exercise.bar) + 1) of \(exercise.bars)"
                }
            case .own where exercise.step == .change: return exercise.change.task
            case .own where exercise.step == .manner: return "Now one like it: keep going"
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

    /// One round of the progression, or of the song.
    private var bars: Int { exercise.tune == nil ? exercise.progression.bars : Int(exercise.round / exercise.bar) }
    /// Four bars stand in each; so many are seen of a long one, that is played at the top.
    var rows: (count: Int, seen: Int, top: Int) {
        let count = (bars + 3) / 4, seen = exercise.tune == nil ? count : min(count, exercise.score == nil ? 5 : 3), at = Int((marked ?? 0) / exercise.bar) % bars
        return (count, seen, min(at / 4, count - seen))
    }

    /// Its bars. A chord that goes on from the bar before is a slash, as in chord charts.
    var chart: [[Cell]] {
        let count = exercise.progression.chords.count, bars = bars, long = exercise.bar, first = Array(exercise.moments.prefix(count).enumerated()), at = marked, now = at.map(exercise.moment)
        return (0..<bars).map { bar in
            let from = long * Double(bar)
            return first.filter { $0.element.from < from + long && $0.element.to > from }.map { index, own in
                let mark = exercise.place(of: index)
                return Cell(id: index, symbol: own.from >= from ? own.symbol : "/", isNow: now.map { $0 % count == index } == true && Int(at! / long) % bars == bar, isMarked: trainer.verdict.marks.contains(mark), fault: trainer.faults[index], place: mark)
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
