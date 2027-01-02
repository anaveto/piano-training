import SwiftUI

#if !RULES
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
            if Library.hasWholes { _ = Library.wholes }
            // Which music fits five fingers, or fewer keys, where it was measured before.
            await MainActor.run { Library.shared.measure(again: false) }
            _ = PieceList.shared
            // With the tunes, for the first melody by ear and the first search in the settings.
            _ = Phrase.all(1, minor: false)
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
                .task { Pieces.shared.renew() }
                .toggleStyle(SwitchToggleStyle(tint: .on))
                .onOpenURL { Inbox.shared.file = $0 }
                .onChange(of: Store.shared.settings.acts) { midi.acts = Store.shared.settings.acts }
        }
        .commands { MenuBar() }
    }
}
#endif

extension Courses {
    static let shared = {
        let all = Courses(.load())
        all.performing.isThere = { Takes.shared.isThere($0, $1) }
        Takes.room = { Store.shared.settings.room }
        OwnPlaying.performed = OwnTakes.of
        return all
    }()
}

#if !RULES
struct HomeView: View {
    let courses: Courses
    @Environment(Midi.self) private var midi
    @Environment(Player.self) private var player
    @Environment(Statistics.self) private var statistics
    @Environment(\.scenePhase) private var scenePhase
    @State private var desk = HomeDesk()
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
                ToolbarItemGroup(placement: .topBarTrailing) { HistoryButton(player: player, statistics: statistics); SettingsButton(shows: $desk.showsSettings); AboutButton(nil, settings) }
            }
            .sheet(isPresented: $desk.showsSettings) { SettingsMenu() }
            .onAppear {
                midi.open(true)
                SkillMap.shared.refresh()
                Speeds.shared.readTurns(.load())
                Inbox.shared.isOpen = false
            }
            .onDisappear { midi.open(false) }
            .onPedal(.start) { desk.open(courses.offer(settings)) }
            .navigationDestination(isPresented: $desk.opensPractice) { Same(AutomaticView(player: player, courses: courses)) }
            .navigationDestination(isPresented: $opensPieces) { Same(CategoryPage(places: Category.pieces.places, courses: courses, place: .training(.passages))) }
            .onChange(of: Inbox.shared.file, initial: true) { if Inbox.shared.file != nil, !Inbox.shared.isOpen { opensPieces = true } }
        }
        .onChange(of: scenePhase) { if scenePhase == .active { midi.comeBack() } else if scenePhase == .background { midi.goAway() } }
        .task { await PhotoReader.correctAgain() }
        .task(id: scenePhase == .active) { if scenePhase == .active { await Books.takeIncoming() } }
        .onChange(of: scenePhase == .active && midi.connected != nil && player.output == .iPad, initial: true) {
            player.playKeys($1)
        }
    }

    /// The numbers take little room until they are opened; what was opened stays so.
    @ViewBuilder private func numbers(isWide: Bool) -> some View {
        let weakest = WeakestView(courses: courses, settings: settings, isOpen: opened("weakest"))
        let week = WeekView(wrong: settings.color(.wrong), courses: courses, subjects: settings.shown, isOpen: opened("week"))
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
            now.open(card, isOpen)
            withAnimation(now.moving) { settings = now }
        }
    }

    /// One tap, and the app leads through everything; below it what it begins with, and why.
    private var practice: some View {
        let offer = courses.offer(settings)
        return Button { desk.open(offer) } label: {
            VStack(spacing: 4) {
                Text("Automatic practice").font(.title.bold())
                if let words = offer.words { Text(words).font(.title3).lineLimit(type.isAccessibilitySize ? nil : 2).minimumScaleFactor(0.7) }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).padding(.vertical, 8)
        }
        .buttonStyle(.main)
        .disabled(!offer.isOpen)
        .accessibilityLabel("Automatic practice")
    }

    private var notices: some View {
        ForEach(courses.notices(settings), id: \.self) {
            Text($0).font(.title3).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 12).background(Color.card, in: .rect(cornerRadius: 16))
        }
    }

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

#endif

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
            Page(.keystrokes) { KeystrokeRows(settings: $settings) }
            ErrorCount()
        }
        Aside {
            SwiftUI.Section {
                ResetButton(title: "Default values of what all trainings share", loss: "Strictness, count-off, how new music goes on, ticks, tempo, loudness signs, the look of the sheet music, the wait before questions and the rows under “Most errors” go back to their first values. The settings of each training, answers and progress stay.") { settings.share(.first) }
                ResetButton(title: "Default values of home screen, automatic practice and sound", loss: "The trainings on the home screen, the daily targets, the pause, breaks and messages, your own verdict, automatic practice, the sound and its loudness go back to their first values, and hidden sounds of the metronome are in their lists again. The settings of each training and what all trainings share stay, and so do answers and progress.") {
                    let first = Settings()
                    (settings.practiceLow, settings.practiceHigh, settings.plan) = (first.practiceLow, first.practiceHigh, first.plan)
                    (settings.practiceBlock, settings.practiceLength, settings.practiceWithout) = (first.practiceBlock, first.practiceLength, first.practiceWithout)
                    settings.practiceCheckUp = first.practiceCheckUp
                    (settings.practiceWithoutAreas, settings.practiceNew, settings.practiceBreak) = (first.practiceWithoutAreas, first.practiceNew, first.practiceBreak)
                    (settings.practiceCard, settings.practiceBack) = (first.practiceCard, first.practiceBack)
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
                if let silent { Text(silent) }
            }
            Section("MIDI keyboard") {
              #if !RULES
              Aside {
                ForEach(midi.listed) { keyboard in
                    HStack(spacing: 16) {
                        Button { midi.select(keyboard) } label: { KeyboardRow(keyboard: keyboard).contentShape(.rect) }
                        Button("Hide") { midi.hide(keyboard) }.accessibilityLabel("Hide \(keyboard.name)")
                    }
                    .buttonStyle(.borderless)
                }
                if let problem = midi.problem {
                    Text(problem).foregroundStyle(.secondary)
                } else if midi.listed.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Looking for keyboards…").foregroundStyle(.secondary)
                    }
                }
              }
              #endif
              Labeled("Hidden keyboards", "They are not on the home page and are not connected by themselves. Everything that is set for them stays.") { if midi.hidden.isEmpty { Text("None").foregroundStyle(.secondary) } }
              #if !RULES
              Aside {
                ForEach(midi.hidden) { keyboard in
                    HStack {
                        Text(keyboard.name).foregroundStyle(.secondary)
                        Spacer()
                        Button("Show") { midi.show(keyboard) }.buttonStyle(.borderless).accessibilityLabel("Show \(keyboard.name)")
                    }
                }
              }
              #endif
              Only(midi.selectedID != nil) {
                Number("Number of keys", "How many keys the keyboard in use has. Nothing comes that needs more. Each keyboard has its own number.", usual: nil, Binding { midi.paired.book.current?.keys ?? 88 } set: { midi.paired.set(keys: $0) }, 25...88) { "\($0) keys" }
                Toggle("Only a part of the keys", "Whatever you have to play, and all that you have to find by ear, stays between two keys that you choose. Each keyboard has its own.", isOn: part.isSet)
                When(midi.paired.book.current?.only != nil, "Only a part of the keys") {
                    Labeled("From the lowest to the highest key", "What does not fit between them waits, and its training says so. With fewer keys than a training needs nothing of it comes. C4 is middle C; some keyboards call it C3.") {
                        HStack(spacing: 6) {
                            NotePicker(title: "Lowest key", value: part.lowest, range: 21...part.highest.wrappedValue)
                            Text("–")
                            NotePicker(title: "Highest key", value: part.highest, range: part.lowest.wrappedValue...part.most)
                        }
                        .fixedSize()
                    }
                }
              }
              #if !RULES
              Aside { if let own = midi.paired.book.current { Button("Forget \(own.name)", role: .destructive) { midi.forget(own.id) } } }
              #endif
            }
    }

    /// What is said of a keyboard to which nothing can be sent, though it was to sound.
    var silent: String? {
        guard let keyboard = midi.connected, !midi.receives, player.output != .separate else { return nil }
        return "\(keyboard.name) takes no MIDI: the questions play on the iPad, and the keyboard keeps its own sound."
    }

    private var part: (isSet: Binding<Bool>, lowest: Binding<Int>, highest: Binding<Int>, most: Int) {
        let keyboards = midi.paired
        return (Binding { keyboards.book.current?.only != nil } set: { keyboards.set(hasPart: $0) }, Binding { keyboards.part.lowerBound } set: { keyboards.set(lowest: $0) }, Binding { keyboards.part.upperBound } set: { keyboards.set(highest: $0) }, keyboards.mostOfPart)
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
            Section { Aside { EmptyView() } } footer: { Text("An area is one skill, such as 3 against 2. One that is off does not come. The number says how well it is learned, from 0 to 100%; what comes most often in music counts most. It falls a little on each day without practice. Of Sight reading it is your level: 100% is level 10. The lowest number comes first.") }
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
        if course.isInKeys(part) { return "in “\(Area.keys)”" }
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
                Text("Perfect: every note right, on the beat and even. An exercise begins slowly and gets faster after each perfect time, until the first mistake. Then you play it some times in free tempo, and once more at the tempo that was perfect. After that it rests until the next day, and goes on then in smaller steps. So it gets up to its goal tempo over the days. It goes faster than that only when you set the tempo yourself, in the training itself. How large the steps are stands under “\(Words.gettingFaster.name)”.")
            }
            Section {
                Number("A session takes about", "What is begun is finished with all its tries, also after this time. Something else of the same field follows only if the session then ends nearer to it, by how long such a thing takes you.", usual: first.practiceBlock, $settings.practiceBlock, 1...60) { "\($0) min" }
                Number("Other fields between two sessions of one", "So many come before technique, listening or any other field has its turn again. With fewer fields switched on it is as many as there are.", usual: first.plan.between, $settings.plan.between, 0...6) { "\($0)" }
                Number("Questions in a row", "So many questions of one kind come in “Notes and chords by ear”, “Chord notation” and “Keys, intervals, analysis”, and so many melodies and progressions in free tempo in “Playing by ear”, “Transposing by ear” and “Progressions”. Then something else has its turn.", usual: first.plan.round, $settings.plan.round, 3...60) { "\($0)" }
                Number("Octaves, leaps and the like come after", "While the key of the day has something left, one of the other groups of “Scales and exercises” comes after so many days of practice: octaves, double notes, fingers, left hand, leaps, pedal, dynamics. One that goes wrong in music comes earlier.", usual: first.plan.others, $settings.plan.others, 1...60) { counted($0, "day") }
                Number("Shorter notes once the rest is as fast", "An exercise of “Scales and exercises” that is perfect at 120 in quarter notes rests. It comes back in eighth notes, and later in sixteenth notes, each time once this much of everything else that is about as hard is as fast. Scales and chords of the key of the day wait the same way for the other keys and exercises of their level.", usual: first.plan.together, $settings.plan.together, 50...100, step: 5) { "\($0)% of it" }
                Number("New areas a day in each training", "Something new comes when all that was begun before had its turn. 0: nothing new.", usual: first.practiceNew, $settings.practiceNew, 0...5) { "\($0)" }
                Number("What you know comes back for at most", "How much of a day’s practice goes to what you have learned and what comes back so that you keep it, in all trainings and with your pieces together. What does not fit waits for the next days, the longest overdue first.", usual: first.practiceBack, $settings.practiceBack, 5...100, step: 5) { $0 == 100 ? "no limit" : "\($0)% of the day" }
                Number("What comes next is announced for", "How long the name of the next area is shown before it opens.", usual: first.practiceCard, $settings.practiceCard, 1...30) { "\($0) s" }
                DayRow()
                Number("Suggests a break after", "After this much practice a message suggests a short break, before the next area. It stops nothing, unless you want messages to wait: in the settings under “\(Words.notices.name)”.", usual: first.practiceBreak, $settings.practiceBreak, 0...120, step: 5) { $0 == 0 ? "never" : "\($0) min" }
                Number("A session ends after", "Automatic practice ends by itself after this time, when the present area is over. “No time”: you end it yourself.", usual: nil, $settings.practiceLength, 0...180, step: 5) { $0 == 0 ? "no time" : "\($0) min" }
            } header: {
                Text("Turns")
            } footer: {
                Text("One thing is worked from beginning to end, then another one: another exercise, other questions, other music. Technique comes first each day. After it comes the field that you have not had for the longest time, and when each had its turn, the one that is farthest behind its share. No exercise comes twice on a day, and none on two days in a row while there are others. Progressions and Lead sheets wait until you can read the chords of their first exercise; until then Improvisation has only two notes, the same over all chords. Leaving notes out and Playing with others wait until you are past the first steps of Sight reading, and Transposing by ear until Playing by ear has begun. Only the time in which an exercise or a question is open counts: no count-off, no wait, no pause.")
            }
            Section {
                Each(Field.allCases) { field in
                    Number("\(field.name)", nil, usual: first.plan[field], Binding { settings.plan[field] } set: { settings.plan[field] = $0 }, 0...100) { $0 == 0 ? "never" : "\($0)" }
                }
            } header: {
                Text("Shares of the time")
            } footer: {
                Text("So many of a hundred minutes. Where one lies behind the others in what you can do, it gets more. The share of pieces goes to reading until there is a piece for you.")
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

#if !RULES
struct EarTrainingView: View {
    @State private var trainer: EarTrainer
    @Stored var settings
    @State private var chooses = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        _trainer = State(initialValue: EarTrainer(player, statistics, course))
    }

    var body: some View {
        TrainingView(title: trainer.course.subject.title, trainer: trainer, settings: $settings, isCovered: chooses,
                     isEmpty: settings.lacksNotes, share: 0.3) {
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
        case .rows:
            VStack(spacing: 0) {
                TimingBar(engine: trainer.rows)
                RowView(reader: trainer.rows, settings: settings)
            }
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
                PlayedView(answer: given, verdict: trainer.verdict, settings: settings, room: trainer.room(settings)).staffFirst()
            } else {
                // Only what was played, and how it was; before it, the first note of a kind that was never right; after two wrong answers the right one.
                let staff = trainer.staff
                NotationView(moments: staff.map { $0.map(\.note) }, room: trainer.room(settings), size: Double(settings.staffSize) / 100,
                             colors: staff.map { $0.map { $0.isRight.map { settings.color($0 ? .right : .wrong) } ?? .primary } })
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
            Prompt(trainer.prompt(settings), trainer.isRight, isCheckUp: trainer.isCheckUp, isOpen: trainer.isOpen, pass: trainer.pass, skip: trainer.skip)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                     isEmpty: settings.lacksChords) {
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
                        Text(trainer.usual ?? " ").font(.title).foregroundStyle(.secondary)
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
            Prompt(trainer.prompt(settings), trainer.correct, isCheckUp: trainer.isCheckUp, isOpen: trainer.isOpen, pass: trainer.pass, skip: trainer.skip)
        }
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
    /// It comes to an end by itself, and the button begins it again.
    var repeats = false
    @ViewBuilder let question: Question
    @ViewBuilder let controls: Controls
    @Environment(Player.self) private var player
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
            let wide = AskedPage.isAcross(area.size)
            QuestionLayout(isAcross: wide, isBroad: isBroad, needs: subject == .chords ? 450 * type...450 * type : 420 * type...500 * type, most: share * area.size.height) {
                question.frame(maxWidth: .infinity, maxHeight: .infinity).environment(\.isAcross, wide)
                    .work(trainer, settings, waiting: settings.waitForPedal, isCovered: isCovered || showsProgress, isEmpty: isEmpty, repeats: repeats, isTitled: true) { if !$0 { trainer.start(settings) } }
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
        .onChange(of: trainer.isTold, initial: true) { told = .next(told, trainer, statistics) }
        .onPaper()
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: subject, color: settings.color(.wrong)) }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { ScoreText(score: trainer.score) }
            // A question that stands open has no name there.
            ToolbarItem(placement: .topBarTrailing) { HistoryButton(player: player, statistics: statistics, subject: subject) }
        }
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

/// Whether it was right, what to do now, "Skip", "Too hard", "Too easy" and "I don't know". They give their place to the sign of the pedal.
struct Prompt: View {
    @Environment(\.sign) private var sign
    @Environment(\.gone) private var gone
    @Environment(\.horizontalSizeClass) private var size
    let text: String
    let correct: Bool?
    /// In a check-up "I don't know" is the way on.
    let isCheckUp: Bool
    /// A question waits for its answer.
    let isOpen: Bool
    let pass: () -> Void, skip: (Level?) -> Void
    /// Where the height is short, the loudspeaker stands here, and all of it closer together.
    let replay: (() -> Void)?

    init(_ text: String, _ correct: Bool?, isCheckUp: Bool, isOpen: Bool, pass: @escaping () -> Void, skip: @escaping (Level?) -> Void, replay: (() -> Void)? = nil) {
        (self.text, self.correct, self.isCheckUp, self.isOpen, self.pass, self.skip, self.replay) = (text, correct, isCheckUp, isOpen, pass, skip, replay)
    }

    private func button(_ name: String, _ isThere: Bool, _ action: @escaping () -> Void) -> some View {
        Button(name, action: action).buttonStyle(.tall).font(.title3).fixedSize().opacity(isThere ? 1 : 0).disabled(!isThere).accessibilityHidden(!isThere)
    }
    private var said: String { gone.map { text == " " ? $0 : "\($0) \(text)" } ?? text }
    private var unknown: some View { button("I don’t know", isOpen, pass) }
    private var next: some View { button("Skip", !isCheckUp) { skip(nil) } }
    private func say(_ level: Level) -> some View { button(level.rawValue, true) { skip(level) } }
    /// Under the verdict, in one row or in two.
    private func under(rows: Int) -> some View {
        VStack(spacing: 8) {
            Verdict(correct: correct)
            if rows == 1 { HStack(spacing: 12) { next; say(.hard); say(.easy); unknown } } else {
                HStack(spacing: 12) { say(.hard); say(.easy) }
                HStack(spacing: 12) { next; unknown }
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            question
            // As high as the panel for the player's own verdict with a line above it, so that it covers no notes.
            if let sign, let own = sign.verdict?.own {
                VStack(spacing: 4) {
                    // The panel has the app's verdict; what else is said of the answer stands above it.
                    Text(own.stage == .told ? text : " ").font(.title2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.5)
                    sign.clipShape(.rect(cornerRadius: 16))
                }
            }
        }
    }

    private var question: some View {
        VStack(spacing: replay == nil ? 16 : 8) {
            // Beside the verdict it takes no height from the notes.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    HStack(spacing: 8) { say(.easy); unknown }.hidden().overlay(alignment: .leading) { HStack(spacing: 8) { next; say(.hard) } }
                    Verdict(correct: correct).fixedSize().frame(maxWidth: .infinity)
                    HStack(spacing: 8) { say(.easy); unknown }
                }
                under(rows: 1)
                // Large text in a small window: smaller, as under each other they would push what comes below them under the settings.
                under(rows: 1).dynamicTypeSize(...DynamicTypeSize.accessibility1)
                under(rows: 1).dynamicTypeSize(...DynamicTypeSize.xLarge)
                under(rows: 2).dynamicTypeSize(...DynamicTypeSize.accessibility1)
                under(rows: 2).dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            HStack(spacing: 8) {
                if let replay { AgainButton(action: replay) }
                // In a narrow window as many lines as it takes: this says what to do.
                Text(said).font(.title2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(size == .compact ? 5 : gone == nil ? 2 : 3).minimumScaleFactor(0.6)
                    .dynamicTypeSize(...(size == .compact ? DynamicTypeSize.accessibility1 : .accessibility5))
            }
        }
        .frame(maxWidth: .infinity)
        .opacity(sign == nil ? 1 : 0).accessibilityHidden(sign != nil)
        .overlay(alignment: .bottom) { if sign?.verdict == nil { sign?.clipShape(.rect(cornerRadius: 16)) } }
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
    private let words: Score.Words?

    init(score: Score) { words = score.words }
    init(share: Double?) { words = .init(share: share) }

    var body: some View {
        if let words {
            Text(words.text).font(.title2.bold()).monospacedDigit().fixedSize().accessibilityLabel(words.spoken)
        }
    }
}

struct Verdict: View {
    let correct: Bool?

    var body: some View {
        // As wide before the answer as after it: what stands above and beside it stays where it is.
        Text(Score.said(false)).hidden()
            .overlay { Text(Score.said(correct)).foregroundStyle(correct == true ? .goodText : .badText) }
            .font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(0.5)
    }
}

/// What the automatic mode is at, in place of the settings that it takes over.
struct CourseView: View {
    @Environment(\.told) private var told
    @Environment(\.isTight) private var isTight
    let course: Course
    private var at: CourseAt { .init(course: course, told: told) }

    var body: some View {
        let most = at.most
        if course.awaitsPlacement { checkUp } else {
        VStack(alignment: .leading, spacing: 14) {
            // As many as have room with their names.
            if course.climbs { climbing } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 28) { learning(most) }.fixedSize()
                    if most > 2 { HStack(spacing: 28) { learning(most - 1) }.fixedSize() }
                    if most > 1 { HStack(spacing: 28) { learning(1) }.fixedSize() }
                    Flow(gap: 28, lines: 14) { learning(min(1, most)) }
                }
            }
            // What has no room goes into the next line; the name of a piece needs a whole one.
            let next = at.next
            Flow(gap: 28, lines: 14) { known; if !course.climbs, let next { fact("Next", next) } }
            if course.climbs, let next { fact("Next", next) }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var checkUp: some View {
        (isTight ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 16))) {
            VStack(alignment: .leading, spacing: 6) {
                Text(at.checkUp).bold()
                Text("Finds out in a few minutes where to begin, from easy to hard.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Leave it out") { course.leaveCheckUp() }.buttonStyle(.tall)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Technique and Pieces: exercises on the way to their tempo.
    private var climbing: some View {
        let work = at.climbing
        return Flow(gap: 28, lines: 14) {
            Text("At work")
            ForEach(Array(work.shown.enumerated()), id: \.offset) { fact($1.name, $1.value) }
            if let more = work.more { Text(more).foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private func learning(_ count: Int) -> some View {
        Text("Learning")
        ForEach(at.learning.prefix(count), id: \.self) { item in
            let right = at.steps(item)
            Fact(name: Text(course.short(item)).bold(), value: steps(right, of: course.needed(item)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Learning \(course.name(item)): \(right) of \(course.needed(item))")
        }
        if let more = at.more(than: count) { Text(more).foregroundStyle(.secondary) }
    }

    @ViewBuilder private func steps(_ right: Int, of needed: Int) -> some View {
        if needed > 8 { Text("\(right) of \(needed)").foregroundStyle(.secondary).monospacedDigit() } else {
            HStack(spacing: 5) { ForEach(0..<needed, id: \.self) { Circle().fill($0 < right ? Color.accentColor : Color.track).frame(width: 11, height: 11) } }
        }
    }

    private var known: some View { ForEach(at.known, id: \.name) { fact($0.name, $0.value) } }

    private func fact(_ name: String, _ value: String) -> some View {
        Fact(name: Text(name), value: Text(value).foregroundStyle(.secondary).monospacedDigit())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name): \(value)")
    }
}
#endif

/// Two settings beside each other, and more of them two to a line; one under the other in a narrow window or with large text, where their words would break.
struct Pair<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var size
    @Environment(\.dynamicTypeSize) private var type
    @ViewBuilder let content: Content

    #if !RULES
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
    #endif
}

struct SoundSettings: View {
    static let asked = Words("Notes asked", "Which of the 12 notes come, in every octave of the range.")
    @Binding var settings: Settings
    let course: Course
    @Binding var chooses: Bool
    /// In the automatic mode both come, and what stands below is of the one or of the other.
    @State private var isNotes = true
    /// Below stands what is set of single notes, or of the other questions: as asked by hand, or as looked at in the automatic mode, `isNotes`.
    static func showsNotes(_ settings: Settings, _ isNotes: Bool) -> Bool { settings.autoNotes ? isNotes : settings.asksNotes }

    #if !RULES
    var body: some View {
        Toggle(.automatic, isOn: $settings.autoNotes)
        if settings.autoNotes { CourseView(course: course) }
        Segments(settings.autoNotes ? "Settings of" : "What is asked", [true, false], settings.autoNotes ? $isNotes : $settings.asksNotes) { $0 ? "Single notes" : "Intervals, chords and more" }
        if Self.showsNotes(settings, isNotes) { notes } else { QuizRows(settings: $settings, subject: .notes, chooses: $chooses) }
    }

    @ViewBuilder private var notes: some View {
        Pair { NoteAsks() }
        if !settings.autoNotes { material }
        Pair { NoteAnswers() }
    }
    #endif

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

    /// The most frequent chords by their symbols, as many as are read.
    static func names(_ settings: Settings) -> String {
        let chords = settings.frequent.prefix(settings.frequentCount), first = chords.prefix(150)
        return first.compactMap { Chord(id: $0.id)?.symbol }.joined(separator: "   ") + (chords.count > first.count ? "   and \(chords.count - first.count) more" : "")
    }
    static func count(_ settings: Settings) -> String { "\(settings.chords.count) of \(ChordType.allCases.count) kinds of chords on \(settings.roots.count) of 12 roots" }

    #if !RULES
    var body: some View {
        Pair { ChordAsks() }
        if settings.autoChords { CourseView(course: course) } else { material }
        Pair { ChordAnswers() }
    }

    @ViewBuilder private var material: some View {
        ChordFrom()
        if settings.byFrequency {
            let names = Text(Self.names(settings))
                .foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            ViewThatFits(in: .vertical) {
                names
                ScrollView { names }
            }
            .frame(maxHeight: 110)
            .fixedSize(horizontal: false, vertical: true)
        } else {
            Beside { Text(Self.count(settings)) } content: { Button("Choose chords") { chooses = true } }
        }
    }
    #endif
}

/// The time of single notes.
struct NoteAsks: Rowed {
    @Stored var settings

    var rows: some Part {
            Seconds("Length of each note", "How long each note of a question sounds. Shorter is harder.", usual: Settings.first.duration, $settings.duration, least: 0.1)
            Seconds("Silence after each note", "The silence between the notes of a question, and before it is heard again. Shorter is harder.", usual: Settings.first.spacing, $settings.spacing, least: 0)
            Seconds(.nextAfter, usual: Settings.first.nextAfter, $settings.nextAfter, least: 0)
    }
}

/// What follows an answer there.
struct NoteAnswers: Rowed {
    @Stored var settings

    var rows: some Part {
            Toggle(.playAnswer, isOn: $settings.repeatCorrect)
        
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

    /// What the button of a group does: all of it, or none where all are chosen.
    static func title(_ group: [ChordType], _ settings: Settings) -> String { settings.chords.isSuperset(of: group) ? "None" : "All" }
    static func turn(_ group: [ChordType], _ settings: inout Settings) { settings.chords = settings.chords.isSuperset(of: group) ? settings.chords.subtracting(group) : settings.chords.union(group) }

    static func nodes(_ settings: Settings) -> [Leaf] {
        keyNames.map { Leaf("Root notes \($0)", also: SightKeyPicker.said($0)) } + ChordType.groups.flatMap { group in group.types.map { Leaf("C" + $0.rawValue, also: [$0.rawValue, group.name] + $0.writings) } }
    }

    #if !RULES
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
                    Beside { Text(group.name) } content: {
                        let title = Self.title(group.types, settings)
                        Button(title) { Self.turn(group.types, &settings) }
                            .accessibilityLabel("\(group.name), \(title)")
                            .textCase(nil)
                    }
                }
            }
        }
        .font(.title3)
        .buttonStyle(.borderless)
        .navigationBarTitleDisplayMode(.inline)
    }
    #endif
}

struct KeyPicker: View {
    let words: Words
    @Binding var keys: Set<Int>
    static let sets: [(String, Set<Int>)] = [("All", Set(0..<12)), ("White", Set(0..<12).subtracting(blackKeys)), ("Black", blackKeys), ("None", Set())]

    init(_ name: String, _ about: String?, keys: Binding<Set<Int>>) { (words, _keys) = (Words(name, about), keys) }

    #if !RULES
    var body: some View {
        Beside { Named(words, stacked: true) } content: {
            Flow(gap: 20, lines: 8) {
                ForEach(Self.sets, id: \.0) { name, some in Button(name) { keys = some }.fixedSize().accessibilityLabel("\(words.name), \(name)") }
            }
        }
        HStack(spacing: 6) {
            ForEach(0..<12, id: \.self) { key in
                Chip(title: keyNames[key], on: keys.contains(key)) { keys.formSymmetricDifference([key]) }.spot("\(words.name) \(keyNames[key])")
            }
        }
    }
    #endif
}

struct Chip: View {
    let title: String
    let on: Bool
    let toggle: () -> Void

    #if !RULES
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
    #endif
}
