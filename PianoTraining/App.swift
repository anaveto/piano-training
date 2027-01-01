import SwiftUI

@main
struct PianoTrainingApp: App {
    @State private var midi: Midi
    @State private var player: Player
    @State private var statistics = Statistics()
    @State private var courses = Courses.shared

    init() {
        Watch.shared.begin()
        Others.found = { Duets.shared.has($0, $1, $2) }
        let midi = Midi.shared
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
        _ = ScreenKeyboard.shared
        // For the checks: every setting with its place, as `-listSettings <file>` asks for.
        if let file = UserDefaults.standard.string(forKey: "listSettings") {
            SettingsPages(midi: midi, player: _player.wrappedValue, statistics: _statistics.wrappedValue).write(to: URL(filePath: file))
            exit(0)
        }
    }

    var body: some Scene {
        WindowGroup {
            HomeView(courses: courses).environment(midi).environment(player).environment(statistics)
                .overlay { NoticeView() }
                .toggleStyle(SwitchToggleStyle(tint: .on))
                .onOpenURL { Inbox.shared.file = $0 }
                .onChange(of: Store.shared.settings.acts) { midi.acts = Store.shared.settings.acts }
        }
        .commands { MenuBar() }
    }
}

/// The trainings' automatic modes.
@MainActor
struct Courses {
    static let shared = Courses()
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
        Takes.room = { Store.shared.settings.room }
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

    /// Every training goes on by these settings.
    func adopt(_ settings: Settings) { for subject in Subject.allCases { self[subject].adopt(settings) } }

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
    @Stored var settings
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        NavigationStack {
            GeometryReader { area in
                let width = area.size.width, isLow = width > area.size.height
                ScrollView {
                    VStack(spacing: isLow ? 14 : 20) {
                        KeyboardCard()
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
            .onPaper()
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) { SettingsButton(shows: $showsSettings); AboutButton(nil, settings) }
            }
            .sheet(isPresented: $showsSettings) { SettingsMenu() }
            .onAppear {
                midi.open(true)
                SkillMap.shared.refresh()
                Speeds.shared.readTurns(.load())
                Inbox.shared.isOpen = false
            }
            .onDisappear { midi.open(false) }
            .navigationDestination(isPresented: $opensPieces) { Same(CategoryPage(places: Category.pieces.places, courses: courses, place: .training(.passages))) }
            .onChange(of: Inbox.shared.file, initial: true) { if Inbox.shared.file != nil, !Inbox.shared.isOpen { opensPieces = true } }
        }
        .onChange(of: scenePhase) { if scenePhase == .active { midi.comeBack() } else if scenePhase == .background { midi.goAway() } }
        .task(id: scenePhase == .active) { if scenePhase == .active { await Books.takeIncoming() } }
        .onChange(of: scenePhase == .active && midi.connected != nil && player.output == .iPad, initial: true) {
            player.playKeys($1)
        }
    }

    /// The numbers take little room until they are opened; what was opened stays so.
    @ViewBuilder private func numbers(isWide: Bool) -> some View {
        let weakest = WeakestView(courses: courses, settings: settings, isOpen: opened("weakest"))
        let week = WeekView(wrong: settings.color(.wrong), courses: courses, subjects: shown, isOpen: opened("week"))
        if isWide {
            HStack(alignment: .top, spacing: 16) {
                weakest
                week
            }
        } else {
            VStack(spacing: 14) { weakest; week }
        }
    }

    private func opened(_ card: String) -> Binding<Bool> {
        Binding { settings.homeOpen.contains(card) } set: { isOpen in
            // Another page may have changed the settings since.
            var now = Store.shared.settings
            if isOpen { now.homeOpen.insert(card) } else { now.homeOpen.remove(card) }

            withAnimation(now.moving) { settings = now }
        }
    }

    /// One tap, and the app leads through everything; below it what it begins with, and why.
    private var practice: some View {
        let chosen = courses.all(settings), first = Practice.needed(chosen)
        return NavigationLink { Same(AutomaticView(player: player, courses: courses)) } label: {
            VStack(spacing: 4) {
                Text("Automatic practice").font(.title.bold())
                if let first { Text("\(first.title). \(first.reason)").font(.title3).lineLimit(type.isAccessibilitySize ? nil : 2).minimumScaleFactor(0.7) }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).padding(.vertical, 8)
        }
        .buttonStyle(.main)
        .disabled(chosen.isEmpty)
        .accessibilityLabel("Automatic practice")
    }

    /// What would otherwise go wrong without a word.
    @ViewBuilder private var notices: some View {
        let none = courses.empty(settings), waiting = none.filter { courses[$0].lacksKeys }, empty = none.filter { !waiting.contains($0) }
        ForEach(Kept.lost + (empty.isEmpty ? [] : ["Left out of Automatic practice, because nothing goes with what is chosen there: " + empty.map(\.title).joined(separator: " · ")])
                + (waiting.isEmpty ? [] : ["Left out of Automatic practice until a keyboard with more keys is connected: " + waiting.map(\.title).joined(separator: " · ")]), id: \.self) {
            Text($0).font(.title3).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 12).background(Color.card, in: .rect(cornerRadius: 16))
        }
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
                Text(midi.state(of: keyboard.id)).foregroundStyle(Color.secondary)
            } else if Keyboards.shared.book[keyboard.id] == nil { Text("New").foregroundStyle(Color.secondary) }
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

/// All settings there are: the top page of the menu, and below it every other one.
struct SettingsPages: Rowed {
    let midi: Midi, player: Player, statistics: Statistics
    @Stored var settings
    private var courses: Courses { .shared }

    var rows: some Part {
        let off = Subject.there.filter { settings.practiceWithout.contains($0.rawValue) }
        Section {
            Page("Automatic practice", "Which trainings come, for how long, and in which order.", detail: off.isEmpty ? "With all \(Subject.there.count) trainings" : "Without " + off.map(\.title).joined(separator: " · ")) { PracticeRows(courses: courses) }
            Page("Home screen and daily targets", "Which trainings the home screen shows, and how many minutes a day each one gets.") { HomeRows(statistics: statistics) }
            Only(PieceList.isThere) { Page("Repertoire", "What the app suggests to learn next.") { Section { WishRows() } } }
            Page("Print", "The paper, and how large the staff is on it.") { Section { PrintRows() } }
            Page("Sound and keyboard", "What plays the sound and how loud, and which keyboard the app listens to.") { SoundRows(midi: midi, player: player) }
            Page(.notices) { NoticeRows() }
            Page(.verdict) { VerdictRows() }
            Seconds("Animations", "How long parts of a page take to open, close or move. 0: at once. The scroll of the music has its own setting, in “Sheet music and colors”.",
                    usual: Settings.first.motion, $settings.motion, least: 0, most: 1)
        }
        Each(Category.of(Subject.there)) { category in
            Section(category.rawValue) { Each(category.among(Subject.there)) { subject in Page(subject.title, nil) { TrainingRows(course: courses[subject]) } } }
        }
        Section("The same in all trainings") {
            Page(.strictness) { StrictRows() }
            Page(.beat) { BeatRows() }
            Page(.gettingFaster) { TempoRows() }
            Page(.signs) { LoudnessRows() }
            Page(.look) { LookRows() }
            Page(.questions) {
                Section {
                    Seconds(.firstWait, usual: Settings.first.firstWait, $settings.firstWait, least: 0)
                    Number(.staffSize, usual: Settings.first.staffSize, $settings.staffSize, 40...200, step: 10) { "\($0)%" }
                }
            }
            Page(.pedals) { PedalRows(settings: $settings) }
            ErrorCount()
        }
        Aside {
            SwiftUI.Section {
                ResetButton(title: "Default values of what all trainings share", loss: "Strictness, count-off, how new music goes on, ticks, tempo, loudness signs, the look of the sheet music, the wait before questions and the rows under “Most errors” go back to their first values. The settings of each training, answers and progress stay.") { settings.share(.first) }
                ResetButton(title: "Default values of home screen, automatic practice and sound", loss: "The trainings on the home screen, the daily targets, the pause, breaks and messages, your own verdict, automatic practice, the sound and its loudness go back to their first values, and hidden sounds of the metronome are in their lists again. The settings of each training and what all trainings share stay, and so do answers and progress.") {
                    let first = Settings()
                    (settings.practiceLow, settings.practiceHigh, settings.practiceShort) = (first.practiceLow, first.practiceHigh, first.practiceShort)
                    (settings.practiceBlock, settings.practiceLength, settings.practiceWithout) = (first.practiceBlock, first.practiceLength, first.practiceWithout)
                    settings.practiceCheckUp = first.practiceCheckUp
                    (settings.practiceWithoutAreas, settings.practiceNew, settings.practiceOpen, settings.practiceGap, settings.practiceBreak) = (first.practiceWithoutAreas, first.practiceNew, first.practiceOpen, first.practiceGap, first.practiceBreak)
                    (settings.practiceCard, settings.practiceStall, settings.practiceBack) = (first.practiceCard, first.practiceStall, first.practiceBack)
                    settings.placeShare = first.placeShare
                    (settings.clean, settings.tries, settings.goalDays, settings.partTurns, settings.stuckTurns, settings.stuckDays) = (first.clean, first.tries, first.goalDays, first.partTurns, first.stuckTurns, first.stuckDays)
                    UserDefaults.standard.removeObject(forKey: "checkUp")
                    (settings.hidden, settings.homeOpen, settings.motion) = ([], [], first.motion)
                    (settings.otherBreak, settings.breakLength, settings.noticeHolds, settings.noticeSeconds) = (first.otherBreak, first.breakLength, first.noticeHolds, first.noticeSeconds)
                    (settings.verdictEverywhere, settings.verdictIn, settings.verdictNear) = (first.verdictEverywhere, first.verdictIn, first.verdictNear)
                    UserDefaults.standard.removeObject(forKey: "dayBegins")
                    (statistics.targets, statistics.idle) = ([:], 30)
                    (player.output, player.velocity, player.fading, player.clicksOnKeyboard, player.beatLevel, player.subdivisionLevel) = (.separate, 49, 20, true, 100, 100)
                    player.resetSounds()
                    (player.listenTempo, player.listenMetre) = (MetronomeAudition.first.tempo, MetronomeAudition.first.metre)
                    UserDefaults.standard.removeObject(forKey: MetronomeSound.defaultsKey)
                    UserDefaults.standard.removeObject(forKey: MetronomeLevels.legacyKey)
                }
            } footer: { Text("The keyboard stays as chosen.") }
        }
    }
}

/// Where the app sounds and how loud, and the keyboard that it listens to.
struct SoundRows: Rowed {
    let midi: Midi, player: Player
    @Stored var settings

    var rows: some Part {
        @Bindable var player = player
            Section {
                let words = Words("Sound", "Where the app's notes and your keys sound. With everything on the keyboard a Kawai piano can play the metronome, too.")
                Aside { Explanation(about: words.about) }
                Setting(words, also: Output.allCases.map(\.rawValue)) { Picker(words, selection: $player.output) { ForEach(Output.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.inline).labelsHidden() }
                Number("Loudness of the app", "How loud all notes are that the app plays: questions, the other hand, bass and tunes. The keys of the piano stay as they are.", usual: 49, $player.velocity, 4...124, step: 5) { "\(loudness($0)) (\($0) of 127)" }
                Aside { MetronomeBeatVolume() }
                Aside { MetronomeSubdivisionVolume() }
                Aside { SameSoundRow() }
                Aside { KeyboardBeatSoundRow() }
                Aside { KeyboardSubdivisionSoundRow() }
                Aside { IPadBeatSoundRow() }
                Aside { IPadSubdivisionSoundRow() }
                Aside { HiddenSoundsRow() }
                Aside { MetronomeListenTempoRow() }
                Aside { MetronomeListenTimeSignatureRow() }
                Aside { MetronomeListenRow() }
                When(player.output == .keyboard, "Sound", "from the keyboard") { Toggle(.pianoClicks, isOn: $player.clicksOnKeyboard) }
                // The recordings play only then; the keyboard and the sampler end a note by themselves.
                When(player.output == .separate || player.output == .keyboard && midi.connected != nil && !midi.receives, "Sound", "from the iPad") {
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
              Aside {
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
              Only(midi.selectedID != nil) {
                Number("Number of keys", "How many keys the keyboard in use has. Nothing comes that needs more. Each keyboard has its own number.", usual: nil, Binding { Keyboards.shared.book.current?.keys ?? 88 } set: { Keyboards.shared.set(keys: $0) }, 25...88) { "\($0) keys" }
                Toggle("Only a part of the keys", "Whatever you have to play, and all that you have to find by ear, stays between two keys that you choose. Each keyboard has its own.", isOn: part.isSet)
                When(Keyboards.shared.book.current?.only != nil, "Only a part of the keys") {
                    Labeled("From the lowest to the highest key", "What does not fit between them waits, and its training says so. With fewer keys than a training needs nothing of it comes.") {
                        HStack(spacing: 6) {
                            NotePicker(title: "Lowest key", value: part.lowest, range: 21...part.highest.wrappedValue)
                            Text("–")
                            NotePicker(title: "Highest key", value: part.highest, range: part.lowest.wrappedValue...part.most)
                        }
                        .fixedSize()
                    }
                }
              }
              Aside { if let own = Keyboards.shared.book.current { Button("Forget \(own.name)", role: .destructive) { midi.forget(own.id) } } }
            }
    }

    /// The part of the keys that is set by hand for the keyboard in use: at first all that it has.
    private var part: (isSet: Binding<Bool>, lowest: Binding<Int>, highest: Binding<Int>, most: Int) {
        let keyboards = Keyboards.shared, keys = keyboards.book.current?.keys ?? 88, own = keyboards.book.current?.only ?? Room(keys: keys).range
        return (Binding { keyboards.book.current?.only != nil } set: { keyboards.set(only: $0 ? Room(keys: keys).range : nil) },
                Binding { own.lowerBound } set: { keyboards.set(only: $0...max($0, own.upperBound)) },
                Binding { own.upperBound } set: { keyboards.set(only: min($0, own.lowerBound)...$0) }, min(108, own.lowerBound + keys - 1))
    }

    /// The words of sheet music for how hard a key is struck.
    private func loudness(_ velocity: Int) -> String {
        [(24, "very, very soft"), (41, "very soft"), (56, "soft"), (72, "medium soft"), (88, "medium loud"), (104, "loud"), (127, "very loud")]
            .first { velocity <= $0.0 }!.1
    }
}

/// Which trainings the home screen shows, and how long each is to be practised every day.
struct HomeRows: Rowed {
    let statistics: Statistics
    @Stored var settings

    var rows: some Part {
        @Bindable var statistics = statistics
            Section {
                Each(Category.allCases) { category in
                    Aside { CategoryName(category) }
                    Each(category.places) { place in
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
            Titled("Daily targets") {
            Section {
                Each(Category.of(Subject.there)) { category in
                    Aside { CategoryName(category) }
                    Each(category.among(Subject.there)) { subject in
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
    }
}

/// Between the rows of a form: the category of those that follow.
struct CategoryName: View {
    let category: Category

    init(_ category: Category) { self.category = category }

    var body: some View { Text(category.rawValue).font(.callout.bold()).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader) }
}

extension HomeRows {
    private func minutes(_ subject: Subject) -> Binding<Int> {
        Binding { Int((statistics.target(subject) ?? 0) / 60) } set: { statistics.targets[subject.rawValue] = $0 }
    }
}

/// Every area that automatic practice goes through, with how well it is learned; each can be left out.
struct AreaRows: Rowed {
    let courses: Courses
    @Stored var settings

    var rows: some Part {
            Section { Aside { EmptyView() } } footer: { Text("An area is one skill, such as 3 against 2. One that is off does not come. The number says how well it is learned, from 0 to 100%; what comes most often in music counts most. The lowest number comes first.") }
            Each(Subject.there.filter { !settings.practiceWithout.contains($0.rawValue) }) { subject in
                let areas = ([subject] + (subject == .technique ? [.passages] : [])).flatMap { own in courses[own].parts.map { Area(subject: own, part: $0) } }.filter { $0.home == subject }
                Only(!areas.isEmpty) {
                    Titled(subject.title) {
                    Section {
                        Each(areas) { area in
                            let words = Words(area.name, area.about)
                            Toggle(words, isOn: Binding { !settings.practiceWithoutAreas.contains(area.id) } set: {
                                if $0 { settings.practiceWithoutAreas.remove(area.id) } else { settings.practiceWithoutAreas.insert(area.id) }
                            }) {
                                HStack {
                                    Named(words, stacked: true)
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
    }

    private func state(_ course: Course, _ part: String) -> String {
        if Practice.waits(course.subject, courses.all(settings)) {
            return course.subject == .shift ? "after Playing by ear" : [.spare, .others].contains(course.subject) ? "after the first steps of Sight reading" : part == SoloWay.few.rawValue ? "when all else had its turn" : "after Chord notation"
        }
        if course.awaitsPlacement { return "check-up first" }
        guard course.isAtWork(part) else { return "not begun" }
        return SkillReport.percent(course.strength(part)) + (course.isTrained(part) ? ", trained today" : "")
    }
}

struct PracticeRows: Rowed {
    let courses: Courses
    @Stored var settings
    private var first: Settings { .first }

    var rows: some Part {
            Section {
                Each(Category.of(Subject.there)) { category in
                    Aside { CategoryName(category) }
                    Each(category.among(Subject.there)) { subject in
                        let isOn = !settings.practiceWithout.contains(subject.rawValue)
                        Toggle(subject.title, nil, isOn: Binding { isOn } set: {
                            if $0 { settings.practiceWithout.remove(subject.rawValue) } else { settings.practiceWithout.insert(subject.rawValue) }
                        })
                        // One is needed.
                        .disabled(isOn && Subject.there.allSatisfy { $0 == subject || settings.practiceWithout.contains($0.rawValue) })
                    }
                }
                Page("Areas", "Every area can be left out. It says how well each is learned.", detail: settings.practiceWithoutAreas.isEmpty ? nil : "\(settings.practiceWithoutAreas.count) left out") { AreaRows(courses: courses) }
            } header: {
                Text("Trainings it goes through")
            } footer: {
                let off = settings.practiceWithout, played: [Subject] = [.harmony, .leads, .solo]
                Text("One that is off never comes in automatic practice. Its own button on the home screen stays."
                     + (off.contains(Subject.chords.rawValue) && played.contains { !off.contains($0.rawValue) } ? " Progressions, Lead sheets and Improvisation are played from chord symbols: with Chord notation off, the app assumes that you can read them." : ""))
            }
            Section {
                Aim()
                Number("Progressions and Improvisation: one exercise on a day, at most", "An exercise rests until tomorrow once it went well, or after it came this many times.", usual: first.tries, $settings.tries, 1...20) { counted($0, "time") }
            } header: {
                Text("Target for reading, ear, theory and chords")
            } footer: {
                Text("It holds for the answers in “Notes and chords by ear”, “Playing by ear”, “Transposing by ear”, “Chord notation” and “Keys, intervals, analysis”, and for the notes in “Sight reading”, “Leaving notes out”, “Transposing at sight”, “Lead sheets”, “Progressions” and “Improvisation”.")
            }
            Section {
                Aside {
                    Goal(subject: .technique)
                    Goal(subject: .rhythm)
                }
                Number("Done when perfect on", "On this many days an exercise of “Scales and exercises”, “Fingering” or “Rhythm”, or a passage of “Learn a piece”, has to be perfect at its goal tempo. Then it is done and comes back seldom.", usual: first.goalDays, $settings.goalDays, 1...30) { counted($0, "day") }
                Number("The hard spot alone after", "When an exercise of “Scales and exercises” or a passage gets no faster for this long, only the notes that go wrong come for a while.", usual: first.partTurns, $settings.partTurns, 0...30) { $0 == 0 ? "never" : counted($0, "day") + " without a gain" }
                Page(WallRules.words) { WallRules() }
                Number("Put aside after", "When an exercise gets no faster for this many days, it is left out for a while.", usual: first.stuckTurns, $settings.stuckTurns, 0...30) { $0 == 0 ? "never" : counted($0, "day") + " without a gain" }
                Number("Put aside for", "How long such an exercise is left out. “No day”: it goes on as always.", usual: first.stuckDays, $settings.stuckDays, 1...60) { $0 == 1 ? "no day" : counted($0 - 1, "day") }
            } header: {
                Text("Target for exercises, rhythms and pieces: perfect")
            } footer: {
                Text("Perfect: every note right, on the beat and even. An exercise begins slowly and gets faster after each perfect time, until the first mistake. Then you play it some times in free tempo, and it comes back at the tempo that was perfect. Perfect there again, it rests until the next day. So it gets up to its goal tempo over the days. It goes faster than that only when you set the tempo yourself, in the training itself. How large the steps are stands under “\(Words.gettingFaster.name)”.")
            }
            Section {
                Number("An area has its turn for at least", "Before this time an area does not end because all of it is learned or nothing gets better. A rhythm has its turn until it rests.", usual: first.practiceShort, $settings.practiceShort, 1...settings.practiceBlock) { "\($0) min" }
                Number("An area has its turn for at most", "What is begun is finished with all its tries, also after this time. Something new begins only if the area then ends nearer to it, by how long such a thing takes you.", usual: first.practiceBlock, $settings.practiceBlock, settings.practiceShort...60) { "\($0) min" }
                Number("New areas a day in each training", "Each training has one turn a day. 1: it may begin a new skill on it. 0: nothing new.", usual: first.practiceNew, $settings.practiceNew, 0...1) { "\($0)" }
                Number("Weak areas of one training at work at a time", "No new skill is begun while this many of a training are still weak, under 25% learned. The groups of Scales and exercises take months and are begun all the same.", usual: first.practiceOpen, $settings.practiceOpen, 1...20) { "\($0)" }
                Number("Weak areas take turns within", "Which area a training works on in its turn of the day. One in which an exercise failed comes first. Then: one of which nothing is learned comes every day, one 25% learned after this long, the firmer the later. What takes longer than one turn comes less often. “1 day”: what waited longest comes first, however weak it is.", usual: first.practiceGap, $settings.practiceGap, 1...30) { counted($0, "day") }
                Number("What you know comes back for at most", "How much of a day’s practice goes to what you have learned and what comes back so that you keep it, in all trainings and with your pieces together. What does not fit waits for the next days, the longest overdue first.", usual: first.practiceBack, $settings.practiceBack, 5...100, step: 5) { $0 == 100 ? "no limit" : "\($0)% of the day" }
                Number("Next area without progress for", "When you have learned nothing new for this long, the next area comes earlier. The least time of an area is kept.", usual: first.practiceStall, $settings.practiceStall, 1...30) { "\($0) min" }
                Number("What comes next is announced for", "How long the name of the next area is shown before it opens.", usual: first.practiceCard, $settings.practiceCard, 1...30) { "\($0) s" }
                DayRow()
                Number("Suggests a break after", "After this much practice a message suggests a short break, before the next area. It stops nothing, unless you want messages to wait: in the settings under “\(Words.notices.name)”.", usual: first.practiceBreak, $settings.practiceBreak, 0...120, step: 5) { $0 == 0 ? "never" : "\($0) min" }
                Number("A session ends after", "Automatic practice ends by itself after this time, when the present area is over. “No time”: you end it yourself.", usual: nil, $settings.practiceLength, 0...180, step: 5) { $0 == 0 ? "no time" : "\($0) min" }
            } header: {
                Text("Turns")
            } footer: {
                Text("Each training has one turn a day, on the area that needs it most. Then come the bars that you added yourself, all of them, every day until they are learned. All the time that is left goes to what never runs out: sight reading, leaving notes out, transposing at sight and by ear, melodies by ear, improvisation, lead sheets, playing with others. What a short day did not reach comes first the next day. Progressions and Lead sheets wait until you can read the chords of their first exercise; until then Improvisation has only two notes, the same over all chords. Leaving notes out and Playing with others wait until you are past the first steps of Sight reading, and Transposing by ear until Playing by ear has begun. Only the time in which an exercise or a question is open counts for a turn and for a check-up: no count-off, no wait, no pause.")
            }
            Section {
                CheckUpRow()
                Number("A check-up takes at most", "No exercise begins that would take longer. Then the training begins with what was found until then. Pauses do not count, nor do exercises in which you press no key.", usual: first.practiceCheckUp, $settings.practiceCheckUp, 1...30) { "\($0) min" }
                Number("Check-up: harder from", "In a check-up, an exercise with this much right counts as known, and a harder one follows.", usual: first.placeShare, $settings.placeShare, 50...100, step: 5) { "\($0)% right" }
                Number("Check-up of “Scales and exercises”: faster from", "In the check-up, an exercise with this much right comes again, faster. With less, the training begins at the last tempo that went well. Leaps have a limit of their own, 85%.", usual: first.clean, $settings.clean, 80...100) { "\($0)% right" }
            } footer: {
                Text("It ends as soon as it has found where to begin. What it passes counts as known once it was right on two later days.")
            }
        Section("The same in all trainings") { Elsewhere(.pedals) }
    }
}

/// Kept beside the settings.
private struct CheckUpRow: Row {
    @AppStorage("checkUp") private var checksUp = true
    let words = Words("Check-up at the very start of a training", "The first time, exercises from easy to hard find out where to begin. Off: every training begins with the easiest.")

    var body: some View { Toggle(words, isOn: $checksUp) }
}

/// Kept beside the settings, too.
private struct DayRow: Row {
    @AppStorage("dayBegins") private var dayBegins = 4
    let words = Words("A new day begins at", "Practice after midnight still counts for the day before, until this hour.")

    var body: some View { Number(words, usual: 4, $dayBegins, 0...8) { "\($0):00" } }
}

struct EarTrainingView: View {
    @State private var trainer: EarTrainer
    @Stored var settings
    @State private var chooses = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        _trainer = State(initialValue: EarTrainer(player, statistics, course))
    }

    var body: some View {
        TrainingView(title: trainer.course.subject.title, trainer: trainer, settings: $settings, isCovered: chooses,
                     isEmpty: !settings.autoNotes && (settings.asksNotes ? settings.notes.isEmpty : settings.heard.list.isEmpty), share: 0.3) {
            HeardView(trainer: trainer, settings: settings)
        } controls: {
            SoundSettings(settings: $settings, course: trainer.course, chooses: $chooses)
        }
        .sheet(isPresented: $chooses) { QuizChoice(settings: $settings, subject: .notes, chooses: $chooses) }
    }
}

/// Playing by ear with whole tunes: melodies in the beat of the page, tunes in one's own way.
struct HeardPage: OpenPage {
    @State private var trainer: EarTrainer
    private let settings: Settings
    private let waiting: Bool

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Settings, waiting: Bool) {
        _trainer = State(initialValue: EarTrainer(player, statistics, course))
        (self.settings, self.waiting) = (settings, waiting)
    }

    nonisolated static func == (one: Self, other: Self) -> Bool { one.waiting == other.waiting && one.settings == other.settings }

    var body: some View {
        HeardView(trainer: trainer, settings: settings)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .work(trainer, settings, waiting: waiting) { if !$0 { trainer.start(settings) } }
            .onPaper()
            .navigationTitle(Subject.byEar.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { ScoreText(score: trainer.score) } }
            .onAppear { trainer.enter() }
    }
}

/// Single notes, one of the other questions, or sheet music for what has a beat.
struct HeardView: View {
    let trainer: EarTrainer
    let settings: Settings

    var body: some View {
        switch trainer.part {
        case .notes: EarQuestion(trainer: trainer.notes, settings: settings)
        case .short: AskedView(trainer: trainer.short, settings: settings)
        case .rows: RowView(reader: trainer.rows, settings: settings)
        }
    }
}

struct EarQuestion: View {
    @Environment(Midi.self) private var midi
    let trainer: Trainer
    let settings: Settings

    var body: some View {
        VStack(spacing: 16) {
            if let given = trainer.given {
                PlayedView(answer: given, verdict: trainer.verdict, settings: settings, room: room).staffFirst()
            } else {
                // Only what was played, and how it was; before it, the first note of a kind that was never right.
                NotationView(moments: trainer.tries.isEmpty && trainer.row.isGiven ? [[trainer.row.moments[0][0]]] : trainer.tries.map { $0.map { Written(key: $0.key) } }, room: room, size: Double(settings.staffSize) / 100,
                             colors: trainer.tries.map { $0.map { settings.color($0.isRight ? .right : .wrong) } })
                    .staffFirst()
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
            Prompt(prompt, trainer.incorrect ? false : trainer.phase == .shown && !trainer.played.isEmpty ? true : nil, isCheckUp: trainer.isCheckUp, isOpen: trainer.isOpen, pass: trainer.pass, skip: trainer.skip)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The staves for every question that these settings allow, as long as this one.
    private var room: StaffLayout.Room {
        let steps = ((settings.autoNotes ? trainer.course.room : settings.notes) + trainer.tried.map(\.key)).map { Written(key: $0).step }
        return .init(steps: (steps.min() ?? 28)...(steps.max() ?? 34), count: trainer.question.isEmpty ? settings.autoNotes ? 1 : settings.count : max(trainer.row.moments.count, trainer.tries.count), chords: !trainer.row.isLine)
    }

    private var prompt: String { settings.autoNotes && trainer.course.isPlacing ? [trainer.course.placingText, state].filter { $0 != " " }.joined(separator: ": ") : state }

    private var state: String {
        if trainer.incorrect, trainer.isApart { return "The right notes, but not together" }
        if trainer.incorrect, trainer.row.isPiece { return "\(SkillReport.percent(trainer.share)) of the notes; \(SkillReport.percent(EarRow.enough)) are enough" }
        if trainer.incorrect, trainer.isShifted { return trainer.question.count == 1 ? "The right note, in another octave" : "The right notes, in another octave" }
        if !settings.autoNotes, settings.notes.isEmpty { return "No chosen note in this range" }
        if trainer.given != nil, !trainer.isNamed { return " " }
        switch trainer.phase {
        case .answering:
            let count = trainer.question.count, row = trainer.row, what = row.item.split(separator: ":").first
            if trainer.isNamed { return "New note: \(trainer.course.name("\(trainer.question[0])"))" }
            if trainer.isNew { return "A new note: play what you hear" }
            if count == 1 { return "Play the note" }
            let task = row.isLine ? "Play the \(count) notes" : what == "p" ? "Play the \(row.moments.count) pairs" : what == "m" ? "Play notes and \(row.item.contains("pair") ? "pairs" : "chords")"
                : what == "r" ? row.item == "r:1" ? "Play the bar with both hands" : "Play the \(row.item.dropFirst(2)) bars with both hands" : "Play with both hands"
            return "\(task)\(row.isGiven ? ", the first note stands there" : ""): \(trainer.played.count) of \(count)\(row.isLine ? "" : " notes")"
        // Where it is from.
        case .shown: return trainer.isNamed ? "New note: \(trainer.course.name("\(trainer.question[0])"))" : trainer.row.title ?? " "
        case .stopped, .playing: return " "
        }
    }
}

struct ChordTrainingView: View {
    @Environment(Midi.self) private var midi
    @State private var trainer: ChordTrainer
    @Stored var settings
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
    /// What the lists beside a question by ear say while it is open: what they said before.
    @Entry var told: ListsBefore?
}

struct ListsBefore: Equatable {
    let session: [String: Tally], all: [String: Tally], learning: [String], steps: [String: Int]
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
                        if let given = trainer.given { PlayedView(answer: given, verdict: trainer.verdict, settings: settings) } else if notes.isEmpty { Color.clear } else { NotationView(moments: [notes], size: Double(settings.staffSize) / 100) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Prompt(prompt, trainer.correct, isCheckUp: trainer.isCheckUp, isOpen: trainer.isOpen, pass: trainer.pass, skip: trainer.skip)
        }
    }

    private var prompt: String {
        if trainer.chord == nil { return !settings.autoChords && !settings.byFrequency && (settings.roots.isEmpty || settings.chords.isEmpty) ? "No chord is chosen" : " " }
        if trainer.isTurned { return "The notes are right, the lowest one is not" }
        if let given = trainer.given { return given.isIncomplete ? "The chord was not complete" : " " }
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
    /// The most of the page's height that the settings take.
    var share = 0.38
    /// The question needs the whole width: the rows of errors stand beside the settings.
    var isBroad = false
    @ViewBuilder let question: Question
    @ViewBuilder let controls: Controls
    @Environment(Statistics.self) private var statistics
    @State private var showsProgress = false
    @State private var showsAll = false
    @State private var told: ListsBefore?
    /// How much larger than usual the words under the question are.
    @ScaledMetric(relativeTo: .largeTitle) private var type = 1.0

    private var course: Course { trainer.course }
    private var subject: Subject { course.subject }

    var body: some View {
        GeometryReader { area in
            let wide = area.size.width > area.size.height
            QuestionLayout(isAcross: wide, isBroad: isBroad, needs: subject == .chords ? 450 * type...450 * type : 420 * type...500 * type, most: share * area.size.height) {
                question.frame(maxWidth: .infinity, maxHeight: .infinity).environment(\.isAcross, wide)
                    .work(trainer, settings, waiting: settings.waitForPedal, isCovered: isCovered || showsProgress, isEmpty: isEmpty, isTitled: true) { if !$0 { trainer.start(settings) } }
                // As many rows as there is height for.
                ViewThatFits(in: .vertical) {
                    ForEach((1...max(1, settings.errors)).reversed(), id: \.self) { count in
                        ErrorsView(subject: subject, rows: count, color: settings.color(.wrong), showsProgress: $showsProgress, showsAll: $showsAll)
                            .padding(16)
                            .background(Color.card, in: .rect(cornerRadius: 16))
                    }
                    Color.clear.frame(height: 0)
                }
                // The settings scroll where they need more than their room.
                ViewThatFits(in: .vertical) {
                    VStack(spacing: 16) { controls }.padding(24)
                    ScrollView { VStack(spacing: 16) { controls }.padding(24) }.scrollIndicatorsFlash(onAppear: true)
                }
                .font(.title3)
                .background(Color.card, in: .rect(cornerRadius: 16))
            }
            .padding(24)
        }
        .environment(\.told, told)
        .onChange(of: trainer.isTold, initial: true) { told = trainer.isTold ? nil : told ?? ListsBefore(session: statistics.session(subject), all: statistics.allTime(subject), learning: course.learning, steps: Dictionary(course.learning.map { ($0, course[$0].steps) }) { $1 }) }
        .onPaper()
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: subject, color: settings.color(.wrong)) }
        .toolbar { ToolbarItem(placement: .topBarLeading) { ScoreText(score: trainer.score) } }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            // Another training may have changed them since this page was made.
            course.adopt(settings)
            trainer.enter()
        }
        .onChange(of: settings) { course.adopt(settings) }
    }
}

/// The question, the rows of errors under it or beside it, and the settings below. The question comes first: it has the height that it needs, whatever the size
/// of the text; then as many of the chosen rows of errors as leave the settings, which scroll, their least height; what is left is for the settings.
struct QuestionLayout: Layout {
    let isAcross: Bool
    /// Across, the question has the whole width, and the rows of errors stand beside the settings.
    var isBroad = false
    /// The height that a staff or a symbol needs with the words and buttons around it, the same for every question, so that nothing moves from one to the next: at least, and
    /// where there is more than that and the rows take, before the settings have any of it.
    let needs: ClosedRange<Double>
    /// The most height that the settings take.
    let most: Double
    private static let space = 24.0, beside = 400.0, leastSettings = 120.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let wide = isAcross ? bounds.width - Self.beside - Self.space : bounds.width, errorsWide = isAcross ? Self.beside : bounds.width
        func height(_ index: Int, _ width: Double, _ height: Double?) -> Double { subviews[index].sizeThatFits(ProposedViewSize(width: width, height: height.map { max(0, $0) })).height }
        func put(_ index: Int, _ x: Double, _ y: Double, _ width: Double, _ height: Double) { subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: width, height: max(0, height))) }
        if isAcross, isBroad {
            let settings = min(most, height(2, wide, nil)), errors = height(1, errorsWide, most), under = max(settings, errors)
            put(0, bounds.minX, bounds.minY, bounds.width, bounds.height - under - Self.space)
            put(1, bounds.maxX - errorsWide, bounds.maxY - under, errorsWide, errors)
            put(2, bounds.minX, bounds.maxY - under, wide, settings)
            return
        }
        let usual = min(most, height(2, bounds.width, nil)), least = min(usual, Self.leastSettings), room = bounds.height - needs.lowerBound - Self.space
        let under = isAcross ? 0 : height(1, errorsWide, room - least - Self.space)
        let settings = min(usual, max(least, bounds.height - needs.upperBound - Self.space - (under > 0 ? under + Self.space : 0))), above = bounds.height - settings - Self.space
        let errors = isAcross ? height(1, errorsWide, above) : under
        put(0, bounds.minX, bounds.minY, wide, isAcross || errors == 0 ? above : above - errors - Self.space)
        put(1, bounds.maxX - errorsWide, isAcross ? bounds.minY + (above - errors) / 2 : bounds.minY + above - errors, errorsWide, errors)
        put(2, bounds.minX, bounds.maxY - settings, bounds.width, settings)
    }
}

extension View {
    /// The staff of a question keeps a height in which it can be read before anything else on the page has its own; where that is not enough for all, the words become smaller.
    func staffFirst() -> some View { frame(minHeight: 90, idealHeight: 90, maxHeight: .infinity).layoutPriority(-1) }
}

/// Whether it was right, what to do now, "Skip" and "I don't know". They give their place to the sign of the pedal.
struct Prompt: View {
    @Environment(\.sign) private var sign
    @Environment(\.gone) private var gone
    let text: String
    let correct: Bool?
    /// In a check-up "I don't know" is the way on.
    let isCheckUp: Bool
    /// A question waits for its answer.
    let isOpen: Bool
    let pass: () -> Void, skip: () -> Void
    /// Where the height is short, the loudspeaker stands here, and all of it closer together.
    let replay: (() -> Void)?

    init(_ text: String, _ correct: Bool?, isCheckUp: Bool, isOpen: Bool, pass: @escaping () -> Void, skip: @escaping () -> Void, replay: (() -> Void)? = nil) {
        (self.text, self.correct, self.isCheckUp, self.isOpen, self.pass, self.skip, self.replay) = (text, correct, isCheckUp, isOpen, pass, skip, replay)
    }

    private func button(_ name: String, _ isThere: Bool, _ action: @escaping () -> Void) -> some View {
        Button(name, action: action).buttonStyle(.tall).font(.title3).fixedSize().opacity(isThere ? 1 : 0).disabled(!isThere).accessibilityHidden(!isThere)
    }
    private var said: String { gone.map { text == " " ? $0 : "\($0) \(text)" } ?? text }
    private var unknown: some View { button("I don’t know", isOpen, pass) }
    private var next: some View { button("Skip", !isCheckUp, skip) }

    var body: some View {
        VStack(spacing: replay == nil ? 16 : 8) {
            // Beside the verdict it takes no height from the notes.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    unknown.hidden().overlay(alignment: .leading) { next }
                    Verdict(correct: correct).fixedSize().frame(maxWidth: .infinity)
                    unknown
                }
                VStack(spacing: 8) { Verdict(correct: correct); HStack(spacing: 12) { next; unknown } }
                // Large text in a small window: smaller, as under each other they would push what comes below them under the settings.
                VStack(spacing: 8) { Verdict(correct: correct); HStack(spacing: 12) { next; unknown }.dynamicTypeSize(...DynamicTypeSize.accessibility1) }
                VStack(spacing: 8) { Verdict(correct: correct); HStack(spacing: 12) { next; unknown }.dynamicTypeSize(...DynamicTypeSize.xLarge) }
            }
            HStack(spacing: 8) {
                if let replay { AgainButton(action: replay) }
                Text(said).font(.title2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(gone == nil ? 2 : 3).minimumScaleFactor(0.6)
            }
        }
        // As high as the panel for the player's own verdict with a line above it, so that it covers no notes.
        .frame(maxWidth: .infinity, minHeight: sign?.verdict == nil ? nil : 104)
        .opacity(sign == nil ? 1 : 0).accessibilityHidden(sign != nil)
        .overlay(alignment: .bottom) {
            VStack(spacing: 4) {
                // The panel has the app's verdict; what else is said of the answer stands above it.
                if sign?.verdict?.own.stage == .told { Text(text).font(.title2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.5) }
                sign?.clipShape(.rect(cornerRadius: 16))
            }
        }
    }
}

/// Plays the question again.
struct AgainButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "speaker.wave.2.fill").font(.system(size: 30))
                .frame(width: 88, height: 48).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play again")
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
            .font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(0.5)
            .foregroundStyle(correct == true ? .goodText : .badText)
    }
}

/// What the automatic mode is at, in place of the settings that it takes over.
struct CourseView: View {
    @Environment(\.told) private var told
    let course: Course
    private var now: [String] { told?.learning ?? course.learning }

    var body: some View {
        let most = min(now.count, max(2, min(3, course.drilled.count)))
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
            let next = told != nil ? nil : course.climbs ? course.newest : course.upcoming.map(course.name)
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
        let learning = now
        return HStack(spacing: 28) {
            Text("Learning")
            ForEach(learning.prefix(count), id: \.self) { item in
                let right = told?.steps[item] ?? course[item].steps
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

/// Two settings beside each other, and more of them two to a line; one under the other in a narrow window or with large text, where their words would break.
struct Pair<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var size
    @Environment(\.dynamicTypeSize) private var type
    @ViewBuilder let content: Content

    var body: some View {
        if size == .compact || type.isAccessibilitySize { VStack(spacing: 16) { content } } else {
            Group(subviews: content) { all in
                VStack(spacing: 16) {
                    ForEach(Array(stride(from: 0, to: all.count, by: 2)), id: \.self) { first in
                        HStack(alignment: .top, spacing: 32) {
                            all[first]
                            if first + 1 < all.count { all[first + 1] }
                        }
                    }
                }
            }
        }
    }
}

struct SoundSettings: View {
    static let asked = Words("Notes asked", "Which of the 12 notes come, in every octave of the range.")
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
        Pair { NoteAsks() }
        if !settings.autoNotes { material }
        Pair { NoteAnswers() }
    }

    @ViewBuilder private var material: some View {
        Pair { NoteMaterial() }
        RowMaterial()
        KeyPicker(Self.asked.name, Self.asked.about, keys: $settings.keys)
    }
}

struct ChordSettings: View {
    @Binding var settings: Settings
    let course: Course
    @Binding var chooses: Bool

    var body: some View {
        Pair { ChordAsks() }
        if settings.autoChords { CourseView(course: course) } else { material }
        Pair { ChordAnswers() }
    }

    @ViewBuilder private var material: some View {
        ChordFrom()
        if settings.byFrequency {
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

/// The time of single notes.
struct NoteAsks: Rowed {
    @Stored var settings

    var rows: some Part {
            Seconds("Length of each note", "How long each note of a question sounds. Shorter is harder.", usual: Settings.first.duration, $settings.duration, least: 0.1)
            Seconds("Silence after each note", "The silence between the notes of a question, and before the next question. Shorter is harder.", usual: Settings.first.spacing, $settings.spacing, least: 0)
    }
}

/// What follows an answer there.
struct NoteAnswers: Rowed {
    @Stored var settings

    var rows: some Part {
            Toggle(.playAnswer, isOn: $settings.repeatCorrect)
            Toggle(.tellAnswer, isOn: $settings.showAnswer)
        
    }
}

/// Which single notes come without the automatic mode.
struct NoteMaterial: Rowed {
    @Stored var settings

    var rows: some Part {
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
}

/// What the notes of a question are, where there are several.
struct RowMaterial: Rowed {
    @Stored var settings
    private static let kinds: [(id: String, name: String)] = [(id: EarRow.single, name: "One note after the other")] + ["p", "m", "b", "r"].map { (id: $0, name: EarRow.together[$0]!) }
    private static let words = Words("Together or one by one", "What the notes of a question are; several take turns.")

    var rows: some Part {
        Setting(Self.words, also: Self.kinds.map(\.name)) {
            let items = settings.rowItems, without = Self.kinds.dropFirst().filter { kind in settings.rowKinds.contains(kind.id) && !items.contains { $0.hasPrefix(kind.id) } }
            VStack(alignment: .leading, spacing: 6) {
                Named(Self.words)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], spacing: 8) {
                    ForEach(Self.kinds, id: \.id) { kind in Chip(title: kind.name, on: settings.rowKinds.contains(kind.id)) { settings.rowKinds.formSymmetricDifference([kind.id]) } }
                }
                if !without.isEmpty { Explanation(about: "The range is too small for: \(without.map(\.name).joined(separator: ", ")). Both hands need an octave, bars of pieces two.") }
            }
        }
        When(settings.rowKinds.contains("r"), Self.words.name, "bars of pieces") {
            Number("Bars of a piece at once", "85% of their notes are enough. They need a range of two octaves.", usual: Settings.first.rowBars, $settings.rowBars, 1...8) { "\($0)" }
        }
    }
}

/// How chords are asked.
struct ChordAsks: Rowed {
    @Stored var settings

    var rows: some Part {
            Toggle(.automatic, isOn: $settings.autoChords)
            Seconds(.pause, usual: Settings.first.chordSpacing, $settings.chordSpacing, least: 0)
        
    }
}

/// What follows an answer there.
struct ChordAnswers: Rowed {
    @Stored var settings

    var rows: some Part {
            Toggle(.playAnswer, isOn: $settings.chordRepeat)
            Toggle(.showAnswer, isOn: $settings.chordShowAnswer)
        
    }
}

/// Which chords come without the automatic mode.
struct ChordFrom: Rowed {
    @Stored var settings

    var rows: some Part {
        Choice("Chords from", "“Most frequent”: the chords that stand most often in written music. “Chosen”: the ones that you ticked.", [false, true], $settings.byFrequency) { $0 ? "Most frequent" : "Chosen" }
        When(settings.byFrequency, "Chords from", "at “Most frequent”") {
            ChordCount(.frequent, settings: settings, count: $settings.frequentCount)
        }
    }
}

/// The roots and the kinds of chords, by group.
struct ChordPicker: View {
    @Binding var settings: Settings

    static func nodes(_ settings: Settings) -> [Leaf] {
        keyNames.map { Leaf("Root notes \($0)", also: SightKeyPicker.said($0)) } + ChordType.groups.flatMap { group in group.types.map { Leaf("C" + $0.rawValue, also: [$0.rawValue, group.name] + $0.writings) } }
    }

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
                            Chip(title: "C" + type.rawValue, on: settings.chords.contains(type)) { settings.chords.formSymmetricDifference([type]) }.spot("C" + type.rawValue)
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
                Chip(title: keyNames[key], on: keys.contains(key)) { keys.formSymmetricDifference([key]) }.spot("\(words.name) \(keyNames[key])")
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
