import SwiftUI

/// The page before Improvisation: over which progressions, with which notes, in which keys.
struct SoloView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    @State private var settings = Settings.load()

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    private var own: Solo { settings.solo }
    private var hasExercises: Bool { settings.autoSolo || !own.list.isEmpty }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                Section {
                    Toggle(.automatic, isOn: $settings.autoSolo).padding(.vertical, 6)
                    if settings.autoSolo {
                        CourseView(course: course).padding(.vertical, 6)
                        Number(.target, usual: Settings.first.soloTarget, $settings.soloTarget, 10...100) { "\($0)% right" }.padding(.vertical, 6)
                        Toggle(.chosen, isOn: $settings.solo.chosen).padding(.vertical, 6)
                    }
                } footer: {
                    Text("The app plays bass and chords, and a short idea over them. First you play it back; then you change one thing of it, play one like it, and at last your own. It says what was right of the copy, whether you kept going, and how many notes fit; it gives no marks for taste." + (Songs.all.isEmpty ? "" : " Later you change tunes, and improvise over whole songs.") + (settings.autoSolo ? " The most frequent progressions first, each in all keys, from the notes of the chord to a motif that you carry through." : ""))
                }
                if !settings.autoSolo || own.chosen { material }
                Section {
                    if !settings.autoSolo {
                        Menued(.order, Technique.Order.allCases, $settings.solo.order, \.rawValue)
                        Number(.tempo, usual: nil, $settings.solo.tempo, 20...300, step: 2) { "\($0) quarter notes a minute" }.padding(.vertical, 6)
                    }
                    if !settings.autoSolo { Menued("What you do with an idea", "Each time you first play back what the app plays. Then you copy it alone, change one thing of it, play one like it, or play your own.", SoloStep.allCases, $settings.solo.goal, \.name) }
                    if !settings.autoSolo, own.ways.contains(.tones) { Number("Notes of each chord", "Only for Chord tones: how many different notes of a chord the ideas have, and yours too.", usual: Settings.first.solo.notes, $settings.solo.notes, 1...3) { ["one", "two", "all"][$0 - 1] }.padding(.vertical, 6) }
                    Toggle(.listen, isOn: $settings.solo.listens).padding(.vertical, 6)
                    if settings.autoSolo || own.goal == .own { Number("Copy the line", "How often you play the line after the app, before a line of your own comes.", usual: Settings.first.solo.matches, $settings.solo.matches, 0...4) { $0 == 0 ? "not" : $0 == 1 ? "once" : "\($0) times" }.padding(.vertical, 6) }
                    Toggle("App plays the line along", "The line sounds the first time you copy it. Off: only the chords and the bass sound.", isOn: $settings.solo.along).disabled(own.goal == .own && own.matches == 0).padding(.vertical, 6)
                    Toggle("The line is on a staff", "You see the line to copy in notes. Off: you only hear it, and its keys light up on the keyboard. In the automatic mode it goes away while you play.", isOn: $settings.solo.writes).padding(.vertical, 6)
                    if settings.autoSolo || own.goal == .own { Number("Then your own line", "How often the chords go round for a line that you make up. The app counts how many of its notes fit.", usual: Settings.first.solo.frees, $settings.solo.frees, own.matches == 0 ? 1...8 : 0...8) { $0 == 0 ? "not" : $0 == 1 ? "once round" : "\($0) times round" }.padding(.vertical, 6) }
                    Number("A silence is a gap from", "A silence this long in your own line is called a gap afterwards. Higher is easier.", usual: Settings.first.solo.rest, $settings.solo.rest, 1...16) { "\($0) beats on" }.padding(.vertical, 6)
                    if !settings.autoSolo, !own.ways.isDisjoint(with: [.half, .varied]) {
                        Picker("Of a tune", "How much of it you play and change.", selection: $settings.solo.length) { Text("8 bars").tag(8); Text("16 bars").tag(16); Text("All of it").tag(0) }.pickerStyle(.menu).padding(.vertical, 6)
                    }
                    if own.ways.contains(.fours) && own.goal == .own || settings.autoSolo { Number("Trading fours in each key", "The app plays four bars, then you play four, in turns. After this many bars the next key comes.", usual: Settings.first.solo.bars, $settings.solo.bars, 8...64, step: 8) { "at least \($0) bars" }.padding(.vertical, 6) }
                    Toggle("Show the notes that fit", "The keys that go with each chord are marked on the keyboard on the page.", isOn: $settings.solo.shows).padding(.vertical, 6)
                    Toggle("App plays the chords", nil, isOn: $settings.solo.chords).padding(.vertical, 6)
                    Toggle("App plays the bass", nil, isOn: $settings.solo.bass).padding(.vertical, 6)
                    Swing(swing: $settings.solo.swing)
                    Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6)
                    Waits(settings: $settings)
                } header: { Text("How") } footer: { Text("Swing is for jazz and blues; there the metronome ticks on two and four, and on every beat when they are so slow that it ticks in between.") }
                if !statistics.allTime(.solo).isEmpty {
                    Section("Errors by progression") { ErrorsView(subject: .solo, rows: settings.soloErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6) }
                }
            }
            .font(.title3)
            StartButton(settings: settings, isDisabled: !hasExercises, isCovered: showsProgress || showsSettings) { (byPedal, started) = ($0, true) }
        }
        .background(Color.paper)
        .navigationTitle("Improvisation")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
        }
        .toolbar { AboutButton(.solo, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .solo, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { SoloPage(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal) }
        .onAppear {
            settings = .load()
        }
    }

    @ViewBuilder private var material: some View {
        Section("What to play") {
            ForEach(SoloWay.there) { way in
                Toggle(way.name, way.details, isOn: Binding { own.ways.contains(way) } set: { _ in settings.solo.ways.formSymmetricDifference([way]) }).padding(.vertical, 4)
            }
        }
        if own.ways.contains(where: \.isOnSongs) {
            Section {
                NavigationLink {
                    SongsPage(chosen: $settings.solo.songs)
                } label: {
                    LabeledContent("Songs") { Text(own.songs.isEmpty ? "All" : "\(own.songs.count) chosen") }.padding(.vertical, 6)
                }
            } footer: { Text("Each stands in its own key.") }
        }
        ProgressionPicker(chosen: $settings.solo.progressions, source: own.source)
        Section("Keys") { SightKeyPicker(keys: $settings.solo.keys) }
    }
}

/// Which songs come; all where none is chosen.
struct SongsPage: View {
    @Binding var chosen: Set<String>
    @State private var search = ""

    var body: some View {
        let found = Songs.all.filter { search.isEmpty || $0.title.localizedStandardContains(search) }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        PaperList {
            Section {
                if !chosen.isEmpty { Button("Choose none, so that all come") { chosen = [] }.padding(.vertical, 6) }
                ForEach(found, id: \.id) { song in
                    Button { chosen.formSymmetricDifference([song.id]) } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(song.title).foregroundStyle(Color.primary)
                                Text("\(song.key.full), \(song.bars) bars").font(.callout).foregroundStyle(Color.secondary)
                            }
                            Spacer()
                            if chosen.contains(song.id) { Image(systemName: "checkmark").bold() }
                        }
                    }
                    .accessibilityAddTraits(chosen.contains(song.id) ? .isSelected : [])
                }
            } header: { Text("\(found.count) song\(found.count == 1 ? "" : "s")") } footer: { Text("The others of the tunes in Lead sheets have no whole song.") }
        }
        .font(.title3)
        .navigationTitle("Songs")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Title")
    }
}

/// One key after the other.
struct SoloPage: View {
    @State private var trainer: Soloist
    private let settings: Settings
    private let waiting: Bool

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Settings, waiting: Bool) {
        _trainer = State(initialValue: Soloist(player, statistics, course))
        (self.settings, self.waiting) = (settings, waiting)
    }

    var body: some View {
        SoloStage(trainer: trainer, settings: settings)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .work(trainer, settings, waiting: waiting) { trainer.start(settings, waiting: $0) }
            .background(Color.paper)
            .navigationTitle("Improvisation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { SoloAccuracy(trainer: trainer) } }
            .onAppear { trainer.enter() }
    }
}

struct SoloAccuracy: View {
    let trainer: Soloist

    var body: some View {
        if let accuracy = trainer.accuracy {
            Text(accuracy, format: .percent.precision(.fractionLength(0))).font(.title2.bold()).monospacedDigit()
                .accessibilityLabel("Accuracy \(accuracy.formatted(.percent.precision(.fractionLength(0))))")
        }
    }
}

/// The chords, the one that sounds marked, and a keyboard with the notes that fit.
struct SoloStage: View {
    @Environment(\.sign) private var sign
    let trainer: Soloist
    let settings: Settings
    @State private var plate: Plate?
    private static let held = Color(hex: 0xB3A4C8), ring = Color(hex: 0x4E7F98)

    var body: some View {
        if let exercise = trainer.exercise {
            let now = exercise.moment(at: place(exercise)), own = exercise.moments[now], isOn = trainer.phase == .playing, asks = settings.asksVerdict(.solo), panel = trainer.verdict.isOpen && sign?.verdict != nil, text = line(exercise)
            let stage = exercise.stage(at: trainer.beat), isPlayed = isOn && (stage == .copy || stage == .own && exercise.round > 0), isHidden = isPlayed && (settings.autoSolo && exercise.round > 0 || exercise.tune != nil)
            // What fits is no help in copying, and it would be one where it counts.
            let shows = trainer.shows && !(settings.autoSolo && stage == .copy)
            VStack(spacing: 18) {
                VStack(spacing: 4) {
                    Text(exercise.tune?.title ?? "\(exercise.way.name) in \(exercise.key.full)").font(.title.bold())
                    Text("\(exercise.tune == nil ? (exercise.step == .own ? "" : exercise.step.name + " · ") + (exercise.limit.map { $0 + " · " } ?? "") + exercise.progression.label : "\(exercise.way.name) · \(exercise.key.full)") · \(trainer.tempo) quarter notes a minute").foregroundStyle(.secondary)
                    if settings.showsTask { Text(exercise.task).foregroundStyle(.secondary) }
                }
                .lineLimit(1).minimumScaleFactor(0.77)
                if let plate, exercise.motif != nil || (exercise.tune == nil ? !exercise.line.isEmpty : exercise.score != nil) && settings.solo.writes {
                    // Four bars or so at a time; pale while the user plays a line of their own.
                    let bar = exercise.round > 0 ? Int(place(exercise) / exercise.bar) : 0, number = plate.engraving.lines.firstIndex { $0.contains(bar) } ?? 0
                    // Each as high as the highest, so that one stands there alone.
                    let room = Color.clear.aspectRatio(SheetLine.width / Double(plate.engraving.piece.lines.map(\.height).max() ?? 1), contentMode: .fit)
                    // What is played from memory is not there then; its room stays.
                    if isHidden { room.frame(maxWidth: 760, maxHeight: 240) } else { room.overlay { Lines(top: number, end: plate.engraving.lines.count, seconds: settings.scroll) { number in room.overlay { SheetLine(plate: plate, number: number) }.transaction { $0.animation = nil } } }
                        .clipped().frame(maxWidth: 760, maxHeight: 240)
                        .opacity(isOn && exercise.round > 0 && exercise.stage(at: trainer.beat) == .own ? 0.3 : 1)
                        .accessibilityElement().accessibilityLabel(exercise.tune != nil ? "Tune" : exercise.line.isEmpty ? "Motif" : "Line")
                    }
                }
                chart(exercise, isOn ? now : nil)
                Text(text).font(.title2.bold()).foregroundStyle(isOn && trainer.beat >= 0 && !exercise.isUsers(trainer.beat) ? Color.reading : .primary).multilineTextAlignment(.center).lineLimit(text.contains("\n") ? 2 : 1).minimumScaleFactor(0.5)
                    // It says nothing while the work waits. At the lower end the sign would take its height from the keys.
                    .frame(maxWidth: .infinity).overlay { if !panel { sign?.fixedSize(horizontal: false, vertical: true) } }.padding(.top, 8)
                // Between the chords, which are tapped, and the keyboard, which gives it its height.
                if panel, let sign { sign.clipShape(.rect(cornerRadius: 16)) }
                Spacer(minLength: 0)
                KeysPicture(strong: shows ? exercise.way == .guide ? own.guide : own.tones : [], light: shows ? exercise.way == .tones ? [] : exercise.way == .guide ? own.scale : own.scale.subtracting(own.tones) : [],
                            // Whether a key fits is not said before the player's own verdict.
                            pressed: trainer.pressed.mapValues { asks ? Self.held : settings.color($0 ? .right : .wrong) }, sounding: settings.autoSolo && isPlayed ? [] : trainer.sounding)
                    .frame(maxHeight: 220)
                if trainer.phase != .stopped { PassButton(course: trainer.course, action: trainer.pass).opacity(sign == nil ? 1 : 0) }
            }
            .font(.title3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: "\(exercise.key.rawValue) \(exercise.motif?.steps ?? []) \(exercise.motif?.beats ?? []) \(exercise.line.map(\.key)) \(exercise.line.map(\.on))") {
                guard let sheet = exercise.written else { return plate = nil }
                plate = await Task.detached(priority: .userInitiated) { () -> Plate? in
                do { return try Plate(sheet) } catch {
                    log.error("not drawn: \(sheet.title), \(sheet.bars.count) bars: \(error)")
                    return nil
                }
            }.value
            }
        }
    }

    /// The beat of the progression, also while the app plays it before the first bar.
    private func place(_ exercise: SoloExercise) -> Double {
        if trainer.beat >= 0 { return trainer.beat }
        let heard = trainer.beat + exercise.modelled + exercise.listened, long = exercise.way == .chorus ? exercise.modelled : exercise.round
        return long > 0 && heard > 0 ? heard.truncatingRemainder(dividingBy: long) : 0
    }

    private func line(_ exercise: SoloExercise) -> String {
        switch trainer.phase {
        case .stopped, .ready: return " "
        // What it says of the exercise before is not meant for this one.
        case .said: return trainer.verdict.isAsking ? " " : trainer.report ?? " "
        case .playing:
            // Counted down in the last bar before.
            let first = -exercise.modelled - exercise.listened, from = trainer.beat < first ? first : -exercise.modelled, left = Int(((from - trainer.beat) / exercise.pulse).rounded(.up)), count = trainer.beat < from && left <= 4 ? "\(left)" : nil
            switch exercise.stage(at: trainer.beat) {
            case .count: return count ?? " "
            case .listen: return (exercise.phrases.isEmpty ? "Read the tune over its chords" : exercise.tune == nil ? "Listen" : exercise.way == .chorus ? "Listen to its first bars" : "Listen to the tune") + (count.map { " · \($0)" } ?? "")
            case .copy where exercise.tune != nil: return exercise.way == .chorus ? "Play its first bars back" : "Play the tune as it is"
            case .copy where exercise.step != .own:
                return trainer.beat >= exercise.copied ? "Now alone" : settings.solo.along ? "Play it together with the app" : "Play it back"
            case .copy: return "Copy the line" + (settings.solo.along ? ", the app plays along" : "")
            case .own where exercise.tune != nil:
                let bar = Int(trainer.beat / exercise.bar) + 1
                return switch exercise.way {
                case .half: trainer.beat < exercise.half ? "Play the tune as it is" : "Change it from here on: keep going"
                case .varied: "Now change all of it: keep going"
                default: "Improvise: bar \(bar) of \(exercise.bars)"
                }
            case .own where exercise.step == .change: return exercise.change.task
            case .own where exercise.step == .manner: return "Now one like it: keep going"
            case .own where exercise.round > 0: return "Your own line now: keep going"
            case .own: return exercise.way == .fours ? "You play" : settings.asksVerdict(.solo) ? " " : trainer.report ?? " "
            case .app: return "The app plays"
            }
        }
    }

    /// One round of the progression, or of the song, four bars in a row; of a long one the row that is played stands at the top. In the player's own verdict
    /// all of it can be scrolled, and a tap on a chord marks what was played over it, in whichever round.
    private func chart(_ exercise: SoloExercise, _ now: Int?) -> some View {
        let bars = exercise.tune == nil ? exercise.progression.bars : Int(exercise.round / exercise.bar), isOpen = trainer.verdict.isOpen
        let rows = (bars + 3) / 4, room = exercise.tune == nil ? rows : min(rows, exercise.score == nil ? 5 : 3), at = Int(place(exercise) / exercise.bar) % bars
        return Color.clear.frame(height: 60 * Double(room) - 8).overlay {
            if isOpen, rows > room {
                ScrollView { VStack(spacing: 0) { ForEach(0..<rows, id: \.self) { row($0, exercise, now, at) } } }
            } else {
                Lines(top: min(at / 4, rows - room), end: rows, seconds: settings.scroll) { row($0, exercise, now, at) }
            }
        }
        .clipped()
        .accessibilityElement(children: isOpen ? .contain : .combine)
        .accessibilityLabel("Chords")
        .accessibilityValue(now.map { exercise.moments[$0].symbol } ?? "")
    }

    private func row(_ row: Int, _ exercise: SoloExercise, _ now: Int?, _ at: Int) -> some View {
        let count = exercise.progression.chords.count, first = Array(exercise.moments.prefix(count).enumerated()), verdict = trainer.verdict
        return HStack(spacing: 8) {
            ForEach(4 * row..<4 * row + 4, id: \.self) { bar in
                let from = exercise.bar * Double(bar), here = first.filter { $0.element.from < from + exercise.bar && $0.element.to > from }
                HStack(spacing: 4) {
                    ForEach(here, id: \.offset) { index, own in
                        let isNow = now.map { $0 % count == index } == true && at == bar, place = exercise.place(of: index), isMarked = verdict.marks.contains(place), fault = trainer.faults[index]
                        Text(own.from >= from ? own.symbol : "–").font(.title.weight(isNow ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.4)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(fault.map { settings.color($0) } ?? (isNow ? Color.button : Color.card), in: .rect(cornerRadius: 8))
                            .overlay { if isMarked { RoundedRectangle(cornerRadius: 8).strokeBorder(Self.ring, lineWidth: 2.5) } }
                            .contentShape(.rect)
                            .onTapGesture { verdict.mark(place) }
                            .allowsHitTesting(verdict.stage == .marking)
                            .accessibilityAddTraits(verdict.stage == .marking ? .isButton : [])
                            .accessibilityAddTraits(isMarked ? .isSelected : [])
                            .accessibilityValue(fault.map { $0 == .wrong ? "red" : "yellow" } ?? "")
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 60, alignment: .top)
    }
}

/// Four octaves of a keyboard from C3 on.
struct KeysPicture: View {
    let strong: Set<Int>, light: Set<Int>
    /// The keys that are down, in the colour of right or wrong.
    let pressed: [Int: Color]
    let sounding: Set<Int>
    private static let whites = (48...96).filter { [0, 2, 4, 5, 7, 9, 11].contains($0 % 12) }

    private func color(_ key: Int, isBlack: Bool) -> Color {
        if let own = pressed[key] { return own }
        if sounding.contains(key) { return Color(hex: 0xEBC38A) }
        // Each has to stand out from a white key and from a black one.
        if strong.contains(key % 12) { return Color(hex: isBlack ? 0xA3CCE0 : 0x7FA9BE) }
        if light.contains(key % 12) { return Color(hex: isBlack ? 0x6A8897 : 0xBFD8E3) }
        return Color(hex: isBlack ? 0x4A4640 : 0xFFFDF9)
    }

    var body: some View {
        Canvas { context, size in
            let width = size.width / Double(Self.whites.count)
            for (place, key) in Self.whites.enumerated() {
                let box = Path(roundedRect: CGRect(x: Double(place) * width, y: 0, width: width, height: size.height), cornerRadius: 3)
                context.fill(box, with: .color(color(key, isBlack: false)))
                context.stroke(box, with: .color(Color(white: 0.6)), lineWidth: 1)
                if key % 12 == 0 { context.draw(Text("C\(key / 12 - 1)").font(.footnote).foregroundStyle(.secondary), at: CGPoint(x: (Double(place) + 0.5) * width, y: size.height - 12)) }
            }
            for (place, key) in Self.whites.enumerated() where [0, 2, 5, 7, 9].contains(key % 12) && key < 96 {
                let box = Path(roundedRect: CGRect(x: (Double(place) + 0.68) * width, y: 0, width: 0.64 * width, height: 0.62 * size.height), cornerRadius: 3)
                context.fill(box, with: .color(color(key + 1, isBlack: true)))
                context.stroke(box, with: .color(Color(white: 0.3)), lineWidth: 1)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Keys that fit")
        .accessibilityValue(strong.sorted().map { "\($0)" }.joined(separator: " "))
    }
}
