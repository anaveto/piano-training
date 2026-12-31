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
                guard practice == nil else { return }
                let settings = Store.shared.settings
                practice = Practice(courses.all(settings), statistics, settings)
                practice?.start()
            }
            .onChange(of: Store.shared.settings.fitted) { practice?.adopt(Store.shared.settings) }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
                practice?.leave(Store.shared.settings)
            }
    }
}

private extension Settings {
    /// What another keyboard changes: its keys, and what it leaves out.
    struct Fitted: Equatable { let keys: Int, most: Int, without: Set<String>, withoutAreas: Set<String> }
    var fitted: Fitted { .init(keys: keyCount, most: mostKeys, without: practiceWithout, withoutAreas: practiceWithoutAreas) }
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
                        case .solo: SoloBlock(practice, player, statistics, courses.solo)
                        case .fingers: Walls(player, statistics, courses.fingers, practice.settings, waiting: practice.waits, practice: practice) { FingerBlock(practice, player, statistics, courses.fingers, waiting: $0, ask: $1) }
                        case .others: OthersBlock(practice, player, statistics, courses.others)
                        case .performing: TakePage(step: block.part.flatMap(Performing.Step.init) ?? .take, player: player, courses: courses, practice: practice)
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
                block.home.color.frame(width: area.size.width * (practice.left?.share ?? 0))
            }
            .frame(height: 5).background(Color.track)
            .accessibilityElement().accessibilityLabel("Progress of this block").accessibilityValue(practice.left?.share.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "")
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
            if let left = practice.left, !left.text.isEmpty { Text(left.text).monospacedDigit().lineLimit(1).fixedSize() }
            Group {
                Button(block.kind == .checkUp ? "Skip the check-up" : "Next training") { skip() }
                Button(practice.more == 0 ? "More of this" : "+ \(Int(practice.more / 60)) min") { practice.addMore() }
                Button("Not today") {
                    practice.leaveOut()
                    skip()
                }
            }
            .fixedSize()
        }
        .lineLimit(1)
        .font(.title3)
        .padding(.horizontal, 24).padding(.vertical, 12)
        .background(Color.card)
    }

    private func skip() {
        guard let subject = practice.block?.home else { return }
        practice.settle?()
        let tallies = statistics.session(subject).values.reduce(Tally(), +)
        practice.finish(share: tallies.count == 0 ? nil : tallies.points / Double(tallies.count))
    }

    private var summary: some View {
        PaperList {
            Section {
                if practice.blocks.isEmpty { Text("Nothing left for today: every training was left out.") }
                ForEach(practice.blocks) { block in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            Circle().fill(block.home.color).frame(width: 12, height: 12)
                            Text(block.title).bold()
                            Spacer()
                            if let share = block.share { Text("\(share.formatted(.percent.precision(.fractionLength(0)))) right").foregroundStyle(.secondary) }
                            Text(spoken(block.seconds)).monospacedDigit()
                        }
                        if !block.learned.isEmpty { Text("Learned: " + block.learned.prefix(12).joined(separator: ", ")).foregroundStyle(.secondary) }
                    }
                    .padding(.vertical, 4)
                }
            } header: { Text("This session: \(spoken(practice.total))") }
            if let next = practice.needed {
                Section("Next time") { LabeledContent(next.title) { Text(next.reason) } }
            }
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

        private let notices = Notices.shared
        private var waits: Bool { practice.settings.waitForPedal }

        var body: some View {
            VStack(spacing: 20) {
                Text(block.id == 0 ? "First" : "Next").font(.title2).foregroundStyle(.secondary)
                Circle().fill(block.home.color).frame(width: 36, height: 36)
                Text(block.title).font(.system(size: 64, weight: .bold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5).padding(.horizontal, 32)
                Text(midi.connected == nil ? "Keyboard disconnected" : block.reason).font(.title2)
                HStack(spacing: 24) {
                    Button("Begin now") { practice.begin(started: true) }.buttonStyle(.main).disabled(midi.connected == nil)
                    Button("End") { practice.end() }
                }
                .font(.title3).padding(.top, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) { if waits, midi.connected != nil { PedalSign(settings: practice.settings, hearsAgain: block.subject == .byEar && practice.settings.byEar.isFree, button: "“Begin now”").padding(.bottom, 28) } }
            .toolbar { SettingsButton(shows: $isSet) }
            .sheet(isPresented: $isSet) { SettingsMenu(subject: block.subject, practice: practice) }
            .onPedal { if midi.connected != nil, !isSet { practice.begin(started: true) } }
            .onAppear {
                notices.settings = practice.settings
                notices.gap(breakAfter: practice.settings.practiceBreak)
            }
            .onChange(of: practice.settings) { notices.settings = practice.settings }
            .task(id: midi.connected != nil && scenePhase == .active && !isSet && !notices.holds) {
                guard !isSet, !notices.holds, midi.connected != nil, scenePhase == .active, (try? await pause(Double(practice.settings.practiceCard))) != nil else { return }
                practice.begin()
            }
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
            .work(trainer, practice.settings, waiting: practice.waits, practice: practice) { if !$0 { trainer.start(practice.settings) } }
            .onAppear {
                trainer.enter()
                trainer.isOver = { end(practice, trainer.score) }
            }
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
            .work(trainer, practice.settings, waiting: practice.waits, practice: practice) { trainer.start(practice.settings, waiting: $0) }
            .onAppear {
                trainer.enter()
                trainer.isOver = {
                    guard practice.isOver() else { return false }
                    Task { practice.finish(share: trainer.accuracy) }
                    return true
                }
            }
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
            .work(trainer, practice.settings, waiting: practice.waits, practice: practice) { trainer.start(practice.settings, waiting: $0) }
            .onAppear {
                trainer.enter()
                trainer.isOver = {
                    guard practice.isOver() else { return false }
                    Task { practice.finish(share: trainer.accuracy) }
                    return true
                }
            }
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
            .work(trainer, practice.settings, waiting: waiting, practice: practice) { trainer.start(practice.settings, waiting: $0) }
            .toolbar { StopButton(stands: trainer.stands, ask: ask) }
            .onAppear {
                trainer.enter()
                trainer.isOver = {
                    guard practice.isOver() else { return false }
                    Task { practice.finish(share: trainer.accuracy) }
                    return true
                }
            }
    }
}

@MainActor private func end(_ practice: Practice, _ score: Score) -> Bool {
    guard practice.isOver() else { return false }
    // The page changes when the question at hand is done with.
    Task { practice.finish(share: score.answers == 0 ? nil : Double(score.right) / Double(score.answers)) }
    return true
}
