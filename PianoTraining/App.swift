import SwiftUI

@main
struct PianoTrainingApp: App {
    @State private var midi: Midi
    @State private var player: Player
    @State private var statistics = Statistics()
    @State private var courses = Courses()

    init() {
        Watch.shared.begin()
        let midi = Midi()
        midi.pedal = Settings.load().pedal
        _midi = State(initialValue: midi)
        _player = State(initialValue: Player(midi))
        // White otherwise, or almost.
        UISegmentedControl.appearance().selectedSegmentTintColor = UIColor(Color.paper)
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = UIColor(Color.paper)
        (UINavigationBar.appearance().standardAppearance, UINavigationBar.appearance().compactAppearance) = (bar, bar)
        Task.detached {
            _ = Glyph.paths
            _ = Library.shared
            _ = PieceList.shared
        }
    }

    var body: some Scene {
        WindowGroup {
            HomeView(courses: courses).environment(midi).environment(player).environment(statistics)
                .toggleStyle(SwitchToggleStyle(tint: .on))
                .onOpenURL { Inbox.shared.file = $0 }
        }
    }
}

/// The trainings' automatic modes.
@MainActor
struct Courses {
    let notes = Course(.notes, .load()), chords = Course(.chords, .load()), keys = Course(.keys, .load()), technique = Course(.technique, .load())
    let harmony = Course(.harmony, .load())
    let byEar = Course(.byEar, .load())
    let theory = Course(.theory, .load())
    let leads = Course(.leads, .load())
    let solo = Course(.solo, .load())
    let rhythm = Course(.rhythm, .load())
    let passages = Course(.passages, .load())

    subscript(_ subject: Subject) -> Course { switch subject { case .notes: notes; case .byEar: byEar; case .chords: chords; case .harmony: harmony; case .leads: leads; case .theory: theory; case .keys: keys; case .rhythm: rhythm; case .technique: technique; case .passages: passages; case .solo: solo } }

    /// Those whose selection holds nothing that could be played: they would show an empty page.
    func empty(_ settings: Settings) -> [Subject] {
        Subject.there.filter { subject in
            guard subject != .passages, !settings.practiceWithout.contains(subject.rawValue) else { return false }
            return subject == .keys && settings.reading.isEmpty || self[subject].isEmpty
        }
    }

    /// Those that automatic practice leads through. Sight reading needs its exercises, and Pieces a passage.
    func all(_ settings: Settings) -> [Subject: Course] {
        var all: [Subject: Course] = [.notes: notes, .byEar: byEar, .chords: chords, .harmony: harmony, .theory: theory, .rhythm: rhythm, .technique: technique, .solo: solo]
        if LeadBook.isThere { all[.leads] = leads }
        if Bank.isThere || !Library.shared.extracts.isEmpty { all[.keys] = keys }
        let empty = empty(settings)
        all = all.filter { !settings.practiceWithout.contains($0.key.rawValue) && !empty.contains($0.key) }
        // Passages of pieces, and the exercises that were made in Technique.
        if passages.parts.contains(where: { !Area(subject: .passages, part: $0).isOff(settings) }) { all[.passages] = passages }
        return all
    }
}

/// The trainings that belong together: each stands in the column of its group, under its name.
enum HomeGroup: String, CaseIterable {
    case reading = "Reading", ear = "Ear", harmony = "Harmony", playing = "Playing"

    var subjects: [Subject] {
        switch self {
        case .reading: [.keys, .rhythm]
        case .ear: [.notes, .byEar]
        case .harmony: [.chords, .harmony, .leads, .theory]
        case .playing: [.technique, .passages, .solo]
        }
    }

    func trainings(_ shown: [Subject]) -> [Subject] { subjects.filter(shown.contains) }

    /// As many beside each other as the width has room for; without those that have nothing to show.
    static func rows(_ shown: [Subject], beside count: Int) -> [[HomeGroup]] {
        let all = allCases.filter { !$0.trainings(shown).isEmpty }
        return stride(from: 0, to: all.count, by: count).map { Array(all[$0..<min($0 + count, all.count)]) }
    }
}

struct HomeView: View {
    let courses: Courses
    @Environment(Midi.self) private var midi
    @Environment(Player.self) private var player
    @Environment(Statistics.self) private var statistics
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsSettings = false
    /// Pieces open by themselves for a file from another app.
    @State private var opensPieces = false
    @State private var settings = Settings.load()
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        NavigationStack {
            GeometryReader { area in
                let width = area.size.width, isLow = width > area.size.height
                // Four groups beside each other, two in a narrow window or with large text.
                let count = type.isAccessibilitySize ? (width < 700 ? 1 : 2) : width < 360 ? 1 : width < 700 ? 2 : 4
                ScrollView {
                    VStack(spacing: isLow ? 14 : 20) {
                        if midi.connected == nil { state }
                        practice
                        notices
                        ForEach(HomeGroup.rows(shown, beside: count), id: \.self) { row in
                            HStack(alignment: .top, spacing: 16) {
                                ForEach(row, id: \.self) { group in
                                    VStack(alignment: .leading, spacing: 10) {
                                        Text(group.rawValue).font(.headline).foregroundStyle(.secondary).padding(.leading, 6).accessibilityAddTraits(.isHeader)
                                        ForEach(group.trainings(shown)) { subject in
                                            button(subject, width < 800 ? .title3 : .title2, isLow)
                                            if subject == .passages, PieceList.isThere { repertoire(width < 800 ? .title3 : .title2, isLow) }
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                // A group that stands alone in the last row is as wide as the others.
                                ForEach(row.count..<max(count, row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                            }
                        }
                        numbers(isWide: width >= 1000 && !type.isAccessibilitySize)
                    }
                    .padding(.horizontal, 24).padding(.vertical, isLow ? 8 : 16)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .background(Color.paper)
            .toolbar {
                // What is as it should be needs no more than this.
                if let keyboard = midi.connected { ToolbarItem(placement: .topBarLeading) { KeyboardRow(keyboard: keyboard).fixedSize() } }
                ToolbarItemGroup(placement: .topBarTrailing) { AboutButton(nil, settings); SettingsButton(shows: $showsSettings) }
            }
            .sheet(isPresented: $showsSettings, onDismiss: { settings = .load() }) { HomeSettings(courses: courses) }
            .onAppear {
                midi.scan(true)
                SkillMap.shared.refresh()
                Inbox.shared.isOpen = false
            }
            .onDisappear { midi.scan(false) }
            .navigationDestination(isPresented: $opensPieces) { PiecesView(player, statistics, courses.passages) }
            .onChange(of: Inbox.shared.file, initial: true) { if Inbox.shared.file != nil, !Inbox.shared.isOpen { opensPieces = true } }
        }
        .onChange(of: scenePhase) { if scenePhase == .active { midi.refresh() } }
        .onChange(of: scenePhase == .active && midi.connected != nil && player.output == .iPad, initial: true) {
            player.playKeys($1)
        }
    }

    /// The numbers take little room until they are opened; what was opened stays so.
    @ViewBuilder private func numbers(isWide: Bool) -> some View {
        let today = TodayView(subjects: shown, isOpen: opened("today")), weakest = WeakestView(courses: courses, settings: settings, isOpen: opened("weakest"))
        let week = WeekView(wrong: settings.color(.wrong), courses: courses, subjects: shown, isOpen: opened("week"))
        if isWide {
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 14) { today; weakest }
                week
            }
        } else {
            VStack(spacing: 14) { today; weakest; week }
        }
    }

    private func opened(_ card: String) -> Binding<Bool> {
        Binding { settings.homeOpen.contains(card) } set: { isOpen in
            // Another page may have changed the settings since.
            var now = Settings.load()
            if isOpen { now.homeOpen.insert(card) } else { now.homeOpen.remove(card) }
            now.save()
            withAnimation(now.moving) { settings = now }
        }
    }

    /// One tap, and the app leads through everything; below it what it begins with, and why.
    private var practice: some View {
        let chosen = courses.all(settings), first = Practice.needed(chosen)
        return NavigationLink { AutomaticView(player: player, courses: courses) } label: {
            VStack(spacing: 4) {
                Text("Automatic practice").font(.title.bold())
                if let first { Text("\(first.title). \(first.reason)").font(.title3).lineLimit(2).minimumScaleFactor(0.7) }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).padding(.vertical, 8)
        }
        .buttonStyle(.main)
        .disabled(midi.connected == nil || chosen.isEmpty)
        .accessibilityLabel("Automatic practice")
    }

    /// What would otherwise go wrong without a word.
    @ViewBuilder private var notices: some View {
        let empty = courses.empty(settings)
        ForEach(Kept.lost.map { "\($0.name) could not be read. " + ($0.hasOlder ? "It goes on from the day before." : "It begins anew; the old file is kept.") }
            + (empty.isEmpty ? [] : ["Left out of Automatic practice, because nothing goes with what is chosen there: " + empty.map(\.title).joined(separator: ", ")]), id: \.self) {
            Text($0).font(.title3).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 12).background(Color.card, in: .rect(cornerRadius: 16))
        }
    }

    /// The keyboard's state, because without one no training opens.
    private var state: some View {
        HStack(spacing: 12) {
            if let keyboard = midi.keyboards.first(where: { $0.id == midi.selectedID }) {
                KeyboardRow(keyboard: keyboard)
            } else if midi.problem == nil {
                if midi.keyboards.isEmpty { ProgressView() }
                Text(midi.keyboards.isEmpty ? "Looking for keyboards…" : "Choose the keyboard in the settings").foregroundStyle(.secondary)
                Spacer()
            }
            if midi.connected == nil, let problem = midi.problem {
                Text(problem).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(Color.card, in: .rect(cornerRadius: 16))
    }

    private var shown: [Subject] { Subject.there.filter { !settings.hidden.contains($0.rawValue) } }

    @ViewBuilder private func training(_ subject: Subject) -> some View {
        switch subject {
        case .notes: EarTrainingView(player, statistics, courses.notes)
        case .byEar, .theory: QuizView(player, statistics, courses[subject])
        case .chords: ChordTrainingView(player, statistics, courses.chords)
        case .harmony: HarmonyView(player, statistics, courses.harmony)
        case .leads: LeadView(player, statistics, courses.leads)
        case .keys: SightSetupView(player, statistics, courses.keys)
        case .rhythm: RhythmView(player, statistics, courses.rhythm)
        case .technique: TechniqueView(player, statistics, courses.technique, courses.passages)
        case .passages: PiecesView(player, statistics, courses.passages)
        case .solo: SoloView(player, statistics, courses.solo)
        }
    }

    /// The list of pieces, which is no training: it needs no keyboard.
    private func repertoire(_ font: Font, _ isLow: Bool) -> some View {
        NavigationLink { RepertoireView(player: player, statistics: statistics, courses: courses) } label: {
            Text("Repertoire").font(font).lineLimit(type.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: isLow ? 36 : 44)
        }
        .buttonStyle(MainButton(side: 8))
    }

    private func button(_ subject: Subject, _ font: Font, _ isLow: Bool) -> some View {
        NavigationLink { training(subject) } label: {
            Text(subject.title).font(font).lineLimit(type.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: isLow ? 36 : 44)
        }
        .buttonStyle(MainButton(side: 8))
        // Music can be photographed, changed and listened to without a keyboard.
        .disabled(midi.connected == nil && subject != .passages && subject != .technique)
    }
}

struct KeyboardRow: View {
    @Environment(Midi.self) private var midi
    let keyboard: Keyboard

    var body: some View {
        let selected = keyboard.id == midi.selectedID
        HStack(spacing: 12) {
            Image(systemName: selected && keyboard.online ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(selected && keyboard.online ? Color.good : Color.secondary)
            Text(keyboard.name).foregroundStyle(Color.primary)
            Spacer()
            if selected {
                Text(keyboard.online ? "Connected" : midi.linked == keyboard.id ? "Connecting…" : "Disconnected").foregroundStyle(Color.secondary)
            }
        }
    }
}

extension Midi {
    var problem: String? {
        switch bluetooth {
        case .poweredOff: "Bluetooth is off."
        case .unauthorized: "Bluetooth is not allowed: Settings › Apps › Piano Training › Bluetooth."
        default: nil
        }
    }
}

/// What applies to all trainings: the daily targets, the sound, the keyboard.
struct HomeSettings: View {
    let courses: Courses
    @Environment(Midi.self) private var midi
    @Environment(Player.self) private var player
    @Environment(Statistics.self) private var statistics
    @Environment(\.dismiss) private var dismiss
    @State private var settings = Settings.load()

    var body: some View {
        @Bindable var player = player
        NavigationStack {
            PaperForm {
                Section {
                    NavigationLink {
                        PracticeSettings(settings: $settings, courses: courses)
                    } label: {
                        let off = Subject.there.filter { settings.practiceWithout.contains($0.rawValue) }
                        Text("Automatic practice")
                        Text(off.isEmpty ? "With all \(Subject.there.count) trainings" : "Without " + off.map(\.title).joined(separator: ", ")).font(.callout).foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Automatic practice")
                    NavigationLink("Home screen and daily targets") { HomeChoice(settings: $settings) }
                    Seconds(title: "Animations", value: $settings.motion, least: 0, most: 1,
                            about: "How long parts of a page take to open, close or move. 0: at once. The scroll of the music has its own setting, behind the gear of each training.")
                }
                Section {
                    Picker("Sound", selection: $player.output) {
                        ForEach(Output.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    Number("Loudness of the questions", $player.velocity, 4...124, step: 5) { "\(loudness($0)) (\($0) of 127)" }
                    // The recordings play only then; the keyboard and the sampler end a note by themselves.
                    if player.output == .separate || player.output == .keyboard && midi.connected != nil && !midi.receives {
                        Number("Each question note fades out in", $player.fading, 0...500, step: 10) { "\($0) ms" }
                    }
                } header: {
                    Text("Sound")
                } footer: {
                    if let keyboard = midi.connected, !midi.receives, player.output != .separate {
                        Text("\(keyboard.name) takes no MIDI: the questions play on the iPad, and the keyboard keeps its own sound.")
                    }
                }
                Section("MIDI keyboard") {
                    ForEach(midi.keyboards) { keyboard in
                        Button { midi.select(keyboard) } label: { KeyboardRow(keyboard: keyboard) }
                    }
                    if let problem = midi.problem {
                        Text(problem).foregroundStyle(.secondary)
                    } else if midi.keyboards.isEmpty {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Looking for keyboards…").foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    ResetButton(title: "Default values", loss: "The trainings on the home screen, the daily targets, the pause, automatic practice, the sound and its loudness go back to their first values. The settings of each training, behind the gear on its page, stay, and so do answers and progress.") {
                        let first = Settings()
                        (settings.practiceLow, settings.practiceHigh, settings.practiceShort) = (first.practiceLow, first.practiceHigh, first.practiceShort)
                        (settings.practiceBlock, settings.practiceLength, settings.practiceWithout) = (first.practiceBlock, first.practiceLength, first.practiceWithout)
                        (settings.practiceWithoutAreas, settings.practiceNew, settings.practiceOpen, settings.practiceBreak) = (first.practiceWithoutAreas, first.practiceNew, first.practiceOpen, first.practiceBreak)
                        (settings.practiceCard, settings.practiceStall, settings.placeMinutes) = (first.practiceCard, first.practiceStall, first.placeMinutes)
                        (settings.placeQuestions, settings.placeExercises, settings.placeShare) = (first.placeQuestions, first.placeExercises, first.placeShare)
                        (settings.clean, settings.tries, settings.goalDays, settings.partTurns, settings.stuckTurns, settings.stuckDays) = (first.clean, first.tries, first.goalDays, first.partTurns, first.stuckTurns, first.stuckDays)
                        (settings.technique.most, settings.rhythm.most) = (first.technique.most, first.rhythm.most)
                        UserDefaults.standard.removeObject(forKey: "checkUp")
                        (settings.hidden, settings.homeOpen, settings.motion) = ([], [], first.motion)
                        UserDefaults.standard.removeObject(forKey: "dayBegins")
                        (statistics.targets, statistics.idle) = ([:], 30)
                        (player.output, player.velocity, player.fading) = (.separate, 49, 20)
                    }
                } footer: {
                    Text("The keyboard stays as chosen.")
                }
            }
            .font(.title3)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onChange(of: settings) { settings.save() }
        }
        .presentationSizing(.page)
    }

    /// The words of sheet music for how hard a key is struck.
    private func loudness(_ velocity: Int) -> String {
        [(24, "very, very soft"), (41, "very soft"), (56, "soft"), (72, "medium soft"), (88, "medium loud"), (104, "loud"), (127, "very loud")]
            .first { velocity <= $0.0 }!.1
    }
}

/// Which trainings the home screen shows, and how long each is to be practised every day.
struct HomeChoice: View {
    @Environment(Statistics.self) private var statistics
    @Binding var settings: Settings

    var body: some View {
        @Bindable var statistics = statistics
        PaperForm {
            Section {
                ForEach(Subject.there) { subject in
                    Toggle(subject.title, isOn: Binding { !settings.hidden.contains(subject.rawValue) } set: {
                        if $0 { settings.hidden.remove(subject.rawValue) } else if settings.hidden.count < Subject.there.count - 1 { settings.hidden.insert(subject.rawValue) }
                    })
                }
            } header: {
                Text("On the home screen")
            } footer: {
                Text("Automatic practice has its own choice of trainings.")
            }
            Section {
                ForEach(Subject.there) { subject in
                    Number(subject.title, minutes(subject), 0...240, step: 5) { $0 == 0 ? "no target" : "\($0) minutes a day" }
                }
                Number("Time without a key counts up to", $statistics.idle, 5...300, step: 5,
                       about: "While a question waits for you, so many seconds without a key still count as practice. A longer wait does not count at all.") { "\($0) s" }
            } header: {
                Text("Daily targets")
            } footer: {
                Text("Count-offs count as practice. Time in which you paused does not.")
            }
        }
        .font(.title3)
        .navigationTitle("Home screen")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension HomeChoice {
    private func minutes(_ subject: Subject) -> Binding<Int> {
        Binding { Int((statistics.target(subject) ?? 0) / 60) } set: { statistics.targets[subject.rawValue] = $0 }
    }
}

/// Every area that automatic practice goes through, with how well it is learned; each can be left out.
private struct AreasPage: View {
    @Binding var settings: Settings
    let courses: Courses

    var body: some View {
        PaperForm {
            ForEach(Subject.there.filter { !settings.practiceWithout.contains($0.rawValue) }) { subject in
                let areas = ([subject] + (subject == .technique ? [.passages] : [])).flatMap { own in courses[own].parts.map { Area(subject: own, part: $0) } }.filter { $0.home == subject }
                if !areas.isEmpty {
                    Section {
                        ForEach(areas) { area in
                            Toggle(isOn: Binding { !settings.practiceWithoutAreas.contains(area.id) } set: {
                                if $0 { settings.practiceWithoutAreas.remove(area.id) } else { settings.practiceWithoutAreas.insert(area.id) }
                            }) {
                                HStack {
                                    Text(area.name)
                                    Spacer()
                                    Text(state(courses[area.subject], area.part)).foregroundStyle(.secondary).monospacedDigit()
                                }
                            }
                        }
                    } header: {
                        HStack(spacing: 8) {
                            Circle().fill(subject.color).frame(width: 12, height: 12)
                            Text(subject.title)
                        }
                    }
                }
            }
            Section {} footer: { Text("How well an area is learned, 0 to 100%: what is known of it, with what comes most often in music counting most. The lowest number comes first.") }
        }
        .font(.title3)
        .navigationTitle("Areas")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func state(_ course: Course, _ part: String) -> String {
        if Practice.waits(course.subject, courses.all(settings)) { return "after Chord notation" }
        if course.awaitsPlacement { return "check-up first" }
        guard course.isAtWork(part) else { return "not begun" }
        return SkillReport.percent(course.strength(part)) + (course.isTrained(part) ? ", trained today" : "")
    }
}

struct PracticeSettings: View {
    @Binding var settings: Settings
    let courses: Courses
    @AppStorage("checkUp") private var checksUp = true
    @AppStorage("dayBegins") private var dayBegins = 4

    var body: some View {
        PaperForm {
            Section {
                ForEach(Subject.there) { subject in
                    let isOn = !settings.practiceWithout.contains(subject.rawValue)
                    Toggle(subject.title, isOn: Binding { isOn } set: {
                        if $0 { settings.practiceWithout.remove(subject.rawValue) } else { settings.practiceWithout.insert(subject.rawValue) }
                    })
                    // One is needed.
                    .disabled(isOn && Subject.there.allSatisfy { $0 == subject || settings.practiceWithout.contains($0.rawValue) })
                }
                NavigationLink {
                    AreasPage(settings: $settings, courses: courses)
                } label: {
                    Text("Areas")
                    Text(settings.practiceWithoutAreas.isEmpty ? "How well each is learned" : "\(settings.practiceWithoutAreas.count) left out").font(.callout).foregroundStyle(.secondary)
                }
                .accessibilityLabel("Areas")
            } header: {
                Text("Trainings it goes through")
            } footer: {
                let off = settings.practiceWithout, played: [Subject] = [.harmony, .leads, .solo]
                Text("One that is off never comes in automatic practice. Its own button on the home screen stays."
                     + (off.contains(Subject.chords.rawValue) && played.contains { !off.contains($0.rawValue) } ? " Progressions, Lead sheets and Improvisation are played from chord symbols: with Chord notation off they come as for someone who can read them." : ""))
            }
            Section {
                Number("Right, at least", $settings.practiceLow, 50...settings.practiceHigh - 2) { "\($0)%" }
                Number("Right, at most", $settings.practiceHigh, settings.practiceLow + 2...100) { "\($0)%" }
                Number("Progressions and Improvisation: one exercise on a day, at most", $settings.tries, 1...20) { counted($0, "time") }
            } header: {
                Text("Target for reading, ear, theory and chords")
            } footer: {
                Text("Of the answers in Ear, Playing by ear, Chord notation and Theory, and of the notes in Sight reading, Progressions, Lead sheets and Improvisation. Below it gets easier, above it harder: other questions, easier music, another tempo.")
            }
            Section {
                Number("Technique: fastest sixteenths", Binding { settings.technique.most / 4 } set: { settings.technique.most = 4 * $0 }, 30...300, step: 5) { "at \($0) beats a minute" }
                Number("Rhythm: fastest sixteenths", $settings.rhythm.most, max(30, settings.push.firstTempo)...300, step: 5) { "at \($0) beats a minute" }
                Number("An exercise is done when it is perfect at its tempo on", $settings.goalDays, 1...30) { counted($0, "day") }
                Number("Only the part that goes wrong after", $settings.partTurns, 0...30) { $0 == 0 ? "never" : counted($0, "day") + " without a gain" }
                Number("Stuck after", $settings.stuckTurns, 0...30) { $0 == 0 ? "never" : counted($0, "day") + " without a gain" }
                Number("What is stuck rests for", $settings.stuckDays, 1...60) { $0 == 1 ? "no day" : counted($0 - 1, "day") }
            } header: {
                Text("Target for Technique, Rhythm and Pieces: perfect")
            } footer: {
                Text("Every note right, on the beat and even. An exercise begins slowly and gets faster after each perfect time, until the first mistake; then it goes back to before that tempo and is put away until the next day. So it comes up over the days to the tempo that is set here. Faster than that only by hand, in the training itself. How large the steps are stands in the settings of Technique.")
            }
            Section {
                Number("An area has its turn for at least", $settings.practiceShort, 1...settings.practiceBlock) { "\($0) min" }
                Number("An area has its turn for at most", $settings.practiceBlock, settings.practiceShort...60) { "\($0) min" }
                Number("New areas a day in each training", $settings.practiceNew, 0...10) { "\($0)" }
                Number("Weak areas of one training at work at a time", $settings.practiceOpen, 1...20) { "\($0)" }
                Number("A turn ends without a gain after", $settings.practiceStall, 1...30) { "\($0) min" }
                Number("What comes next is announced for", $settings.practiceCard, 1...30) { "\($0) s" }
                Number("A new day begins at", $dayBegins, 0...8) { "\($0):00" }
                Number("Suggests a break after", $settings.practiceBreak, 0...120, step: 5) { $0 == 0 ? "never" : "\($0) min" }
                Number("A session ends after", $settings.practiceLength, 0...180, step: 5) { $0 == 0 ? "no time" : "\($0) min" }
            } header: {
                Text("Turns")
            } footer: {
                Text("What is weakest comes first, for one short turn a day; then the next weakest, until everything was trained. After that comes what never runs out: sight reading, lead sheets, melodies by ear, improvisation. Progressions, Lead sheets and Improvisation wait until the first major and minor chords can be read. An exercise of Technique, Rhythm or Pieces takes as long as it takes. Only the time in which an exercise or a question is open counts for a turn and for a check-up: no count-off, no wait, no pause.")
            }
            Section {
                Toggle("Check-up at the very start of a training", isOn: $checksUp)
                Number("A check-up takes at most", $settings.placeMinutes, 3...60) { "\($0) min" }
                Number("Questions, at most", $settings.placeQuestions, 10...300, step: 10) { "\($0)" }
                Number("Exercises, at most", $settings.placeExercises, 4...60) { "\($0)" }
                Number("An exercise is passed from", $settings.placeShare, 50...100, step: 5) { "\($0)% right" }
                Number("Technique in the check-up: clean from", $settings.clean, 80...100) { "\($0)% right" }
            } footer: {
                Text("In 3 to 10 minutes it finds where to begin: from the easiest up, in growing steps, until something goes wrong; what is known takes no time. What it passes counts as known once it was right on two later days.")
            }
            PedalRows(settings: $settings)
        }
        .font(.title3)
        .navigationTitle("Automatic practice")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct EarTrainingView: View {
    @Environment(Midi.self) private var midi
    @State private var trainer: Trainer
    @State private var settings = Settings.load()

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        _trainer = State(initialValue: Trainer(player, statistics, course))
    }

    var body: some View {
        TrainingView(title: "Ear", trainer: trainer, settings: $settings, isEmpty: !settings.autoNotes && settings.notes.isEmpty) {
            EarQuestion(trainer: trainer, settings: settings)
        } controls: {
            SoundSettings(settings: $settings, course: trainer.course)
        }
    }
}

struct EarQuestion: View {
    @Environment(Midi.self) private var midi
    let trainer: Trainer
    let settings: Settings

    var body: some View {
        VStack(spacing: 16) {
            NotationView(moments: trainer.phase == .shown || trainer.isNew ? trainer.question.map { [Written(key: $0)] } : [], room: room, size: Double(settings.staffSize) / 100)
                .frame(maxHeight: .infinity)
            Button(action: trainer.replay) {
                Image(systemName: "speaker.wave.2.fill").font(.system(size: 30))
                    .frame(width: 88, height: 52).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play again")
            Prompt(prompt, trainer.incorrect ? false : trainer.phase == .shown ? true : nil, trainer.course, isAutomatic: settings.autoNotes, pass: trainer.pass)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The staves for every question that these settings allow, as long as this one.
    private var room: StaffLayout.Room {
        let steps = (settings.autoNotes ? trainer.course.room : settings.notes).map { Written(key: $0).step }
        return .init(steps: (steps.min() ?? 28)...(steps.max() ?? 34), count: trainer.question.isEmpty ? settings.autoNotes ? 1 : settings.count : trainer.question.count)
    }

    private var prompt: String { settings.autoNotes && trainer.course.isPlacing ? [trainer.course.placingText, state].filter { $0 != " " }.joined(separator: ": ") : state }

    private var state: String {
        if trainer.incorrect, trainer.isShifted { return trainer.question.count == 1 ? "The right note, in another octave" : "The right notes, in another octave" }
        if !settings.autoNotes, settings.notes.isEmpty { return "No selected key in this range" }
        switch trainer.phase {
        case .answering:
            let count = trainer.question.count
            return trainer.isNew ? "New note: \(trainer.course.name("\(trainer.question[0])"))" : count == 1 ? "Play the note"
                : "Play the \(count) notes: \(trainer.played.count) of \(count)"
        case .shown, .stopped: return " "
        case .playing: return "Listen"
        }
    }
}

struct ChordTrainingView: View {
    @Environment(Midi.self) private var midi
    @State private var trainer: ChordTrainer
    @State private var settings = Settings.load()
    @State private var chooses = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        _trainer = State(initialValue: ChordTrainer(player, statistics, course))
    }

    var body: some View {
        TrainingView(title: "Chord notation", trainer: trainer, settings: $settings, isCovered: chooses,
                     isEmpty: !settings.autoChords && !settings.byFrequency && (settings.roots.isEmpty || settings.chords.isEmpty)) {
            ChordQuestion(trainer: trainer, settings: settings)
        } controls: {
            ChordSettings(settings: $settings, course: trainer.course, chooses: $chooses)
        }
        .sheet(isPresented: $chooses) {
            NavigationStack {
                ChordPicker(settings: $settings).navigationTitle("Chosen chords").toolbar { Button("Done") { chooses = false } }
            }
            .presentationSizing(.page)
        }
    }
}

extension EnvironmentValues {
    /// Whether the page lies across, where the settings under a question change its height.
    @Entry var isAcross: Bool?
}

struct ChordQuestion: View {
    @Environment(Midi.self) private var midi
    @Environment(\.isAcross) private var isAcross
    let trainer: ChordTrainer
    let settings: Settings

    var body: some View {
        VStack(spacing: 16) {
            GeometryReader { area in
                // In landscape there is no height for the notes below the symbol; upright only with many rows of errors, as the notes need 160 points.
                let layout = isAcross ?? (area.size.width > 2 * area.size.height) || area.size.height < 330 ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 16))
                layout {
                    VStack(spacing: 4) {
                        Text(trainer.chord == nil ? " " : trainer.symbol).font(.system(size: 96, weight: .medium))
                            .lineLimit(1).minimumScaleFactor(0.4)
                        // Once there is an answer, the usual way of writing it.
                        Text(usual ?? " ").font(.title).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    Group {
                        let notes = trainer.answer.isEmpty ? trainer.help : trainer.answer
                        if notes.isEmpty { Color.clear } else { NotationView(moments: [notes], size: Double(settings.staffSize) / 100) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Prompt(prompt, trainer.correct, trainer.course, isAutomatic: settings.autoChords, pass: trainer.pass)
        }
    }

    private var prompt: String {
        if trainer.chord == nil { return "No chord selected" }
        if trainer.isTurned { return "The notes are right, the lowest one is not" }
        return !trainer.answer.isEmpty ? " " : !trainer.help.isEmpty ? "Play these notes" : settings.autoChords && trainer.course.isPlacing ? "\(trainer.course.placingText): Play the chord" : trainer.isNew ? "New chord"
            : trainer.newWriting != nil ? "New way of writing" : "Play the chord"
    }

    private var usual: String? {
        guard let chord = trainer.chord, !trainer.answer.isEmpty || !trainer.help.isEmpty else { return nil }
        let name = Chord(root: chord.root, type: chord.type, bass: chord.bass).symbol
        return name == trainer.symbol ? nil : "= \(name)"
    }
}

/// What both trainings share: the question above, the settings below, and running only while the keyboard is connected.
struct TrainingView<Question: View, Controls: View>: View {
    let title: String
    let trainer: any Asking
    @Binding var settings: Settings
    /// Another page stands above this one.
    var isCovered = false
    /// Nothing is chosen.
    var isEmpty = false
    @ViewBuilder let question: Question
    @ViewBuilder let controls: Controls
    @State private var showsProgress = false
    @State private var showsSettings = false

    private var course: Course { trainer.course }
    private var subject: Subject { course.subject }

    var body: some View {
        GeometryReader { area in
            let wide = area.size.width > area.size.height
            let layout = wide ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 24))
            VStack(spacing: 24) {
                layout {
                    question.frame(maxWidth: .infinity, maxHeight: .infinity).environment(\.isAcross, wide)
                        .work(trainer, settings, waiting: settings.waitForPedal, isCovered: isCovered || showsProgress || showsSettings, isEmpty: isEmpty) { if !$0 { trainer.start(settings) } }
                    ErrorsView(subject: subject, rows: subject == .notes ? settings.noteErrors : subject == .byEar ? settings.byEarErrors : subject == .theory ? settings.theoryErrors : settings.chordErrors, color: settings.color(.wrong), showsProgress: $showsProgress)
                        .padding(16)
                        .background(Color.card, in: .rect(cornerRadius: 16))
                        .frame(width: wide ? 400 : nil)
                }
                VStack(spacing: 16) { controls }
                    .font(.title3)
                    .padding(24)
                    .background(Color.card, in: .rect(cornerRadius: 16))
            }
            .padding(24)
        }
        .background(Color.paper)
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: subject, color: settings.color(.wrong)) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .toolbar {
            ScoreText(score: trainer.score)
            SettingsButton(shows: $showsSettings)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            // Another training may have changed them since this page was made.
            settings = .load()
            trainer.enter()
        }
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
        }
    }
}

/// Whether it was right, what to do now, and "I don't know" in a check-up. They give their place to the sign of the pedal.
struct Prompt: View {
    @Environment(\.sign) private var sign
    let text: String
    let correct: Bool?
    let course: Course
    let isAutomatic: Bool
    let pass: () -> Void

    init(_ text: String, _ correct: Bool?, _ course: Course, isAutomatic: Bool, pass: @escaping () -> Void) {
        (self.text, self.correct, self.course, self.isAutomatic, self.pass) = (text, correct, course, isAutomatic, pass)
    }

    var body: some View {
        VStack(spacing: 16) {
            Verdict(correct: correct)
            Text(text).font(.title2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5)
            if isAutomatic { PassButton(course: course, action: pass) }
        }
        .frame(maxWidth: .infinity)
        .opacity(sign == nil ? 1 : 0)
        .overlay(alignment: .bottom) { sign }
    }
}

struct ScoreText: View {
    let score: Score

    var body: some View {
        if score.answers > 0 {
            let share = (Double(score.right) / Double(score.answers)).formatted(.percent.precision(.fractionLength(0)))
            Text("\(score.right)/\(score.answers)   \(share)")
                .font(.title2.bold()).monospacedDigit()
                .accessibilityLabel("Score \(score.right) of \(score.answers), \(share)")
        }
    }
}

struct Verdict: View {
    let correct: Bool?

    var body: some View {
        Text(correct.map { $0 ? "Correct" : "Incorrect" } ?? " ")
            .font(.largeTitle.bold())
            .foregroundStyle(correct == true ? .goodText : .badText)
    }
}

/// What the automatic mode is at, in place of the settings that it takes over.
struct CourseView: View {
    let course: Course

    var body: some View {
        let most = min(course.learning.count, max(2, min(3, course.drilled.count)))
        if course.awaitsPlacement { checkUp } else {
        VStack(alignment: .leading, spacing: 14) {
            // As many as have room with their names.
            if course.climbs { climbing } else {
                ViewThatFits(in: .horizontal) {
                    learning(most)
                    learning(max(0, most - 1))
                    learning(min(1, most))
                }
            }
            HStack(spacing: 28) {
                fact("Known", course.standing)
                fact("Due today", "\(course.due.count)")
                if !course.climbs, let next = course.upcoming { fact("Next", course.name(next)) }
                Spacer(minLength: 0)
            }
            // The name of a piece needs the whole line.
            if course.climbs, let next = course.newest { fact("Next", next) }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var checkUp: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(course.isPlacing ? course.placingText : "Begins with a check-up").bold()
                Text("Finds in a few minutes where to begin: from the easiest up, in growing steps.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("Leave it out") { course.leaveCheckUp() }.buttonStyle(.tall)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Technique and Pieces: exercises on the way to their tempo.
    private var climbing: some View {
        let work = course.atWork
        return HStack(spacing: 28) {
            Text("At work")
            ForEach(Array(work.prefix(3).enumerated()), id: \.offset) { fact($1.name, SkillReport.percent($1.share)) }
            if work.isEmpty { Text("Nothing yet").foregroundStyle(.secondary) }
            if work.count > 3 { Text("and \(work.count - 3) more").foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
    }

    private func learning(_ count: Int) -> some View {
        let learning = course.learning
        return HStack(spacing: 28) {
            Text("Learning")
            ForEach(learning.prefix(count), id: \.self) { item in
                let right = course[item].steps
                HStack(spacing: 10) {
                    Text(course.name(item)).bold()
                    if course.needed > 8 {
                        Text("\(right) of \(course.needed)").foregroundStyle(.secondary).monospacedDigit()
                    } else {
                        HStack(spacing: 5) {
                            ForEach(0..<course.needed, id: \.self) {
                                Circle().fill($0 < right ? Color.accentColor : Color.track).frame(width: 11, height: 11)
                            }
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Learning \(course.name(item)): \(right) of \(course.needed)")
            }
            if count == 0 { Text("Nothing new").foregroundStyle(.secondary) }
            if learning.count > count, count > 0 { Text("and \(learning.count - count) more").foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
    }

    private func fact(_ name: String, _ value: String) -> some View {
        HStack(spacing: 10) {
            Text(name)
            Text(value).foregroundStyle(.secondary).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(value)")
    }
}

struct SoundSettings: View {
    @Binding var settings: Settings
    let course: Course

    var body: some View {
        Toggle("Automatic", isOn: $settings.autoNotes)
        if settings.autoNotes { CourseView(course: course) }
        HStack(spacing: 32) {
            Seconds(title: "Duration", value: $settings.duration, least: 0.1)
            Seconds(title: "Spacing", value: $settings.spacing, least: 0)
        }
        if !settings.autoNotes { material }
        HStack(spacing: 32) {
            Toggle("Repeat correct notes", isOn: $settings.repeatCorrect)
            Toggle("Show answer when incorrect", isOn: $settings.showAnswer)
        }
    }

    @ViewBuilder private var material: some View {
        HStack(spacing: 32) {
            LabeledContent("Range") {
                HStack(spacing: 6) {
                    NotePicker(title: "Lowest note", value: $settings.low, range: 21...settings.high)
                    Text("–")
                    NotePicker(title: "Highest note", value: $settings.high, range: settings.low...108)
                }
                .fixedSize()
            }
            LabeledContent("Number of notes") {
                Stepper("\(settings.count)", value: $settings.count, in: 1...Int.max).fixedSize()
            }
        }
        KeyPicker(title: "Keys", keys: $settings.keys)
    }
}

struct ChordSettings: View {
    @Binding var settings: Settings
    let course: Course
    @Binding var chooses: Bool

    var body: some View {
        HStack(spacing: 32) {
            Toggle("Automatic", isOn: $settings.autoChords).fixedSize()
            if settings.autoChords { Spacer(minLength: 0) } else {
                Picker("Chords from", selection: $settings.byFrequency) {
                    Text("Chosen").tag(false)
                    Text("Most frequent").tag(true)
                }
                .pickerStyle(.segmented)
            }
            Seconds(title: "Spacing", value: $settings.chordSpacing, least: 0)
        }
        if settings.autoChords { CourseView(course: course) } else { material }
        HStack(spacing: 32) {
            Toggle("Repeat correct notes", isOn: $settings.chordRepeat)
            Toggle("Show answer when incorrect", isOn: $settings.chordShowAnswer)
        }
    }

    @ViewBuilder private var material: some View {
        if settings.byFrequency {
            ChordCount(title: "Number of chords", settings: settings, count: $settings.frequentCount)
            let chords = settings.frequent.prefix(settings.frequentCount), first = chords.prefix(150)
            let names = Text(first.compactMap { Chord(id: $0.id)?.symbol }.joined(separator: "   ") + (chords.count > first.count ? "   and \(chords.count - first.count) more" : ""))
                .foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            ViewThatFits(in: .vertical) {
                names
                ScrollView { names }
            }
            .frame(maxHeight: 110)
            .fixedSize(horizontal: false, vertical: true)
        } else {
            HStack {
                Text("\(settings.chords.count) of \(ChordType.allCases.count) kinds of chords on \(settings.roots.count) of 12 roots")
                Spacer()
                Button("Choose chords") { chooses = true }
            }
        }
    }
}

/// The roots and the kinds of chords, by group.
struct ChordPicker: View {
    @Binding var settings: Settings

    var body: some View {
        PaperForm {
            Section("Roots") { VStack(spacing: 16) { KeyPicker(title: "Root notes", keys: $settings.roots) } }
            Section {
                LabeledContent("Chords") {
                    HStack(spacing: 20) {
                        Button("All") { settings.chords = Set(ChordType.allCases) }
                        Button("None") { settings.chords = [] }
                    }
                }
            }
            ForEach(ChordType.groups, id: \.name) { group in
                Section {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                        ForEach(group.types, id: \.self) { type in
                            Chip(title: "C" + type.rawValue, on: settings.chords.contains(type)) { settings.chords.formSymmetricDifference([type]) }
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    HStack {
                        Text(group.name)
                        Spacer()
                        let on = settings.chords.isSuperset(of: group.types)
                        Button(on ? "None" : "All") { settings.chords = on ? settings.chords.subtracting(group.types) : settings.chords.union(group.types) }
                            .accessibilityLabel("\(group.name), \(on ? "None" : "All")")
                            .textCase(nil)
                    }
                }
            }
        }
        .font(.title3)
        .buttonStyle(.borderless)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct Seconds: View {
    let title: String
    @Binding var value: Double
    let least: Double
    var most = 10.0
    /// What it does, under its name.
    var about: String?

    var body: some View {
        LabeledContent {
            Stepper("\(value.formatted(.number.precision(.fractionLength(1)))) s",
                    value: Binding(get: { value }, set: { value = ($0 * 10).rounded() / 10 }), in: least...most, step: 0.1)
            .fixedSize().accessibilityLabel(title)
        } label: {
            Text(title)
            if let about { Text(about).font(.callout) }
        }
    }
}

struct KeyPicker: View {
    let title: String
    @Binding var keys: Set<Int>

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 20) {
                Button("All") { keys = Set(0..<12) }
                Button("White") { keys = Set(0..<12).subtracting(blackKeys) }
                Button("Black") { keys = blackKeys }
                Button("None") { keys = [] }
            }
        }
        HStack(spacing: 6) {
            ForEach(0..<12, id: \.self) { key in
                Chip(title: keyNames[key], on: keys.contains(key)) { keys.formSymmetricDifference([key]) }
            }
        }
    }
}

struct Chip: View {
    let title: String
    let on: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Text(title)
                .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Color.button : Color.track.opacity(0.5), in: .rect(cornerRadius: 8))
                .foregroundStyle(on ? .primary : .secondary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
