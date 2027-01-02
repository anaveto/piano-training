import Foundation

// What the page of a question says and shows: by ear, and in Theory. And the choice of what is asked.

extension Settings {
    /// Nothing is chosen that could be asked in this training.
    func lacksQuestions(_ subject: Subject) -> Bool { !self[autoQuiz: subject] && self[quiz: subject].list.isEmpty }
    /// Of Playing by ear more than melodies can come: whole tunes, or real pieces with both hands.
    var asksTunes: Bool { (autoByEar ? byEar.path : byEar.list).contains { Quiz.kind($0) != .melody } }
    /// Under the choices of the start page of Playing by ear.
    var byEarWords: String { (byEar.isFree ? "Listen, then find the same notes on the piano." : "Listen, then play the same in the same time.") + " The page shows only what you played, and whether it was right." }
}

@MainActor struct AskedPage {
    let trainer: Asker, settings: Settings

    var isOpen: Bool { trainer.isAnswerShown }
    private var isByEar: Bool { trainer.course.subject != .theory }

    /// What the words and signs of the question mean: with what is new, and with the answer after a wrong one. In a check-up they are what is asked.
    var explained: String? {
        let course = trainer.course
        guard let question = trainer.question, trainer.isNamed || trainer.helps || !isByEar && (trainer.incorrect || trainer.isPassed) && trainer.phase == .shown, !(settings[autoQuiz: course.subject] && course.isPlacing) else { return nil }
        return Quiz.explained(question.item)
    }

    /// The kind, and the key where the answer goes by it.
    var title: String {
        guard let question = trainer.question else { return " " }
        if let keys = question.keys { return keys }
        // The answer stands there; a written question says what it is.
        if let part = question.part { return part.title }
        if trainer.isNamed { return "New: \(question.asks ?? trainer.course.name(question.item))" }
        switch question.kind {
        case .side: return "Higher, lower or the same?"
        case .interval: return trainer.isNew ? "A new interval" : "Interval"
        case .chord: return trainer.isNew ? "A new chord" : "Chord"
        case .degree: return "\(trainer.isNew ? "A new note" : "Note") in \(question.key.name)"
        case .hands: return "Both hands in \(question.key.name)"
        default: return question.asks ?? ""
        }
    }

    /// Under the two keys: the tune that is known, or what is new.
    var name: String? {
        guard let question = trainer.question, question.heardIn != nil, question.part != nil || question.kind == .familiar || trainer.isNew else { return nil }
        return (trainer.isNew ? "New: " : "") + (question.part.map { "“\($0.title)”" } ?? trainer.course.name(question.item))
    }

    /// Of a tune in one's own way: the phrases that were not found.
    var lost: [Int] { trainer.question?.part.flatMap { part in trainer.heard?.lost.map { $0 + part.phrases.lowerBound } } ?? [] }

    /// The note from which the answer goes, where it is no part of it.
    var before: [[Written]] { trainer.question.map { $0.side != nil || $0.kind == .above ? $0.given : [] } ?? [] }

    var shown: [[Written]] {
        guard let question = trainer.question else { return [] }
        if let told = trainer.told { return before + told.map { $0.map(\.note) } }
        // After what is given all that was played.
        if isByEar { return question.given + trainer.tried.map { $0.map { question.key.written($0.key).note } } }
        if question.side != nil { return question.given + (isOpen ? question.answer : []) }
        return isOpen ? question.answer : trainer.done >= question.given.count ? Array(question.answer.prefix(trainer.done)) : question.given
    }

    /// Of each note that stands there, whether it is right; nothing of what was given. In Theory all of them are black.
    var colors: [[Bool?]] { !isByEar ? [] : (trainer.told == nil ? trainer.question?.given ?? [] : before).map { $0.map { _ in nil } } + (trainer.told?.map { $0.map(\.isRight) } ?? trainer.tried.map { $0.map(\.isRight) }) }

    /// The rows of errors stand beside the question only where that leaves it the width for its words: 400 points are for the rows, 72 for the space around both. In a window
    /// that is hardly wider than high they stand under it.
    static func isAcross(_ window: CGSize) -> Bool { window.width > window.height && window.width >= 960 }
    /// The lines for what is asked. The circle of fifths gives way to a second one.
    func lines(isNarrow: Bool) -> Int { isNarrow || trainer.question?.fifths != nil ? 2 : 1 }

    /// The staves for the whole answer, so that they stay while it grows.
    var room: StaffLayout.Room {
        // On one staff the room is that of the staff and of the ledger lines next to it.
        if let clef = trainer.question?.clef, let step = trainer.question?.answer[0][0].step { return .init(steps: min(clef.bottom - 4, step)...max(clef.bottom + 12, step), count: 1) }
        let steps = (trainer.question?.answer.joined().map(\.step) ?? []) + (isByEar ? shown.joined().map(\.step) : []), count = trainer.question.map { max($0.hidesCount ? 9 : 1, $0.answer.count + (isByEar ? $0.given.count : $0.side == nil ? 0 : 1)) } ?? 1
        return .init(steps: min(28, steps.min() ?? 28)...max(38, steps.max() ?? 38), count: count, chords: trainer.question?.answer.contains { $0.count > 1 } == true)
    }

    /// The chords by their places in the key, as far as they are found. Without names their line is kept free where there is room, but not below the circle of fifths.
    func hasNames(isTight: Bool) -> Bool { trainer.question?.names.isEmpty == false || !isTight && trainer.question?.example == nil && trainer.question?.fifths == nil }
    var names: String {
        guard let question = trainer.question, !question.names.isEmpty else { return " " }
        // For a tune the user's own chords; after wrong ones the next of the tune's, and all of them where nobody found them.
        if question.tune != nil, trainer.phase != .shown || trainer.given != nil || trainer.found.count == question.answer.count {
            let own = question.names.indices.map(trainer.name), next = trainer.isTold ? own.firstIndex(of: nil) : trainer.reached
            return own.indices.map { own[$0] ?? (trainer.phase == .shown || trainer.helps && $0 == next ? "(\(question.names[$0]))" : "·") }.joined(separator: "   ")
        }
        return question.names.enumerated().map { isOpen || !isByEar && $0.offset < trainer.done ? $0.element : question.names.count > 1 ? "·" : " " }.joined(separator: "   ")
    }

    /// The loudspeaker stands there. While the player's own verdict is asked for, its room belongs to the notes.
    var isHeard: Bool { !trainer.verdict.isOpen && (trainer.course.subject != .theory || trainer.question?.tune != nil || trainer.question?.example != nil && trainer.question?.choices.isEmpty == false) }

    /// Of the answer that stands there; nothing where there is none.
    var isRight: Bool? { trainer.incorrect ? false : trainer.phase == .shown && !trainer.isPassed ? true : nil }

    /// The place in a tune where the next chord belongs.
    var now: Int? { trainer.phase == .shown || trainer.given != nil ? nil : trainer.reached }

    /// So many of the keys on the circle of fifths stand there as found.
    var found: Int { trainer.incorrect || trainer.isPassed ? 0 : trainer.done }

    /// The piano key of the right one of the answers in words, once it may be seen.
    var choice: Int? { isOpen ? trainer.question?.answer[0][0].key : nil }

    var prompt: String {
        guard let question = trainer.question else { return !settings[quiz: trainer.course.subject].list.isEmpty || settings[autoQuiz: trainer.course.subject] ? " " : "Nothing is chosen" }
        if trainer.isTurned { return "The notes are right, the lowest one is not" }
        let missing = trainer.given?.isIncomplete == true ? "Some notes were missing" : nil
        if trainer.given != nil, trainer.phase == .answering { return missing ?? " " }
        let check = settings[autoQuiz: trainer.course.subject] && trainer.course.isPlacing ? "\(trainer.course.placingText): " : ""
        if question.want != nil || question.part?.form == .listen { return check + recalled(question) }
        switch trainer.phase {
        // The tune's own chords stand above, unless the user found others.
        case .shown where question.tune != nil && (trainer.found.count != question.answer.count || trainer.found.map(\.name) == question.names): return question.tune!.title
        case .shown:
            // By ear the name of what is asked is told only once it was found.
            let says = isByEar && !isOpen || question.says.isEmpty || question.names == [question.says] ? nil : question.says, all = [missing, says].compactMap { $0 }
            return all.isEmpty ? " " : all.joined(separator: ": ")
        case .answering where question.tune != nil: return check + "Play any chord that fits: \(trainer.reached) of \(question.answer.count)"
        case .answering:
            let count = question.answer.count
            if question.hidesCount { return check + "Play the notes one after the other" + (trainer.reached == 0 ? "" : ": \(trainer.reached) so far") }
            switch question.fifths?.ask {
            case .find: return check + "Tap its place: no key shows where it stands"
            case .count: return check + "No key is a number: tap it" + (trainer.isTapped ? "" : ", or play its letter")
            case .other: return check + "Both are one key: tap the name" + (trainer.isTapped ? "" : ", or play its letter")
            default: break
            }
            if !question.choices.isEmpty { return check + (trainer.isTapped ? "Tap the answer" : "Tap the answer, or play its key") }
            if question.side != nil { return check + "Higher: any key to the right of it. Lower: any key to the left. The same: the same key" }
            return check + (count == 1 ? question.answer[0].count == 1 ? "Play the note" : question.kind == .interval ? "Play both notes" : "Play the chord"
                : "Play the \(count) \(question.answer.contains { $0.count > 1 } ? "chords" : question.kind == .voices ? "places" : "notes"): \(trainer.reached) of \(count)")
        case .told: return question.answer.count == 1 && question.answer[0].count == 1 ? "Play this note" : "Play these notes"
        case .stopped: return " "
        case .playing: return check.isEmpty ? " " : trainer.course.placingText
        }
    }

    /// What is played in one's own way: what to do, and what it lacked.
    private func recalled(_ question: Question) -> String {
        switch trainer.phase {
        case .stopped, .told: return " "
        case .playing: return question.part?.form == .listen ? "Listen to all of it, or play a key when that is enough" : "Listen"
        case .answering where trainer.verdict.isOpen: return " "
        case .answering where trainer.done > 0: return "It counts when the hands rest"
        case .answering: return question.task
        case .shown: return question.told(trainer.incorrect ? trainer.heard : nil)
        }
    }
}

extension Question {
    /// What to do with what is played in one's own way.
    var task: String {
        let hands = kind.base == .whole ? "" : " with both hands"
        return part?.isFromMemory == true ? "Play all of it from memory\(hands), \(way.map { String($0.prefix { $0 != "," }) } ?? "in \(key.name)")" : "Play it\(hands), in your own way"
    }

    /// What it was; of an answer that was not right, what it lacked.
    func told(_ heard: Recall.Heard?) -> String {
        guard let heard, let want else { return says.isEmpty ? " " : says }
        let missed = part.map { own in heard.lost.map { "\($0 + own.phrases.lowerBound + 1)" } } ?? []
        if !missed.isEmpty { return "Not found: phrase\(missed.count == 1 ? "" : "s") \(missed.prefix(6).joined(separator: ", "))\(missed.count > 6 ? " and more" : "")" }
        // Which ones is not told: their names would be the answer.
        if heard.off.count > want.spare { return "The tune is there. Chords without their bass note\(kind.base == .backed ? " or third" : ""): \(heard.off.count) of \(want.chords.count)" }
        if heard.share < Recall.bound(want.bars) { return "\(SkillReport.percent(heard.share)) of the tune was there, \(SkillReport.percent(Recall.bound(want.bars))) is enough" }
        if let few = heard.few { return "Too few notes of the upper line: \(few) of \(want.line.count)" }
        return 2 * heard.bare > want.chords.count ? "The tune and its bass are there. Chords with their third or seventh only in the tune: \(heard.bare) of \(want.chords.count)" : "The upper line is there, the bass is not"
    }
}

extension Question.Phrases {
    /// Which of them are asked for, and what of them.
    var words: String {
        let (first, last) = (phrases.lowerBound + 1, phrases.upperBound)
        if form == .listen { return "The whole tune" }
        let what = last - first + 1 == count && count > 1 ? "The whole tune" : first == last ? "Phrase \(first) of \(count)" : "Phrases \(first) to \(last) of \(count)"
        return what + (form == .bass ? ": its bass notes" : form == .chords ? ": its chords" : isFromMemory ? " from memory" : "")
    }
}

extension Example {
    /// What has a colour: not before the answer where that would tell it.
    func coloured(_ isOpen: Bool) -> Set<Int> { isOpen || !isSecret ? chosen : [] }
    /// What is not written yet.
    func covered(_ isOpen: Bool) -> Set<Int> { isOpen ? [] : hidden }
    /// What it is from stands there with the answer.
    func words(_ isOpen: Bool) -> String { isOpen ? title : " " }
}

extension PlayedAnswer.Note {
    /// "C4, wrong".
    var said: String { "\(Chord.name(written))\(written.step / 7)\(isRight.map { $0 ? ", right" : ", wrong" } ?? "")" }

    /// A chord that is right or wrong as one: "C E G, right".
    static func said(_ chord: [PlayedAnswer.Note]) -> String { "\(chord.map { Chord.name($0.written) }.joined(separator: " "))\(chord.first?.isRight.map { $0 ? ", right" : ", wrong" } ?? "")" }

    /// The heads of a chord stand closer than a finger is wide: the nearest one is meant, if the finger is on the notes at all.
    static func nearest(_ point: CGPoint, _ heads: [CGRect]) -> Int? {
        func far(_ box: CGRect) -> Double { hypot(box.midX - point.x, box.midY - point.y) }
        return heads.indices.min { far(heads[$0]) < far(heads[$1]) }.flatMap { far(heads[$0]) < 44 ? $0 : nil }
    }
}

extension Harmonising {
    /// Where the chords of the first `count` places stand that are on this line, from and to: one that goes on over its end is on both lines.
    func spans(on line: Piece.Line, _ count: Int) -> [(index: Int, from: Double, to: Double)] {
        places.indices.prefix(count).filter { places[$0].from < line.end && places[$0].to > line.start }
            .map { ($0, line.x(Double(max(line.start, places[$0].from))) - 0.8 * Drawing.space, line.x(Double(min(line.end, places[$0].to))) - 1.2 * Drawing.space) }
    }
}

extension Quiz {
    /// Whether this kind is asked for, turned round; and one item of it.
    mutating func turn(_ kind: Kind) { kinds.formSymmetricDifference([kind]) }
    mutating func turn(_ item: String) { chosen.formSymmetricDifference([item]) }

    /// The kinds that are asked for, in one line.
    var titles: String { Kind.all(in: place).filter(kinds.contains).map(\.title).joined(separator: ", ") }

    func items(_ kind: Kind) -> [String] { all.filter { Quiz.kind($0) == kind } }
    /// Only some of a kind are asked for: a button gives all of them back.
    func hasChosen(_ kind: Kind) -> Bool { !chosen.isDisjoint(with: items(kind)) }

    /// Of whole tunes: how many are chosen, and those in which the word stands, in the order in which they come.
    func chosenTunes(_ kind: Kind) -> String { hasChosen(kind) ? "\(chosen.intersection(items(kind)).count) chosen" : "All" }
    func tunes(_ kind: Kind, _ search: String) -> [(item: String, title: String, words: String)] {
        items(kind).compactMap { item in
            guard let tune = LeadBook.shared.named[Quiz.rest(item)] ?? Shift.tune(item), search.isEmpty || tune.title.localizedStandardContains(search) || tune.by.localizedStandardContains(search) else { return nil }
            return (item, tune.title, "\(tune.by.isEmpty ? "" : tune.by + ", ")\((kind.isShift ? Shift.song(item) : tune.song)?.count ?? 0) bars")
        }
    }

    /// Beside each other: long names need more room.
    static func columns(_ kind: Kind) -> Int { [.bass, .progression, .signature, .circle, .tones, .cadence, .familiar, .phrase, .row, .made, .leads, .home, .ending, .foreign, .moved].contains(kind) ? 2 : 4 }

    /// Of one item under the heading of its kind.
    static func title(_ item: String, _ kind: Kind) -> String {
        let name = Quiz.name(item) ?? item
        return kind == .bass ? name.replacingOccurrences(of: "Bass line of ", with: "") : kind == .melody ? name.replacingOccurrences(of: "Melodies, about", with: "About") : name
    }
}
