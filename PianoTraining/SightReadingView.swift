import SwiftUI

#if !RULES
struct SightSetupView: View {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let course: Course
    @Stored var settings

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    private var hasKeys: Bool { settings.autoKeys || !settings.sightKeys.isEmpty }
    private var hasExercises: Bool { settings.reading.chosen?.isEmpty != true && settings.hasReading }

    var body: some View {
        if Bank.isThere || !Library.shared.extracts.isEmpty { setup } else {
            ContentUnavailableView("No exercises", systemImage: "music.note.list", description: Text("This copy of the app was built without them: see “Exercises” in README.md."))
        }
    }

    private var setup: some View {
        SetUpPage(player, statistics, course, $settings, errorsBy: "key", isEmpty: !hasKeys || !hasExercises, note: settings.lacksWhole) {
            Section {
                Toggle(.automatic, isOn: $settings.autoKeys).padding(.vertical, 6)
                NavigationLink { Same(ReadingView(settings: $settings, course: course)) } label: {
                    LabeledContent("What to read", value: settings.reading.name(settings.readings)).padding(.vertical, 6)
                }
                if settings.autoKeys {
                    CourseView(course: course).padding(.vertical, 6)
                    if !course.levels.isEmpty {
                        LabeledContent("Your level to read", value: course.levels.sorted { $0.key < $1.key }.map { "\($0.key) \(Scale.reading.number($0.value))" }.joined(separator: " · ")).padding(.vertical, 6)
                    }
                } else { ReadingRange() }
            }
            if !settings.autoKeys { Section("Keys") { SightKeyPicker(keys: $settings.sightKeys) } }
        } more: {
            if Library.hasWholes { Section("Music") { ReadingPieces() } }
            Section("Beat") {
                Picker("Beat", nil, selection: $settings.readsFree) {
                    Text("In time").tag(false)
                    Text("Free tempo").tag(true)
                }
                .pickerStyle(.segmented).padding(.vertical, 6)
                Explanation(about: "\(Words.free.name): \(Words.free.about!) Bars that went wrong come once more; wrong again, and they become an exercise in “Learn a piece”.").padding(.vertical, 6)
                ReadingTempo()
                if settings.autoKeys, course.tempo(settings.tempo) < settings.tempo {
                    LabeledContent("Tempo now", value: "\(course.tempo(settings.tempo)) quarter notes a minute").padding(.vertical, 6)
                }
                Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6)
                MetronomeBeatVolume().padding(.vertical, 6)
                MetronomeSubdivisionVolume().padding(.vertical, 6)
                SameSoundRow().padding(.vertical, 6)
                KeyboardBeatSoundRow().padding(.vertical, 6)
                KeyboardSubdivisionSoundRow().padding(.vertical, 6)
                IPadBeatSoundRow().padding(.vertical, 6)
                IPadSubdivisionSoundRow().padding(.vertical, 6)
                HiddenSoundsRow().padding(.vertical, 6)
                MetronomeListenTempoRow().padding(.vertical, 6)
                MetronomeListenTimeSignatureRow().padding(.vertical, 6)
                MetronomeListenRow().padding(.vertical, 6)
                ReadingTurns()
                Waits(settings: $settings)
            }
            OptionsSection(options: $settings.options, metronome: settings.metronome, isFree: settings.readsFree)
            Strictness(settings: $settings, subject: .keys)
        }
    }
}
#endif

struct SightKeyPicker: Part {
    @Binding var keys: Set<MusicKey>
    /// Under that a name of a key breaks: then there are more lines.
    @ScaledMetric(relativeTo: .body) private var least: CGFloat = 38

    var nodes: [Leaf] { (0..<30).map { MusicKey(rawValue: $0).name }.map { Leaf($0, also: Self.said($0)) } }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 24) { several }
            VStack(alignment: .leading, spacing: 12) { several }
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 6)
        VStack(spacing: 6) {
            ForEach([0, 15], id: \.self) { first in
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { chips(first).frame(minWidth: least) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: least), spacing: 6)], spacing: 6) { chips(first) }.padding(.bottom, 6)
                }
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder private var several: some View {
        Button("All") { keys = MusicKey.major.union(MusicKey.minor) }
        Button("Major") { keys = MusicKey.major }
        Button("Minor") { keys = MusicKey.minor }
        Button("None") { keys = [] }
    }

    private func chips(_ first: Int) -> some View {
        ForEach(first..<first + 15, id: \.self) { number in
            let key = MusicKey(rawValue: number)
            Chip(title: key.name, on: keys.contains(key)) { keys.formSymmetricDifference([key]) }.spot(key.name)
        }
    }

    /// "C sharp minor" for C♯m.
    static func said(_ name: String) -> [String] {
        let isMinor = name.hasSuffix("m"), root = (isMinor ? String(name.dropLast()) : name).replacing("♯", with: " sharp").replacing("♭", with: " flat")
        return [root + (isMinor ? " minor" : " major"), name.replacing("♯", with: "#").replacing("♭", with: "b")]
    }
}

/// What is judged, the same wherever there is sheet music; only how far off the beat is still green is set for each of three by itself.
struct Strictness: Rowed {
    @Binding var settings: Settings
    let subject: Subject

    private var timing: WritableKeyPath<Settings, Int> { Settings.timing(of: subject) }

    var rows: some Part {
        let isSymbols = [.harmony, .leads].contains(subject), usual = Settings.first[keyPath: timing]
        Section("Strictness") {
            if isSymbols || subject == .rhythm {
                Number(.timing, usual: usual, $settings[dynamicMember: timing], 10...300, step: 5) { "\($0) ms early or late" }.padding(.vertical, 6)
            } else {
                Limit(.timing, usual: usual, on: $settings.judgeTiming, $settings.timing, 10...300, step: 5) { "\($0) ms early or late" }
            }
            Limit(Words.noteLength.name, "\(Words.noteLength.about!) The number is for holding it too long. What is too short is set behind the gear.", usual: Settings.first.length, on: $settings.judgeLength, $settings.length, 5...100, step: 5) {
                "held up to \(100 + $0)%"
            }
            Only(isSymbols) { Toggle(.octave, isOn: $settings.exact).padding(.vertical, 6) }
            Only(!isSymbols && subject != .rhythm) {
                Toggle("Rests", "A key that you strike in a rest, or hold into it, turns the rest red.", isOn: $settings.judgeRests).padding(.vertical, 6)
                Toggle("Wrong keys", "A key that is not in the music counts as a mistake and shows red. Off: only the written notes count.", isOn: $settings.judgeWrongKeys).padding(.vertical, 6)
            }
        }
    }
}

/// Whether the notes are colored, and say why: the same wherever sheet music is judged.
struct NoteColors: Rowed {
    @Binding var settings: Settings

    var rows: some Part {
        Toggle("Note colors", "Each note is colored once you have played it: green right, yellow a little early, late, short or long, red wrong or missing.", isOn: $settings.noteColors).padding(.vertical, 6)
        When(settings.noteColors, "Note colors") { Toggle("Say why a note is yellow or red", "A sign beside it: early, late, short, long, or the key you played instead. Tap the sign to read it in words.", isOn: $settings.saysWhy).padding(.vertical, 6) }
    }
}

/// How even each note has to be beside its neighbours, the same for Technique and Pieces.
struct Evenly: Rowed {
    @Binding var strict: Strict
    private let first = Settings.first.strict

    var rows: some Part {
        Section {
            Limit("Uneven notes", "How far a note may be from its place between the notes around it, as a share of its length. Lower is stricter.", usual: first.share, on: $strict.judgesTime, $strict.share, 3...50, step: 1) { "up to \($0)% of a note" }
            When(strict.judgesTime, "Uneven notes") { Number("In any case even up to", "A note is never uneven when it is off by less than this, however fast the music is.", usual: first.least, $strict.least, 3...50) { "\($0) ms" }.padding(.vertical, 6) }
            Limit("Ahead of or behind the beat", "How far a whole run of notes may be ahead of the metronome or behind it, even if it is even. Lower is stricter.", usual: first.beatShare, on: $strict.judgesBeat, $strict.beatShare, 5...100, step: 5) { "up to \($0)% of a note" }
            When(strict.judgesBeat, "Ahead of or behind the beat") { Number("In any case on the beat up to", "Being ahead of or behind the metronome by less than this never counts.", usual: first.beatLeast, $strict.beatLeast, 5...100, step: 5) { "\($0) ms" }.padding(.vertical, 6) }
            Limit("Single notes too loud or too soft", "How far a note may stand out from the ones around it, in 127 steps from softest to loudest. Lower is stricter.", usual: first.loudness, on: $strict.judgesLoudness, $strict.loudness, 4...60, step: 1) { "up to \($0) of 127 steps" }
            Number("Loudness asked for: up to", "How far from the sign is still right. One step is from p to mp. Lower is stricter.", usual: first.level, $strict.level, 5...30) { "\((Double($0) / 10).formatted()) step\($0 == 10 ? "" : "s") off" }.padding(.vertical, 6)
            Number("A crescendo or diminuendo: at least", "How much of the change that is asked for has to be heard. Higher is stricter.", usual: first.change, $strict.change, 10...100, step: 5) { "\($0)% of what is asked for" }.padding(.vertical, 6)
            Number("One note of a chord louder than the others: by", "Where the highest or lowest note of each chord is to stand out: how much louder it has to be.", usual: first.voice, $strict.voice, 3...40) { "\($0) of 127 at least" }.padding(.vertical, 6)
            Number("Yellow notes in a perfect exercise", "How many notes may be yellow in an exercise that still counts as perfect. With 0 every note has to be green.", usual: first.offs, $strict.offs, 0...50) { "up to \($0)%" }.padding(.vertical, 6)
            Limit("Hands and chords together", "How far apart the two hands, or the notes of one chord, may sound. Lower is stricter.", usual: first.hands, on: $strict.judgesHands, $strict.hands, 5...100, step: 5) { "up to \($0) ms apart" }
        } header: {
            Text("Evenness")
        } footer: {
            Text("Each note is compared with the four before and after it. An exercise is perfect when nothing is wrong or left out, no more notes than that are yellow for their time or their length, no beat is uneven, no place in the beat always early or late, and no note far too loud or too soft.")
        }
    }
}

/// How a session pushes the speed.
struct Pushing: Rowed {
    @Binding var push: Push
    static let about = "You work on one passage until it is done for the day. A new one: you read it once in free tempo, then it comes at the first tempo. After a mistake you play it in free tempo, so that your hands learn it right, and then slower: a new one at two thirds and at one third of the first tempo, one that you could play before at the tempo that was perfect. When it is perfect, it gets faster until the first mistake of the day, up to 120 beats a minute, a real piece up to its own tempo. After the mistake it is over for the day as soon as it is perfect once at the slower tempo. In large steps as long as no day ended at a mistake, in smaller ones after that. After three failures in a row it rests until tomorrow."

    var rows: some Part {
        let first = Settings.first.push
        Number("The next day begins at", "How slowly an exercise begins, measured from the tempo of its last mistake. Lower is easier and takes longer.", usual: first.begins, $push.begins, 30...100, step: 5) { "\($0)% of the last limit" }
        Number("Faster until the first mistake by", "How much faster an exercise comes each time that it was perfect, as long as it never went wrong. The last step ends at its goal.", usual: first.steps.first, $push.steps.first, 1...60) { "\($0) beats a minute" }
        Number("After one day with a mistake by", "A mistake ends the climb of the day. On the next day the exercise gets faster in these steps.", usual: first.steps.second, $push.steps.second, 1...60) { "\($0) beats a minute" }
        Number("After more such days by", "Once an exercise ended at a mistake on two days or more.", usual: first.steps.third, $push.steps.third, 1...60) { "\($0) beats a minute" }
        Number("Rounds in free tempo after a mistake", "How often you play an exercise without a beat before it comes again in tempo.", usual: first.freeRounds, $push.freeRounds, 1...10) { "\($0)" }
        Number("Longest time for one exercise", "After so many minutes on one day the next mistake is the last: you play the exercise in free tempo, and it rests until tomorrow. While it is perfect, it goes on.", usual: first.minutes, $push.minutes, 0...60) { $0 == 0 ? "no limit" : "\($0) min a day" }
        Number("Perfect times before it rests", "How often an exercise has to be perfect after the mistake of the day, at the tempo that was perfect before it. Then it rests until tomorrow.", usual: first.again, $push.again, 1...10) { "\($0)" }
        Number("Bad days before it gets slower", "A mistake at a tempo that you already played perfectly is taken as a slip: the next day begins as before. After this many slips in a row in one key, that key gets slower.", usual: first.slips, $push.slips, 1...20) { "\($0)" }
    }
}

#if !RULES
struct SightReadingView: OpenPage {
    @State private var reader: SightReader
    private let settings: Settings
    private let waiting: Bool
    private let subject: Subject
    /// The session that this is a part of.
    private let practice: Practice?
    /// A piece by itself.
    private let part: SightReader.Part?
    /// What had its turn today.
    private let anyway: Bool
    /// Of Lead sheets: the progressions that are looked for in tunes.
    private let sequences: [String]
    /// Begins the trial for the exercise at hand (WallView.swift).
    private let ask: StopButton.Ask?

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Settings, waiting: Bool, practice: Practice? = nil, part: SightReader.Part? = nil, anyway: Bool = false, for sequences: [Together.Sequence] = [], ask: StopButton.Ask? = nil) {
        _reader = State(initialValue: SightReader(player, statistics, course, for: sequences))
        (self.settings, self.waiting, self.practice, self.part, self.anyway, self.ask, self.sequences, subject) = (settings, waiting, practice, part, anyway, ask, sequences.map(\.id), course.subject)
    }

    /// The settings may change while it is open.
    nonisolated static func == (one: Self, other: Self) -> Bool { one.subject == other.subject && one.waiting == other.waiting && one.practice === other.practice && one.part == other.part && one.anyway == other.anyway && one.sequences == other.sequences && one.settings == other.settings }

    var body: some View {
        MusicPage(reader: reader, settings: settings)
        .onAppear {
            practice?.lead(reader)
        }
        .safeAreaInset(edge: .bottom) { Foot(reader: reader, settings: settings) }
        .safeAreaInset(edge: .top, spacing: 0) { TimingBar(engine: reader) }
        .work(reader, settings, home: home, waiting: waiting, practice: practice, repeats: part != nil) { waits in
            reader.begin(settings, waiting: waits, part: part, anyway: anyway)
            // At once, so that the page opens with all of them.
            MusicPage(reader: reader, settings: settings).provide()
        }
        .onPaper()
        .navigationTitle(SightReader.title(subject, home: home, settings, isPractice: practice != nil))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { StopButton(stands: reader.stands, ask: ask) }
        .toolbar { ToolbarItem(placement: .topBarLeading) { ScoreText(share: reader.accuracy) } }
    }

    private var home: Subject { Area(subject: subject, part: part?.id ?? reader.course.focus ?? "").home }
}

/// A question with a beat inside a training that asks: its lines, and what is counted and said below them.
struct RowView: View {
    let reader: SightReader
    let settings: Settings

    var body: some View {
        VStack(spacing: 0) {
            MusicPage(reader: reader, settings: settings, isBesideSettings: true)
            Foot(reader: reader, settings: settings)
        }
    }
}

/// The lines of the music, those that are played or all of them.
struct MusicPage: View {
    @Environment(\.dynamicTypeSize) private var type
    let reader: SightReader
    let settings: Settings
    /// A small area over the settings of a training: a row is seen whole there, and the count stands in the sign alone.
    var isBesideSettings = false
    private var page: MusicRows { .init(reader: reader, isBesideSettings: isBesideSettings) }

    var body: some View {
        GeometryReader { page in
            let width = width(page.size)
            if reader.phase == .playing {
                // Laid out from its first row on: a page that scrolls goes no further than there is music below, and what comes next may not be there yet.
                let all = reader.rows, rows = open(page.size.height, width)
                Lines(top: rows.startIndex, end: rows.endIndex, now: reader.current, count: all.count, seconds: settings.scroll, high: { high(all[$0], width) }) { line(all[$0], in: all, width).modifier(ComesIn(passage: all[$0].passage, height: page.size.height, seconds: settings.scroll)) }
                    .frame(width: page.size.width, height: page.size.height)
                    .clipped()
            } else {
                let all = reader.rows
                StoppedLines(at: reader.current, of: all, height: page.size.height) { line($0, in: all, width) } open: { ForEach(open(page.size.height, width)) { line($0, in: all, width) } }
            }
        }
        .modifier(TellsWhy(reader: reader, settings: settings))
        .background { GeometryReader { page in Color.clear.onChange(of: [page.size.width, page.size.height, Double(reader.rows.count), Double(DynamicTypeSize.allCases.firstIndex(of: type) ?? 0)], initial: true) { reader.page = page.size; provide() } } }
    }

    private func line(_ row: SightReader.Row, in rows: [SightReader.Row], _ width: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            counting(page.countOff(over: row, in: rows))
            if page.hasHeading(row) { heading(row.passage) }
            let ending = reader.ending(of: row)
            if page.isChart(row) { ChartView(row: row, reader: reader, settings: settings) } else {
                SwingMarks(row.passage.piece, row.line, width: reader.width)
                WayMarks(row, width: reader.width)
                if case let own = row.passage.symbols, !own.isEmpty { SymbolsView(row: row, symbols: own, width: reader.width) }
                LineView(row: row, reader: reader, settings: settings, isEnd: ending != .goesOn)
                    .overlay(alignment: .trailing) { if ending == .goesOn { GoesOn() } }
            }
            if page.showsMoved(under: row), let engraver = Library.shared.engraver, let own = row.passage.moved(with: engraver) {
                Text("The same in \(own.piece.key.name), as it was to be played").font(.title3).foregroundStyle(.secondary).padding(.top, 12)
                // Why each is wrong stands above.
                let plain = { var own = settings; own.saysWhy = false; return own }()
                ForEach(own.piece.lines.indices, id: \.self) { number in
                    let line = own.piece.lines[number]
                    LineView(row: .init(id: -1 - number, passage: own, line: line, drawing: Drawing(line, of: own.piece, secret: []), edges: line.edges), reader: reader, settings: plain, isEnd: number == own.piece.lines.count - 1)
                }
            }
            counting(page.countOff(under: row))
        }
        .frame(width: width)
        .padding(.vertical, page.isChart(row) ? 0 : 10)
    }

    @ViewBuilder private func counting(_ own: MusicRows.Counted?) -> some View {
        if let own {
            CountOff(row: own.row, reader: reader, beats: own.beats).overlay(alignment: .trailing) { if page.hasButtonsBelow(own.row.passage) { again(own.row.passage).padding(.leading, 12).background(Color.paper) } }
        }
    }

    /// The height of a row while it is played.
    private func high(_ row: SightReader.Row, _ width: Double) -> Double {
        let words = row.line.start > 0 || row.passage.goesOn ? 0 : (row.passage.caption == nil ? 0 : 56) + (row.passage.target == nil ? 0 : 32) + (row.passage.octaves == nil ? 0 : 32) + (row.passage.isPractice ? 32 : 0), symbols = row.passage.tapping?.symbols ?? []
        if page.isChart(row) { return Double(words) + ChartView.height(row) + (reader.ending(of: row).map { $0 == .goesOn } == false ? CountOff.height(type) + 4 : 0) }
        var height = Double(row.line.height) * width / (Drawing.margin + reader.width) + Double(20 + words)
        if !symbols.isEmpty { height += SymbolsView.height(symbols, type) + 4 }
        if SwingMarks(row.passage.piece, row.line, width: reader.width) != nil { height += SwingMarks.height(type) + 4 }
        if WayMarks(row, width: reader.width) != nil { height += WayMarks.height(type) + 4 }
        for own in [page.countOff(over: row, in: reader.rows), page.countOff(under: row)] where own != nil { height += CountOff.height(type) + 4 }
        return height
    }

    func provide() {
        let width = width(reader.page)
        page.provide { high($0, width) }
    }

    private func width(_ size: CGSize) -> Double { page.width(size, size: settings.lineSize) { high($0, 0) } }

    private func open(_ height: Double, _ width: Double) -> ArraySlice<SightReader.Row> { page.open(height) { high($0, width) } }

    /// What an exercise is; in a break also what plays it again.
    @ViewBuilder private func heading(_ passage: Passage) -> some View {
        let own = page.heading(passage), hasButtons = own.hasButtons
        if own.isThere {
            // In one line where the words need no other line for it.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 24) {
                    words(passage).fixedSize()
                    Spacer(minLength: 0)
                    if hasButtons { again(passage) }
                }
                VStack(alignment: .leading, spacing: 8) {
                    words(passage)
                    if hasButtons { again(passage) }
                }
            }
        }
    }

    private func words(_ passage: Passage) -> some View {
        let words = page.words(passage)
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(words.large, id: \.self) { Text($0).font(.title2.bold()) }
            if let caption = words.caption {
                let own = caption.plays.map { Text("\(Image(systemName: "speaker.wave.2.fill")) \($0)").bold().foregroundStyle(Color.primary) + Text(" · ") } ?? Text("")
                Text("\(Text(caption.first))\(own)\(Text(caption.last))").font(.title3).foregroundStyle(.secondary)
            }
        }
    }

    /// What can be done with an exercise in a break, over two lines where one is too narrow.
    private func again(_ passage: Passage) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 24) { sounds(passage); OnceMore(reader: reader, passage: passage) }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 24) { sounds(passage) }
                OnceMore(reader: reader, passage: passage)
            }
        }
    }

    @ViewBuilder private func sounds(_ passage: Passage) -> some View {
        if reader.canChoose(passage) {
            let isOn = reader.choosing === passage
            Button(isOn ? "Tap a note of the tune" : "The tune is another line", systemImage: "hand.tap") { reader.choosing = isOn ? nil : passage }.font(.title3).fixedSize()
        }
        if page.canHear(passage) { hear("As you played it", passage, false) }
        if page.isWritten(passage) { hear("As written", passage, true) }
        switch page.made(passage) {
        case .there(let made): Label("In “Learn a piece”: \(made)", systemImage: "checkmark").font(.title3).foregroundStyle(.secondary).fixedSize()
        case .offered: Button("Make an exercise", systemImage: "plus") { passage.makeExercise() }.font(.title3).fixedSize()
        case nil: EmptyView()
        }
    }

    private func hear(_ title: String, _ passage: Passage, _ asWritten: Bool) -> some View {
        Button(title, systemImage: page.isHeard(passage, asWritten: asWritten) ? "stop.circle" : "play.circle") { reader.hear(passage, asWritten: asWritten) }.font(.title3).fixedSize()
    }
}

/// In a break: the exercise once more from its beginning.
private struct OnceMore: View {
    @Environment(\.goOn) private var goOn
    let reader: SightReader, passage: Passage

    var body: some View {
        if reader.canRepeat(passage) {
            Button("Once more", systemImage: "arrow.counterclockwise") {
                reader.onceMore(passage)
                goOn()
            }
            .font(.title3).fixedSize()
        }
    }
}

/// All lines in a break, to scroll through, the present one at the top. A scroll view opens at the first lines and goes to its place after that, at times by way of others, so `open`, the lines
/// as they stood while they were played, stay until the present one stands at the top, as large as they were: in the height of the page alone, all of them would be made smaller to fit.
private struct StoppedLines<Line: View, Open: View>: View {
    let row: Int, rows: [SightReader.Row], height: Double
    let line: (SightReader.Row) -> Line
    @ViewBuilder let open: Open
    @State private var isThere: Bool

    init(at row: Int, of rows: [SightReader.Row], height: Double, line: @escaping (SightReader.Row) -> Line, @ViewBuilder open: () -> Open) { (self.row, self.rows, self.height, self.line, self.open, _isThere) = (row, rows, height, line, open(), State(initialValue: row == 0)) }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { own in
                        // The last line reaches the top, too.
                        line(own).frame(minHeight: own.id == rows.last?.id ? height : nil, alignment: .top)
                            .background { if !isThere, own.id == row { place(scroll) } }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .coordinateSpace(.named("StoppedLines"))
            .onAppear { scroll.scrollTo(row, anchor: .top) }
            // "Once more" goes back to its first line.
            .onChange(of: row) { scroll.scrollTo(row, anchor: .top) }
        }
        .opacity(isThere ? 1 : 0)
        .overlay(alignment: .top) { if !isThere { VStack(spacing: 0) { open }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).clipped() } }
    }

    /// Where the present line stands. The heights of lines that were not drawn yet are guessed, so the first way to it may end beside it.
    /// Seen only a turn of the run loop later: in the same one the page is laid out again from its first lines, which were then on the screen for a picture, 20 ms before the present one.
    private func place(_ scroll: ScrollViewProxy) -> some View {
        Color.clear.onGeometryChange(for: Double.self) { $0.frame(in: .named("StoppedLines")).minY } action: { if abs($0) < 1 { DispatchQueue.main.async { isThere = true } } else { scroll.scrollTo(row, anchor: .top) } }
    }
}

/// Below the music: the count and what was said last, and under them the sign of the pedal, alone where nothing was said yet. Where the page is narrow "Too hard", "Skip" and "Too easy" have a row of their own.
private struct Foot: View {
    @Environment(\.sign) private var sign
    @Environment(\.goOn) private var goOn
    @Environment(\.dynamicTypeSize) private var type
    let reader: SightReader
    let settings: Settings
    private var page: MusicRows { .init(reader: reader) }

    var body: some View {
        // By the width alone, so that it is as high from the first exercise to the last.
        ViewThatFits(in: .horizontal) {
            foot(isWide: true).frame(idealWidth: type.isAccessibilitySize ? 1300 : 1000, maxWidth: .infinity)
            foot(isWide: false)
        }
    }

    private func foot(isWide: Bool) -> some View {
        VStack(spacing: 0) {
            if page.says(isSigned: sign != nil) {
                said(isWide: isWide)
                if !isWide, page.canSkip { leave.dynamicTypeSize(...DynamicTypeSize.accessibility1).padding(.horizontal, 12).frame(maxWidth: .infinity).frame(height: 52, alignment: .top) }
            }
            // As high as its words are: what stands above it moves up, nothing goes over the edge.
            if let sign { sign.padding(.vertical, reader.verdict.isOpen ? 0 : 6).frame(minHeight: 72).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity).background(Color.card)
        // The music has always as much room, so that it does not move: with the sign less of it is seen.
        .frame(height: isWide ? 72 : 124, alignment: .bottom)
    }

    private var leave: some View { LeaveButtons(course: reader.course, isCheckUp: reader.isCheckUp) { reader.skip($0); if reader.phase == .ready { goOn() } } }

    private func said(isWide: Bool) -> some View {
        HStack(spacing: 20) {
            ZStack { CountBadge(left: reader.count) }.frame(width: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(reader.report ?? "").font(.title3).lineLimit(2).minimumScaleFactor(0.8)
                if let own = page.said { Text(own).font(.callout).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.82) }
                if let figures = page.figures { Text(figures).font(.callout).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.82) }
            }
            .monospacedDigit().frame(maxWidth: .infinity, alignment: .leading)
            if isWide, page.canSkip { leave.fixedSize() }
            // Two lines of large text would lie on the row below.
            Group {
                if let keys = page.again(settings) { DoneButton("Hear it again", keys: keys, action: reader.replay) }
                if let done = page.done(settings) { DoneButton(done.words, keys: done.keys, isPedal: done.isPedal, action: reader.done) }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        // Larger the buttons would be higher than their row.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .padding(.horizontal, 20).frame(height: 72)
    }
}

/// The beats left of the count before the music.
struct CountBadge: View {
    let left: Int?

    var body: some View {
        if let left {
            Text("\(left)").font(.system(size: 44, weight: .bold)).monospacedDigit().frame(width: 64, height: 64).background(Color.accentColor.opacity(0.22), in: .circle).accessibilityLabel("Count \(left)")
        }
    }
}

/// Lines of music under each other, from the one with the number `top` on. When a later one takes its place, all scroll up together, as one page.
/// A finger scrolls through all of them at any time; with the next line that is played the page goes back to the music (PageScroll.swift).
struct Lines<Line: View>: View {
    let top: Int
    let end: Int
    /// The line that is played, which may stand below the top; and how many lines there are.
    let now: Int
    let count: Int
    /// How long it scrolls.
    let seconds: Double
    /// How high a line is, as long as it was not drawn.
    let high: (Int) -> Double
    @ViewBuilder let line: (Int) -> Line
    /// The last scroll: what stood at the top before it, what stands there since, and how far the lines went that were seen before.
    @State private var turn: (from: Int, to: Int, end: Int)?
    @State private var hand = PageScroll()
    @State private var page = CGSize.zero

    var body: some View {
        // The lines that go stay until the next scroll, to move with the others.
        let from = turn.map { $0.to == top ? $0.from : $0.to } ?? top, last = max(end, top), first = hand.seen?.lowerBound ?? top
        // Drawn by hand: the next one on each side, too, so that its height is known before it is seen.
        let drawn = hand.seen.map { min(count, max(0, $0.lowerBound - 1))..<min(count, $0.upperBound + 1) } ?? min(from, top)..<max(last, min(count, turn?.end ?? 0))
        AtPlace(hand: hand, top: top) {
            ForEach(drawn, id: \.self) { number in
                line(number)
                    .accessibilityHidden(number < first)
                    .onGeometryChange(for: Double.self) { $0.size.height } action: { hand.measures(number, $0) }
                    .transition(.identity)
                    .layoutValue(key: Scrolled.Place.self, value: number)
            }
        }
        // Back to the beginning goes at once.
        .animation(seconds > 0 && top > from ? .easeInOut(duration: seconds) : nil, value: top)
        .overlay { Finger(hand: hand, top: top, lines: hand.lines(count, high), height: page.height) }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { if page.width != $0.width { hand.forgets() }; page = $0 }
        .onChange(of: [top, now, count], initial: true) { old, new in
            if new[1] < old[1] { hand.forgets() }
            guard let place = hand.at else { if turn == nil || old[0] != new[0] { turn = (old[0], top, 0) }; return }
            // Lines that come below are no reason to go back.
            guard new[0] != old[0] || new[1] != old[1] || new[2] < old[2] else { return }
            // From farther than two pages it would only flicker.
            let isNear = seconds > 0 && abs(hand.lines(count, high).way(from: place, to: Double(top))) < 2 * page.height, until = drawn.upperBound
            withAnimation(isNear ? .easeInOut(duration: seconds) : nil) { if hand.follows() { turn = isNear ? (Int(place), top, until) : (top, top, 0) } }
        }
    }
}

/// The lines where the page stands now. Apart from them, so that none is made again while a finger draws them.
private struct AtPlace<Content: View>: View {
    let hand: PageScroll, top: Int
    @ViewBuilder let content: Content

    var body: some View { Scrolled(top: hand.at ?? Double(top)) { content } }
}

/// Takes the finger that scrolls: a scroll view over the lines, as long as they are and empty, so that the page glides and stops as any other. A tap goes on to the page.
private struct Finger: View {
    let hand: PageScroll, top: Int, lines: LineStack, height: Double
    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        let all = lines.way(from: 0, to: Double(lines.count)), above = lines.way(from: 0, to: Double(top)), isAway = hand.seen != nil
        // Where only the gap under the last line goes over the edge there is nothing to scroll to.
        if height > 0, all > height + 10 {
            ScrollView { Color.clear.contentShape(.rect).frame(height: max(all, above + height)) }
                .scrollIndicators(.hidden)
                .scrollPosition($position)
                .onScrollGeometryChange(for: Double.self) { $0.contentOffset.y } action: { hand.moves(to: $1, lines, height: height) }
                .onScrollPhaseChange { _, phase, scroll in
                    let offset = scroll.geometry.contentOffset.y
                    if phase == .interacting { hand.begins(top: top, offset: offset); hand.moves(to: offset, lines, height: height) }
                    if phase == .idle {
                        hand.rests()
                        // As far as the lines above are high, now that they were drawn: from elsewhere the first line could not be reached.
                        go(to: lines.way(from: 0, to: hand.at ?? Double(top)))
                    }
                }
                // Unseen it goes along with the music, so that it ends where the lines do.
                .onScrollGeometryChange(for: Double.self) { $0.contentSize.height } action: { _, _ in if !isAway { go(to: above) } }
                .onChange(of: isAway ? nil : above, initial: true) { if !isAway { go(to: above) } }
                .onDisappear { hand.rests() }
                .accessibilityHidden(true)
        }
    }

    private func go(to place: Double) {
        hand.stands(at: place)
        position.scrollTo(y: place)
    }
}

/// A line that was not there when the page had room for it comes in from below, once.
struct ComesIn: ViewModifier {
    let passage: Passage, height: Double, seconds: Double
    @State private var isBelow: Bool

    init(passage: Passage, height: Double, seconds: Double) {
        (self.passage, self.height, self.seconds, _isBelow) = (passage, height, seconds, State(initialValue: passage.comesIn && seconds > 0))
    }

    func body(content: Content) -> some View {
        content
            // Only the page moves: what changes in a line, as the cursor, does so at once.
            .transaction { $0.animation = nil }
            .offset(y: isBelow ? height : 0)
            .onAppear { if isBelow { withAnimation(.easeInOut(duration: seconds)) { isBelow = false } } }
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
        let size = ProposedViewSize(width: bounds.width, height: nil), tops = MusicRows.tops(subviews.map { ($0[Place.self], $0.sizeThatFits(size).height) }, at: top)
        // A line that has left the page takes along the words that hang over its edge.
        for (line, y) in zip(subviews, tops) { line.place(at: CGPoint(x: bounds.midX, y: bounds.minY + (y ?? -10_000)), anchor: .top, proposal: size) }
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
    static func height(_ type: DynamicTypeSize) -> Double { 34 * type.marks }
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 12) {
            Text(beats.map { "Count-off: \($0) beat\($0 == 1 ? "" : "s")" } ?? "Count-off").font(.headline)
            TimelineView(.animation(minimumInterval: 0.05, paused: reader.phase != .playing)) { _ in
                // A long one gets smaller dots.
                let done = reader.counted(after: row), size = 14 * min(1, 24 / Double(max(1, beats ?? 0))), strong = reader.strong(after: row, beats ?? 0)
                HStack(spacing: size * 4 / 7) {
                    ForEach(0..<(beats ?? 0), id: \.self) { beat in
                        // The first beat of a bar is larger, as it is louder.
                        let size = strong[beat] ? 1.5 * size : size
                        Circle().fill(beat < done ? Color.accentColor : .clear).overlay { Circle().strokeBorder(Color.accentColor, lineWidth: size / 7) }.frame(width: size, height: size)
                    }
                }
            }
            Rectangle().fill(.secondary.opacity(0.4)).frame(height: 1)
        }
        .foregroundStyle(.secondary)
        .dynamicTypeSize(...DynamicTypeSize.mostMarks)
        .frame(height: Self.height(type))
        .padding(.leading, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(beats.map { "Count-off, \($0) beats" } ?? "Count-off")
    }
}

/// Over a line of music, where swing begins or ends.
struct SwingMarks: View {
    static func height(_ type: DynamicTypeSize) -> Double { 28 * type.marks }
    @Environment(\.dynamicTypeSize) private var type
    let marks: [Piece.Swing]
    let line: Piece.Line
    let width: Double

    /// Nothing where the line has no mark.
    init?(_ piece: Piece, _ line: Piece.Line, width: Double) {
        marks = piece.swings.filter { $0.isMark && $0.tick >= line.start && $0.tick < line.end }
        (self.line, self.width) = (line, width)
        if marks.isEmpty { return nil }
    }

    var body: some View {
        Canvas { context, size in
            let scale = size.width / (Drawing.margin + width)
            var from = 0.0
            for mark in marks {
                let text = context.resolve(Text(mark.name).font(.system(size: 21 * type.marks, weight: .bold, design: .serif))), wide = text.measure(in: CGSize(width: 1000, height: 100)).width
                let x = max(from, min((Drawing.margin + line.x(Double(mark.tick))) * scale, size.width - wide))
                context.draw(text, at: CGPoint(x: x, y: Self.height(type) / 2), anchor: .leading)
                from = x + wide + 12
            }
        }
        .frame(height: Self.height(type))
        .accessibilityElement()
        .accessibilityLabel(marks.map(\.name).joined(separator: ", "))
    }
}

/// Chord symbols above a line of music, each over its first note, in one size for the whole exercise.
struct SymbolsView: View {
    let row: SightReader.Row
    let symbols: [(tick: Int, name: String, more: String)]
    let width: Double
    static func height(_ symbols: [(tick: Int, name: String, more: String)], _ type: DynamicTypeSize) -> Double { (symbols.contains { !$0.more.isEmpty } ? 62 : 42) * type.marks }
    @Environment(\.dynamicTypeSize) private var type

    /// The symbols of a line, where each begins and how much room it has before the next one.
    private func places(_ line: Piece.Line, _ whole: Double) -> [(tick: Int, name: String, more: String, x: Double, room: Double)] {
        let own = symbols.filter { $0.tick >= line.start && $0.tick < line.end }, scale = whole / (Drawing.margin + width)
        let left = own.map { (Drawing.margin + line.x(Double($0.tick))) * scale }
        return own.indices.map { (own[$0].tick, own[$0].name, own[$0].more, left[$0], max(20, ($0 + 1 < own.count ? left[$0 + 1] : whole) - left[$0] - 6)) }
    }

    var body: some View {
        // From memory they come up when their chord was due.
        let seen = Set(symbols.map(\.tick).filter { $0 >= row.line.start && $0 < row.line.end && row.passage.shows(symbol: $0) })
        Canvas { context, size in
            func text(_ name: String, _ size: Double, _ width: Font.Width = .standard) -> GraphicsContext.ResolvedText {
                context.resolve(Text(name).font(.system(size: size, weight: .semibold).width(width)))
            }
            func wide(_ text: GraphicsContext.ResolvedText) -> Double { text.measure(in: CGSize(width: 1000, height: 100)).width }
            let large = type.marks, one = min(30 * large, max(21, row.passage.piece.lines.flatMap { places($0, size.width) }.map { 30 * $0.room / wide(text($0.name, 30)) }.min() ?? 30 * large))
            for symbol in places(row.line, size.width) where seen.contains(symbol.tick) {
                // One that is still too long takes the narrow letters, then the narrowest.
                var name = text(symbol.name, one)
                for width in [Font.Width.condensed, .compressed] where wide(name) > symbol.room { name = text(symbol.name, one, width) }
                if wide(name) > symbol.room { name = text(symbol.name, one * symbol.room / wide(name), .compressed) }
                context.draw(name, at: CGPoint(x: symbol.x, y: 20 * large), anchor: .leading)
                if !symbol.more.isEmpty {
                    func small(_ size: Double) -> GraphicsContext.ResolvedText { context.resolve(Text(symbol.more).font(.system(size: size)).foregroundStyle(.secondary)) }
                    context.draw(small(17 * large * min(1, symbol.room / wide(small(17 * large)))), at: CGPoint(x: symbol.x, y: 50 * large), anchor: .leading)
                }
            }
        }
        .frame(height: Self.height(symbols, type))
        .accessibilityElement()
        // From which note the first one goes up is heard as well.
        .accessibilityLabel("Chords " + places(row.line, 1).filter { seen.contains($0.tick) }.map { $0.more.contains(" hand from ") ? "\($0.name), \($0.more)," : $0.name }.joined(separator: " "))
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
        let passage = row.passage, colored = settings.colors(in: reader.course.subject), saysWhy = settings.saysWhy(in: reader.course.subject)
        Canvas { context, size in
            let scale = size.width / (Drawing.margin + reader.width)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: Drawing.margin, y: 0)
            WayMarks.grounds(row).forEach { context.fill(Path(roundedRect: $0, cornerRadius: Drawing.space / 2), with: .color(.way.opacity(0.6))) }
            row.drawing.draw(in: context, with: (isEnd ? row.closing : []) + row.drawing.around.filter { passage.isSeen($0.note) && passage.elsewhere($0.note) == nil }.flatMap(\.paths)) { note in
                switch row.look(of: note, colored: colored) {
                case nil: nil
                case .mark(let mark): .color(settings.color(mark))
                case .black: .foreground
                case .aside: .color(Color.aside)
                case .grey: .color(Color.track)
                }
            }
            for (key, mark) in row.elsewhere(colored: colored) {
                row.drawing.paths(of: key, in: row).forEach { context.fill($0, with: mark.map { .color(settings.color($0)) } ?? .foreground) }
            }
            for extra in row.extras(colored: colored) {
                row.drawing.paths(of: extra, in: row).forEach { context.fill($0, with: .color(settings.color(.wrong))) }
            }
            for (press, x) in row.presses {
                row.drawing.paths(of: press, at: x, in: row).forEach { context.fill($0, with: colored ? passage.mark(press).map { .color(settings.color($0)) } ?? .foreground : .foreground) }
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
        .overlay { if colored, saysWhy { ReasonsView(row: row, width: reader.width, settings: settings) } }
        .overlay { if passage === reader.atVerdict { MarksView(row: row, width: reader.width, marks: reader.verdict.marks) } }
        .overlay {
            if settings.showsBar, row.id == reader.current, reader.phase != .stopped { MovingBar(line: row.line, width: Drawing.margin + reader.width) { _ in reader.position(in: row) } }
        }
        .overlay {
            if reader.choosing === passage {
                GeometryReader { line in Color.clear.contentShape(.rect).onTapGesture { place in note(at: place, line.size).map { reader.choose($0, of: passage) } } }
            }
        }
        .aspectRatio((Drawing.margin + reader.width) / Double(row.line.height), contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Line \(row.id + 1), \(row.passage.piece.key.name)")
        .accessibilityValue(row.passage.isWithheld ? "not judged yet" : "green \(count(.right)), yellow \(count(.off)), red \(count(.wrong)), wrong keys \(row.passage.shownExtras.count)" + (colored && saysWhy ? row.reasons(1).flatMap(\.info).map { ", \($0)" }.joined() : ""))
    }

    /// The note whose head is the nearest to a tap, a finger's width off at the most.
    private func note(at place: CGPoint, _ size: CGSize) -> Int? {
        let scale = size.width / (Drawing.margin + reader.width), x = place.x / scale - Drawing.margin, y = place.y / scale, notes = row.passage.piece.notes
        func far(_ head: (x: Double, y: Double)) -> Double { hypot(head.x - x, head.y - y) }
        return row.drawing.heads.filter { notes[$0.key].key > 0 && notes[$0.key].end > notes[$0.key].start && far($0.value) * scale < 40 }.min { far($0.value) < far($1.value) }?.key
    }

    private func count(_ mark: Mark) -> Int { row.drawing.notes.filter { row.passage.shown($0.note) == mark }.count + row.presses.filter { row.passage.mark($0.press) == mark }.count }
}

/// Where the music is in a line, at a time: from above the upper staff to below the lower one.
struct MovingBar: View {
    let line: Piece.Line
    /// Of the whole line, in the units of the engraving.
    let width: Double
    let place: (Date) -> Double?

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                guard let x = place(timeline.date) else { return }
                let scale = size.width / width, space = Drawing.space * scale, top = Double(line.staves[0]) * scale - 3 * space
                let bar = CGRect(x: (Drawing.margin + x) * scale - 0.4 * space, y: top, width: 2 * space, height: Double(line.staves.last!) * scale + 7 * space - top)
                context.fill(Path(roundedRect: bar, cornerRadius: space / 2), with: .color(.accentColor.opacity(0.22)))
            }
        }
        .allowsHitTesting(false)
    }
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
            // A beam or a slur piece by piece: around all of it lies much that is empty.
            if kind == 2 { boxes += Self.slices(path) } else if box.width < 20 * Self.space || box.height > Self.space { boxes.append(box) }
        }
        for glyph in line.glyphs { add(Self.sign(glyph.code, x: Double(glyph.x), y: Double(glyph.y)), to: glyph.note, 0) }
        for word in line.words { add(Glyph.text(word), to: -1, 0) }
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

    /// What stays black, with `more` of it, and each note in its own colour, or not at all.
    func draw(in context: GraphicsContext, with more: [Path] = [], _ color: (Int) -> GraphicsContext.Shading?) {
        (ground + more).forEach { context.fill($0, with: .foreground) }
        for (note, paths) in notes { if let own = color(note) { paths.forEach { context.fill($0, with: own) } } }
    }

    /// Boxes a staff space wide around a shape.
    private static func slices(_ path: Path) -> [CGRect] {
        var places: [Int: CGRect] = [:], last = CGPoint.zero
        func line(_ end: CGPoint) {
            let steps = max(1, Int((abs(end.x - last.x) / space * 4).rounded(.up))), begin = last
            for step in 1...steps {
                let part = Double(step) / Double(steps), next = CGPoint(x: begin.x + (end.x - begin.x) * part, y: begin.y + (end.y - begin.y) * part)
                let box = CGRect(x: min(last.x, next.x), y: min(last.y, next.y), width: abs(next.x - last.x), height: abs(next.y - last.y))
                for place in [last.x, next.x].map({ Int(($0 / space).rounded(.down)) }) { places[place] = places[place].map { $0.union(box) } ?? box }
                last = next
            }
        }
        path.forEach { element in
            switch element {
            case .move(let to): last = to
            case .line(let to): line(to)
            case .quadCurve(let to, _): line(to)
            case .curve(let to, let first, let second):
                let from = last
                for step in 1...12 {
                    let t = Double(step) / 12, u = 1 - t, a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    line(CGPoint(x: a * from.x + b * first.x + c * second.x + d * to.x, y: a * from.y + b * first.y + c * second.y + d * to.y))
                }
            case .closeSubpath: break
            }
        }
        return Array(places.values)
    }

    /// A key by ear, as it was struck: in its octave, or the nearest that the line has room for; and a thin line for as long as it was down, where there is a beat.
    @MainActor func paths(of press: Passage.Press, at x: Double, in row: SightReader.Row) -> [Path] {
        let key = row.placed(press.key, press.staff, near: press.tick)
        return head(row.passage.written(key, near: press.tick), press.staff, at: x, in: row) + (row.held(press, at: x).map { [Path(CGRect(x: $0.lowerBound, y: row.height(of: key, press.staff, near: press.tick) - 0.12 * Self.space, width: $0.upperBound - $0.lowerBound, height: 0.24 * Self.space))] } ?? [])
    }

    /// A wrong key: its note head where it was pressed.
    @MainActor func paths(of extra: Passage.Extra, in row: SightReader.Row) -> [Path] { head(row.passage.written(extra.key, near: extra.tick), extra.staff, at: row.line.x(extra.tick), in: row) }

    /// The head of a note, with sign and ledger lines.
    private func head(_ note: Written, _ staff: Int, at x: Double, in row: SightReader.Row) -> [Path] {
        let topStep = staff == 0 ? 38 : 26, top = Double(staff == 0 ? row.line.staves[0] : row.line.staves.last!)
        func y(_ step: Int) -> Double { top + Double(topStep - step) * Self.space / 2 }
        var path = Self.sign(0xE0A4, x: x, y: y(note.step)), lines = Path()
        if note.alter != OwnChords.sign(note.step, row.passage.piece.key.sharps) {
            let glyph = Glyph.accidental(note.alter)
            path.addPath(Self.sign(Int(glyph.rawValue), x: x - (glyph.width + 0.2) * Self.space, y: y(note.step)))
        }
        let ledgers = Array(stride(from: topStep + 2, through: max(note.step, topStep + 1), by: 2))
            + Array(stride(from: topStep - 10, through: min(note.step, topStep - 9), by: -2))
        for step in ledgers { lines.addRect(CGRect(x: x - 60, y: y(step) - 12, width: 330, height: 24)) }
        return [path, lines]
    }

    private static func sign(_ code: Int, x: Double, y: Double) -> Path {
        if code >= Piece.Glyph.upright { return sign(code - Piece.Glyph.upright, x: 0, y: 0).applying(CGAffineTransform(translationX: x, y: y).rotated(by: -.pi / 2)) }
        // Small signs, as of grace notes: Engraver.swift.
        let (base, size) = code >= 0x12000 ? (code - 0x4000, 0.5) : code >= 0x10000 ? (code - 0x2000, 0.75) : (code, 1)
        return Glyph.path(UInt16(base)).applying(CGAffineTransform(translationX: x, y: y).scaledBy(x: size * space, y: size * space))
    }
}
#endif

/// How hard the music is without the automatic mode.
struct ReadingRange: Rowed {
    @Stored var settings

    var rows: some Part {
                        // Each row only where its music was chosen.
                        When(!settings.reading.isBookAlone, "What to read", "at other music than the Bach exercises") {
                            Levels(.levels, .reading, $settings.levelLow, $settings.levelHigh).padding(.vertical, 6)
                        }
                        When(settings.reading.hasBook && Bank.isThere, "What to read", "at the Bach exercises") {
                            Choice(.book, Course.grades, $settings.grade, Course.title)
                        }
    }
}

/// The tempo of Sight reading.
struct ReadingTempo: Rowed {
    @Stored var settings

    var rows: some Part {
                    Tempo(.tempo, usual: nil, $settings.tempo, 20...240) { "\($0) quarter notes a minute" }.padding(.vertical, 6)
    }
}

/// Extracts or whole pieces, and how long one of these may be.
struct ReadingPieces: Rowed {
    @Stored var settings

    var rows: some Part {
        Only(Library.hasWholes) {
            Choice(.whole, [false, true], $settings.readsWhole) { $0 ? "Whole pieces" : "Extracts" }
            Number(.wholeMost, usual: Settings.first.wholeMost, $settings.wholeMost, Settings.wholeRange, step: 30) { Settings.said(seconds: $0) }.padding(.vertical, 6)
        }
    }
}

/// How often a key comes in a row.
struct ReadingTurns: Rowed {
    @Stored var settings

    var rows: some Part {
                    Number("Exercises per key", "How many exercises follow each other in one key before the next key comes.", usual: Settings.first.perKey, $settings.perKey, 1...50) { "\($0) in a row" }.padding(.vertical, 6)
                    OnceEach(settings: $settings)
    }
}
