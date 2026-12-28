import SwiftUI

@main
struct PianoTrainingApp: App {
    @State private var midi: Midi
    @State private var player: Player
    @State private var statistics = Statistics()
    @State private var courses = Courses()

    init() {
        Watch.shared.begin()
        Others.found = { Duets.shared.has($0, $1, $2) }
        let midi = Midi()
        midi.acts = Settings.load().acts
        midi.onStruck = { Takes.shared.struck() }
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
                .overlay { NoticeView() }
                .toggleStyle(SwitchToggleStyle(tint: .on))
                .onOpenURL { Inbox.shared.file = $0 }
        }
        .commands { MenuBar() }
    }
}

/// The trainings' automatic modes.
@MainActor
struct Courses {
    let notes = Course(.notes, .load()), chords = Course(.chords, .load()), keys = Course(.keys, .load()), technique = Course(.technique, .load())
    let harmony = Course(.harmony, .load())
    let byEar = Course(.byEar, .load()), shift = Course(.shift, .load())
    let theory = Course(.theory, .load())
    let leads = Course(.leads, .load())
    let transposing = Course(.transposing, .load())
    let solo = Course(.solo, .load())
    let rhythm = Course(.rhythm, .load())
    let fingers = Course(.fingers, .load())
    let passages = Course(.passages, .load())
    let performing = {
        let course = Course(.performing, .load())
        course.isThere = { Takes.shared.isThere($0, $1) }
        return course
    }()
    let spare = Course(.spare, .load())
    let mistakes = Course(.mistakes, .load())
    let others = Course(.others, .load())

    init() {
        // How hard its pages are hangs on what is read in Sight reading.
        (spare.reading, others.reading) = (keys, keys)
        OwnPlaying.performed = OwnTakes.of
    }

    subscript(_ subject: Subject) -> Course { switch subject { case .notes: notes; case .byEar: byEar; case .shift: shift; case .chords: chords; case .harmony: harmony; case .leads: leads; case .transposing: transposing; case .theory: theory; case .keys: keys; case .rhythm: rhythm; case .technique: technique; case .fingers: fingers; case .passages: passages; case .solo: solo; case .spare: spare; case .mistakes: mistakes; case .others: others; case .performing: performing } }

    /// Those whose selection holds nothing that could be played: they would show an empty page.
    func empty(_ settings: Settings) -> [Subject] {
        Subject.there.filter { subject in
            guard ![.passages, .performing].contains(subject), !settings.practiceWithout.contains(subject.rawValue) else { return false }
            return subject == .keys && settings.reading.isEmpty || self[subject].isEmpty
        }
    }

    /// Those that automatic practice leads through. Sight reading needs its exercises, and Pieces a passage.
    func all(_ settings: Settings) -> [Subject: Course] {
        var all: [Subject: Course] = [.notes: notes, .byEar: byEar, .shift: shift, .chords: chords, .harmony: harmony, .theory: theory, .rhythm: rhythm, .technique: technique, .solo: solo, .transposing: transposing]
        if LeadBook.isThere { all[.leads] = leads }
        if Fingering.isThere { all[.fingers] = fingers }
        if Finding.isThere { all[.mistakes] = mistakes }
        if Bank.isThere || !Library.shared.extracts.isEmpty { all[.keys] = keys }
        if !performing.path.isEmpty { all[.performing] = performing }
        if !Library.shared.extracts.isEmpty { all[.spare] = spare }
        if Others.isThere { all[.others] = others }
        let empty = empty(settings)
        all = all.filter { !settings.practiceWithout.contains($0.key.rawValue) && !empty.contains($0.key) }
        // Passages of pieces, and the exercises that were made in Technique.
        if passages.parts.contains(where: { !Area(subject: .passages, part: $0).isOff(settings) }) { all[.passages] = passages }
        return all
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
                ScrollView {
                    VStack(spacing: isLow ? 14 : 20) {
                        if midi.connected == nil { state }
                        ColdStart(courses: courses, settings: settings)
                        practice
                        notices
                        CategoryCards(courses: courses, settings: settings, width: width - 48)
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
                ToolbarItemGroup(placement: .topBarTrailing) { SettingsButton(shows: $showsSettings); AboutButton(nil, settings) }
            }
            .sheet(isPresented: $showsSettings, onDismiss: { settings = .load() }) { HomeSettings(courses: courses) }
            .onAppear {
                midi.scan(true)
                SkillMap.shared.refresh()
                Speeds.shared.readTurns(.load())
                Inbox.shared.isOpen = false
            }
            .onDisappear { midi.scan(false) }
            .navigationDestination(isPresented: $opensPieces) { CategoryPage(places: Category.pieces.places, courses: courses, place: .training(.passages)) }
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
            + (empty.isEmpty ? [] : ["Left out of Automatic practice, because nothing goes with what is chosen there: " + empty.map(\.title).joined(separator: " · ")]), id: \.self) {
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
}

struct KeyboardRow: View {
    @Environment(Midi.self) private var midi
    let keyboard: Keyboard

    var body: some View {
        let selected = keyboard.id == midi.selectedID
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.good).opacity(selected && keyboard.online ? 1 : 0)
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
                        Text(off.isEmpty ? "With all \(Subject.there.count) trainings" : "Without " + off.map(\.title).joined(separator: " · ")).font(.callout).foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Automatic practice")
                    NavigationLink("Home screen and daily targets") { HomeChoice(settings: $settings) }
                    Seconds("Animations", "How long parts of a page take to open, close or move. 0: at once. The scroll of the music has its own setting, behind the gear of each training.",
                            usual: Settings.first.motion, $settings.motion, least: 0, most: 1)
                }
                NoticeRows(settings: $settings)
                VerdictRows(settings: $settings)
                Section {
                    let words = Words("Sound", "Where the app's notes and your keys sound. With everything on the keyboard a Kawai piano can play the metronome, too.")
                    Explanation(about: words.about)
                    Picker(words, selection: $player.output) {
                        ForEach(Output.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    Number("Loudness of the app", "How loud all notes are that the app plays: questions, the other hand, bass and tunes. The keys of the piano stay as they are.", usual: 49, $player.velocity, 4...124, step: 5) { "\(loudness($0)) (\($0) of 127)" }
                    if player.output == .keyboard {
                        Toggle("Metronome from the piano", "A Kawai piano plays it by itself, also in its headphones. Off, or where the piano does not answer: the iPad clicks.", isOn: $player.clicksOnKeyboard)
                    }
                    // The recordings play only then; the keyboard and the sampler end a note by themselves.
                    if player.output == .separate || player.output == .keyboard && midi.connected != nil && !midi.receives {
                        Number("Each question note fades out in", "How long a note takes to die away when it ends. 0: it breaks off.", usual: 20, $player.fading, 0...500, step: 10) { "\($0) ms" }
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
                    ResetButton(title: "Default values", loss: "The trainings on the home screen, the daily targets, the pause, breaks and messages, your own verdict, automatic practice, the sound and its loudness go back to their first values. The settings of each training, behind the gear on its page, stay, and so do answers and progress.") {
                        let first = Settings()
                        (settings.practiceLow, settings.practiceHigh, settings.practiceShort) = (first.practiceLow, first.practiceHigh, first.practiceShort)
                        (settings.practiceBlock, settings.practiceLength, settings.practiceWithout) = (first.practiceBlock, first.practiceLength, first.practiceWithout)
                        (settings.practiceWithoutAreas, settings.practiceNew, settings.practiceOpen, settings.practiceGap, settings.practiceBreak) = (first.practiceWithoutAreas, first.practiceNew, first.practiceOpen, first.practiceGap, first.practiceBreak)
                        (settings.practiceCard, settings.practiceStall, settings.practiceBack, settings.placeMinutes) = (first.practiceCard, first.practiceStall, first.practiceBack, first.placeMinutes)
                        (settings.placeQuestions, settings.placeExercises, settings.placeShare) = (first.placeQuestions, first.placeExercises, first.placeShare)
                        (settings.clean, settings.tries, settings.goalDays, settings.partTurns, settings.stuckTurns, settings.stuckDays) = (first.clean, first.tries, first.goalDays, first.partTurns, first.stuckTurns, first.stuckDays)
                        (settings.technique.most, settings.rhythm.most, settings.wall) = (first.technique.most, first.rhythm.most, first.wall)
                        UserDefaults.standard.removeObject(forKey: "checkUp")
                        (settings.hidden, settings.homeOpen, settings.motion) = ([], [], first.motion)
                        (settings.otherBreak, settings.breakLength, settings.noticeHolds, settings.noticeSeconds) = (first.otherBreak, first.breakLength, first.noticeHolds, first.noticeSeconds)
                        (settings.verdictEverywhere, settings.verdictIn, settings.verdictNear) = (first.verdictEverywhere, first.verdictIn, first.verdictNear)
                        UserDefaults.standard.removeObject(forKey: "dayBegins")
                        (statistics.targets, statistics.idle) = ([:], 30)
                        (player.output, player.velocity, player.fading, player.clicksOnKeyboard) = (.separate, 49, 20, true)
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
                ForEach(Category.allCases) { category in
                    CategoryName(category)
                    ForEach(category.places) { place in
                        let isOn = !settings.hidden.contains(place.id)
                        Toggle(place.title, nil, isOn: Binding { isOn } set: { if $0 { settings.hidden.remove(place.id) } else { settings.hidden.insert(place.id) } })
                            // One is needed.
                            .disabled(isOn && place.subject != nil && Subject.there.allSatisfy { $0 == place.subject || settings.hidden.contains($0.rawValue) })
                    }
                }
            } header: {
                Text("On the home screen")
            } footer: {
                Text("Automatic practice has its own choice of trainings.")
            }
            Section {
                ForEach(Category.of(Subject.there)) { category in
                    CategoryName(category)
                    ForEach(category.among(Subject.there)) { subject in
                        Number(subject.title, nil, usual: nil, minutes(subject), 0...240, step: 5) { $0 == 0 ? "no target" : "\($0) minutes a day" }
                    }
                }
                Number("Pauses count up to", "While a question waits for you, this many seconds without a key still count as practice. A longer wait does not count at all.",
                       usual: 30, $statistics.idle, 5...300, step: 5) { "\($0) s" }
            } header: {
                Text("Daily targets")
            } footer: {
                Text("How long you want to practise each training on a day. The home screen shows how much of it is done. Count-offs count as practice. Time in which you paused does not.")
            }
        }
        .font(.title3)
        .navigationTitle("Home screen and daily targets")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Between the rows of a form: the category of those that follow.
struct CategoryName: View {
    let category: Category

    init(_ category: Category) { self.category = category }

    var body: some View { Text(category.rawValue).font(.callout.bold()).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader) }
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
            Section {} footer: { Text("An area is one skill, such as 3 against 2. One that is off does not come. The number says how well it is learned, from 0 to 100%; what comes most often in music counts most. The lowest number comes first.") }
            ForEach(Subject.there.filter { !settings.practiceWithout.contains($0.rawValue) }) { subject in
                let areas = ([subject] + (subject == .technique ? [.passages] : [])).flatMap { own in courses[own].parts.map { Area(subject: own, part: $0) } }.filter { $0.home == subject }
                if !areas.isEmpty {
                    Section {
                        ForEach(areas) { area in
                            Toggle(Words(area.name, nil), isOn: Binding { !settings.practiceWithoutAreas.contains(area.id) } set: {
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
        }
        .font(.title3)
        .navigationTitle("Areas")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func state(_ course: Course, _ part: String) -> String {
        if Practice.waits(course.subject, courses.all(settings)) { return course.subject == .shift ? "after Playing by ear" : [.spare, .others].contains(course.subject) ? "after the first steps of Sight reading" : "after Chord notation" }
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
    private var first: Settings { .first }

    var body: some View {
        PaperForm {
            Section {
                ForEach(Category.of(Subject.there)) { category in
                    CategoryName(category)
                    ForEach(category.among(Subject.there)) { subject in
                        let isOn = !settings.practiceWithout.contains(subject.rawValue)
                        Toggle(subject.title, nil, isOn: Binding { isOn } set: {
                            if $0 { settings.practiceWithout.remove(subject.rawValue) } else { settings.practiceWithout.insert(subject.rawValue) }
                        })
                        // One is needed.
                        .disabled(isOn && Subject.there.allSatisfy { $0 == subject || settings.practiceWithout.contains($0.rawValue) })
                    }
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
                     + (off.contains(Subject.chords.rawValue) && played.contains { !off.contains($0.rawValue) } ? " Progressions, Lead sheets and Improvisation are played from chord symbols: with Chord notation off, the app assumes that you can read them." : ""))
            }
            Section {
                Aim(settings: $settings)
                Number("Progressions and Improvisation: one exercise on a day, at most", "An exercise rests until tomorrow once it went well, or after it came this many times.", usual: first.tries, $settings.tries, 1...20) { counted($0, "time") }
            } header: {
                Text("Target for reading, ear, theory and chords")
            } footer: {
                Text("It holds for the answers in “Notes and chords by ear”, “Playing by ear”, “Transposing by ear”, “Chord notation” and “Keys, intervals, analysis”, and for the notes in “Sight reading”, “Leaving notes out”, “Transposing at sight”, “Lead sheets”, “Progressions” and “Improvisation”.")
            }
            Section {
                Goal(settings: $settings, subject: .technique)
                Goal(settings: $settings, subject: .rhythm)
                Number("Done when perfect on", "On this many days an exercise of “Scales and exercises”, “Fingering” or “Rhythm”, or a passage of “Learn a piece”, has to be perfect at its goal tempo. Then it is done and comes back seldom.", usual: first.goalDays, $settings.goalDays, 1...30) { counted($0, "day") }
                Number("The hard spot alone after", "When an exercise of “Scales and exercises” or a passage gets no faster for this long, only the notes that go wrong come for a while.", usual: first.partTurns, $settings.partTurns, 0...30) { $0 == 0 ? "never" : counted($0, "day") + " without a gain" }
                NavigationLink { WallRules(rule: $settings.wall) } label: {
                    Text("Where a tempo stops")
                    Explanation(about: "When an exercise or a passage gets no faster although all is clean below, a trial of about a minute shows the place. Then you try another movement or other fingers there, and the piano decides.")
                }
                .accessibilityLabel("Where a tempo stops")
                Number("Put aside after", "When an exercise gets no faster for this many days, it is left out for a while.", usual: first.stuckTurns, $settings.stuckTurns, 0...30) { $0 == 0 ? "never" : counted($0, "day") + " without a gain" }
                Number("Put aside for", "How long such an exercise is left out. “No day”: it goes on as always.", usual: first.stuckDays, $settings.stuckDays, 1...60) { $0 == 1 ? "no day" : counted($0 - 1, "day") }
            } header: {
                Text("Target for exercises, rhythms and pieces: perfect")
            } footer: {
                Text("Perfect: every note right, on the beat and even. An exercise begins slowly and gets faster after each perfect time, until the first mistake. Then it goes back to just below that tempo and rests until the next day. So it gets up to its goal tempo over the days. It goes faster than that only when you set the tempo yourself, in the training itself. How large the steps are stands in the settings of “Scales and exercises”.")
            }
            Section {
                Number("An area has its turn for at least", "The time before the next area may come. “Scales and exercises”, “Fingering”, “Rhythm” and “Learn a piece” take the time they need.", usual: first.practiceShort, $settings.practiceShort, 1...settings.practiceBlock) { "\($0) min" }
                Number("An area has its turn for at most", "The time after which the next area comes. At the end of a session, what never runs out, such as Sight reading, gets twice as long.", usual: first.practiceBlock, $settings.practiceBlock, settings.practiceShort...60) { "\($0) min" }
                Number("New areas a day in each training", "How many new skills are begun on one day in each training. 0: nothing new.", usual: first.practiceNew, $settings.practiceNew, 0...10) { "\($0)" }
                Number("Weak areas of one training at work at a time", "No new skill is begun while this many of a training are still weak, under 25% learned. The groups of Scales and exercises take months and are begun all the same.", usual: first.practiceOpen, $settings.practiceOpen, 1...20) { "\($0)" }
                Number("Weak areas take turns within", "When a day is too short for all areas, keys that failed in an exercise come first, then the weak areas, under 25% learned: one of which nothing is learned every day, one near 25% after this long. The others follow, the firmer the later. What takes longer than one turn comes less often. “1 day”: what waited longest comes first, however weak it is.", usual: first.practiceGap, $settings.practiceGap, 1...30) { counted($0, "day") }
                Number("What you know comes back for at most", "How much of a day’s practice goes to what you have learned and what comes back so that you keep it, in all trainings and with your pieces together. What does not fit waits for the next days, the longest overdue first.", usual: first.practiceBack, $settings.practiceBack, 5...50, step: 5) { "\($0)% of the day" }
                Number("Next area without progress for", "When you have learned nothing new for this long, the next area comes earlier. The least time of an area is kept.", usual: first.practiceStall, $settings.practiceStall, 1...30) { "\($0) min" }
                Number("What comes next is announced for", "How long the name of the next area is shown before it opens.", usual: first.practiceCard, $settings.practiceCard, 1...30) { "\($0) s" }
                Number("A new day begins at", "Practice after midnight still counts for the day before, until this hour.", usual: 4, $dayBegins, 0...8) { "\($0):00" }
                Number("Suggests a break after", "After this much practice a message suggests a short break, before the next area. It stops nothing, unless you want messages to wait: in the settings of the home screen.", usual: first.practiceBreak, $settings.practiceBreak, 0...120, step: 5) { $0 == 0 ? "never" : "\($0) min" }
                Number("A session ends after", "Automatic practice ends by itself after this time, when the present area is over. “No time”: you end it yourself.", usual: nil, $settings.practiceLength, 0...180, step: 5) { $0 == 0 ? "no time" : "\($0) min" }
            } header: {
                Text("Turns")
            } footer: {
                Text("What is weakest comes first, for one short turn a day; then the next weakest, until everything was trained. When a day is too short for all weak areas, they take turns, so that none is left out for long. After that comes what never runs out: sight reading, transposing at sight, lead sheets, melodies by ear, improvisation. Progressions, Lead sheets and Improvisation wait until you can read the chords of their first exercise, and Leaving notes out and Playing with others until you are past the first steps of Sight reading. Only the time in which an exercise or a question is open counts for a turn and for a check-up: no count-off, no wait, no pause.")
            }
            Section {
                Toggle("Check-up at the very start of a training", "The first time, exercises from easy to hard find out where to begin. Off: every training begins with the easiest.", isOn: $checksUp)
                Number("A check-up takes at most", "The longest a check-up takes. Then the training begins with what was found until then.", usual: first.placeMinutes, $settings.placeMinutes, 3...60) { "\($0) min" }
                Number("Questions in a check-up, at most", "The most questions in a check-up of “Notes and chords by ear”, “Playing by ear”, “Transposing by ear”, “Chord notation” or “Keys, intervals, analysis”. Most end before.", usual: first.placeQuestions, $settings.placeQuestions, 10...300, step: 10) { "\($0)" }
                Number("Exercises in a check-up, at most", "The most exercises in a check-up of Rhythm, Transposing at sight, Progressions, Lead sheets, Leaving notes out, Improvisation or Playing with others. Sight reading ends after 10 at the latest.", usual: first.placeExercises, $settings.placeExercises, 4...60) { "\($0)" }
                Number("Check-up: harder from", "In a check-up, an exercise with this much right counts as known, and a harder one follows.", usual: first.placeShare, $settings.placeShare, 50...100, step: 5) { "\($0)% right" }
                Number("Check-up of “Scales and exercises”: faster from", "In the check-up, an exercise with this much right comes again, faster. With less, the training begins at the last tempo that went well. Leaps have a limit of their own, 85%.", usual: first.clean, $settings.clean, 80...100) { "\($0)% right" }
            } footer: {
                Text("It takes 3 to 10 minutes. What it passes counts as known once it was right on two later days.")
            }
            PedalRows(settings: $settings)
        }
        .font(.title3)
        .navigationTitle("Automatic practice")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct EarTrainingView: View {
    @State private var trainer: Asker
    @State private var settings = Settings.load()
    @State private var chooses = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        _trainer = State(initialValue: Asker(player, statistics, course))
    }

    var body: some View {
        TrainingView(title: trainer.course.subject.title, trainer: trainer, settings: $settings, isCovered: chooses,
                     isEmpty: !settings.autoNotes && (settings.asksNotes ? settings.notes.isEmpty : settings.heard.list.isEmpty)) {
            HeardView(trainer: trainer, settings: settings)
        } controls: {
            SoundSettings(settings: $settings, course: trainer.course, chooses: $chooses)
        }
        .sheet(isPresented: $chooses) { QuizChoice(settings: $settings, subject: .notes, chooses: $chooses) }
    }
}

/// Single notes, or one of the other questions.
struct HeardView: View {
    let trainer: Asker
    let settings: Settings

    var body: some View { if trainer.asksNotes(settings) { EarQuestion(trainer: trainer, settings: settings) } else { AskedView(trainer: trainer, settings: settings) } }
}

struct EarQuestion: View {
    @Environment(Midi.self) private var midi
    let trainer: Asker
    let settings: Settings

    private var row: EarRow { trainer.question?.row ?? EarRow([Int]()) }

    var body: some View {
        VStack(spacing: 16) {
            if let given = trainer.given {
                PlayedView(answer: given, verdict: trainer.verdict, settings: settings, room: room).frame(maxHeight: .infinity)
            } else {
                NotationView(moments: trainer.phase == .stopped ? [] : trainer.phase == .shown || trainer.isNamed ? row.moments : row.isGiven ? [[row.moments[0][0]]] : [], room: room, size: Double(settings.staffSize) / 100)
                    .frame(maxHeight: .infinity)
            }
            // While the player's own verdict is asked for, its room belongs to the notes.
            if !trainer.verdict.isOpen {
                Button(action: trainer.replay) {
                    Image(systemName: "speaker.wave.2.fill").font(.system(size: 30))
                        .frame(width: 88, height: 52).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play again")
            }
            Prompt(prompt, trainer.correct, trainer.course, pass: trainer.phase == .stopped ? nil : trainer.pass)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The staves for every question that these settings allow, as long as this one.
    private var room: StaffLayout.Room {
        let steps = (settings.autoNotes ? trainer.course.room : settings.notes).map { Written(key: $0).step }
        return .init(steps: (steps.min() ?? 28)...(steps.max() ?? 34), count: row.moments.isEmpty ? settings.autoNotes ? 1 : settings.count : row.moments.count, chords: !row.isLine)
    }

    private var prompt: String { settings.autoNotes && trainer.course.isPlacing ? [trainer.course.placingText, state].filter { $0 != " " }.joined(separator: ": ") : state }

    private var state: String {
        if trainer.incorrect, let judged = trainer.judged {
            if judged.isApart { return "The right notes, but not together" }
            if row.isPiece { return "\(SkillReport.percent(judged.share)) of the notes; \(SkillReport.percent(EarRow.enough)) are enough" }
            if judged.isShifted { return row.notes.count == 1 ? "The right note, in another octave" : "The right notes, in another octave" }
        }
        if !settings.autoNotes, settings.notes.isEmpty { return "No chosen note in this range" }
        if trainer.given != nil, !trainer.isNamed { return " " }
        switch trainer.phase {
        case .answering:
            let count = row.notes.count, what = row.item.split(separator: ":").first
            if trainer.isNamed { return "New note: \(trainer.course.name(row.item))" }
            if trainer.isNew { return "A new note: play what you hear" }
            if count == 1 { return "Play the note" }
            let task = row.isLine ? "Play the \(count) notes" : what == "p" ? "Play the \(row.moments.count) pairs" : what == "m" ? "Play notes and \(row.item.contains("pair") ? "pairs" : "chords")"
                : what == "r" ? row.item == "r:1" ? "Play the bar with both hands" : "Play the \(row.item.dropFirst(2)) bars with both hands" : "Play with both hands"
            return "\(task)\(row.isGiven ? ", the first note stands there" : ""): \(trainer.reached) of \(count)\(row.isLine ? "" : " notes")"
        // Where it is from.
        case .shown: return trainer.isNamed ? "New note: \(trainer.course.name(row.item))" : row.title ?? " "
        case .stopped: return " "
        case .playing: return "Listen"
        }
    }
}

struct ChordTrainingView: View {
    @Environment(Midi.self) private var midi
    @State private var trainer: Asker
    @State private var settings = Settings.load()
    @State private var chooses = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        _trainer = State(initialValue: Asker(player, statistics, course))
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
    let trainer: Asker
    let settings: Settings

    private var sign: ChordSign? { trainer.question?.sign }
    /// The answer, or the notes that help.
    private var notes: [Written] { trainer.phase == .shown || trainer.helps ? trainer.question?.answer.first ?? [] : [] }

    var body: some View {
        VStack(spacing: 16) {
            GeometryReader { area in
                // In landscape there is no height for the notes below the symbol; upright only with many rows of errors, as the notes need 160 points.
                let layout = isAcross ?? (area.size.width > 2 * area.size.height) || area.size.height < 330 ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 16))
                layout {
                    VStack(spacing: 4) {
                        Text(sign?.symbol ?? " ").font(.system(size: 96, weight: .medium))
                            .lineLimit(1).minimumScaleFactor(0.4)
                        // Once there is an answer, the usual way of writing it.
                        Text(usual ?? " ").font(.title).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    Group {
                        if let given = trainer.given { PlayedView(answer: given, verdict: trainer.verdict, settings: settings) } else if notes.isEmpty { Color.clear } else { NotationView(moments: [notes], size: Double(settings.staffSize) / 100) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Prompt(prompt, trainer.correct, trainer.course, pass: trainer.phase == .stopped ? nil : trainer.pass)
        }
    }

    private var prompt: String {
        guard let sign else { return "No chord is chosen" }
        if trainer.isTurned { return "The notes are right, the lowest one is not" }
        if let given = trainer.given { return given.isIncomplete ? "The chord was not complete" : " " }
        return trainer.phase == .shown ? " " : trainer.helps ? "Play these notes" : settings.autoChords && trainer.course.isPlacing ? "\(trainer.course.placingText): Play the chord" : sign.isNew ? "New chord"
            : sign.newWriting != nil ? "New way of writing" : "Play the chord"
    }

    private var usual: String? {
        guard let sign, !notes.isEmpty else { return nil }
        let name = Chord(root: sign.chord.root, type: sign.chord.type, bass: sign.chord.bass).symbol
        return name == sign.symbol ? nil : "= \(name)"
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
    /// The most of the page's height that the settings take.
    var share = 0.38
    /// The question needs the whole width: what else stands beside it goes below.
    var isBroad = false
    @ViewBuilder let question: Question
    @ViewBuilder let controls: Controls
    @State private var showsProgress = false
    @State private var showsSettings = false

    private var course: Course { trainer.course }
    private var subject: Subject { course.subject }

    var body: some View {
        GeometryReader { area in
            let wide = area.size.width > area.size.height
            let row = AnyLayout(HStackLayout(spacing: 24)), column = AnyLayout(VStackLayout(spacing: 24))
            VStack(spacing: 24) {
                (wide && !isBroad ? row : column) {
                    question.frame(maxWidth: .infinity, maxHeight: .infinity).environment(\.isAcross, wide)
                        .work(trainer, settings, waiting: settings.waitForPedal, isCovered: isCovered || showsProgress || showsSettings, isEmpty: isEmpty, isTitled: true) { if !$0 { trainer.start(settings) } }
                    if !(wide && isBroad) { errors(wide) }
                }
                (wide ? row : column) {
                    if wide, isBroad { below(area.size.height).frame(maxHeight: .infinity, alignment: .top); errors(wide) } else { below(area.size.height) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(24)
        }
        .background(Color.paper)
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: subject, color: settings.color(.wrong)) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .toolbar { ToolbarItem(placement: .topBarLeading) { ScoreText(score: trainer.score) } }
        .toolbar { SettingsButton(shows: $showsSettings) }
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

    private func errors(_ wide: Bool) -> some View {
        ErrorsView(subject: subject, rows: settings.errors, color: settings.color(.wrong), showsProgress: $showsProgress)
            .padding(16)
            .background(Color.card, in: .rect(cornerRadius: 16))
            .frame(width: wide ? 400 : nil)
    }

    /// The question keeps its room: the settings scroll where they need more than theirs.
    private func below(_ height: CGFloat) -> some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 16) { controls }.padding(24)
            ScrollView { VStack(spacing: 16) { controls }.padding(24) }.scrollIndicatorsFlash(onAppear: true)
        }
        .font(.title3)
        .frame(maxHeight: share * height)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color.card, in: .rect(cornerRadius: 16))
    }
}

/// Whether it was right, what to do now, and "I don't know" while a question is open. They give their place to the sign of the pedal.
struct Prompt: View {
    @Environment(\.sign) private var sign
    let text: String
    let correct: Bool?
    let course: Course
    /// Nothing while no question is open.
    let pass: (() -> Void)?

    init(_ text: String, _ correct: Bool?, _ course: Course, pass: (() -> Void)?) {
        (self.text, self.correct, self.course, self.pass) = (text, correct, course, pass)
    }

    var body: some View {
        VStack(spacing: 16) {
            Verdict(correct: correct)
            Text(text).font(.title2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
            if let pass { PassButton(course: course, action: pass) }
        }
        // As high as the panel for the player's own verdict with a line above it, so that it covers no notes.
        .frame(maxWidth: .infinity, minHeight: sign?.verdict == nil ? nil : 104)
        .opacity(sign == nil ? 1 : 0)
        .overlay(alignment: .bottom) {
            VStack(spacing: 4) {
                // The panel has the app's verdict; what else is said of the answer stands above it.
                if sign?.verdict?.own.stage == .told { Text(text).font(.title2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.5) }
                sign?.clipShape(.rect(cornerRadius: 16))
            }
        }
    }
}

/// How much was right since the start, beside Back: of answers their number, too; of notes it would say little.
struct ScoreText: View {
    private let score: Score?, share: Double?

    init(score: Score) { (self.score, share) = (score, score.answers == 0 ? nil : Double(score.right) / Double(score.answers)) }
    init(share: Double?) { (score, self.share) = (nil, share) }

    var body: some View {
        if let text = share?.formatted(.percent.precision(.fractionLength(0))) {
            Text((score.map { "\($0.right)/\($0.answers)   " } ?? "") + text)
                .font(.title2.bold()).monospacedDigit().fixedSize()
                .accessibilityLabel(score.map { "Score \($0.right) of \($0.answers), \(text)" } ?? "Accuracy \(text)")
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
                    learning(most).fixedSize()
                    if most > 2 { learning(most - 1).fixedSize() }
                    if most > 1 { learning(1).fixedSize() }
                    learning(min(1, most))
                }
            }
            // What comes next goes below where there is no room for it; the name of a piece needs the whole line.
            let next = course.climbs ? course.newest : course.upcoming.map(course.name)
            ViewThatFits(in: .horizontal) {
                if !course.climbs { HStack(spacing: 28) { known; if let next { fact("Next", next) } }.fixedSize() }
                VStack(alignment: .leading, spacing: 14) { HStack(spacing: 28) { known }; if let next { fact("Next", next) } }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var checkUp: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(course.isPlacing ? course.placingText : "Begins with a check-up").bold()
                Text("Finds out in a few minutes where to begin, from easy to hard.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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
                    Text(course.short(item)).bold()
                    if course.needed(item) > 8 {
                        Text("\(right) of \(course.needed(item))").foregroundStyle(.secondary).monospacedDigit()
                    } else {
                        HStack(spacing: 5) {
                            ForEach(0..<course.needed(item), id: \.self) {
                                Circle().fill($0 < right ? Color.accentColor : Color.track).frame(width: 11, height: 11)
                            }
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Learning \(course.name(item)): \(right) of \(course.needed(item))")
            }
            if count == 0 { Text("Nothing new").foregroundStyle(.secondary) }
            if learning.count > count, count > 0 { Text("and \(learning.count - count) more").foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var known: some View {
        fact("Known", course.standing)
        if course.subject == .chords { fact("Reads the symbols of tunes", "up to level \(course.settings.symbolLevel(of: course.items(.known)))") }
        if course.subject == .notes { fact("Chords of tunes known by ear", course.tuneChords) }
        fact("Due today", "\(course.due.count)")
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

/// Two settings beside each other; one under the other in a narrow window or with large text, where their words would break.
struct Pair<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var size
    @Environment(\.dynamicTypeSize) private var type
    @ViewBuilder let content: Content

    var body: some View {
        if size == .compact || type.isAccessibilitySize { VStack(spacing: 16) { content } } else { HStack(alignment: .top, spacing: 32) { content } }
    }
}

struct SoundSettings: View {
    @Binding var settings: Settings
    let course: Course
    @Binding var chooses: Bool
    /// In the automatic mode both come, and what stands below is of the one or of the other.
    @State private var isNotes = true

    var body: some View {
        Toggle(.automatic, isOn: $settings.autoNotes)
        if settings.autoNotes { CourseView(course: course) }
        Picker(settings.autoNotes ? "Settings of" : "What is asked", nil, selection: settings.autoNotes ? $isNotes : $settings.asksNotes) {
            Text("Single notes").tag(true)
            Text("Intervals, chords and more").tag(false)
        }
        .pickerStyle(.segmented)
        if settings.autoNotes ? isNotes : settings.asksNotes { notes } else { QuizRows(settings: $settings, subject: .notes, chooses: $chooses) }
    }

    @ViewBuilder private var notes: some View {
        Pair {
            Seconds("Length of each note", "How long each note of a question sounds. Shorter is harder.", usual: Settings.first.duration, $settings.duration, least: 0.1)
            Seconds("Silence after each note", "The silence between the notes of a question, and before the next question. Shorter is harder.", usual: Settings.first.spacing, $settings.spacing, least: 0)
        }
        if !settings.autoNotes { material }
        Pair {
            Toggle(.playAnswer, isOn: $settings.repeatCorrect)
            Toggle(.showAnswer, isOn: $settings.showAnswer)
        }
    }

    @ViewBuilder private var material: some View {
        Pair {
            Labeled(.range) {
                HStack(spacing: 6) {
                    NotePicker(title: "Lowest note", value: $settings.low, range: 21...settings.high)
                    Text("–")
                    NotePicker(title: "Highest note", value: $settings.high, range: settings.low...108)
                }
                .fixedSize()
            }
            Number("Notes in a row", "How many notes each question has, one after the other. More is harder.", usual: nil, $settings.count, 1...Int.max) { "\($0)" }
        }
        VStack(alignment: .leading, spacing: 6) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], spacing: 8) {
                ForEach([(EarRow.single, "One note after the other")] + ["p", "m", "b", "r"].map { ($0, EarRow.together[$0]!) }, id: \.0) { kind, name in
                    Chip(title: name, on: settings.rowKinds.contains(kind)) { settings.rowKinds.formSymmetricDifference([kind]) }
                }
            }
            let items = settings.rowItems, without = ["p", "m", "b", "r"].filter { kind in settings.rowKinds.contains(kind) && !items.contains { $0.hasPrefix(kind) } }
            if !without.isEmpty { Explanation(about: "The range is too small for: \(without.map { EarRow.together[$0]! }.joined(separator: ", ")). Both hands need an octave, bars of pieces two.") }
            if settings.rowKinds.contains("r") { Number("Bars of a piece at once", "85% of their notes are enough. They need a range of two octaves.", usual: Settings.first.rowBars, $settings.rowBars, 1...8) { "\($0)" } }
        }
        KeyPicker("Notes asked", "Which of the 12 notes come, in every octave of the range.", keys: $settings.keys)
    }
}

struct ChordSettings: View {
    @Binding var settings: Settings
    let course: Course
    @Binding var chooses: Bool

    var body: some View {
        Pair {
            Toggle(.automatic, isOn: $settings.autoChords)
            Seconds(.pause, usual: Settings.first.chordSpacing, $settings.chordSpacing, least: 0)
        }
        if settings.autoChords { CourseView(course: course) } else { material }
        Pair {
            Toggle(.playAnswer, isOn: $settings.chordRepeat)
            Toggle(.showAnswer, isOn: $settings.chordShowAnswer)
        }
    }

    @ViewBuilder private var material: some View {
        Choice("Chords from", "“Most frequent”: the chords that stand most often in written music. “Chosen”: the ones that you ticked.", [false, true], $settings.byFrequency) { $0 ? "Most frequent" : "Chosen" }
        if settings.byFrequency {
            ChordCount(.frequent, settings: settings, count: $settings.frequentCount)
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
            Section("Roots") { VStack(spacing: 16) { KeyPicker("Root notes", nil, keys: $settings.roots) } }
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

struct KeyPicker: View {
    let words: Words
    @Binding var keys: Set<Int>

    init(_ name: String, _ about: String?, keys: Binding<Set<Int>>) { (words, _keys) = (Words(name, about), keys) }

    var body: some View {
        Labeled(words) {
            HStack(spacing: 20) {
                ForEach([("All", Set(0..<12)), ("White", Set(0..<12).subtracting(blackKeys)), ("Black", blackKeys), ("None", Set())], id: \.0) { name, some in
                    // With two lines beside them the buttons would lose the name.
                    if words.about == nil { Button(name) { keys = some } } else { Button(name) { keys = some }.accessibilityLabel("\(words.name), \(name)") }
                }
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
                .foregroundStyle(on ? .primary : Color.reading)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
