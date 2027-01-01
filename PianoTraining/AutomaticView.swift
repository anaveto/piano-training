import SwiftUI

/// Automatic practice. The session is made when the page opens, with the settings of that moment.
struct AutomaticView: OpenPage {
    @Environment(Statistics.self) private var statistics
    let player: Player
    let courses: Courses
    @State private var practice: Practice?

    var body: some View {
        ZStack { if let practice { SessionView(practice: practice, player: player, courses: courses) } }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onPaper()
            .navigationTitle("Automatic practice")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                if practice == nil { practice = .opened(courses, statistics, Store.shared.settings) }
            }
            .onChange(of: Store.shared.settings.fitted) { practice?.adopt(Store.shared.settings) }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
                practice?.leave(Store.shared.settings)
            }
    }
}

/// One training after the other, each announced by a card that goes by itself.
private struct SessionView: View {
    @Environment(Statistics.self) private var statistics
    @Environment(\.dismiss) private var dismiss
    @State private var isSet = false
    let practice: Practice
    let player: Player
    let courses: Courses

    var body: some View {
        ZStack {
            if practice.stage == .done { summary } else if let block = practice.block {
                VStack(spacing: 0) {
                    if practice.stage == .card { Card(practice: practice, block: block) } else {
                        header(block)
                        switch block.subject {
                        case .notes: AskingBlock(trainer: EarTrainer(player, statistics, courses.notes), practice: practice) { HeardView(trainer: $0, settings: practice.settings) }
                        case .chords: AskingBlock(trainer: ChordTrainer(player, statistics, courses.chords), practice: practice) { ChordQuestion(trainer: $0, settings: practice.settings) }
                        case .shift, .theory: AskingBlock(trainer: Asker(player, statistics, courses[block.subject]), practice: practice) { AskedView(trainer: $0, settings: practice.settings) }
                        case .mistakes: AskingBlock(trainer: MistakeFinder(player, statistics, courses.mistakes), practice: practice) { FoundView(finder: $0, settings: practice.settings) }
                        case .rapid: AskingBlock(trainer: RapidTrainer(player, statistics, courses.rapid), practice: practice) { RapidQuestion(trainer: $0, settings: practice.settings) }
                        case .solo: SoloBlock(practice, player, statistics, courses.solo)
                        case .fingers: Walls(player, statistics, courses.fingers, practice.settings, waiting: practice.waits, practice: practice) { FingerBlock(practice, player, statistics, courses.fingers, waiting: $0, ask: $1) }
                        case .others: OthersBlock(practice, player, statistics, courses.others)
                        case .performing: TakePage(step: block.part.flatMap(Performing.Step.init) ?? .take, player: player, courses: courses, practice: practice)
                        // A step of a whole piece has no wall before it.
                        case .passages where block.piece != nil: SightReadingView(player, statistics, courses.passages, practice.settings, waiting: practice.waits, practice: practice, part: practice.part)
                        case .technique, .passages, .rhythm, .harmony:
                            Walls(player, statistics, courses[block.subject], practice.settings, waiting: practice.waits, practice: practice) { SightReadingView(player, statistics, courses[block.subject], practice.settings, waiting: $0, practice: practice, ask: $1) }
                        // Melodies follow each other on the page; with whole tunes the questions take turns.
                        case .byEar where block.part != Quiz.Kind.melody.rawValue: AskingBlock(trainer: EarTrainer(player, statistics, courses.byEar), practice: practice) { HeardView(trainer: $0, settings: practice.settings) }
                        case .byEar, .leads, .keys, .transposing, .spare: SightReadingView(player, statistics, courses[block.subject], practice.settings, waiting: practice.waits, practice: practice)
                        }
                    }
                }
                .id(block.id)
            }
        }
    }

    private func header(_ block: Practice.Block) -> some View {
        VStack(spacing: 0) {
            controls(block)
            // How much of it is done.
            GeometryReader { area in
                block.home.color.frame(width: area.size.width * practice.done)
            }
            .frame(height: 5).background(Color.track)
            .accessibilityElement().accessibilityLabel("Progress of this block").accessibilityValue(practice.doneWords)
        }
    }

    private func controls(_ block: Practice.Block) -> some View {
        HStack(spacing: 16) {
            Circle().fill(block.home.color).frame(width: 14, height: 14)
            // The buttons are never cut; a long name gets smaller.
            Text(block.title).bold().minimumScaleFactor(0.6).layoutPriority(1)
            // It stood on the card before; here only where there is room for all of it.
            ViewThatFits(in: .horizontal) {
                Text(block.reason).foregroundStyle(.secondary).lineLimit(1)
                Color.clear.frame(width: 0, height: 0)
            }
            Spacer(minLength: 0)
            if let left = practice.leftWords { Text(left).monospacedDigit().lineLimit(1).fixedSize() }
            Group {
                Button(practice.skipWords) { practice.skip(statistics) }
                Button(practice.moreWords) { practice.addMore() }
                Button("Not today") { practice.notToday(statistics) }
            }
            .fixedSize()
        }
        .lineLimit(1)
        .font(.title3)
        .padding(.horizontal, 24).padding(.vertical, 12)
        .background(Color.card)
    }

    private var summary: some View {
        PaperList {
            Section {
                if let nothing = practice.nothing { Text(nothing) }
                ForEach(practice.blocks) { block in
                    let line = practice.line(block)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            Circle().fill(block.home.color).frame(width: 12, height: 12)
                            Text(line.title).bold()
                            Spacer()
                            if let right = line.right { Text(right).foregroundStyle(.secondary) }
                            Text(line.time).monospacedDigit()
                        }
                        if let learned = line.learned { Text(learned).foregroundStyle(.secondary) }
                    }
                    .padding(.vertical, 4)
                }
            } header: { Text(practice.totalWords) }
            if let next = practice.needed {
                Section("Next time") { LabeledContent(next.title) { Text(next.reason) } }
            }
            Section { NavigationLink("What you played, heard and answered") { Same(HistoryPage(player, statistics)) } }
        }
        .font(.title3)
        .toolbar { SettingsButton(shows: $isSet) }
        .sheet(isPresented: $isSet) { SettingsMenu(page: "Automatic practice", practice: practice) }
        .safeAreaInset(edge: .bottom) {
            Button { dismiss() } label: { Text("Done").font(.title).frame(maxWidth: 400).padding(.vertical, 8) }
                .buttonStyle(.main).padding(.bottom, 32)
        }
    }

    /// What comes next, and why. It goes by itself, and the training stands ready; the pedal starts it at once.
    private struct Card: View {
        @Environment(Midi.self) private var midi
        @Environment(\.scenePhase) private var scenePhase
        let practice: Practice
        let block: Practice.Block
        @State private var isSet = false

        private var card: PracticeCard { .init(practice: practice, block: block, hasKeyboard: midi.connected != nil, isActive: scenePhase == .active, isSet: isSet) }

        var body: some View {
            VStack(spacing: 20) {
                Text(card.head).font(.title2).foregroundStyle(.secondary)
                Circle().fill(block.home.color).frame(width: 36, height: 36)
                Text(block.title).font(.system(size: 64, weight: .bold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5).padding(.horizontal, 32)
                Text(card.reason).font(.title2)
                HStack(spacing: 24) {
                    Button("Begin now") { practice.begin(started: true) }.buttonStyle(.main).disabled(!card.hasKeyboard)
                    Button("End") { practice.end() }
                }
                .font(.title3).padding(.top, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) { if case let .start(sparesRight, hearsAgain) = card.sign { PedalSign(settings: practice.settings, sparesRight: sparesRight, hearsAgain: hearsAgain, button: "“Begin now”", pauses: block.subject.pauses).padding(.bottom, 28) } }
            .toolbar { SettingsButton(shows: $isSet) }
            .sheet(isPresented: $isSet) { SettingsMenu(subject: block.subject, practice: practice) }
            .onPedal(.start) { card.pedal() }
            .onAppear { card.opened() }
            .onChange(of: practice.settings) { card.told() }
            .task(id: card.runs) { await card.wait() }
        }
    }
}

/// A training that asks, inside a session: it ends when the session says so.
private struct AskingBlock<Trainer: Asking, Question: View>: View {
    @State var trainer: Trainer
    let practice: Practice
    @ViewBuilder let question: (Trainer) -> Question

    var body: some View {
        question(trainer)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Before the work, which starts as the page appears: what has nothing to play says so at once.
            .onAppear {
                trainer.enter()
                practice.attend(trainer)
            }
            .work(trainer, practice.settings, waiting: practice.waits, practice: practice) { if !$0 { trainer.start(practice.settings) } }
            .toolbar { ToolbarItem(placement: .topBarLeading) { ScoreText(score: trainer.score) } }
    }
}

private struct SoloBlock: View {
    @State private var trainer: Soloist
    private let practice: Practice

    init(_ practice: Practice, _ player: Player, _ statistics: Statistics, _ course: Course) {
        self.practice = practice
        _trainer = State(initialValue: Soloist(player, statistics, course))
    }

    var body: some View {
        SoloStage(trainer: trainer, settings: practice.settings)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Before the work, which starts as the page appears: what has nothing to play says so at once.
            .onAppear {
                trainer.enter()
                practice.attend(trainer)
            }
            .work(trainer, practice.settings, waiting: practice.waits, practice: practice) { trainer.start(practice.settings, waiting: $0) }
            .toolbar { ToolbarItem(placement: .topBarLeading) { ScoreText(share: trainer.accuracy) } }
    }
}

private struct OthersBlock: View {
    @State private var trainer: Duettist
    private let practice: Practice

    init(_ practice: Practice, _ player: Player, _ statistics: Statistics, _ course: Course) {
        self.practice = practice
        _trainer = State(initialValue: Duettist(player, statistics, course))
    }

    var body: some View {
        // As with Improvisation: what is empty never appears, and would never start.
        ZStack { OthersStage(trainer: trainer, settings: practice.settings) }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Before the work, which starts as the page appears: what has nothing to play says so at once.
            .onAppear {
                trainer.enter()
                practice.attend(trainer)
            }
            .work(trainer, practice.settings, waiting: practice.waits, practice: practice) { trainer.start(practice.settings, waiting: $0) }
            .toolbar { ToolbarItem(placement: .topBarLeading) { ScoreText(share: trainer.accuracy) } }
    }
}

/// The same for Fingering.
private struct FingerBlock: View {
    @State private var trainer: Fingerer
    private let practice: Practice, waiting: Bool, ask: StopButton.Ask

    init(_ practice: Practice, _ player: Player, _ statistics: Statistics, _ course: Course, waiting: Bool, ask: @escaping StopButton.Ask) {
        (self.practice, self.waiting, self.ask) = (practice, waiting, ask)
        _trainer = State(initialValue: Fingerer(player, statistics, course))
    }

    var body: some View {
        ZStack { FingerStage(trainer: trainer, settings: practice.settings) }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Before the work, which starts as the page appears: what has nothing to play says so at once.
            .onAppear {
                trainer.enter()
                practice.attend(trainer)
            }
            .work(trainer, practice.settings, waiting: waiting, practice: practice) { trainer.start(practice.settings, waiting: $0) }
            .toolbar { StopButton(stands: trainer.stands, ask: ask) }
    }
}
