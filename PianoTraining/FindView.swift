import SwiftUI

#if !RULES
/// Finding mistakes: the music, which of two versions is wrong or whether the only one is, and then where and what it is.
struct FindView: View {
    @State private var finder: MistakeFinder
    @Stored var settings
    @State private var chooses = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { _finder = State(initialValue: MistakeFinder(player, statistics, course)) }

    var body: some View {
        TrainingView(title: Subject.mistakes.title, trainer: finder, settings: $settings, isCovered: chooses, isEmpty: !settings.autoFinding && settings.finding.isEmpty, share: 0.3, isBroad: true) {
            FoundView(finder: finder, settings: settings)
        } controls: {
            FindRows(course: finder.course, chooses: $chooses)
        }
        .sheet(isPresented: $chooses) {
            NavigationStack { FindPicker(own: $settings.finding).navigationTitle("What to find").toolbar { Button("Done") { chooses = false } } }.presentationSizing(.page)
        }
    }
}

/// How the questions come, and by hand which.
private struct FindRows: View {
    @Stored var settings
    let course: Course
    @Binding var chooses: Bool
    private var chosen: String {
        let own = settings.finding, steps = Finding.Step.allCases.filter { own.chosen.contains($0.rawValue) }.map(\.name), kinds = Finding.Kind.allCases.filter { own.kinds.contains($0.rawValue) }.map(\.name)
        return ((steps.isEmpty ? ["All steps"] : steps) + kinds).joined(separator: ", ")
    }

    var body: some View {
        Toggle(.automatic, isOn: $settings.autoFinding)
        Pair { FindingAsks() }
        if settings.autoFinding { CourseView(course: course) } else {
            HStack {
                Text(chosen).lineLimit(1).minimumScaleFactor(0.6)
                Spacer()
                Button("Choose") { chooses = true }
            }
        }
    }
}

#endif

/// How fast the music is, and how long the answer stays.
struct FindingAsks: Rowed {
    @Stored var settings

    var rows: some Part {
        Tempo(.tempo, usual: nil, $settings.finding.tempo, 40...160) { "\($0) quarter notes a minute" }
        Seconds(.pause, usual: Settings.first.finding.spacing, $settings.finding.spacing, least: 0.5)
    }
}

/// By hand: the steps, the kinds of mistakes, and the music.
struct FindPicker: View {
    @Binding var own: Finding
    private static let most = Words("Bars at most", "The easy steps have two bars, the others four.")
    static var nodes: [Leaf] { Finding.Step.allCases.map { Leaf($0.name) } + Finding.Kind.allCases.map { Leaf($0.name) } + [Leaf(.levels), Leaf(most)] + SightKeyPicker(keys: .constant([])).nodes }

    #if !RULES
    var body: some View {
        PaperForm {
            Section { chips(Finding.Step.allCases.map { ($0.rawValue, $0.name) }, $own.chosen) } header: { Text("Steps") } footer: { Text("With none chosen all of them come.") }
            Section { chips(Finding.Kind.allCases.map { ($0.rawValue, $0.name) }, $own.kinds) } header: { Text("Kinds of mistakes") } footer: {
                Text("With none chosen each step has its own. Else each step asks for those that it can have, and “\(Finding.Step.own.name)” comes only if it is chosen above.")
            }
            Section("Music") {
                Levels(.levels, .reading, $own.levelLow, $own.levelHigh).padding(.vertical, 6).spot(Words.levels.name)
                Number(Self.most, usual: nil, $own.bars, 0...4) { $0 == 0 ? "as the step has them" : counted($0, "bar") }.padding(.vertical, 6).spot(Self.most.name)
            }
            Section { SightKeyPicker(keys: $own.keys) } header: { Text("Keys") } footer: { Text("With all of them the music comes in the key it is written in.") }
        }
        .font(.title3)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func chips(_ all: [(id: String, name: String)], _ chosen: Binding<Set<String>>) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 6)], spacing: 6) {
            ForEach(all, id: \.id) { one in Chip(title: one.name, on: chosen.wrappedValue.contains(one.id)) { chosen.wrappedValue.formSymmetricDifference([one.id]) }.spot(one.name) }
        }
        .padding(.vertical, 4)
    }
    #endif
}

#if !RULES
struct FoundView: View {
    @Environment(\.sign) private var sign
    let finder: MistakeFinder, settings: Settings
    /// Made once for each question.
    @State private var plate: Plate?

    var body: some View {
        VStack(spacing: 14) {
            Text(title).font(.title.bold()).lineLimit(1).minimumScaleFactor(0.6)
            VStack(spacing: 8) {
                if isHidden { Image(systemName: "ear").font(.system(size: 64)).foregroundStyle(.secondary).accessibilityLabel("The page is hidden") } else if let plate {
                    ForEach(plate.engraving.lines.indices, id: \.self) { number in
                        SheetLine(plate: plate, number: number).overlay { RingsView(finder: finder, settings: settings, plate: plate, number: number) }
                    }
                    Text(finder.isOpen ? finder.question?.title ?? " " : " ").font(.callout).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.82)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            buttons.frame(minHeight: 104).opacity(sign == nil ? 1 : 0).accessibilityHidden(sign != nil)
            Prompt(prompt, finder.isCorrect, isCheckUp: finder.isCheckUp, isOpen: finder.canPass, pass: finder.pass, skip: finder.skip)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: finder.question.map { "\($0.id) \($0.item) \($0.hidden.count)" }, initial: true) { plate = finder.question.map { Plate($0.piece, without: $0.hidden) } }
    }

    /// By ear alone, until something is to be pointed out.
    private var isHidden: Bool { finder.step == .heart && finder.version == nil && !finder.isOpen }

    // MARK: The buttons, in one place

    @ViewBuilder private var buttons: some View {
        if let question = finder.question, finder.phase != .stopped {
            HStack(spacing: 16) {
                if finder.isMarking {
                    if question.step != .own { ActButton("Back", .left, settings, action: finder.back) }
                    if question.step.asksKind { kinds }
                    // Of two versions one has one mistake: there the last word is enough, unless a key left the place open.
                    if !question.step.isPair || finder.isWhole { Button("Confirm", action: finder.confirm).font(.title3.bold()).buttonStyle(.main).disabled(!finder.isWhole) }
                } else if finder.isOpen { again } else {
                    ActButton(question.step.isPair ? "First" : "Incorrect", .left, settings) { finder.choose(0) }
                    again
                    ActButton(question.step.isPair ? "Second" : "Correct", .right, settings) { finder.choose(1) }
                }
            }
        } else { Color.clear }
    }

    private var again: some View {
        Button(action: finder.replay) { Image(systemName: "speaker.wave.2.fill").font(.system(size: 30)).frame(width: 88, height: 48).contentShape(.rect) }
            .buttonStyle(.plain).accessibilityLabel("Play again").opacity(finder.isNew ? 0 : 1)
    }

    private var kinds: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 124), spacing: 8)], spacing: 8) {
            ForEach(finder.kinds, id: \.self) { kind in
                Chip(title: kind.name, on: finder.marks.last?.kind == kind) { finder.take(kind) }
                    .overlay { if finder.pointed == kind { RoundedRectangle(cornerRadius: 8).strokeBorder(MarksView.color, lineWidth: 3) } }
            }
        }
        .font(.title3)
    }

    // MARK: Words

    private var title: String {
        guard let question = finder.question else { return " " }
        if finder.isNew { return "New: \(Finding.name(question.item) ?? "")" }
        switch question.step {
        case .which: return "Which one is wrong?"
        case .place: return "Which one is wrong, and where?"
        case .what, .hands, .played, .hard: return "Which one is wrong, where, and what is it?"
        case .alone: return "Is it right? If not: where, and what is it?"
        case .heart: return "Is it as it is written?"
        case .own: return "You played this yourself. What went wrong?"
        }
    }

    private var prompt: String {
        guard let question = finder.question else {
            if !settings.autoFinding, settings.finding.isEmpty { return "Nothing is chosen" }
            guard finder.phase == .stopped, finder.isWithout else { return " " }
            return settings.autoFinding || settings.finding.list == [Finding.own] ? "Nothing that you played is there to be found" : "There is no music with that"
        }
        let step = question.step, check = settings.autoFinding && finder.course.isPlacing ? "\(finder.course.placingText): " : ""
        if finder.phase == .shown { return answer(question) + (finder.wanted == nil || finder.isNew ? "" : finder.isFixed ? ". That is it" : ". Play the beat as it is written") }
        if finder.isNew { return answer(question) }
        if finder.phase == .stopped { return " " }
        if finder.isMarking {
            if !step.asksKind { return check + (finder.isWhole ? "The same key again: its next place" : "Tap the note, or play its key") }
            guard let mark = finder.marks.last else { return check + "Tap the note or play its key, and say what it is" }
            if mark.kind == nil { return check + "What is it?" }
            if mark.place == nil, mark.kind?.hasPlace == true { return check + "Where is it?" }
            return check + (step.isPair ? "The same key again: its next place" : "\(counted(finder.marks.count, "mistake")) marked. Is there one more?")
        }
        switch finder.sounding {
        case 0? where step.isPair: return check + "The first one"
        case 1? where step.isPair: return check + "The second one"
        case 0? where step == .heart: return check + "As it is written"
        case 1?: return check + "Is this the same?"
        case nil: return check + (step.isPair ? "Which one is wrong?" : "Is it right?")
        default: return check + "Listen"
        }
    }

    /// "The second one. Bar 2: F♯ was missing".
    private func answer(_ question: Slipped) -> String {
        let bars = question.mistakes.map { mistake -> String in
            guard mistake.kind.hasPlace else { return mistake.words }
            let bar = question.piece.part(of: mistake.tick).bar + (question.piece.upbeat == 0 ? 1 : 0)
            return (bar == 0 ? "Before bar 1" : "Bar \(bar)") + ": " + mistake.words
        }
        let which = question.step.isPair ? [question.wrong == 0 ? "The first one" : "The second one"] : []
        return question.mistakes.isEmpty ? "Nothing was wrong" : (which + bars).joined(separator: ". ")
    }
}

/// What the player pointed out on a line of the music, and with the answer where it was. A tap takes the note that is nearest.
private struct RingsView: View {
    let finder: MistakeFinder, settings: Settings, plate: Plate, number: Int
    private var heads: [Int: (x: Double, y: Double)] { plate.drawings[number].heads }
    private var marked: [Int] { finder.marks.compactMap(\.place?.note).filter { heads[$0] != nil } }

    var body: some View {
        GeometryReader { area in
            let scale = area.size.width / SheetLine.width
            Canvas { context, _ in
                for note in marked { ring(note, 1.25, MarksView.color, scale, context) }
                if finder.isOpen { for note in (finder.question?.mistakes ?? []).compactMap(\.note) { ring(note, 1.7, settings.color(.wrong), scale, context) } }
            }
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { tap($0.location, scale) }, isEnabled: finder.isMarking && finder.step?.asksPlace == true)
        }
        .accessibilityElement()
        .accessibilityLabel("Marked")
        .accessibilityValue("\(marked.count)")
    }

    private func place(_ note: Int, _ scale: Double) -> CGPoint? { heads[note].map { CGPoint(x: (Drawing.margin + $0.x) * scale, y: $0.y * scale) } }

    private func ring(_ note: Int, _ size: Double, _ color: Color, _ scale: Double, _ context: GraphicsContext) {
        guard let at = place(note, scale) else { return }
        let half = max(9, size * Drawing.space * scale)
        context.stroke(Path(ellipseIn: CGRect(x: at.x - half, y: at.y - half, width: 2 * half, height: 2 * half)), with: .color(color), lineWidth: 2.5)
    }

    private func tap(_ point: CGPoint, _ scale: Double) {
        guard let question = finder.question else { return }
        let notes = question.piece.notes
        func far(_ note: Int) -> Double { place(note, scale).map { hypot($0.x - point.x, $0.y - point.y) } ?? .infinity }
        let open = heads.keys.filter { notes[$0].key > 0 && notes[$0].end > notes[$0].start && !question.hidden.contains($0) }
        guard let best = open.min(by: { far($0) < far($1) }), far(best) < max(32, 3 * Drawing.space * scale) else { return }
        finder.tap(.init(note: best, tick: notes[best].start, staff: notes[best].staff))
    }
}
#endif
