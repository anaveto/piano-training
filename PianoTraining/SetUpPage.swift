import SwiftUI

#if !RULES
/// The page before the work of a training: its own rows, where the most errors are, and the button that begins, by the pedal too.
struct SetUpPage<Rows: View, More: View>: View {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let course: Course
    @Binding var settings: Settings
    /// "progression": what its errors are listed by.
    let kind: String
    /// Nothing is chosen, or there is nothing to do.
    let isEmpty: Bool
    /// Another page of its own stands above this one.
    let isCovered: Bool
    /// What had its turn today, said above the button; it can be played all the same.
    let note: String?
    /// One more: it begins without the button.
    let calls: Int
    let rows: Rows, more: More
    @State private var opens = StartOpens()
    /// `rows` stand above the errors, `more` below them.
    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Binding<Settings>, errorsBy kind: String, isEmpty: Bool, isCovered: Bool = false, note: String? = nil, calls: Int = 0,
         @ViewBuilder rows: () -> Rows, @ViewBuilder more: () -> More = { EmptyView() }) {
        (self.player, self.statistics, self.course, _settings, self.kind, self.isEmpty, self.isCovered, self.note, self.calls) = (player, statistics, course, settings, kind, isEmpty, isCovered, note, calls)
        (self.rows, self.more) = (rows(), more())
    }

    private var subject: Subject { course.subject }
    private var page: StartPage { .init(course: course, settings: settings, statistics: statistics, isEmpty: isEmpty) }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                rows
                if page.hasErrors {
                    Section("Errors by \(kind)") {
                        ErrorsView(subject: subject, rows: settings.errors, color: settings.color(.wrong), showsProgress: $opens.showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                more
            }
            .font(.title3)
            if let note {
                HStack(spacing: 16) {
                    Text(note).foregroundStyle(.secondary)
                    Button("Play it anyway") { opens.playAnyway() }.buttonStyle(.tall).disabled(midi.connected == nil)
                }
                .font(.title3)
            }
            if let lacks = page.lacks { Text(lacks).font(.title3).foregroundStyle(.secondary) }
            StartButton(settings: settings, isDisabled: page.isOff, isCovered: opens.isCovered(isCovered), subject: subject) { opens.start(byPedal: $0) }
        }
        .onPaper()
        .navigationTitle(subject.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { HistoryButton(player: player, statistics: statistics, subject: subject); SettingsButton(shows: $opens.showsSettings); AboutButton(subject, settings) }
        .sheet(isPresented: $opens.showsSettings) { SettingsMenu(subject: subject) }
        .sheet(isPresented: $opens.showsProgress) { ProgressSheet(subject: subject, color: settings.color(.wrong), course: page.levels) }
        .navigationDestination(isPresented: $opens.isBegun) {
            let waiting = opens.waits(settings)
            switch subject {
            case .solo: Same(SoloPage(player, statistics, course, settings, waiting: waiting))
            case .others: Same(OthersPage(player, statistics, course, settings, waiting: waiting))
            // Where a tempo is raised a wall in it can be looked at.
            case .fingers: Same(Walls(player, statistics, course, settings, waiting: waiting) { waits, ask in FingerPage(player, statistics, course, settings, waiting: waits, ask: ask) })
            case .technique, .passages, .rhythm, .harmony:
                Same(Walls(player, statistics, course, settings, waiting: waiting) { waits, ask in SightReadingView(player, statistics, course, settings, waiting: waits, anyway: opens.anyway, ask: ask) })
            default: Same(SightReadingView(player, statistics, course, settings, waiting: waiting, anyway: opens.anyway))
            }
        }
        .onChange(of: settings) { course.adopt(settings) }
        .onChange(of: calls) { opens.start(byPedal: false) }
        .onAppear {
            // Another training may have changed them since this page was made.
            course.adopt(settings)
        }
    }
}
#endif

/// Whether the app chooses what comes, and where it is then.
struct AutomaticRows<Facts: View>: Rowed {
    let course: Course
    @Binding var isOn: Bool
    @Binding var isChosen: Bool
    let facts: Facts

    init(_ course: Course, isOn: Binding<Bool>, chosen: Binding<Bool>, @ViewBuilder facts: () -> Facts = { EmptyView() }) { (self.course, _isOn, _isChosen, self.facts) = (course, isOn, chosen, facts()) }

    var rows: some Part {
        Toggle(.automatic, isOn: $isOn).padding(.vertical, 6)
        When(isOn, "Automatic") {
            OnStart {
                CourseView(course: course).padding(.vertical, 6)
                facts
            }
            Toggle(.chosen, isOn: $isChosen).padding(.vertical, 6)
        }
    }
}
