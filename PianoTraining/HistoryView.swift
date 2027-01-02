import SwiftUI

#if !RULES
/// Opens the history from a page's bar: of all trainings, or of one. A question that stands open meanwhile has no name there.
struct HistoryButton: View {
    let player: Player, statistics: Statistics
    var subject: Subject?

    var body: some View {
        NavigationLink { Same(HistoryPage(player, statistics, only: subject)) } label: { Label("History", systemImage: "clock.arrow.circlepath") }
    }
}

/// What was played, heard and asked, the last of it first.
struct HistoryPage: OpenPage {
    let player: Player, statistics: Statistics
    nonisolated let page: String
    @State private var list: HistoryList
    @State private var opened: String?

    init(_ player: Player, _ statistics: Statistics, only subject: Subject? = nil) {
        (self.player, self.statistics, page) = (player, statistics, subject?.rawValue ?? "")
        _list = State(initialValue: HistoryList(only: subject))
    }

    var body: some View {
        let days = list.days
        PaperList {
            Section {
                Menued("Training", nil, [nil] + list.subjects, $list.subject) { $0?.title ?? "All" }
                Menued("Show", nil, HistoryList.Which.allCases, $list.which, \.rawValue)
            }
            if let empty = list.empty(days) { Section { Text(empty).foregroundStyle(.secondary) } }
            ForEach(days) { day in
                Section(HistoryList.name(day.id)) {
                    ForEach(day.entries) { entry in Button { opened = entry.id } label: { HistoryRow(entry: entry) }.buttonStyle(.plain) }
                }
            }
        }
        .font(.title3)
        .searchable(text: $list.text, prompt: "Piece, chord, key …")
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { id in if let entry = list.reader.entry(id) { Same(HistoryEntryPage(entry, player, statistics, list.reader)) } }
        .onAppear { list.reader.read() }
        .onDisappear { list.reader.stop() }
    }
}

private struct HistoryRow: View {
    @Environment(\.isTight) private var isTight
    let entry: History.Entry

    var body: some View {
        let thing = HistoryThing(entry), when = entry.tries.last!.at.formatted(date: .omitted, time: .shortened)
        let side = isTight ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        side {
            VStack(alignment: .leading, spacing: 4) {
                Text(thing.title).bold()
                Text([entry.subject.title, entry.isOpen ? "" : thing.details].filter { !$0.isEmpty && $0 != thing.title }.joined(separator: " · ")).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: isTight ? .leading : .trailing, spacing: 4) {
                Text(thing.result)
                Text(when).foregroundStyle(.secondary)
            }
            .monospacedDigit()
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// One thing of a day: how it went, its notes, and the ways to go on with it.
struct HistoryEntryPage: OpenPage {
    @Environment(\.horizontalSizeClass) private var size
    let player: Player, statistics: Statistics
    nonisolated let page: String
    @State private var desk: HistoryDesk
    @State private var plate: Plate?
    @State private var problem: String?
    @Stored var settings

    init(_ entry: History.Entry, _ player: Player, _ statistics: Statistics, _ reader: HistoryReader? = nil) {
        (self.player, self.statistics, page) = (player, statistics, "\(entry.id) \(entry.tries.count)")
        _desk = State(initialValue: HistoryDesk(entry, player, reader))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                head
                if desk.isOpen {
                    Text("It was not answered. Nothing here says what it was, so that it can be asked again.")
                    Button("Show what it was") { desk.tell() }.buttonStyle(.tall)
                }
                actions
                if let message = desk.message { Text(message) }
                music
                tries
                if let guide = desk.thing.guide(settings) { about(guide) }
            }
            .font(.title3)
            .padding(.horizontal, size == .compact ? 16 : 28).padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onPaper()
        .navigationTitle(desk.entry.subject.title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $desk.opened) { Same(PieceView(player: player, statistics: statistics, course: Courses.shared.passages, id: $0)) }
        .navigationDestination(item: $desk.drill) { Same(HistoryDrill($0, player, statistics)) }
        .task(id: desk.isOpen) { await engrave() }
        .onDisappear { desk.hush() }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(desk.thing.title).font(.title.bold()).textSelection(.enabled)
            if !desk.thing.details.isEmpty { Text(desk.thing.details).foregroundStyle(.secondary).textSelection(.enabled) }
            Text("\(HistoryList.name(desk.entry.day)): \(desk.thing.result)")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var actions: some View {
        Flow(gap: 12) {
            if desk.canPractise { Button("Practise it", systemImage: "play.fill") { desk.practise() }.buttonStyle(.main) }
            if desk.canListen { Button(desk.listening == nil ? "Listen" : "Stop", systemImage: desk.listening == nil ? "speaker.wave.2.fill" : "stop.fill") { desk.listening == nil ? desk.listen() : desk.hush() }.buttonStyle(.tall) }
            if let word = desk.trainWord { Button(word, systemImage: "arrow.counterclockwise") { desk.train() }.buttonStyle(.tall) }
            ForEach(Array(desk.wholes.enumerated()), id: \.offset) { number, word in Button(word, systemImage: "music.note.list") { desk.openWhole(number) }.buttonStyle(.tall) }
        }
    }

    @ViewBuilder private var music: some View {
        if let notes = desk.notes {
            VStack(alignment: .leading, spacing: 12) {
                if let plate {
                    LazyVStack(spacing: 16) {
                        ForEach(plate.engraving.lines.indices, id: \.self) { number in
                            SheetLine(plate: plate, number: number, tint: { desk.went($0).map { settings.color($0).opacity(0.28) } }, position: desk.listening == nil ? nil : { _ in desk.position(plate.begins) }, cursor: settings.cursor)
                        }
                    }
                } else if let problem { Text(problem) } else { ProgressView().frame(maxWidth: .infinity).padding(40) }
                if !desk.plays.isEmpty { Text(desk.rows.contains(where: \.hasBars) ? "The color of a bar: how it went in all tries of the day together. A tap on a try shows that one alone." : "The color of a bar: how it went.").foregroundStyle(.secondary) }
                if notes.isGuessed { Text("How long each note lasts was not written down at that time: here it goes on to the next one.").foregroundStyle(.secondary) }
                if desk.lacksWhole { Text("The app has no score of the whole piece.").foregroundStyle(.secondary) }
            }
        }
    }

    private var tries: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(desk.rows.count == 1 ? "How it went" : "How it went, \(desk.rows.count) times").bold()
            ForEach(desk.rows) { row in
                if row.hasBars {
                    Button { desk.show(row.id) } label: { words(row).padding(.horizontal, 10).padding(.vertical, 6).background(desk.shown == row.id ? Color.button : .clear, in: .rect(cornerRadius: 10)).contentShape(.rect) }
                        .buttonStyle(.plain).accessibilityAddTraits(desk.shown == row.id ? .isSelected : []).padding(.horizontal, -10)
                } else { words(row) }
            }
            if !desk.otherDays.isEmpty {
                Text("On other days").bold()
                ForEach(desk.otherDays, id: \.day) { Text("\(HistoryList.name($0.day)): \($0.result)").monospacedDigit().fixedSize(horizontal: false, vertical: true) }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: 16))
    }

    private func words(_ row: HistoryDesk.Row) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(row.when): \(row.how)").monospacedDigit()
            if !row.more.isEmpty { Text(row.more).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    /// To read up on it: what its training says of it.
    private func about(_ guide: Guide) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(guide.title).bold()
            if let explained = desk.thing.explained { Text(explained) }
            Text(guide.task)
            ForEach(guide.rows + guide.words, id: \.head) { row in
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.head).bold()
                    Text(row.text).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            let sources = desk.thing.sources(settings)
            if !sources.isEmpty {
                Text("To read on").bold()
                ForEach(sources, id: \.title) { source in if let page = source.page { Link(source.title, destination: page) } else { Text(source.title) } }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: 16))
    }

    private func engrave() async {
        desk.read()
        guard plate == nil, let sheet = desk.notes?.sheet.fitted else { return }
        let made = await Task.detached(priority: .userInitiated) { Result { try Plate(sheet) } }.value
        switch made {
        case .success(let new): plate = new
        case .failure(let error):
            log.error("history: not shown: \(error, privacy: .public)")
            problem = "The notes cannot be shown."
        }
    }
}

/// A training with one thing in it, as it was asked before.
struct HistoryDrill: OpenPage {
    let player: Player, statistics: Statistics, exercise: PieceDesk.Exercise
    private var settings: Settings { exercise.settings }

    init(_ exercise: PieceDesk.Exercise, _ player: Player, _ statistics: Statistics) { (self.exercise, self.player, self.statistics) = (exercise, player, statistics) }

    nonisolated static func == (one: Self, other: Self) -> Bool { one.exercise == other.exercise }

    var body: some View {
        let course = Course(exercise.subject, settings), waiting = settings.waitForPedal
        switch exercise.subject {
        case .notes: HistoryQuestions(EarTrainer(player, statistics, course), exercise) { HeardView(trainer: $0, settings: settings) }
        case .byEar where settings.asksTunes: HeardPage(player, statistics, course, settings, waiting: waiting)
        case .shift, .theory: HistoryQuestions(Asker(player, statistics, course), exercise) { AskedView(trainer: $0, settings: settings) }
        case .chords: HistoryQuestions(ChordTrainer(player, statistics, course), exercise) { ChordQuestion(trainer: $0, settings: settings) }
        case .rapid: HistoryQuestions(RapidTrainer(player, statistics, course, only: exercise.items), exercise) { RapidQuestion(trainer: $0, settings: settings) }
        case .mistakes: HistoryQuestions(MistakeFinder(player, statistics, course), exercise) { FoundView(finder: $0, settings: settings) }
        case .solo: SoloPage(player, statistics, course, settings, waiting: waiting)
        case .others: OthersPage(player, statistics, course, settings, waiting: waiting)
        default: SightReadingView(player, statistics, course, settings, waiting: waiting)
        }
    }
}

/// A training that asks, by itself on a page.
private struct HistoryQuestions<Trainer: Asking, Question: View>: View {
    @State private var trainer: Trainer
    private let exercise: PieceDesk.Exercise
    private let question: (Trainer) -> Question

    init(_ trainer: Trainer, _ exercise: PieceDesk.Exercise, @ViewBuilder question: @escaping (Trainer) -> Question) {
        _trainer = State(initialValue: trainer)
        (self.exercise, self.question) = (exercise, question)
    }

    var body: some View {
        question(trainer)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .work(trainer, exercise.settings, waiting: exercise.settings.waitForPedal) { if !$0 { trainer.start(exercise.settings) } }
            .onPaper()
            .navigationTitle(exercise.subject.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { ScoreText(score: trainer.score) } }
            .onAppear { trainer.enter() }
    }
}
#endif
