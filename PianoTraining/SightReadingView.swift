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
            List {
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
                        if !Library.shared.extracts.isEmpty {
                            LabeledContent("Level of the extracts") {
                                HStack(spacing: 20) {
                                    Stepper("from \((Double(settings.levelLow) / 10).formatted(.number.precision(.fractionLength(1))))", value: $settings.levelLow, in: 10...100, step: 5).fixedSize()
                                    Stepper("to \((Double(settings.levelHigh) / 10).formatted(.number.precision(.fractionLength(1))))", value: $settings.levelHigh, in: 10...100, step: 5).fixedSize()
                                }
                            }
                            .padding(.vertical, 6)
                        }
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
                if !settings.autoKeys { Section("Keys") { SightKeyPicker(keys: $settings.sightKeys) } }
                if !statistics.allTime(.keys).isEmpty {
                    Section("Errors by key") {
                        ErrorsView(subject: .keys, rows: settings.keyErrors, showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                Section("Beat") {
                    LabeledContent("Tempo") {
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
                    LabeledContent("Wait between exercises") {
                        Stepper("\(settings.gap) beats", value: $settings.gap, in: 0...64).fixedSize()
                    }
                    .padding(.vertical, 6)
                    Toggle("Wait also where the key stays the same", isOn: $settings.gapInKey).padding(.vertical, 6)
                    Toggle("Wait for the \(pedalNames[settings.pedal] ?? "") pedal to start", isOn: $settings.waitForPedal).padding(.vertical, 6)
                }
                Section("While reading") {
                    Toggle("Bars disappear as they begin", isOn: $settings.hidesPlayed).padding(.vertical, 6)
                    if settings.hidesPlayed { Number("Earlier by", $settings.hideBeats, 0...16) { $0 == 1 ? "1 beat" : "\($0) beats" }.padding(.vertical, 6) }
                    Number("Look at each exercise before it begins", $settings.look, 0...60, step: 5) { "\($0) s" }.padding(.vertical, 6)
                    if settings.metronome {
                        Number("Bars without the metronome", $settings.silentBars, 0...16) { $0 == 0 ? "none" : "\($0)" }.padding(.vertical, 6)
                        if settings.silentBars > 0 { Number("Bars with it before those", $settings.clickBars, 1...16) { "\($0)" }.padding(.vertical, 6) }
                    }
                    LabeledContent("Hands") {
                        Picker("Hands", selection: $settings.hands) {
                            Text("Both").tag(2)
                            Text("Right").tag(0)
                            Text("Left").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }
                    .padding(.vertical, 6)
                    Toggle("Rhythm only: any key counts", isOn: $settings.rhythmOnly).padding(.vertical, 6)
                }
                Strictness(settings: $settings)
                Section("Sheet music") {
                    Toggle("Note colors", isOn: $settings.noteColors).padding(.vertical, 6)
                }
            }
            .font(.title3)
            Button {
                byPedal = false
                started = true
            } label: {
                Text("Start").font(.title).frame(maxWidth: 400).padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!hasKeys || !hasExercises)
            .padding(.bottom, 48)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Sight reading practice")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
            midi.pedal = settings.pedal
        }
        .toolbar { SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .keys) }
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
                "\(100 - $0) to \(100 + $0) %"
            }
            Toggle("Rests", isOn: $settings.judgeRests).padding(.vertical, 6)
            Toggle("Wrong keys", isOn: $settings.judgeWrongKeys).padding(.vertical, 6)
        }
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

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Settings, waiting: Bool, practice: Practice? = nil, part: SightReader.Part? = nil) {
        _reader = State(initialValue: SightReader(player, statistics, course))
        (self.settings, self.waiting, self.practice, self.part) = (settings, waiting, practice, part)
    }

    private var ready: Bool { midi.connected != nil && scenePhase == .active }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(reader.rows) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            if row.line.start == 0, let caption = row.passage.caption { Text(caption).font(.title3).foregroundStyle(.secondary) }
                            if let own = row.passage.tapping?.symbols, !own.isEmpty { SymbolsView(row: row, symbols: own, width: reader.width) }
                            LineView(row: row, reader: reader, settings: settings)
                        }
                        .containerRelativeFrame(.horizontal) { width, _ in (width - 40) * Double(settings.lineSize) / 100 }
                        .padding(.vertical, 10)
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollDisabled(reader.phase == .playing)
            .onChange(of: reader.current) { withAnimation(.easeInOut(duration: 0.35)) { scroll.scrollTo(reader.current, anchor: .top) } }
            .onChange(of: reader.phase) { if reader.phase == .playing { scroll.scrollTo(reader.current, anchor: .top) } }
        }
        .overlay {
            if let count = reader.count {
                Text("\(count)")
                    .font(.system(size: 120, weight: .bold)).monospacedDigit()
                    .frame(width: 200, height: 200)
                    .background(.regularMaterial, in: .circle)
                    .accessibilityLabel("Count \(count)")
            } else if midi.connected == nil {
                Text("Keyboard disconnected").font(.title).padding(24).background(.regularMaterial, in: .capsule)
            }
        }
        .overlay(alignment: .bottom) {
            if reader.phase == .ready, midi.connected != nil {
                Text("Press the \(pedalNames[settings.pedal] ?? "") pedal to start").font(.title2).padding(.horizontal, 24).padding(.vertical, 14)
                    .background(.regularMaterial, in: .capsule).padding(.bottom, 32)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let report = reader.report {
                Text(report).font(.title3).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, 24).padding(.vertical, 12).frame(maxWidth: .infinity).background(.bar)
            }
        }
        .background(Color(.systemBackground))
        .navigationTitle(practice != nil ? "Automatic practice" : subject != .keys ? subject.title : settings.autoKeys ? "Automatic" : settings.reading.isBookAlone ? "Grade \(settings.grade)" : "Sight reading")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let accuracy = reader.accuracy {
                Text(accuracy, format: .percent.precision(.fractionLength(0)))
                    .font(.title2.bold()).monospacedDigit()
                    .accessibilityLabel("Accuracy \(accuracy.formatted(.percent.precision(.fractionLength(0))))")
            }
            if reader.phase == .playing {
                Button("Pause", systemImage: "pause.fill") { reader.pause() }
            } else if part != nil, reader.phase == .stopped {
                Button("Again", systemImage: "arrow.counterclockwise") { reader.start(settings, waiting: false, part: part) }.disabled(!ready)
            } else {
                Button(reader.phase == .ready ? "Begin" : "Continue", systemImage: "play.fill") { reader.resume() }.disabled(!ready)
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
            midi.onPedal = {
                // The pedal also begins a piece again that is over.
                if part != nil, reader.phase == .stopped { reader.start(settings, waiting: false, part: part) } else { reader.toggle() }
                practised()
            }
            reader.isOver = practice.map { practice in { practice.isOver() } }
            reader.onEnd = { practice?.finish(share: reader.accuracy) }
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            midi.onKey = nil
            // The page before has its own use for the pedal, and appears before this one goes.
            if practice == nil { UIApplication.shared.isIdleTimerDisabled = false } else { midi.onPedal = nil }
            reader.stop()
            statistics.rest()
        }
        .onChange(of: ready, initial: true) {
            ready ? reader.start(settings, waiting: waiting, part: part) : reader.pause()
            ready ? statistics.practise(subject) : statistics.rest()
            ready ? practice?.practise() : practice?.rest()
        }
    }

    private var subject: Subject { reader.course.subject }

    private func practised() {
        statistics.practise(subject)
        practice?.practise()
    }
}

/// Chord symbols above a line of music, each over its first note.
struct SymbolsView: View {
    let row: SightReader.Row
    let symbols: [(tick: Int, name: String, more: String)]
    let width: Double

    var body: some View {
        let own = symbols.filter { $0.tick >= row.line.start && $0.tick < row.line.end }
        Canvas { context, size in
            let scale = size.width / (Drawing.margin + width)
            for (index, symbol) in own.enumerated() {
                let x = (Drawing.margin + row.line.x(Double(symbol.tick))) * scale, end = index + 1 < own.count ? (Drawing.margin + row.line.x(Double(own[index + 1].tick))) * scale : size.width
                // A long one gets smaller before it runs into the next one.
                var name = context.resolve(Text(symbol.name).font(.system(size: 30, weight: .semibold)))
                let wide = name.measure(in: size).width, room = max(20, end - x - 8)
                if wide > room { name = context.resolve(Text(symbol.name).font(.system(size: 30 * room / wide, weight: .semibold))) }
                context.draw(name, at: CGPoint(x: x, y: 20), anchor: .leading)
                if !symbol.more.isEmpty { context.draw(Text(symbol.more).font(.system(size: 17)).foregroundStyle(.secondary), at: CGPoint(x: x, y: 50), anchor: .leading) }
            }
        }
        .frame(height: symbols.contains { !$0.more.isEmpty } ? 62 : 42)
        .accessibilityElement()
        .accessibilityLabel("Chords " + own.map(\.name).joined(separator: " "))
    }
}

/// One line of sheet music with the colours of what was played, if wanted, and the bar that moves with the beat. Without
/// colours the wrong keys are not drawn: in black they would be part of the music.
struct LineView: View {
    let row: SightReader.Row
    let reader: SightReader
    let settings: Settings

    var body: some View {
        let marks = row.passage.marks, colored = settings.noteColors
        Canvas { context, size in
            let scale = size.width / (Drawing.margin + reader.width)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: Drawing.margin, y: 0)
            row.drawing.ground.forEach { context.fill($0, with: .foreground) }
            for (note, paths) in row.drawing.around where row.passage.isSeen(note) { paths.forEach { context.fill($0, with: .foreground) } }
            for (note, paths) in row.drawing.notes where row.passage.isSeen(note) {
                let plain: GraphicsContext.Shading = row.passage.isPlayed(note) ? .foreground : .color(Color(.systemGray3))
                paths.forEach { context.fill($0, with: colored ? marks[note].map { .color(settings.color($0)) } ?? plain : plain) }
            }
            for extra in colored ? row.passage.extras : [] where extra.tick >= Double(row.line.start) && extra.tick < Double(row.line.end) {
                row.drawing.paths(of: extra, in: row).forEach { context.fill($0, with: .color(settings.color(.wrong))) }
            }
            // The bars that have disappeared: the empty staves stay, with clef and key.
            if row.id == reader.current, reader.hidden > row.line.start {
                let left = Double(row.line.columns[0].x) - 1.2 * Drawing.space, right = row.line.x(Double(reader.hidden)) - (reader.hidden < row.line.end ? 0.4 * Drawing.space : 0)
                context.fill(Path(CGRect(x: left, y: -2 * Drawing.space, width: right - left, height: Double(row.line.height) + 4 * Drawing.space)), with: .color(Color(.systemBackground)))
                for top in row.line.staves {
                    for index in 0..<5 { context.fill(Path(CGRect(x: left, y: Double(top) + Double(index) * Drawing.space - 10, width: right - left, height: 20)), with: .foreground) }
                }
            }
        }
        .overlay {
            // An echo is seen once it was played.
            if let tick = reader.cover(of: row) {
                Canvas { context, size in
                    let scale = size.width / (Drawing.margin + reader.width)
                    context.scaleBy(x: scale, y: scale)
                    context.translateBy(x: Drawing.margin, y: 0)
                    let left = tick <= row.line.start ? Double(row.line.columns[0].x) - 1.2 * Drawing.space : row.line.x(Double(tick)) - 0.4 * Drawing.space
                    guard tick < row.line.end else { return }
                    context.fill(Path(CGRect(x: left, y: -2 * Drawing.space, width: reader.width - left, height: Double(row.line.height) + 4 * Drawing.space)), with: .color(Color(.systemBackground)))
                    for top in row.line.staves {
                        for index in 0..<5 { context.fill(Path(CGRect(x: left, y: Double(top) + Double(index) * Drawing.space - 10, width: reader.width - left, height: 20)), with: .foreground) }
                    }
                }
            }
        }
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
                                         height: Double(row.line.staves[1]) * scale + 7 * space - top)
                        context.fill(Path(roundedRect: bar, cornerRadius: space / 2), with: .color(.accentColor.opacity(0.22)))
                    }
                }
            }
        }
        .aspectRatio((Drawing.margin + reader.width) / Double(row.line.height), contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Line \(row.id + 1), \(row.passage.piece.key.name)")
        .accessibilityValue("green \(count(.right)), yellow \(count(.off)), red \(count(.wrong)), wrong keys \(row.passage.extras.count)")
    }

    private func count(_ mark: Mark) -> Int { row.drawing.notes.filter { row.passage.marks[$0.note] == mark }.count }
}

extension Mark {
    /// As it is at first; `Settings.color` is the one that the user chose.
    var color: Color { Settings().color(self) }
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

    init(_ line: Piece.Line, of piece: Piece, secret: Set<Int> = []) {
        var paths: [Int: [Path]] = [:]
        let heads = secret.isEmpty ? [] : line.glyphs.filter { $0.note >= 0 && (0xE0A0...0xE0AF).contains($0.code & 0xFFFF % 0x2000 | 0xE000) }
        /// The one hidden note that a ledger line is there for; it stands between the staff and the note.
        func ledger(_ stroke: Piece.Stroke) -> Int? {
            guard stroke.note == -1, stroke.y1 == stroke.y2, abs(stroke.x2 - stroke.x1) < 3 * Int(Self.space) else { return nil }
            let own = heads.filter { head in
                let top = line.staves[piece.notes[head.note].staff], bottom = top + 4 * Int(Self.space), slack = Int(Self.space) / 4
                return head.x + Int(Self.space) > min(stroke.x1, stroke.x2) && head.x < max(stroke.x1, stroke.x2) && (stroke.y1 < top ? head.y <= stroke.y1 + slack : stroke.y1 > bottom && head.y >= stroke.y1 - slack)
            }
            return own.allSatisfy { secret.contains($0.note) } ? own.last?.note : nil
        }
        func add(_ path: Path, to note: Int, _ kind: Int) { paths[note, default: [Path(), Path(), Path()]][kind].addPath(path) }
        for glyph in line.glyphs { add(Self.sign(glyph.code, x: Double(glyph.x), y: Double(glyph.y)), to: glyph.note, 0) }
        for stroke in line.strokes {
            let half = Double(stroke.width) / 2
            var path = Path()
            if stroke.x1 == stroke.x2 {
                path.addRect(CGRect(x: Double(stroke.x1) - half, y: Double(min(stroke.y1, stroke.y2)), width: 2 * half, height: Double(abs(stroke.y2 - stroke.y1))))
            } else {
                path.addRect(CGRect(x: Double(min(stroke.x1, stroke.x2)), y: Double(stroke.y1) - half, width: Double(abs(stroke.x2 - stroke.x1)), height: 2 * half))
            }
            add(path, to: ledger(stroke).map { -2 - $0 } ?? stroke.note, 1)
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
            add(path, to: shape.note, 2)
        }
        // What belongs to a chord, but not to one that is hidden, is drawn as all the rest.
        for (note, own) in paths where note < -1 && !secret.contains(-2 - note) {
            paths[note] = nil
            paths[-1] = zip(paths[-1] ?? [Path(), Path(), Path()], own).map { ground, more in var all = ground; all.addPath(more); return all }
        }
        ground = paths.removeValue(forKey: -1) ?? []
        around = paths.filter { $0.key < -1 }.map { (-2 - $0.key, $0.value) }
        notes = paths.filter { $0.key >= 0 }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    /// A wrong key: its note head where it was pressed, with sign and ledger lines.
    func paths(of extra: Passage.Extra, in row: SightReader.Row) -> [Path] {
        let (note, sign) = row.passage.piece.key.written(extra.key)
        let topStep = extra.staff == 0 ? 38 : 26, top = Double(row.line.staves[extra.staff])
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
