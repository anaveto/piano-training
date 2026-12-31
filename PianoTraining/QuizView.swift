import SwiftUI

/// Theory and Transposing by ear: the question, and what is asked. Notes and chords by ear and Playing by ear have the same questions on their pages.
struct QuizView: View {
    @State private var trainer: Asker
    @Stored var settings
    @State private var chooses = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        _trainer = State(initialValue: Asker(player, statistics, course))
    }

    var body: some View {
        TrainingView(title: trainer.course.subject.title, trainer: trainer, settings: $settings, isCovered: chooses,
                     isEmpty: !settings[autoQuiz: trainer.course.subject] && settings[quiz: trainer.course.subject].list.isEmpty, share: trainer.course.subject == .theory ? 0.2 : 0.29) {
            AskedView(trainer: trainer, settings: settings)
        } controls: {
            QuizSettings(settings: $settings, course: trainer.course, chooses: $chooses)
        }
        .sheet(isPresented: $chooses) { QuizChoice(settings: $settings, subject: trainer.course.subject, chooses: $chooses) }
    }
}

/// The page before Playing by ear: what is played back, and how strictly.
struct ByEarView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var chooses = false
    @State private var started = false
    @State private var byPedal = false
    @Stored var settings

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    /// More than melodies can come: whole tunes, or real pieces with both hands.
    private var hasTunes: Bool { (settings.autoByEar ? settings.byEar.path : settings.byEar.list).contains { Quiz.kind($0) != .melody } }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                ByEarStart(course: course, chooses: $chooses)
                if !statistics.allTime(.byEar).isEmpty {
                    Section("Errors by level") { ErrorsView(subject: .byEar, rows: settings.errors, color: settings.color(.wrong), showsProgress: $showsProgress).padding(.vertical, 6) }
                }
                ByEarBeat()
            }
            .font(.title3)
            StartButton(settings: settings, isDisabled: !settings.autoByEar && settings.byEar.list.isEmpty, isCovered: showsProgress || showsSettings || chooses, hearsAgain: settings.byEar.isFree) { (byPedal, started) = ($0, true) }
        }
        .onPaper()
        .navigationTitle(Subject.byEar.title)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) { course.adopt(settings) }
        .toolbar { AboutButton(.byEar, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsMenu(subject: course.subject) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .byEar, color: settings.color(.wrong)) }
        .sheet(isPresented: $chooses) { QuizChoice(settings: $settings, subject: .byEar, chooses: $chooses) }
        .navigationDestination(isPresented: $started) {
            let waiting = settings.waitForPedal && !byPedal
            if hasTunes { Same(HeardPage(player, statistics, course, settings, waiting: waiting)) } else { Same(SightReadingView(player, statistics, course, settings, waiting: waiting)) }
        }
        // Another training may have changed them since this page was made.
        .onAppear { course.adopt(settings) }
    }
}

/// What the start page of Playing by ear begins with.
struct ByEarStart: Rowed {
    let course: Course
    var chooses: Binding<Bool>?
    @Stored var settings

    var rows: some Part {
        Section {
            Toggle(.automatic, isOn: $settings.autoByEar).padding(.vertical, 6)
            When(settings.autoByEar, "Automatic") { OnStart { CourseView(course: course).padding(.vertical, 6) } }
            When(!settings.autoByEar, "Automatic", "off") {
                OnStart { LabeledContent("Levels and keys") { Button("Choose") { chooses?.wrappedValue = true }.buttonStyle(.borderless) }.padding(.vertical, 6) }
            }
            Toggle(.seeks, isOn: $settings.byEar.isFree).padding(.vertical, 6)
            Choice("Show the first note", "When the first note stands there before you play. At the very beginning: until your first phrase was right. After that only your ear helps.", Quiz.First.allCases, $settings.byEar.first, \.rawValue).padding(.vertical, 6)
            Toggle(Words.octave.name, "Only the octave that you heard is right. Off: any octave, as long as you stay in it.", isOn: $settings.byEar.exact).padding(.vertical, 6)
        } footer: { Text((settings.byEar.isFree ? "Listen, then find the same notes on the piano." : "Listen, then play the same in the same time.") + " The page shows only what you played, and whether it was right.") }
    }
}

/// The beat and the strictness on that page.
struct ByEarBeat: Rowed {
    @Stored var settings

    var rows: some Part {
        Section("Beat") {
            Tempo(.tempo, usual: nil, $settings.byEar.tempo, 30...240) { "\($0) quarter notes a minute" }.padding(.vertical, 6)
            When(!settings.byEar.isFree, "Free tempo", "off") { inTime }
        }
        When(!settings.byEar.isFree, "Free tempo", "off") {
            OnStart { Strictness(settings: $settings, subject: .byEar) }
        }
        OnStart { Section("Sheet music") { NoteColors(settings: $settings) } }
    }

    /// The ticks, how often it comes again, and the count between two.
    @Tree private var inTime: some Part {
            OnStart { Toggle(.earMetronome, isOn: $settings.earMetronome).padding(.vertical, 6) }
            OnStart { MetronomeBeatVolume().padding(.vertical, 6) }
            OnStart { MetronomeSubdivisionVolume().padding(.vertical, 6) }
            OnStart { SameSoundRow().padding(.vertical, 6) }
            OnStart { KeyboardBeatSoundRow().padding(.vertical, 6) }
            OnStart { KeyboardSubdivisionSoundRow().padding(.vertical, 6) }
            OnStart { IPadBeatSoundRow().padding(.vertical, 6) }
            OnStart { IPadSubdivisionSoundRow().padding(.vertical, 6) }
            OnStart { HiddenSoundsRow().padding(.vertical, 6) }
            OnStart { MetronomeListenTempoRow().padding(.vertical, 6) }
            OnStart { MetronomeListenTimeSignatureRow().padding(.vertical, 6) }
            OnStart { MetronomeListenRow().padding(.vertical, 6) }
            OnStart { OnceEach(settings: $settings) }
            OnStart { Waits(settings: $settings) }
    }
}

/// The page on which the questions are chosen.
struct QuizChoice: View {
    @Binding var settings: Settings
    let subject: Subject
    @Binding var chooses: Bool

    var body: some View {
        NavigationStack {
            QuizPicker(own: $settings[dynamicMember: \.[quiz: subject]]).navigationTitle(subject == .theory ? "What to ask" : "What to play back").toolbar { Button("Done") { chooses = false } }
        }
        .presentationSizing(.page)
    }
}

/// An answer as it was played. While the player says where it went wrong, a tap marks a note; then each one has the colour of the app's verdict, and behind what
/// was wrong stands what was asked for, without a colour.
struct PlayedView: View {
    let answer: PlayedAnswer
    let verdict: OwnVerdict
    let settings: Settings
    /// What the question shows before it.
    var first: [[Written]] = []
    var room: StaffLayout.Room?
    var signature = 0
    var clef: Clef?
    /// Of the size that is set.
    var share = 1.0
    static let ring = Color(hex: 0x4E7F98)

    private var staff: NotationView {
        NotationView(moments: first + answer.moments.map { $0.map(\.written) }, room: room, signature: signature, clef: clef, size: share * Double(settings.staffSize) / 100)
    }

    /// The notes that were played, each with the place of its head.
    private func heads(in area: CGSize) -> [(note: PlayedAnswer.Note, box: CGRect, space: Double)] {
        let (layout, scale, origin) = staff.placed(in: area)
        return zip(answer.moments, layout.heads.dropFirst(first.count)).flatMap { zip($0, $1) }.filter { $0.0.place != nil }.map { note, head in
            (note, CGRect(x: origin.x + head.minX * scale, y: origin.y + head.minY * scale, width: head.width * scale, height: head.height * scale), scale)
        }
    }

    var body: some View {
        staff
            .background {
                Canvas { context, area in
                    for (note, box, space) in heads(in: area) {
                        guard let isRight = note.isRight else { continue }
                        context.fill(Path(ellipseIn: box.insetBy(dx: -0.45 * space, dy: -0.1 * space)), with: .color(settings.color(isRight ? .right : .wrong)))
                    }
                }
            }
            .overlay {
                GeometryReader { area in
                    let heads = heads(in: area.size)
                    ZStack {
                        ForEach(heads.indices, id: \.self) { index in
                            let (note, box, space) = heads[index], half = max(9, 1.25 * space), isMarked = verdict.marks.contains(note.place!)
                            Circle().stroke(Self.ring, lineWidth: 2.5).opacity(isMarked ? 1 : 0)
                                .frame(width: 2 * half, height: 2 * half)
                                .accessibilityElement()
                                .accessibilityLabel("\(Chord.name(note.written))\(note.written.step / 7)\(note.isRight.map { $0 ? ", right" : ", wrong" } ?? "")")
                                .accessibilityAddTraits(isMarked ? [.isButton, .isSelected] : .isButton)
                                .position(x: box.midX, y: box.midY)
                        }
                    }
                    .frame(width: area.size.width, height: area.size.height)
                    .contentShape(.rect)
                    // The heads of a chord stand closer than a finger is wide: the nearest one is meant.
                    .onTapGesture { point in
                        func far(_ box: CGRect) -> Double { hypot(box.midX - point.x, box.midY - point.y) }
                        if let near = heads.min(by: { far($0.box) < far($1.box) }), far(near.box) < 44 { verdict.mark(near.note.place!) }
                    }
                }
            }
    }
}

struct AskedView: View {
    let trainer: Asker
    let settings: Settings
    @Environment(\.horizontalSizeClass) private var size

    var body: some View {
        // Where not everything has its full size, nothing is kept free for names and the loudspeaker stands beside the last button.
        ViewThatFits(in: .vertical) {
            arranged(isTight: false)
            if trainer.question?.example == nil { arranged(isTight: true) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func arranged(isTight: Bool) -> some View {
        VStack(spacing: isTight ? 8 : 14) {
            Text(title).font(.title.bold()).multilineTextAlignment(.center).lineLimit(size == .compact ? 2 : 1).minimumScaleFactor(0.6)
            if let name { Text(name).font(.title3).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6) }
            if let explained { Text(explained).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(4).minimumScaleFactor(0.7).frame(maxWidth: 820).padding(.horizontal, 20) }
            if let part = trainer.question?.part { PhrasesView(part: part, lost: trainer.heard.map { heard in heard.lost.map { $0 + part.phrases.lowerBound } } ?? [], color: settings.color(.wrong)) }
            // Of what is played by ear in one's own way nothing stands there: it would tell.
            if trainer.question?.kind.base == .hands { Spacer() } else if let question = trainer.question, let example = question.example {
                PassageLayout {
                    ExampleView(example: example, isOpen: isOpen)
                    if question.choices.isEmpty {
                        // Beside each other, so that the passage has the height that it needs for the width of the page.
                        HStack {
                            if !trainer.verdict.isOpen { again }
                            if let given = trainer.given { PlayedView(answer: given, verdict: trainer.verdict, settings: settings, room: room, share: 0.9).frame(minHeight: 44, idealHeight: 190, maxHeight: 190) } else {
                                NotationView(moments: shown, room: room, signature: 0, clef: nil, size: 0.9 * Double(settings.staffSize) / 100).frame(minHeight: 44, idealHeight: 190, maxHeight: 190)
                            }
                            if !trainer.verdict.isOpen { again.hidden() }
                        }
                    } else { ChoicesView(choices: question.choices, right: isOpen ? question.answer[0][0].key : nil, choose: trainer.choose) }
                }
            } else if let tune = trainer.question?.tune {
                TuneView(tune: tune, chords: trainer.chords(for: tune), now: trainer.phase == .shown || trainer.given != nil ? nil : trainer.reached, given: trainer.given, verdict: trainer.verdict, settings: settings).staffFirst()
            } else if let given = trainer.given {
                PlayedView(answer: given, verdict: trainer.verdict, settings: settings, first: before, room: room, signature: trainer.question?.signature ?? 0, clef: trainer.question?.clef).staffFirst()
            } else {
                NotationView(moments: shown, room: room, signature: trainer.question?.signature ?? 0, clef: trainer.question?.clef, size: Double(settings.staffSize) / 100, colors: colors).staffFirst()
            }
            if let figures = trainer.question?.figures { Text(figures).font(.system(size: 44, weight: .medium, design: .serif)) }
            // The chords by their places in the key, as far as they are found.
            if trainer.question?.names.isEmpty == false || !isTight && trainer.question?.example == nil { Text(names).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.4) }
            // While the player's own verdict is asked for, its room belongs to the notes.
            let isHeard = !trainer.verdict.isOpen && (trainer.course.subject != .theory || trainer.question?.tune != nil || trainer.question?.example != nil && trainer.question?.choices.isEmpty == false)
            if isHeard, !isTight { again }
            Prompt(prompt, trainer.incorrect ? false : trainer.phase == .shown && !trainer.isPassed ? true : nil, isCheckUp: trainer.isCheckUp, isOpen: trainer.isOpen, pass: trainer.pass, skip: trainer.skip, replay: isHeard && isTight ? { trainer.replay() } : nil)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var again: some View { AgainButton(action: trainer.replay) }

    private var isOpen: Bool { trainer.isAnswerShown }
    private var isByEar: Bool { trainer.course.subject != .theory }

    /// What the words and signs of the question mean: with what is new, and with the answer after a wrong one. In a check-up they are what is asked.
    private var explained: String? {
        let course = trainer.course
        guard let question = trainer.question, trainer.isNamed || trainer.helps || !isByEar && (trainer.incorrect || trainer.isPassed) && trainer.phase == .shown, !(settings[autoQuiz: course.subject] && course.isPlacing) else { return nil }
        return Quiz.explained(question.item)
    }

    /// The kind, and the key where the answer goes by it.
    private var title: String {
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
    private var name: String? {
        guard let question = trainer.question, question.heardIn != nil || question.isAgain, question.part != nil || question.kind == .familiar || trainer.isNew else { return nil }
        return (trainer.isNew ? "New: " : "") + (question.part.map { "“\($0.title)”" } ?? trainer.course.name(question.item))
    }

    /// The note from which the answer goes, where it is no part of it.
    private var before: [[Written]] { trainer.question.map { $0.side != nil || $0.kind == .above ? $0.given : [] } ?? [] }

    private var shown: [[Written]] {
        guard let question = trainer.question else { return [] }
        // After what is given all that was played.
        if isByEar { return question.given + trainer.tried.map { $0.map { question.key.written($0.key).note } } }
        if question.side != nil { return question.given + (isOpen ? question.answer : []) }
        return isOpen ? question.answer : trainer.done >= question.given.count ? Array(question.answer.prefix(trainer.done)) : question.given
    }

    private var colors: [[Color]] { !isByEar ? [] : (trainer.question?.given ?? []).map { $0.map { _ in .primary } } + trainer.tried.map { $0.map { settings.color($0.isRight ? .right : .wrong) } } }

    /// The staves for the whole answer, so that they stay while it grows.
    private var room: StaffLayout.Room {
        // On one staff the room is that of the staff and of the ledger lines next to it.
        if let clef = trainer.question?.clef, let step = trainer.question?.answer[0][0].step { return .init(steps: min(clef.bottom - 4, step)...max(clef.bottom + 12, step), count: 1) }
        let steps = (trainer.question?.answer.joined().map(\.step) ?? []) + (isByEar ? shown.joined().map(\.step) : []), count = trainer.question.map { max($0.hidesCount ? 9 : 1, $0.answer.count + (isByEar ? $0.given.count : $0.side == nil ? 0 : 1)) } ?? 1
        return .init(steps: min(28, steps.min() ?? 28)...max(38, steps.max() ?? 38), count: count, chords: trainer.question?.answer.contains { $0.count > 1 } == true)
    }

    private var names: String {
        guard let question = trainer.question, !question.names.isEmpty else { return " " }
        // For a tune the user's own chords; after wrong ones the next of the tune's, and all of them where nobody found them.
        if question.tune != nil, trainer.phase != .shown || trainer.given != nil || trainer.found.count == question.answer.count {
            let own = question.names.indices.map(trainer.name), next = trainer.isTold ? own.firstIndex(of: nil) : trainer.reached
            return own.indices.map { own[$0] ?? (trainer.phase == .shown || trainer.helps && $0 == next ? "(\(question.names[$0]))" : "·") }.joined(separator: "   ")
        }
        return question.names.enumerated().map { isOpen || !isByEar && $0.offset < trainer.done ? $0.element : question.names.count > 1 ? "·" : " " }.joined(separator: "   ")
    }

    private var prompt: String {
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
            if !question.choices.isEmpty { return check + (trainer.isTapped ? "Tap the answer" : "Tap the answer, or play its key") }
            if question.side != nil { return check + "Higher: any key to the right of it. Lower: any key to the left. The same: the same key" }
            return check + (count == 1 ? question.answer[0].count == 1 ? "Play the note" : question.kind == .interval ? "Play both notes" : "Play the chord"
                : "Play the \(count) \(question.answer.contains { $0.count > 1 } ? "chords" : question.kind == .voices ? "places" : "notes"): \(trainer.reached) of \(count)")
        case .stopped: return " "
        case .playing: return check.isEmpty ? " " : trainer.course.placingText
        }
    }
}

extension AskedView {
    /// What is played in one's own way: what to do, and what it lacked.
    private func recalled(_ question: Question) -> String {
        let hands = question.kind.base == .whole ? "" : " with both hands"
        switch trainer.phase {
        case .stopped: return " "
        case .playing: return question.part?.form == .listen ? "Listen to all of it, or play a key when that is enough" : "Listen"
        case .answering where trainer.verdict.isOpen: return " "
        case .answering where trainer.done > 0: return "It counts when the hands rest"
        case .answering: return question.part?.isFromMemory == true ? "Play all of it from memory\(hands), \(question.way.map { String($0.prefix { $0 != "," }) } ?? "in \(question.key.name)")" : "Play it\(question.kind.base == .hands ? " with both hands" : hands), in your own way"
        case .shown:
            guard trainer.incorrect, let heard = trainer.heard, let want = question.want else { return question.says.isEmpty ? " " : question.says }
            let part = question.part, lost = heard.lost.map { "\($0 + 1 + (part?.phrases.lowerBound ?? 0))" }
            if part != nil, !lost.isEmpty { return "Not found: phrase\(lost.count == 1 ? "" : "s") \(lost.prefix(6).joined(separator: ", "))\(lost.count > 6 ? " and more" : "")" }
            // Which ones is not told: their names would be the answer.
            if 4 * heard.off.count > want.chords.count { return "The tune is there. Chords without their bass note\(question.kind.base == .backed ? " or third" : ""): \(heard.off.count) of \(want.chords.count)" }
            return heard.share < Recall.bound(want.bars) ? "\(SkillReport.percent(heard.share)) of the tune was there, \(SkillReport.percent(Recall.bound(want.bars))) is enough" : "The upper line is there, the bass is not"
        }
    }
}

/// The phrases of a tune, those that are asked for now in colour, and what they are.
struct PhrasesView: View {
    let part: Question.Phrases
    let lost: [Int], color: Color

    var body: some View {
        VStack(spacing: 8) {
            Text(name).font(.title3).foregroundStyle(.secondary)
            HStack(spacing: part.count > 40 ? 2 : 5) {
                ForEach(0..<part.count, id: \.self) { number in
                    Capsule().fill(lost.contains(number) ? color : part.phrases.contains(number) ? Color.accentColor : Color.track).frame(maxWidth: 44).frame(height: 8)
                }
            }
            .frame(maxWidth: 820).padding(.horizontal, 20)
            .accessibilityHidden(true)
        }
    }

    private var name: String {
        let (first, last) = (part.phrases.lowerBound + 1, part.phrases.upperBound)
        if part.form == .listen { return "The whole tune" }
        let what = last - first + 1 == part.count && part.count > 1 ? "The whole tune" : first == last ? "Phrase \(first) of \(part.count)" : "Phrases \(first) to \(last) of \(part.count)"
        return what + (part.form == .bass ? ": its bass notes" : part.form == .chords ? ": its chords" : part.isFromMemory ? " from memory" : "")
    }
}

/// A passage and what is below it: in a small window the passage keeps the height in which it can be read, and what is below gives way as far as it can.
private struct PassageLayout: Layout {
    /// As wide as this the notes are large enough, where the window has the room.
    static let least = 640.0, space = 14.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions(by: CGSize(width: Self.least, height: 300)) }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        func height(_ index: Int, _ width: Double, _ height: CGFloat?) -> Double { subviews[index].sizeThatFits(ProposedViewSize(width: width, height: height)).height }
        let passage = height(0, min(bounds.width, Self.least), nil), usual = height(1, bounds.width, nil), least = height(1, bounds.width, 0)
        let below = max(least, min(usual, bounds.height - Self.space - passage)), above = max(0, bounds.height - Self.space - below)
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: above))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + above + Self.space), proposal: ProposedViewSize(width: bounds.width, height: below))
    }
}

/// A passage of a real piece, with the notes that are asked for in colour. What it is from stands there with the answer.
struct ExampleView: View {
    let example: Example
    let isOpen: Bool
    /// Made once for each passage.
    @State private var plate: Plate?

    var body: some View {
        VStack(spacing: 8) {
            if let plate {
                // All lines have the same size, however high each one is.
                VStack(spacing: 0) {
                    ForEach(plate.engraving.lines.indices, id: \.self) { SheetLine(plate: plate, number: $0, chosen: isOpen || !example.isSecret ? example.chosen : [], hidden: isOpen ? [] : example.hidden) }
                }
                .aspectRatio(SheetLine.width / Double(plate.engraving.piece.lines.reduce(0) { $0 + $1.height }), contentMode: .fit)
            }
            Text(isOpen ? example.title : " ").font(.callout).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: "\(example.id) \(example.key.rawValue) \(example.marked?.lowerBound ?? 0) \(isOpen)", initial: true) { plate = (isOpen ? example.open ?? example.piece : example.piece).map { Plate($0, without: isOpen ? [] : example.hidden) } }
    }
}

/// Answers in words, each with the piano key that stands for it.
struct ChoicesView: View {
    let choices: [String]
    /// The key of the right one, once it may be seen.
    let right: Int?
    let choose: (Int) -> Void
    @Environment(\.horizontalSizeClass) private var size

    var body: some View {
        // In a small window five answers beside each other need all of its width.
        let isNarrow = size == .compact
        HStack(spacing: isNarrow ? 4 : 10) {
            ForEach(choices.indices, id: \.self) { number in
                Button { choose(number) } label: {
                    VStack(spacing: 4) {
                        Text(choices[number]).font(.title3.weight(.medium)).multilineTextAlignment(.center).lineLimit(4).minimumScaleFactor(0.7)
                        Text(["C", "D", "E", "F", "G"][number]).font(.headline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 72).padding(.horizontal, isNarrow ? 2 : 6)
                    .background(right == Question.keys[number] ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.12), in: .rect(cornerRadius: 12)).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, isNarrow ? 4 : 20)
    }
}

/// A tune with the chords that were found for it, or played. The bar stands where the next one belongs. While the player says where it went wrong, a tap
/// marks a chord; then each one has the colour of the app's verdict.
struct TuneView: View {
    let tune: Harmonising
    let chords: [[Written]]
    let now: Int?
    var given: PlayedAnswer?
    let verdict: OwnVerdict
    let settings: Settings
    @State private var plate: Plate?

    var body: some View {
        VStack(spacing: 8) {
            if let plate {
                ForEach(plate.engraving.lines.indices, id: \.self) { number in
                    SheetLine(plate: plate, number: number, position: now.map { now in { _ in tune.places.indices.contains(now) ? Double(tune.places[now].from) : nil } })
                        .allowsHitTesting(false).accessibilityHidden(true)
                        .background { if let given { marks(given, plate.engraving.piece.lines[number]) } }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: given == nil ? .ignore : .contain)
        .accessibilityLabel("Sheet music")
        .task(id: "\(tune.title) \(tune.key.rawValue) \(tune.line.map(\.key)) \(chords)") {
            let sheet = tune.sheet(chords)
            let made = await Task.detached(priority: .userInitiated) { () -> Plate? in
                do { return try Plate(sheet) } catch {
                    log.error("not drawn: \(sheet.title), \(sheet.bars.count) bars: \(error)")
                    return nil
                }
            }.value
            if !Task.isCancelled { plate = made }
        }
    }

    /// Behind the notes of the lower staff, one place for each chord on this line.
    private func marks(_ given: PlayedAnswer, _ line: Piece.Line) -> some View {
        GeometryReader { area in
            let scale = area.size.width / SheetLine.width, top = (Double(line.staves[1]) - 2 * Drawing.space) * scale, height = 8 * Drawing.space * scale
            ForEach(given.moments.indices.filter { tune.places[$0].from < line.end && tune.places[$0].to > line.start }, id: \.self) { index in
                let notes = given.moments[index], own = notes.first, isMarked = own?.place.map(verdict.marks.contains) == true
                let from = line.x(Double(max(line.start, tune.places[index].from))) - 0.8 * Drawing.space, to = line.x(Double(min(line.end, tune.places[index].to))) - 1.2 * Drawing.space
                RoundedRectangle(cornerRadius: 8).fill(own?.isRight.map { settings.color($0 ? .right : .wrong) } ?? .clear)
                    .overlay { if isMarked { RoundedRectangle(cornerRadius: 8).strokeBorder(PlayedView.ring, lineWidth: 2.5) } }
                    .contentShape(.rect)
                    .frame(width: max(0, to - from) * scale, height: height)
                    .onTapGesture { if let place = own?.place { verdict.mark(place) } }
                    .accessibilityElement()
                    .accessibilityLabel("\(notes.map { Chord.name($0.written) }.joined(separator: " "))\(own?.isRight.map { $0 ? ", right" : ", wrong" } ?? "")")
                    .accessibilityAddTraits(isMarked ? [.isButton, .isSelected] : .isButton)
                    .position(x: (Drawing.margin + (from + to) / 2) * scale, y: top + height / 2)
            }
        }
    }
}

struct QuizSettings: View {
    @Binding var settings: Settings
    let course: Course
    @Binding var chooses: Bool
    private var automatic: Binding<Bool> { $settings[dynamicMember: \.[autoQuiz: course.subject]] }

    var body: some View {
        Toggle(.automatic, isOn: automatic)
        QuizRows(settings: $settings, subject: course.subject, course: course, chooses: $chooses)
    }
}

/// How they are asked, and by hand what is.
struct QuizRows: View {
    @Binding var settings: Settings
    let subject: Subject
    /// Where it stands is shown here.
    var course: Course?
    @Binding var chooses: Bool
    private var kinds: [Quiz.Kind] { Quiz.Kind.all(in: settings[quiz: subject].place) }

    var body: some View {
        Pair { QuizAsks(subject: subject) }
        if settings[autoQuiz: subject] { if let course { CourseView(course: course) } } else {
            HStack {
                Text(kinds.filter(settings[quiz: subject].kinds.contains).map(\.title).joined(separator: ", ")).lineLimit(1).minimumScaleFactor(0.6)
                Spacer()
                Button("Choose") { chooses = true }
            }
        }
        Pair { QuizAnswers(subject: subject) }
    }
}

/// The time of these questions.
struct QuizAsks: Rowed {
    @Stored var settings
    let subject: Subject
    private var own: Binding<Quiz> { $settings[dynamicMember: \.[quiz: subject]] }

    var rows: some Part {
            Tempo(.tempo, usual: nil, own.tempo, 30...240) { "\($0)" }
            Seconds(.pause, usual: Settings.first[quiz: subject].spacing, own.spacing, least: 0)
            Only(subject == .notes) {
                Toggle(.seeks, isOn: own.isFree)
                When(!own.wrappedValue.isFree, "Free tempo", "off") { Toggle(.earMetronome, isOn: $settings.earMetronome) }
            }
        
    }
}

/// What follows an answer.
struct QuizAnswers: Rowed {
    @Stored var settings
    let subject: Subject
    private var own: Binding<Quiz> { $settings[dynamicMember: \.[quiz: subject]] }

    var rows: some Part {
            Toggle(.playAnswer, isOn: own.repeats)
            Toggle(subject == .theory ? .showAnswer : .tellAnswer, isOn: own.shows)
        
    }
}

/// Which kinds, in which keys; `limits`: for the automatic mode, without the single items.
struct QuizPicker: View {
    @Binding var own: Quiz
    var limits = false
    private var kinds: [Quiz.Kind] { Quiz.Kind.all(in: own.place) }

    /// What a search finds here: the kinds, the keys, and the single items of the chosen kinds.
    static func nodes(_ own: Quiz, limits: Bool = true) -> [Leaf] {
        Quiz.Kind.all(in: own.place).map { Leaf(Words($0.title, $0.details)) } + SightKeyPicker(keys: .constant([])).nodes
            + (own.place == .shift ? [Leaf("Keys to hear it in"), Leaf("How far", also: (1...6).map { Options.distances[$0] })] : []) + (limits || !own.kinds.contains(where: \.isWhole) ? [] : [Leaf("Begin with", also: Quiz.Begin.allCases.map(\.rawValue))])
            + (limits ? [] : own.all.filter { Quiz.kind($0).map(own.kinds.contains) == true }.map { Leaf(Quiz.name($0) ?? $0) })
    }

    var body: some View {
        PaperForm {
            Section {
                ForEach(kinds) { kind in
                    Toggle(kind.title, kind.details, isOn: Binding { own.kinds.contains(kind) } set: { _ in own.kinds.formSymmetricDifference([kind]) }).spot(kind.title)
                }
            } header: { Text("Kinds") } footer: { if !limits { Text("Everything of each kind is asked, or only what you choose below.") } }
            Section(own.place == .shift ? "Keys to play in" : "Keys") { SightKeyPicker(keys: $own.keys) }
            if own.place == .shift { heard }
            if own.place == .theory { Section { NavigationLink("The signs of a score and what they mean") { Same(SignsPage()) } } }
            if !limits { ForEach(kinds.filter(own.kinds.contains)) { kind in items(kind) } }
        }
        .font(.title3)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func items(_ kind: Quiz.Kind) -> some View {
        if kind.isWhole { return AnyView(tunes(kind)) }
        return AnyView(single(kind))
    }

    /// Hundreds: a list by itself, with a search.
    private func tunes(_ kind: Quiz.Kind) -> some View {
        let all = own.all.filter { Quiz.kind($0) == kind }, chosen = own.chosen.intersection(all).count
        return Section(kind.title) {
            NavigationLink { Same(WholeTunesPage(own: $own, kind: kind, all: all)) } label: { LabeledContent("Tunes", value: chosen == 0 ? "All" : "\(chosen) chosen") }
            Choice("Begin with", "With which step a tune begins; the others follow. “Where it was left”: it is built up from its first phrase to all of it, over several days.",
                   Quiz.Begin.allCases.filter { $0 != .listen || [.whole, .memory, .bassed, .song].contains(kind) }, Binding { own.begin(kind.rawValue) } set: { own.begins[kind.rawValue] = $0 }, \.rawValue).spot("Begin with")
        }
    }

    /// Transposing by ear: where it sounds first.
    @ViewBuilder private var heard: some View {
        Section {
            SightKeyPicker(keys: $own.heardKeys).spot("Keys to hear it in")
        } header: { Text("Keys to hear it in") } footer: { Text("With none ticked the app chooses. A tune that you know by ear is heard in the key in which you learned it.") }
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], spacing: 8) {
                ForEach(1...6, id: \.self) { far in
                    let name = Options.distances[far]
                    Chip(title: name.prefix(1).uppercased() + name.dropFirst(), on: own.far.contains(far)) { own.far.formSymmetricDifference([far]) }
                }
            }
            .padding(.vertical, 6).spot("How far")
        } header: { Text("How far") } footer: { Text("Up or down, the nearer way. With none ticked: any distance. Where no two of the keys that you ticked are so far apart, the keys count.") }
        .buttonStyle(.borderless)
    }

    private func single(_ kind: Quiz.Kind) -> some View {
        let all = own.all.filter { Quiz.kind($0) == kind }, columns = [.bass, .progression, .signature, .tones, .cadence, .familiar, .phrase, .row, .made, .leads, .home, .ending, .foreign, .moved].contains(kind) ? 2 : 4
        return Section {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 6) {
                ForEach(all, id: \.self) { item in
                    Chip(title: title(item, kind), on: own.chosen.contains(item)) { own.chosen.formSymmetricDifference([item]) }.spot(Quiz.name(item) ?? item)
                }
            }
            .padding(.vertical, 4)
        } header: {
            HStack {
                Text(kind.title)
                Spacer()
                if !own.chosen.isDisjoint(with: all) {
                    Button("All of them") { own.chosen.subtract(all) }.textCase(nil).accessibilityLabel("\(kind.title), all of them")
                } else { Text("All").textCase(nil) }
            }
        }
        .buttonStyle(.borderless)
    }

    private func title(_ item: String, _ kind: Quiz.Kind) -> String {
        let name = Quiz.name(item) ?? item
        return kind == .bass ? name.replacingOccurrences(of: "Bass line of ", with: "") : kind == .melody ? name.replacingOccurrences(of: "Melodies, about", with: "About") : name
    }
}

/// Which whole tunes come, the easy ones first; all where none is chosen.
struct WholeTunesPage: OpenPage {
    @Binding var own: Quiz
    let kind: Quiz.Kind
    let all: [String]
    nonisolated var page: String { kind.rawValue }
    @State private var search = ""

    var body: some View {
        let tunes = all.compactMap { item in (LeadBook.shared.named[Quiz.rest(item)] ?? Shift.tune(item)).map { (item: item, tune: $0) } }
        let found = tunes.filter { search.isEmpty || $0.tune.title.localizedStandardContains(search) || $0.tune.by.localizedStandardContains(search) }
        PaperList {
            Section {
                if !own.chosen.isDisjoint(with: all) { Button("Choose none, so that all come") { own.chosen.subtract(all) }.padding(.vertical, 6) }
                ForEach(found, id: \.item) { item, tune in
                    Button { own.chosen.formSymmetricDifference([item]) } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(tune.title).foregroundStyle(Color.primary)
                                Text("\(tune.by.isEmpty ? "" : tune.by + ", ")\((kind.isShift ? Shift.song(item) : tune.song)?.count ?? 0) bars").font(.callout).foregroundStyle(Color.secondary)
                            }
                            Spacer()
                            if own.chosen.contains(item) { Image(systemName: "checkmark").bold() }
                        }
                    }
                    .accessibilityAddTraits(own.chosen.contains(item) ? .isSelected : [])
                }
            } header: { Text("\(found.count) tune\(found.count == 1 ? "" : "s"), the easy ones first") }
        }
        .font(.title3)
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Title or composer")
    }
}
