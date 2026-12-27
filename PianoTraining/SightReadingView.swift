import SwiftUI

struct SightSetupView: View {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    @State private var settings = Settings.load()

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    private var hasKeys: Bool { settings.autoKeys || !settings.sightKeys.isEmpty }
    private var hasExercises: Bool { settings.reading.chosen?.isEmpty != true && (settings.reading.hasBook && Bank.isThere || !settings.reading.extracts(of: .shared).isEmpty) }

    var body: some View {
        if Bank.isThere || !Library.shared.extracts.isEmpty { setup } else {
            ContentUnavailableView("No exercises", systemImage: "music.note.list", description: Text("This copy of the app was built without them: see “Exercises” in README.md."))
        }
    }

    private var setup: some View {
        VStack(spacing: 24) {
            PaperList {
                Section {
                    Toggle("Automatic", isOn: $settings.autoKeys).padding(.vertical, 6)
                    NavigationLink { ReadingView(settings: $settings, course: course) } label: {
                        LabeledContent("What to read", value: settings.reading.name(settings.readings)).padding(.vertical, 6)
                    }
                    if settings.autoKeys {
                        CourseView(course: course).padding(.vertical, 6)
                        if !course.levels.isEmpty {
                            LabeledContent("Your level", value: course.levels.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.formatted(.number.precision(.fractionLength(1))))" }.joined(separator: " · ")).padding(.vertical, 6)
                        }
                        Number("Target", $settings.target, 10...100) { "\($0) % right" }.padding(.vertical, 6)
                    } else {
                        // Each row only where its music was chosen.
                        if !settings.reading.isBookAlone {
                            LabeledContent("Level of the extracts") {
                                HStack(spacing: 20) {
                                    Stepper("from \((Double(settings.levelLow) / 10).formatted(.number.precision(.fractionLength(1))))", value: $settings.levelLow, in: 0...100, step: 5).fixedSize()
                                    Stepper("to \((Double(settings.levelHigh) / 10).formatted(.number.precision(.fractionLength(1))))", value: $settings.levelHigh, in: 0...100, step: 5).fixedSize()
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        if settings.reading.hasBook, Bank.isThere {
                            LabeledContent("Difficulty of the Bach exercises") {
                                Picker("Difficulty", selection: $settings.grade) {
                                    ForEach(Course.grades, id: \.self) { Text("Grade \($0)") }
                                }
                                .pickerStyle(.segmented)
                                .fixedSize()
                            }
                            .padding(.vertical, 6)
                        }
                    }
                }
                if !settings.autoKeys { Section("Keys") { SightKeyPicker(keys: $settings.sightKeys) } }
                if !statistics.allTime(.keys).isEmpty {
                    Section("Errors by key") {
                        ErrorsView(subject: .keys, rows: settings.keyErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                Section("Beat") {
                    Picker("Beat", selection: $settings.readsFree) {
                        Text("In time").tag(false)
                        Text("Free tempo").tag(true)
                    }
                    .pickerStyle(.segmented).padding(.vertical, 6)
                    if settings.readsFree { Text("The music waits for the notes. Bars that went wrong come once more; wrong again, and they become an exercise in Pieces.").foregroundStyle(.secondary).padding(.vertical, 6) }
                    LabeledContent(settings.autoKeys ? "Tempo, at most" : "Tempo") {
                        Stepper("\(settings.tempo) beats a minute", value: $settings.tempo, in: 20...240, step: 2).fixedSize()
                    }
                    .padding(.vertical, 6)
                    if settings.autoKeys, course.tempo(settings.tempo) < settings.tempo {
                        LabeledContent("Tempo now", value: "\(course.tempo(settings.tempo)) beats a minute").padding(.vertical, 6)
                    }
                    Toggle("Metronome", isOn: $settings.metronome).padding(.vertical, 6)
                    LabeledContent("Exercises per key") {
                        Stepper("\(settings.perKey) in a row", value: $settings.perKey, in: 1...50).fixedSize()
                    }
                    .padding(.vertical, 6)
                    Waits(settings: $settings)
                    Toggle("Wait for the \(pedalNames[settings.pedal] ?? "") pedal to start", isOn: $settings.waitForPedal).padding(.vertical, 6)
                }
                OptionsSection(options: $settings.options, metronome: settings.metronome)
                Strictness(settings: $settings)
                Section("Sheet music") {
                    NoteColors(settings: $settings)
                }
            }
            .font(.title3)
            Button {
                byPedal = false
                started = true
            } label: {
                Text("Start").font(.title).frame(maxWidth: 400).padding(.vertical, 12)
            }
            .buttonStyle(.main)
            .disabled(!hasKeys || !hasExercises)
            .padding(.bottom, 48)
        }
        .background(Color.paper)
        .navigationTitle("Sight reading")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
            midi.pedal = settings.pedal
        }
        .toolbar { AboutButton(.keys, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .keys, color: settings.color(.wrong), course: course) }
        .navigationDestination(isPresented: $started) { SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal) }
        .onAppear {
            // Another training may have changed them since this page was made.
            settings = .load()
            midi.pedal = settings.pedal
            midi.onPedal = {
                guard hasKeys, hasExercises, !showsProgress, !showsSettings else { return }
                byPedal = true
                started = true
            }
        }
    }
}

struct SightKeyPicker: View {
    @Binding var keys: Set<MusicKey>

    var body: some View {
        HStack(spacing: 24) {
            Button("All") { keys = MusicKey.major.union(MusicKey.minor) }
            Button("Major") { keys = MusicKey.major }
            Button("Minor") { keys = MusicKey.minor }
            Button("None") { keys = [] }
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 6)
        VStack(spacing: 6) {
            ForEach([0, 15], id: \.self) { first in
                HStack(spacing: 6) {
                    ForEach(first..<first + 15, id: \.self) { number in
                        let key = MusicKey(rawValue: number)
                        Chip(title: key.name, on: keys.contains(key)) { keys.formSymmetricDifference([key]) }
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }
}

/// What is judged, the same for sight reading and Technique.
struct Strictness: View {
    @Binding var settings: Settings

    var body: some View {
        Section("Strictness") {
            Limit(title: "Timing", on: $settings.judgeTiming, value: $settings.timing, range: 25...300, step: 25) {
                "up to \($0) ms early or late"
            }
            Limit(title: "Note length", on: $settings.judgeLength, value: $settings.length, range: 5...100, step: 5) {
                "held up to \(100 + $0) %"
            }
            Toggle("Rests", isOn: $settings.judgeRests).padding(.vertical, 6)
            Toggle("Wrong keys", isOn: $settings.judgeWrongKeys).padding(.vertical, 6)
        }
    }
}

/// Whether the notes are coloured, and say why: the same wherever sheet music is judged.
struct NoteColors: View {
    @Binding var settings: Settings

    var body: some View {
        Toggle("Note colors", isOn: $settings.noteColors).padding(.vertical, 6)
        if settings.noteColors { Toggle("Say why a note is yellow or red", isOn: $settings.saysWhy).padding(.vertical, 6) }
    }
}

/// How even each note has to be beside its neighbours, the same for Technique and Pieces.
struct Evenly: View {
    @Binding var strict: Strict

    var body: some View {
        Section {
            Limit(title: "Uneven notes", on: $strict.judgesTime, value: $strict.share, range: 3...50, step: 1) { "up to \($0) % of a note" }
            if strict.judgesTime { Number("In any case even up to", $strict.least, 3...50) { "\($0) ms" }.padding(.vertical, 6) }
            Limit(title: "Off the metronome on the whole", on: $strict.judgesBeat, value: $strict.beatShare, range: 5...100, step: 5) { "up to \($0) % of a note" }
            if strict.judgesBeat { Number("In any case on the beat up to", $strict.beatLeast, 5...100, step: 5) { "\($0) ms" }.padding(.vertical, 6) }
            Limit(title: "Single notes too loud or too soft", on: $strict.judgesLoudness, value: $strict.loudness, range: 4...60, step: 1) { "up to \($0) of 127 steps" }
            Number("Loudness asked for: up to", $strict.level, 5...30) { "\((Double($0) / 10).formatted()) level\($0 == 10 ? "" : "s") off" }.padding(.vertical, 6)
            Number("A crescendo or diminuendo: at least", $strict.change, 10...100, step: 5) { "\($0) % of what is asked for" }.padding(.vertical, 6)
            Number("One note of a chord louder than the others: by", $strict.voice, 3...40) { "\($0) of 127 at least" }.padding(.vertical, 6)
            Number("Yellow notes in an exercise that is clean", $strict.offs, 0...50) { "up to \($0) %" }.padding(.vertical, 6)
            Limit(title: "Hands and chords together", on: $strict.judgesHands, value: $strict.hands, range: 5...100, step: 5) { "up to \($0) ms apart" }
        } header: {
            Text("Evenness")
        } footer: {
            Text("Each note is compared with the four before and after it. An exercise is clean when nothing is wrong or left out, at most \(strict.offs) % of the notes are yellow for their time or their length, no beat is uneven, no place in the beat always early or late, and no note far too loud or too soft.")
        }
    }
}

/// How a session pushes the speed.
struct Pushing: View {
    @Binding var push: Push

    var body: some View {
        Number("The next day begins at", $push.begins, 30...100, step: 5) { "\($0) % of the last limit" }.padding(.vertical, 6)
        Number("After a clean round", $push.faster, 1...30) { "\($0) % faster" }.padding(.vertical, 6)
        Number("A key with a mistake begins by itself at", $push.alone, 30...100, step: 5) { "\($0) % of the limit" }.padding(.vertical, 6)
        Number("Before the limit", $push.again, 1...10) { "\($0) clean" }.padding(.vertical, 6)
        Number("After a start that was too fast", $push.fallen, 0...10) { "\($0) more at the first clean tempo" }.padding(.vertical, 6)
        Text("An exercise begins slowly, goes through all its keys and comes faster until the first mistake or uneven beat: that is the limit of the day. The keys with a mistake are then played alone, from slower back up to before the limit. Then it is put away until tomorrow. On the next days only these keys come, until they are clean at the limit; then all of them again. If the first tempo is too fast already, it falls step by step until it is perfect, and stays there. The first time it begins at the tempo that is set.").font(.callout).foregroundStyle(.secondary).padding(.vertical, 6)
    }
}

/// Something that is judged or not, and how far off is still green.
struct Limit: View {
    let title: String
    @Binding var on: Bool
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    let text: (Int) -> String

    var body: some View {
        HStack(spacing: 16) {
            Text(title)
            Spacer()
            if on { Stepper(text(value), value: $value, in: range, step: step).fixedSize() }
            Toggle(title, isOn: $on).labelsHidden()
        }
        .padding(.vertical, 6)
    }
}

struct SightReadingView: View {
    @Environment(Midi.self) private var midi
    @Environment(Statistics.self) private var statistics
    @Environment(\.scenePhase) private var scenePhase
    @State private var reader: SightReader
    private let settings: Settings
    private let waiting: Bool
    /// The session that this is a part of.
    private let practice: Practice?
    /// A piece by itself.
    private let part: SightReader.Part?
    /// It was playing when the info button was touched.
    @State private var played = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Settings, waiting: Bool, practice: Practice? = nil, part: SightReader.Part? = nil) {
        _reader = State(initialValue: SightReader(player, statistics, course))
        (self.settings, self.waiting, self.practice, self.part) = (settings, waiting, practice, part)
    }

    private var ready: Bool { midi.connected != nil && scenePhase == .active }

    var body: some View {
        GeometryReader { page in
            let width = width(page.size)
            if reader.phase == .playing {
                // Laid out from its first row on: a page that scrolls goes no further than there is music below, and what comes next may not be there yet.
                let all = reader.rows, rows = open(page.size.height, width)
                Lines(top: rows.startIndex, end: rows.endIndex, seconds: settings.scroll) { line(all[$0], width) }
                    .frame(width: page.size.width, height: page.size.height)
                    .clipped()
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(spacing: 0) { ForEach(reader.rows) { line($0, width) } }.frame(maxWidth: .infinity).padding(.bottom, max(0, page.size.height - 200))
                    }
                    .onAppear { scroll.scrollTo(reader.current, anchor: .top) }
                }
            }
        }
        .background { GeometryReader { page in Color.clear.onChange(of: [page.size.width, page.size.height, Double(reader.rows.count)], initial: true) { provide(page.size.height, width(page.size)) } } }
        .overlay {
            if midi.connected == nil {
                Text("Keyboard disconnected").font(.title).padding(24).background(.regularMaterial, in: .capsule)
            }
        }
        .overlay(alignment: .bottom) {
            if reader.phase == .ready, midi.connected != nil {
                Text("Press the \(pedalNames[settings.pedal] ?? "") pedal to start").font(.title2).padding(.horizontal, 24).padding(.vertical, 14)
                    .background(.regularMaterial, in: .capsule).padding(.bottom, 32)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if settings.showsTask, part == nil, reader.phase != .stopped { TaskLine(guide: reader.guide).padding(.horizontal, 20).frame(height: 40).background(Color.paper) }
        }
        .safeAreaInset(edge: .bottom) {
            // Always as high, so that the music does not move; the count stands beside what was said last, and not over the music.
            HStack(spacing: 20) {
                ZStack {
                    if let count = reader.count {
                        Text("\(count)").font(.system(size: 44, weight: .bold)).monospacedDigit().frame(width: 64, height: 64).background(Color.accentColor.opacity(0.22), in: .circle)
                            .accessibilityLabel("Count \(count)")
                    }
                }
                .frame(width: 64)
                // To be read from the piano: the figures come only with the pause.
                VStack(alignment: .leading, spacing: 2) {
                    Text(reader.report ?? "").font(.title3).lineLimit(reader.phase == .playing || reader.figures == nil ? 2 : 1).minimumScaleFactor(0.8)
                    if reader.phase != .playing, let figures = reader.figures { Text(figures).font(.callout).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) }
                }
                .monospacedDigit().frame(maxWidth: .infinity, alignment: .leading)
                if reader.phase != .stopped { PassButton(course: reader.course, action: reader.pass) }
            }
            .padding(.horizontal, 20).frame(height: 72).background(Color.card)
        }
        .background(Color.paper)
        .navigationTitle(practice != nil ? "Automatic practice" : subject != .keys ? subject.title : settings.autoKeys ? "Automatic" : settings.reading.isBookAlone ? "Grade \(settings.grade)" : "Sight reading")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let accuracy = reader.accuracy {
                Text(accuracy, format: .percent.precision(.fractionLength(0)))
                    .font(.title2.bold()).monospacedDigit()
                    .accessibilityLabel("Accuracy \(accuracy.formatted(.percent.precision(.fractionLength(0))))")
            }
            if reader.phase != .stopped {
                // While it is read the music waits, and is counted off again after it.
                GuideButton(guide: reader.guide) { opened in
                    if opened { (played, _) = (reader.phase == .playing, reader.pause()) } else if played, ready { reader.resume() }
                }
            }
            if reader.phase == .playing {
                Button("Pause", systemImage: "pause.fill") { reader.pause() }
            } else if part != nil, reader.phase == .stopped {
                Button("Again", systemImage: "arrow.counterclockwise") { reader.start(settings, waiting: false, part: part) }.disabled(!ready)
            } else {
                Button(reader.phase == .ready ? "Begin" : "Continue", systemImage: "play.fill") { reader.resume() }.disabled(!ready || reader.phase == .stopped)
            }
            if let practice { Button("End") { practice.end() } }
        }
        .onAppear {
            midi.pedal = settings.pedal
            midi.onKey = { note, down, time, velocity in
                if down { statistics.notes.strike(note, velocity) }
                reader.key(note, down, time)
                practised()
            }
            midi.onSustain = { reader.pedal($0, $1) }
            midi.onPedal = {
                // The pedal also begins a piece again that is over.
                if part != nil, reader.phase == .stopped { reader.start(settings, waiting: false, part: part) } else if !(settings.pedal == 64 && reader.isPedalled) { reader.toggle() }
                practised()
            }
            reader.isOver = practice.map { practice in { practice.isOver(after: $0) } }
            reader.onClimb = { practice?.climb = $0 }
            reader.onEnd = { practice?.finish(share: reader.accuracy) }
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            midi.onKey = nil
            midi.onSustain = nil
            // The page before has its own use for the pedal, and appears before this one goes.
            if practice == nil { UIApplication.shared.isIdleTimerDisabled = false } else { midi.onPedal = nil }
            reader.stop()
            statistics.rest()
        }
        .onChange(of: ready, initial: true) {
            ready ? reader.start(settings, waiting: waiting, part: part) : reader.pause()
            ready ? statistics.practise(subject) : statistics.rest()
            ready ? practice?.practise() : practice?.rest()
            if ready, reader.phase == .stopped { practice?.finish(share: nil, isEmpty: true) }
        }
        .onChange(of: reader.isOpen, initial: true) { practice?.open(reader.isOpen) }
    }

    private var subject: Subject { reader.course.subject }

    private func line(_ row: SightReader.Row, _ width: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if row.line.start == 0, !row.passage.goesOn || reader.phase != .playing { heading(row.passage) }
            if let own = row.passage.tapping?.symbols, !own.isEmpty { SymbolsView(row: row, symbols: own, width: reader.width) }
            let ending = reader.ending(of: row)
            LineView(row: row, reader: reader, settings: settings, isEnd: ending != .goesOn)
                .overlay(alignment: .trailing) { if ending == .goesOn { GoesOn() } }
            if case .counted(let beats) = ending { CountOff(row: row, reader: reader, beats: beats) }
        }
        .frame(width: width)
        .padding(.vertical, 10)
    }

    /// The height of a row while it is played.
    private func high(_ row: SightReader.Row, _ width: Double) -> Double {
        let words = row.line.start > 0 || row.passage.goesOn ? 0 : (row.passage.caption == nil ? 0 : 56) + (row.passage.target == nil ? 0 : 32), symbols = row.passage.tapping?.symbols ?? []
        return Double(row.line.height) * width / (Drawing.margin + reader.width) + Double(20 + words + (symbols.isEmpty ? 0 : symbols.contains { !$0.more.isEmpty } ? 66 : 46))
            + (reader.ending(of: row).map { $0 == .goesOn } == false ? CountOff.height + 4 : 0)
    }

    /// As many exercises stand ready as the page has room for by the smallest so far, and one more: none is seen to come.
    private func provide(_ height: Double, _ width: Double) {
        let least = Dictionary(grouping: reader.rows) { ObjectIdentifier($0.passage) }.values.map { $0.reduce(0) { $0 + high($1, width) } }.min()
        reader.room = least.map { Int((height / $0).rounded(.up)) + 1 } ?? 0
    }

    private func width(_ page: CGSize) -> Double { max(1, (page.width - 40) * Double(settings.lineSize) / 100) }

    /// The rows on the page, from the top one on; at its lower edge the music goes on, and one more stands below it.
    private func open(_ height: Double, _ width: Double) -> ArraySlice<SightReader.Row> {
        let rows = reader.rows
        guard rows.indices.contains(reader.current) else { return rows[...] }
        func fits(_ range: ClosedRange<Int>) -> Bool { rows[range].reduce(0) { $0 + high($1, width) } <= height }
        // Where there is room, the line before always stays, above the present one and the next.
        let now = reader.current, first = now > 0 && (fits(now - 1...min(now + 1, rows.count - 1)) || reader.top < now && fits(now - 1...now)) ? now - 1 : now
        var last = first, room = height
        while last < rows.count, room > 0 { (room, last) = (room - high(rows[last], width), last + 1) }
        return rows[first..<min(last + 1, rows.count)]
    }

    /// What an exercise is; in a break also what plays it again.
    @ViewBuilder private func heading(_ passage: Passage) -> some View {
        let canHear = reader.phase != .playing && reader.phase != .ready && passage.heard.count > 3
        if passage.caption != nil || passage.target != nil || canHear {
            // In one line where the words need no other line for it.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 24) {
                    words(passage).fixedSize()
                    Spacer(minLength: 0)
                    if canHear { again(passage) }
                }
                VStack(alignment: .leading, spacing: 8) {
                    words(passage)
                    if canHear { HStack(spacing: 24) { again(passage) } }
                }
            }
        }
    }

    private func words(_ passage: Passage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let target = passage.target { Text("Play it in \(target.name), \(Options.steps(passage.shift))").font(.title2.bold()) }
            if let caption = passage.caption { Text(caption).font(.title3).foregroundStyle(.secondary) }
        }
    }

    /// What can be done with an exercise in a break.
    @ViewBuilder private func again(_ passage: Passage) -> some View {
        hear("As you played it", passage, false)
        hear("As written", passage, true)
        if let made = passage.made {
            Label("In Pieces: \(made)", systemImage: "checkmark").font(.title3).foregroundStyle(.secondary).fixedSize()
        } else if passage.music.flatMap({ passage.stumbled(in: $0.sheet) }) != nil {
            Button("Make an exercise", systemImage: "plus") { passage.makeExercise() }.font(.title3).fixedSize()
        }
    }

    private func hear(_ title: String, _ passage: Passage, _ asWritten: Bool) -> some View {
        let isOn = reader.hearing.map { $0.passage === passage && $0.asWritten == asWritten } ?? false
        return Button(title, systemImage: isOn ? "stop.circle" : "play.circle") { reader.hear(passage, asWritten: asWritten) }.font(.title3).fixedSize()
    }

    private func practised() {
        statistics.practise(subject)
        practice?.practise()
    }
}

/// Lines of music under each other, from the one with the number `top` on. When a later one takes its place, all scroll up together, as one page.
struct Lines<Line: View>: View {
    let top: Int
    let end: Int
    /// How long it scrolls.
    let seconds: Double
    @ViewBuilder let line: (Int) -> Line
    /// The last scroll: what stood at the top before it, and what stands there since.
    @State private var turn: (from: Int, to: Int)?

    var body: some View {
        // The lines that go stay until the next scroll, to move with the others.
        let from = turn.map { $0.to == top ? $0.from : $0.to } ?? top
        Scrolled(top: Double(top)) {
            ForEach(min(from, top)..<max(end, top), id: \.self) { number in
                line(number)
                    // Only the page moves: what changes in a line, as the cursor, does so at once.
                    .transaction { $0.animation = nil }
                    .accessibilityHidden(number < top)
                    .transition(.identity)
                    .layoutValue(key: Scrolled.Place.self, value: number)
            }
        }
        // Back to the beginning goes at once.
        .animation(seconds > 0 && top > from ? .easeInOut(duration: seconds) : nil, value: top)
        .onChange(of: top, initial: true) { turn = ($0, $1) }
    }
}

/// Places the lines by the heights that they have. `top` has a part while the page scrolls.
struct Scrolled: Layout {
    struct Place: LayoutValueKey { static let defaultValue = 0 }

    var top: Double
    var animatableData: Double {
        get { top }
        set { top = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let size = ProposedViewSize(width: bounds.width, height: nil), heights = subviews.map { $0.sizeThatFits(size).height }
        var y = bounds.minY - zip(subviews, heights).reduce(0) { $0 + $1.1 * min(1, max(0, top - Double($1.0[Place.self]))) }
        for (line, height) in zip(subviews, heights) {
            // A line that has left the page takes along the words that hang over its edge.
            line.place(at: CGPoint(x: bounds.midX, y: y + height < bounds.minY + 0.5 ? y - 10_000 : y), anchor: .top, proposal: size)
            y += height
        }
    }
}

/// At the end of a row whose music goes on in the next one: play on.
struct GoesOn: View {
    var body: some View {
        Image(systemName: "arrow.turn.down.left").font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary).offset(x: 19)
            .accessibilityLabel("Goes on")
    }
}

/// Between two exercises: here so many beats are counted off, a dot for each, filled as they come.
struct CountOff: View {
    let row: SightReader.Row
    let reader: SightReader
    let beats: Int?
    static let height = 34.0

    var body: some View {
        HStack(spacing: 12) {
            Text(beats.map { "Count-off: \($0) beat\($0 == 1 ? "" : "s")" } ?? "Count-off").font(.headline)
            TimelineView(.animation(minimumInterval: 0.05, paused: reader.phase != .playing)) { _ in
                let done = reader.counted(after: row)
                HStack(spacing: 8) {
                    ForEach(0..<(beats ?? 0), id: \.self) { beat in
                        Circle().fill(beat < done ? Color.accentColor : .clear).overlay { Circle().strokeBorder(Color.accentColor, lineWidth: 2) }.frame(width: 14, height: 14)
                    }
                }
            }
            Rectangle().fill(.secondary.opacity(0.4)).frame(height: 1)
        }
        .foregroundStyle(.secondary)
        .frame(height: Self.height)
        .padding(.leading, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(beats.map { "Count-off, \($0) beats" } ?? "Count-off")
    }
}

/// Chord symbols above a line of music, each over its first note, in one size for the whole exercise.
struct SymbolsView: View {
    let row: SightReader.Row
    let symbols: [(tick: Int, name: String, more: String)]
    let width: Double

    /// The symbols of a line, where each begins and how much room it has before the next one.
    private func places(_ line: Piece.Line, _ whole: Double) -> [(name: String, more: String, x: Double, room: Double)] {
        let own = symbols.filter { $0.tick >= line.start && $0.tick < line.end }, scale = whole / (Drawing.margin + width)
        let left = own.map { (Drawing.margin + line.x(Double($0.tick))) * scale }
        return own.indices.map { (own[$0].name, own[$0].more, left[$0], max(20, ($0 + 1 < own.count ? left[$0 + 1] : whole) - left[$0] - 6)) }
    }

    var body: some View {
        Canvas { context, size in
            func text(_ name: String, _ size: Double, _ width: Font.Width = .standard) -> GraphicsContext.ResolvedText {
                context.resolve(Text(name).font(.system(size: size, weight: .semibold).width(width)))
            }
            func wide(_ text: GraphicsContext.ResolvedText) -> Double { text.measure(in: CGSize(width: 1000, height: 100)).width }
            let one = min(30, max(21, row.passage.piece.lines.flatMap { places($0, size.width) }.map { 30 * $0.room / wide(text($0.name, 30)) }.min() ?? 30))
            for symbol in places(row.line, size.width) {
                // One that is still too long takes the narrow letters, then the narrowest.
                var name = text(symbol.name, one)
                for width in [Font.Width.condensed, .compressed] where wide(name) > symbol.room { name = text(symbol.name, one, width) }
                if wide(name) > symbol.room { name = text(symbol.name, one * symbol.room / wide(name), .compressed) }
                context.draw(name, at: CGPoint(x: symbol.x, y: 20), anchor: .leading)
                if !symbol.more.isEmpty {
                    func small(_ size: Double) -> GraphicsContext.ResolvedText { context.resolve(Text(symbol.more).font(.system(size: size)).foregroundStyle(.secondary)) }
                    context.draw(small(17 * min(1, symbol.room / wide(small(17)))), at: CGPoint(x: symbol.x, y: 50), anchor: .leading)
                }
            }
        }
        .frame(height: symbols.contains { !$0.more.isEmpty } ? 62 : 42)
        .accessibilityElement()
        .accessibilityLabel("Chords " + places(row.line, 1).map(\.name).joined(separator: " "))
    }
}

/// One line of sheet music with the colours of what was played, if wanted, and the bar that moves with the beat. Without
/// colours the wrong keys are not drawn: in black they would be part of the music.
struct LineView: View {
    let row: SightReader.Row
    let reader: SightReader
    let settings: Settings
    /// The exercise ends here: its last bar line is a double one.
    var isEnd = false

    var body: some View {
        let passage = row.passage, colored = settings.noteColors
        Canvas { context, size in
            let scale = size.width / (Drawing.margin + reader.width)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: Drawing.margin, y: 0)
            row.drawing.ground.forEach { context.fill($0, with: .foreground) }
            if isEnd { row.closing.forEach { context.fill($0, with: .foreground) } }
            for (note, paths) in row.drawing.around where passage.isSeen(note) { paths.forEach { context.fill($0, with: .foreground) } }
            for (note, paths) in row.drawing.notes where passage.isSeen(note) {
                let plain: GraphicsContext.Shading = passage.isPlayed(note) ? .foreground : .color(Color.track)
                paths.forEach { context.fill($0, with: colored ? passage.shown(note).map { .color(settings.color($0)) } ?? plain : plain) }
            }
            for extra in colored ? passage.extras : [] where extra.tick >= Double(row.line.start) && extra.tick < Double(row.line.end) && passage.isScored(at: extra.tick) {
                row.drawing.paths(of: extra, in: row).forEach { context.fill($0, with: .color(settings.color(.wrong))) }
            }
            // The bars that have disappeared: the empty staves stay, with clef and key.
            if row.id == reader.current, reader.hidden > row.line.start {
                let left = Double(row.line.columns[0].x) - 1.2 * Drawing.space, right = row.line.x(Double(reader.hidden)) - (reader.hidden < row.line.end ? 0.4 * Drawing.space : 0)
                context.fill(Path(CGRect(x: left, y: -2 * Drawing.space, width: right - left, height: Double(row.line.height) + 4 * Drawing.space)), with: .color(Color.paper))
                for top in row.line.staves {
                    for index in 0..<5 { context.fill(Path(CGRect(x: left, y: Double(top) + Double(index) * Drawing.space - 10, width: right - left, height: 20)), with: .foreground) }
                }
            }
        }
        .overlay { if colored, settings.saysWhy { ReasonsView(row: row, width: reader.width, settings: settings) } }
        .overlay {
            if settings.showsBar, row.id == reader.current, reader.phase != .stopped {
                TimelineView(.animation) { timeline in
                    Canvas { context, size in
                        // The date makes each frame a new drawing.
                        _ = timeline.date
                        guard let x = reader.position(in: row) else { return }
                        let scale = size.width / (Drawing.margin + reader.width), space = Drawing.space * scale
                        let top = Double(row.line.staves[0]) * scale - 3 * space
                        let bar = CGRect(x: (Drawing.margin + x) * scale - 0.4 * space, y: top, width: 2 * space,
                                         height: Double(row.line.staves.last!) * scale + 7 * space - top)
                        context.fill(Path(roundedRect: bar, cornerRadius: space / 2), with: .color(.accentColor.opacity(0.22)))
                    }
                }
            }
        }
        .aspectRatio((Drawing.margin + reader.width) / Double(row.line.height), contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Line \(row.id + 1), \(row.passage.piece.key.name)")
        .accessibilityValue("green \(count(.right)), yellow \(count(.off)), red \(count(.wrong)), wrong keys \(row.passage.extras.count)" + (colored && settings.saysWhy ? row.reasons(1).map { ", \($0.words)" }.joined() : ""))
    }

    private func count(_ mark: Mark) -> Int { row.drawing.notes.filter { row.passage.shown($0.note) == mark }.count }
}

extension SightReader.Row {
    /// The double bar line at the end of a piece: a thin and a thick one.
    var closing: [Path] {
        guard let edge = edges.last, let top = line.staves.first, let bottom = line.staves.last else { return [] }
        let height = Double(bottom - top) + 4 * Drawing.space
        return [(0.95, 0.15), (0.5, 0.5)].map { left, width in Path(CGRect(x: edge - left * Drawing.space, y: Double(top), width: width * Drawing.space, height: height)) }
    }
}

/// The signs of a line as paths, in the units of the engraving: what stays black, and what belongs to each note.
struct Drawing {
    static let space = 180.0
    /// For the brace, left of the staves.
    static let margin = 400.0

    /// Signs, strokes and shapes apart: in one path, crossing ones would cut holes into each other.
    let ground: [Path]
    let notes: [(note: Int, paths: [Path])]
    /// Of notes that are hidden at first: stems, dots and ledger lines, which stay black.
    let around: [(note: Int, paths: [Path])]
    /// The middle of the head of each note.
    let heads: [Int: (x: Double, y: Double)]
    /// Around each sign, stroke and shape but the lines of the staves.
    let boxes: [CGRect]

    init(_ line: Piece.Line, of piece: Piece, secret: Set<Int> = []) {
        var paths: [Int: [Path]] = [:]
        let heads = secret.isEmpty ? [] : line.heads
        var boxes: [CGRect] = []
        func add(_ path: Path, to note: Int, _ kind: Int) {
            paths[note, default: [Path(), Path(), Path()]][kind].addPath(path)
            let box = path.boundingRect
            if box.width < 20 * Self.space || box.height > Self.space { boxes.append(box) }
        }
        for glyph in line.glyphs { add(Self.sign(glyph.code, x: Double(glyph.x), y: Double(glyph.y)), to: glyph.note, 0) }
        for stroke in line.strokes {
            let half = Double(stroke.width) / 2
            var path = Path()
            if stroke.x1 == stroke.x2 {
                path.addRect(CGRect(x: Double(stroke.x1) - half, y: Double(min(stroke.y1, stroke.y2)), width: 2 * half, height: Double(abs(stroke.y2 - stroke.y1))))
            } else {
                path.addRect(CGRect(x: Double(min(stroke.x1, stroke.x2)), y: Double(stroke.y1) - half, width: Double(abs(stroke.x2 - stroke.x1)), height: 2 * half))
            }
            add(path, to: heads.isEmpty ? stroke.note : piece.hidden(under: stroke, in: line, heads, secret).map { -2 - $0 } ?? stroke.note, 1)
        }
        for shape in line.shapes {
            var path = Path()
            path.move(to: shape.points[0])
            if shape.curved {
                for index in stride(from: 1, to: shape.points.count - 2, by: 3) {
                    path.addCurve(to: shape.points[index + 2], control1: shape.points[index], control2: shape.points[index + 1])
                }
            } else {
                path.addLines(shape.points)
            }
            path.closeSubpath()
            add(path, to: shape.note == -1 && !heads.isEmpty ? piece.hidden(at: shape, in: line, heads, secret).map { -2 - $0 } ?? -1 : shape.note, 2)
        }
        // What belongs to a chord, but not to one that is hidden, is drawn as all the rest.
        for (note, own) in paths where note < -1 && !secret.contains(-2 - note) {
            paths[note] = nil
            paths[-1] = zip(paths[-1] ?? [Path(), Path(), Path()], own).map { ground, more in var all = ground; all.addPath(more); return all }
        }
        self.heads = Dictionary(line.heads.map { ($0.note, (Double($0.x) + 0.6 * Self.space, Double($0.y))) }) { first, _ in first }
        self.boxes = boxes
        ground = paths.removeValue(forKey: -1) ?? []
        around = paths.filter { $0.key < -1 }.map { (-2 - $0.key, $0.value) }
        notes = paths.filter { $0.key >= 0 }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    /// A wrong key: its note head where it was pressed, with sign and ledger lines.
    func paths(of extra: Passage.Extra, in row: SightReader.Row) -> [Path] {
        let (note, sign) = row.passage.piece.key.written(extra.key)
        let topStep = extra.staff == 0 ? 38 : 26, top = Double(extra.staff == 0 ? row.line.staves[0] : row.line.staves.last!)
        func y(_ step: Int) -> Double { top + Double(topStep - step) * Self.space / 2 }
        let x = row.line.x(extra.tick)
        var path = Self.sign(0xE0A4, x: x, y: y(note.step)), lines = Path()
        if sign {
            let glyph = Glyph.accidental(note.alter)
            path.addPath(Self.sign(Int(glyph.rawValue), x: x - (glyph.width + 0.2) * Self.space, y: y(note.step)))
        }
        let ledgers = Array(stride(from: topStep + 2, through: max(note.step, topStep + 1), by: 2))
            + Array(stride(from: topStep - 10, through: min(note.step, topStep - 9), by: -2))
        for step in ledgers { lines.addRect(CGRect(x: x - 60, y: y(step) - 12, width: 330, height: 24)) }
        return [path, lines]
    }

    private static func sign(_ code: Int, x: Double, y: Double) -> Path {
        // Small signs, as of grace notes: Engraver.swift.
        let (base, size) = code >= 0x12000 ? (code - 0x4000, 0.5) : code >= 0x10000 ? (code - 0x2000, 0.75) : (code, 1)
        return Glyph.path(UInt16(base)).applying(CGAffineTransform(translationX: x, y: y).scaledBy(x: size * space, y: size * space))
    }
}
