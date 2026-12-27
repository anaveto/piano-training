import SwiftUI

/// Automatic practice. The session is made when the page opens, with the settings of that moment.
struct AutomaticView: View {
    @Environment(Statistics.self) private var statistics
    let player: Player
    let courses: Courses
    @State private var practice: Practice?

    var body: some View {
        ZStack { if let practice { SessionView(practice: practice, player: player, courses: courses) } }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.paper)
            .navigationTitle("Automatic practice")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                guard practice == nil else { return }
                let settings = Settings.load()
                practice = Practice(courses.all(settings), statistics, settings)
                practice?.start()
            }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
                practice?.leave(.load())
            }
    }
}

/// One training after the other, each announced by a card that goes by itself.
private struct SessionView: View {
    @Environment(Statistics.self) private var statistics
    @Environment(\.dismiss) private var dismiss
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
                        case .notes: EarBlock(practice, player, statistics, courses.notes)
                        case .chords: ChordBlock(practice, player, statistics, courses.chords)
                        case .byEar, .theory: QuizBlock(practice, player, statistics, courses[block.subject])
                        case .solo: SoloBlock(practice, player, statistics, courses.solo)
                        case .harmony, .leads, .keys, .rhythm, .technique, .passages: SightReadingView(player, statistics, courses[block.subject], practice.settings, waiting: false, practice: practice)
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
                block.subject.color.frame(width: area.size.width * (practice.left?.share ?? 0))
            }
            .frame(height: 5).background(Color.track)
            .accessibilityElement().accessibilityLabel("Progress of this block").accessibilityValue(practice.left?.share.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "")
        }
    }

    private func controls(_ block: Practice.Block) -> some View {
        HStack(spacing: 16) {
            Circle().fill(block.subject.color).frame(width: 14, height: 14)
            // The buttons are never cut; a long name gets smaller.
            Text(block.title).bold().minimumScaleFactor(0.6).layoutPriority(1)
            // It stood on the card before; here only where there is room for all of it.
            ViewThatFits(in: .horizontal) {
                Text(block.reason).foregroundStyle(.secondary).lineLimit(1)
                Color.clear.frame(width: 0, height: 0)
            }
            Spacer(minLength: 0)
            if let left = practice.left { Text(left.text).monospacedDigit().lineLimit(1).fixedSize() }
            Group {
                Button("Skip") { skip() }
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
        guard let subject = practice.block?.subject else { return }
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
                            Circle().fill(block.subject.color).frame(width: 12, height: 12)
                            Text(block.title).bold()
                            Spacer()
                            if let share = block.share { Text("\(share.formatted(.percent.precision(.fractionLength(0)))) right").foregroundStyle(.secondary) }
                            Text(spoken(block.time)).monospacedDigit()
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
        .safeAreaInset(edge: .bottom) {
            Button { dismiss() } label: { Text("Done").font(.title).frame(maxWidth: 400).padding(.vertical, 8) }
                .buttonStyle(.main).padding(.bottom, 32)
        }
    }

    /// What comes next, and why; it goes by itself.
    private struct Card: View {
        @Environment(Midi.self) private var midi
        @Environment(\.scenePhase) private var scenePhase
        let practice: Practice
        let block: Practice.Block

        var body: some View {
            VStack(spacing: 20) {
                Text(block.id == 0 ? "First" : "Next").font(.title2).foregroundStyle(.secondary)
                Circle().fill(block.subject.color).frame(width: 36, height: 36)
                Text(block.title).font(.system(size: 64, weight: .bold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5).padding(.horizontal, 32)
                Text(midi.connected == nil ? "Keyboard disconnected" : block.reason).font(.title2)
                if practice.wantsBreak { Text("\(spoken(practice.total)) so far: time for a short break. Any key goes on.").font(.title2).foregroundStyle(.secondary) }
                HStack(spacing: 24) {
                    Button("Begin now") { practice.begin() }.buttonStyle(.main).disabled(midi.connected == nil)
                    Button("End") { practice.end() }
                }
                .font(.title3).padding(.top, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear { if practice.wantsBreak { midi.onKey = { _, down, _, _ in if down { practice.begin() } } } }
            .task(id: midi.connected != nil && scenePhase == .active) {
                guard !practice.wantsBreak, midi.connected != nil, scenePhase == .active, (try? await Task.sleep(for: .seconds(practice.settings.practiceCard))) != nil else { return }
                practice.begin()
            }
        }
    }
}

/// One training inside a session: it runs while the keyboard is connected, and ends when the session says so.
private struct BlockView<Question: View>: View {
    @Environment(Midi.self) private var midi
    @Environment(Statistics.self) private var statistics
    @Environment(\.scenePhase) private var scenePhase
    let practice: Practice
    let subject: Subject
    let guide: () -> Guide?
    let start: () -> Void
    let stop: () -> Void
    let key: (Int, Bool) -> Void
    /// A question is open.
    let isOpen: Bool
    @ViewBuilder let question: Question
    /// The middle pedal pauses here, too.
    @State private var paused = false
    /// It was paused before the info button was touched.
    @State private var waited = false

    private var ready: Bool { midi.connected != nil && scenePhase == .active && !paused }

    var body: some View {
        // Improvisation has nothing to show before its trainer starts, and what is empty never appears: then it would never start.
        ZStack { question }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Those that ask say it themselves.
            .overlay(alignment: .bottom) { if paused, ![.notes, .byEar, .theory].contains(subject) { Text("Paused").font(.title).padding(24).background(.regularMaterial, in: .capsule) } }
            .toolbar {
                // While it is read the question waits.
                GuideButton(guide: guide()) { if $0 { (waited, paused) = (paused, true) } else { paused = waited } }
                Button(paused ? "Continue" : "Pause", systemImage: paused ? "play.fill" : "pause.fill") { paused.toggle() }
                Button("End") { practice.end() }
            }
            .onAppear {
                midi.pedal = practice.settings.pedal
                midi.onPedal = { paused.toggle() }
                midi.onKey = { note, down, _, velocity in
                    if down { statistics.notes.strike(note, velocity) }
                    if ready {
                        statistics.practise(subject)
                        practice.practise()
                    }
                    key(note, down)
                }
            }
            .onDisappear {
                (midi.onKey, midi.onPedal) = (nil, nil)
                stop()
                statistics.rest()
            }
            .onChange(of: ready, initial: true) {
                ready ? start() : stop()
                ready ? statistics.practise(subject) : statistics.rest()
                ready ? practice.practise() : practice.rest()
            }
            .onChange(of: isOpen, initial: true) { practice.open(isOpen) }
    }
}

private struct EarBlock: View {
    @State private var trainer: Trainer
    private let practice: Practice

    init(_ practice: Practice, _ player: Player, _ statistics: Statistics, _ course: Course) {
        self.practice = practice
        _trainer = State(initialValue: Trainer(player, statistics, course))
    }

    var body: some View {
        BlockView(practice: practice, subject: .notes, guide: { .of(.notes, "", practice.settings, .init(isCheckUp: practice.settings.autoNotes && trainer.course.isPlacing)) }, start: { trainer.start(practice.settings) }, stop: trainer.stop, key: trainer.key, isOpen: trainer.isOpen) {
            EarQuestion(trainer: trainer, settings: practice.settings)
        }
        .onAppear {
            trainer.enter()
            trainer.isOver = { end(practice, trainer.score) }
        }
        .toolbar { ScoreText(score: trainer.score) }
    }
}

private struct ChordBlock: View {
    @State private var trainer: ChordTrainer
    private let practice: Practice

    init(_ practice: Practice, _ player: Player, _ statistics: Statistics, _ course: Course) {
        self.practice = practice
        _trainer = State(initialValue: ChordTrainer(player, statistics, course))
    }

    var body: some View {
        BlockView(practice: practice, subject: .chords, guide: { .of(.chords, "", practice.settings, .init(isCheckUp: practice.settings.autoChords && trainer.course.isPlacing)) }, start: { trainer.start(practice.settings) }, stop: trainer.stop, key: trainer.key, isOpen: trainer.isOpen) {
            ChordQuestion(trainer: trainer, settings: practice.settings)
        }
        .onAppear {
            trainer.enter()
            trainer.isOver = { end(practice, trainer.score) }
        }
        .toolbar { ScoreText(score: trainer.score) }
    }
}

private struct QuizBlock: View {
    @State private var trainer: Asker
    private let practice: Practice

    init(_ practice: Practice, _ player: Player, _ statistics: Statistics, _ course: Course) {
        self.practice = practice
        _trainer = State(initialValue: Asker(player, statistics, course))
    }

    var body: some View {
        BlockView(practice: practice, subject: trainer.course.subject, guide: { trainer.guide(practice.settings) }, start: { trainer.start(practice.settings) }, stop: trainer.stop, key: trainer.key, isOpen: trainer.isOpen) {
            AskedView(trainer: trainer, settings: practice.settings)
        }
        .onAppear {
            trainer.enter()
            trainer.isOver = { end(practice, trainer.score) }
        }
        .toolbar { ScoreText(score: trainer.score) }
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
        BlockView(practice: practice, subject: .solo, guide: { trainer.guide }, start: { trainer.start(practice.settings, waiting: false) }, stop: trainer.stop, key: { trainer.key($0, $1, at: now) }, isOpen: trainer.isOpen) {
            SoloStage(trainer: trainer, settings: practice.settings)
        }
        .onAppear {
            trainer.enter()
            trainer.isOver = {
                guard practice.isOver() else { return false }
                Task { practice.finish(share: trainer.accuracy) }
                return true
            }
        }
        .toolbar { SoloAccuracy(trainer: trainer) }
    }
}

@MainActor private func end(_ practice: Practice, _ score: Score) -> Bool {
    guard practice.isOver() else { return false }
    // The page changes when the question at hand is done with.
    Task { practice.finish(share: score.answers == 0 ? nil : Double(score.right) / Double(score.answers)) }
    return true
}
