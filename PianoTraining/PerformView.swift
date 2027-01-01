import SwiftUI

#if !RULES
/// On the home screen until the first key of the day: the piece in work, played once before anything else.
struct ColdStart: View {
    let courses: Courses, settings: Settings
    @Environment(Midi.self) private var midi
    @Environment(Player.self) private var player

    var body: some View {
        if settings.performing.isShown, !settings.hidden.contains(Subject.performing.rawValue), Takes.shared.isFresh, let piece = Takes.shared.piece(settings.performing) {
            NavigationLink { Same(TakePage(step: .cold, player: player, courses: courses)) } label: {
                HStack(spacing: 14) {
                    Image(systemName: "sunrise").font(.title2).foregroundStyle(Color.reading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Cold start: \(piece.title)").font(.title3.bold()).lineLimit(2).multilineTextAlignment(.leading)
                        Text("Once, before anything else today").foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                .background(Color.card, in: .rect(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .disabled(midi.connected == nil)
            .accessibilityLabel("Cold start: \(piece.title)")
        }
    }
}

/// The page of the training: the cold start, the way to a recital, and what was played.
struct PerformView: View {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let courses: Courses
    @State private var takes = Takes.shared
    @Stored var settings
    @State private var opened: Opened?
    @State private var showsSettings = false

    init(_ player: Player, _ statistics: Statistics, _ courses: Courses) { (self.player, self.statistics, self.courses) = (player, statistics, courses) }

    private struct Opened: Hashable { let step: Performing.Step? }
    private var course: Course { courses.performing }
    private var limits: Performing { settings.performing }
    /// In the user's order; at the end those for which there is no music yet.
    private var steps: [Performing.Step] {
        let there = course.path.compactMap(Performing.Step.init)
        return there + Performing.Step.allCases.filter { !there.contains($0) }
    }

    /// The first step that is open and has something to do today, else the first one that can be played.
    private var next: Performing.Step? {
        let there = steps.filter { course.path.contains($0.rawValue) && ($0 == .cold ? takes.isFresh : takes.isThere($0, limits)) && course.isReached($0.rawValue) }
        return there.first { course[$0.rawValue].stage != .known && !course.isPutAway($0.rawValue) || $0 == .cold } ?? there.first
    }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                Section { cold } header: { Text("Cold start") } footer: { Text("The first key of the day begins it, and there is only one. Nothing is counted in, and nothing is said before the end.") }
                Section { ForEach(steps, content: row) } header: { Text("The way to a recital") } footer: { Text("Each step opens the next one in Automatic practice. By hand you can take any of them at any time.") }
                if !takes.all.isEmpty { Section("Your last takes") { ForEach(takes.all.suffix(12).reversed()) { TakeRow(entry: $0, player: player, isNamed: true) } } }
            }
            .font(.title3)
            StartButton(settings: settings, isDisabled: next == nil, isCovered: showsSettings, subject: .performing) { _ in opened = Opened(step: next) }
        }
        .onPaper()
        .navigationTitle(Subject.performing.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { HistoryButton(player: player, statistics: statistics, subject: .performing); AboutButton(.performing, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsMenu(subject: .performing) }
        .navigationDestination(item: $opened) { Same(TakePage(step: $0.step, player: player, courses: courses)) }
        .onChange(of: settings) { course.adopt(settings) }
        // Another training may have changed them since this page was made.
        .onAppear { course.adopt(settings) }
    }

    @ViewBuilder private var cold: some View {
        if let piece = takes.piece(limits) {
            Button { opened = Opened(step: takes.isFresh ? .cold : nil) } label: {
                line(takes.isFresh ? "sunrise" : "sun.max", piece.title, takes.isFresh ? "No key was struck yet today" : takes.cold.map(\.line) ?? Performing.later, isOn: takes.isFresh)
            }
            .buttonStyle(.plain).disabled(midi.connected == nil)
        } else { Text(settings.room.isWhole || Pieces.shared.listed.isEmpty ? "It needs a piece: add one under “\(Subject.passages.title)”." : settings.room.none).foregroundStyle(.secondary) }
    }

    private func row(_ step: Performing.Step) -> some View {
        let item = step.rawValue, own = course[item], isDone = own.stage == .known, isNext = next == step, needed = course.needed(item), name = "\(steps.firstIndex(of: step)! + 1). \(step.name)"
        let state = !course.path.contains(item) ? settings.room.isWhole || Pieces.shared.listed.isEmpty ? "Needs a piece" : "Needs a piece for \(settings.room.name)" : isDone ? "Done; it comes back now and then" : own.steps > 0 ? "Went well on \(own.steps) of \(needed) days" : course.isReached(item) ? "" : "Opens after “\(course.opener(of: item).map(course.name) ?? "")”"
        return NavigationLink { Same(StepPage(step: step, player: player, courses: courses)) } label: {
            line(isDone ? "checkmark.circle.fill" : own.steps > 0 ? "checkmark.circle" : isNext ? "play.circle.fill" : "circle", name, step.task + (state.isEmpty ? "" : " \(state)."), isOn: isNext, isGood: own.steps > 0 || isDone)
        }
        .accessibilityLabel(name)
    }

    private func line(_ image: String, _ title: String, _ text: String, isOn: Bool, isGood: Bool = false) -> some View {
        HStack(spacing: 14) {
            Image(systemName: image).font(.title2).frame(width: 34).foregroundStyle(isGood ? Color.good : isOn ? Color.accentColor : Color.track)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).bold(isOn)
                Text(text).font(.body).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}

extension Performing {
    /// On the day of a cold start, once a key was struck.
    static let later = "Something was played already today. Tomorrow again; now it is an ordinary take."
}

/// One step by itself: with which music, and what happens in it.
private struct StepPage: OpenPage {
    let step: Performing.Step
    nonisolated var page: String { step.rawValue }
    let player: Player
    let courses: Courses
    @State private var takes = Takes.shared
    @Stored var settings
    /// The piece that was chosen for this step; none: the app chooses.
    @State private var own: String?
    @State private var started = false
    @State private var changes = false
    @State private var chooses = false

    private var limits: Performing { settings.performing }
    private var days: Int { courses.performing[step.rawValue].steps }
    /// One take is played from the app's collection until a piece is chosen for it.
    private var isDrawn: Bool { step == .take && own == nil }
    private var music: [Work] { isDrawn ? [] : (step.isProgramme || own == nil ? takes.music(step, limits, level: 0, days: days).compactMap(\.work) : own.flatMap { Pieces.shared[$0] }.map { [$0] } ?? []) }
    /// So many keys the chosen piece needs, where the keyboard in use has too few for it.
    private var needed: Int? { own.flatMap { Pieces.shared[$0] }.flatMap { takes.lacks($0) } }
    private func name(_ piece: Work) -> String { piece.title + (takes.lacks(piece).map { " · needs \($0) keys" } ?? "") }
    /// The day's cold start is over.
    private var isLate: Bool { step == .cold && !takes.isFresh }

    var body: some View {
        let music = music
        VStack(spacing: 24) {
            PaperList {
                Section { Text(isLate ? Performing.later : step.task) } footer: { Text(step.right) }
                if step.isProgramme { programme(music) } else { piece(music.first) }
                if step == .on {
                    Section {
                        Toggle("The page goes dark", "For \(Int(limits.dark)) seconds you play without the notes.", isOn: $settings.performing.darkens)
                        Toggle("Somebody coughs", nil, isOn: $settings.performing.coughs)
                    } header: { Text("What happens") } footer: { if !limits.darkens, !limits.coughs { Text("Nothing: then it goes well when you reach the end and play nothing twice.") } }
                }
                if step == .start, let piece = music.first {
                    Section {
                        ForEach(takes.places(piece, limits), id: \.self) { bar in
                            LabeledContent(piece.sheet.name(bar..<bar + 1).capitalizedFirst, value: piece.sheet.landmark(bar) ?? "")
                        }
                        Button("Change the places") { changes = true }
                    } header: { Text("Places") } footer: { Text("Where something new begins: a double bar, another key, a long rest, a phrase. A bar in which your cold start broke on \(limits.breaks) days is added by itself. Only places in the bars that you play come.") }
                }
                if step == .listeners {
                    Section { Choice("Who listens", nil, Performing.Listener.allCases, $takes.listener, \.rawValue) } footer: { Text(takes.listener.about + "\nFor the feeling of a strange piano: many digital pianos have a setting “Touch curve”. With a lighter or a heavier one the same keys answer differently.") }
                }
            }
            .font(.title3)
            StartButton(settings: settings, isDisabled: needed != nil || (isDrawn ? !takes.isThere(.take, limits) : music.isEmpty), isCovered: changes || chooses, subject: .performing) { _ in started = true }
        }
        .onPaper()
        .navigationTitle(step.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $started) { Same(TakePage(step: isLate ? nil : step, player: player, courses: courses, own: own)) }
        .sheet(isPresented: $changes) { if let piece = music.first { StartsView(id: piece.id, limits: limits) } }
        .onChange(of: own, initial: true) { self.music.forEach { Pieces.shared.complete($0.id) } }
    }

    /// The finished ones, and the others.
    private var pieces: (finished: [Work], others: [Work]) {
        let finished = takes.finished, ids = Set(finished.map(\.id))
        return (finished, Pieces.shared.listed.filter { !ids.contains($0.id) })
    }
    private static let finished = "A piece counts as finished when you “can play” it in Repertoire, or when you played it as a whole."

    private func piece(_ piece: Work?) -> some View {
        let (finished, others) = pieces
        func names(_ all: [Work]) -> some View { ForEach(all) { Text(name($0)).tag(String?.some($0.id)) } }
        return Section {
            if finished.isEmpty, others.isEmpty { Text(step == .take ? "From the app's collection" : "Add a piece under “\(Subject.passages.title)”.").foregroundStyle(.secondary) } else {
                Picker("Piece", nil, selection: Binding { own ?? piece?.id } set: { own = $0; if step == .cold, let id = $0 { takes.choose(id) } }) {
                    if step == .take { Text("From the app's collection").tag(String?.none) } else if piece == nil { Text("None yet").tag(String?.none) }
                    if step == .heart {
                        names(finished)
                        if !others.isEmpty { Section("Other pieces") { names(others) } }
                    } else { names(Pieces.shared.listed) }
                }
                .pickerStyle(.menu)
                if let needed { Text(settings.room.needs(needed)).foregroundStyle(.secondary) } else if piece == nil, !isDrawn, (finished + others).allSatisfy({ takes.lacks($0) != nil }) { Text(settings.room.none).foregroundStyle(.secondary) }
                if let piece { TakeWays(piece: piece, step: step, chooses: $chooses) }
            }
        } header: { Text("Piece") } footer: {
            if isDrawn { Text("A short piece from the app's collection, \(limits.shortest) to \(limits.longest) bars long and well below the level that you read." + (takes.hasShorts(limits) ? "" : " None of that length lies on \(settings.room.there).")) }
            if step == .heart { Text("The app takes finished pieces. " + Self.finished) }
        }
    }

    private func entry(_ piece: Work, in music: [Work]) -> some View {
        let place = music.firstIndex { $0.id == piece.id }, needed = takes.lacks(piece)
        return Button {
            // What waits for a keyboard with more keys stays in it.
            var all = takes.programme.isEmpty ? music.map(\.id) : takes.programme
            if place != nil { all.removeAll { $0 == piece.id } } else { all.append(piece.id) }
            takes.programme = all
        } label: {
            HStack {
                Image(systemName: place.map { "\(min(50, $0 + 1)).circle.fill" } ?? "circle").font(.title2).foregroundStyle(place == nil ? Color.track : Color.accentColor)
                Text(name(piece)).foregroundStyle(needed == nil ? Color.primary : .secondary)
                Spacer()
                Text("\(Int(piece.sheet.seconds / 60)):\(String(format: "%02d", Int(piece.sheet.seconds) % 60))").monospacedDigit().foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(needed != nil)
    }

    @ViewBuilder private func programme(_ music: [Work]) -> some View {
        let (finished, others) = pieces
        Section {
            if finished.isEmpty { Text("No finished piece yet. " + Self.finished).foregroundStyle(.secondary) }
            ForEach(finished) { entry($0, in: music) }
            if !takes.programme.isEmpty { Button("As suggested") { takes.programme = [] } }
        } header: { Text("Programme, about \(max(1, Int((music.reduce(0) { $0 + $1.sheet.seconds } / 60).rounded()))) min") } footer: { Text("In the order in which you tap them. The app suggests those that you did not perform for longest.") }
        if !others.isEmpty { Section("Other pieces") { ForEach(others) { entry($0, in: music) } } }
        if !music.isEmpty {
            Section("How each is played") {
                ForEach(music) { piece in
                    NavigationLink { Same(WaysPage(piece: piece, step: step)) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(piece.title)
                            Text((piece.sheet.part(takes.bars(piece)) + (step == .recital || takes.isHeart(piece.id) ? ", by heart" : "")).capitalizedFirst).font(.body).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

extension Sheet {
    /// "the whole piece", "to the end of bar 16", "bars 17 to 32"
    func part(_ own: Range<Int>) -> String { own.lowerBound > 0 ? name(own) : own.upperBound == bars.count ? "the whole piece" : "to the end of \(name(own.upperBound - 1..<own.upperBound))" }
}

extension Work {
    /// What can be played of it without choosing each bar: up to the end of each section, and what is played now.
    @MainActor func parts(_ now: Range<Int>) -> [Range<Int>] { Set(sections.map { 0..<$0.upperBound } + [now]).sorted { ($0.lowerBound, $0.upperBound) < ($1.lowerBound, $1.upperBound) } }
}

/// How a piece is performed: how far, and by heart or not.
private struct TakeWays: View {
    let piece: Work, step: Performing.Step
    /// The page to choose the bars in stands above this one.
    @Binding var chooses: Bool
    @State private var takes = Takes.shared

    var body: some View {
        // Those are always by heart.
        if step != .heart, step != .recital {
            Toggle("By heart", "Only the title is shown.", isOn: Binding { takes.isHeart(piece.id) } set: { _ in takes.turnHeart(piece.id) })
        }
        Picker("How far", "The app takes what you know: up to the end of the last section that is secure.", selection: Binding { takes.bars(piece) } set: { takes.setBars($0, of: piece.id) }) {
            ForEach(piece.parts(takes.bars(piece)), id: \.self) { Text(piece.sheet.part($0).capitalizedFirst) }
        }
        .pickerStyle(.menu)
        Button("Choose the bars") { chooses = true }.sheet(isPresented: $chooses) { TakeBars(piece: piece) }
    }
}

/// The same for one piece of a programme.
private struct WaysPage: OpenPage {
    let piece: Work, step: Performing.Step
    nonisolated var page: String { piece.id }
    @State private var chooses = false

    var body: some View {
        PaperList { Section { TakeWays(piece: piece, step: step, chooses: $chooses) } }
            .font(.title3)
            .navigationTitle(piece.title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// The bars that are performed, chosen in the notes.
struct TakeBars: View {
    @Environment(\.dismiss) private var dismiss
    let piece: Work

    var body: some View {
        let takes = Takes.shared
        NavigationStack {
            PieceBars(piece, chosen: takes.bars(piece)) { bars in
                let needed = bars.flatMap { takes.lacks(piece, $0) }
                if let needed { Text(Takes.room().needs(needed)).foregroundStyle(.secondary) }
                Button("As suggested") { keep(nil) }.disabled(!takes.hasBars(piece.id))
                Button("Done") { keep(bars) }.buttonStyle(.main).disabled(bars == nil || needed != nil)
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationSizing(.page)
    }

    private func keep(_ bars: Range<Int>?) {
        Takes.shared.setBars(bars, of: piece.id)
        dismiss()
    }
}

/// The places to begin at: a tap on a bar adds or removes one.
private struct StartsView: View {
    @Environment(\.dismiss) private var dismiss
    let id: String, limits: Performing

    var body: some View {
        NavigationStack {
            ScrollView {
                if let piece = Pieces.shared[id] {
                    let starts = Takes.shared.starts(piece, limits)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 10)], spacing: 10) {
                        ForEach(piece.sheet.bars.indices, id: \.self) { bar in
                            let isOn = starts.contains(bar)
                            Button(piece.sheet.number(bar) == 0 ? "Upbeat" : "\(piece.sheet.number(bar))") { change { $0.starts = isOn ? starts.filter { $0 != bar } : (starts + [bar]).sorted() } }
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(isOn ? Color.button : Color.card, in: .rect(cornerRadius: 10))
                                .foregroundStyle(Color.primary).buttonStyle(.plain).disabled(isOn && starts.count == 1)
                                .accessibilityLabel(piece.sheet.name(bar..<bar + 1).capitalizedFirst + (isOn ? ", a place to begin" : ""))
                        }
                    }
                    .padding(20)
                }
            }
            .font(.title3)
            .onPaper()
            .navigationTitle("You begin at the blue bars")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .bottomBar) { Button("As suggested") { change { $0.starts = nil } }.disabled(Pieces.shared[id]?.way?.starts == nil) }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationSizing(.page)
    }

    private func change(_ how: (inout Way) -> Void) {
        guard var piece = Pieces.shared[id] else { return }
        var way = piece.way ?? Way()
        how(&way)
        piece.way = way
        Pieces.shared.save(piece)
    }
}

/// A take in a list: what came of it, and the recording.
struct TakeRow: View {
    let entry: Takes.Entry, player: Player
    /// With the name of the piece.
    var isNamed = false
    @State private var isOn = false

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text([isNamed ? entry.title : "", entry.at.formatted(date: .abbreviated, time: .omitted), entry.isCold ? "cold" : ""].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                Text(entry.line)
                Text(entry.more).font(.body).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            ListenButton(id: entry.id, player: player)
        }
        .padding(.vertical, 4)
    }
}

/// Plays the recording of a take; it stops with the page.
struct ListenButton: View {
    let id: String, player: Player
    @State private var isOn = false
    @State private var isGone = false

    var body: some View {
        Button(isOn ? "Stop" : "Listen", systemImage: isOn ? "stop.fill" : "speaker.wave.2.fill") {
            if isOn { return stop() }
            guard let sound = Takes.shared.sound(id), let end = sound.map(\.off).max() else { return isGone = true }
            do { try player.perform(sound) } catch { log.error("not played: \(error, privacy: .public)"); return isGone = true }
            isOn = true
            Task { try? await Task.sleep(for: .seconds(end + 0.5)); isOn = false }
        }
        .buttonStyle(.tall).disabled(isGone)
        .onDisappear { if isOn { stop() } }
    }

    private func stop() {
        isOn = false
        player.stop()
    }
}

/// The takes of a piece over the days: the first of each day, cold, and the last one later that day.
struct TakeDots: View {
    let entries: [Takes.Entry]

    var body: some View {
        // Single places are no takes of the piece.
        let entries = entries.filter { $0.step != Performing.Step.start.rawValue }, days = Array(Set(entries.map(\.day)).sorted().suffix(16))
        VStack(alignment: .leading, spacing: 8) {
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                row("Cold", days) { day in entries.first { $0.day == day && $0.isCold } }
                row("Later that day", days) { day in entries.last { $0.day == day && !$0.isCold } }
            }
            Text("Green: to the end, and nothing twice. Yellow: to the end. Red: not to the end.").font(.callout).foregroundStyle(.secondary)
        }
        .font(.body)
    }

    private func row(_ name: String, _ days: [Int], _ entry: @escaping (Int) -> Takes.Entry?) -> some View {
        GridRow {
            Text(name)
            ForEach(days, id: \.self) { day in
                let own = entry(day)
                Circle().fill(own.map { !$0.verdict.isReached ? Color.bad : $0.verdict.wentBack ? .fair : .good } ?? .clear).overlay { if own == nil { Circle().strokeBorder(Color.track, lineWidth: 2) } }.frame(width: 18, height: 18)
                    .accessibilityElement().accessibilityLabel(own.map { "\(name), \($0.at.formatted(date: .abbreviated, time: .omitted)): \($0.line)" } ?? "\(name): none").accessibilityHidden(own == nil)
            }
        }
    }
}

/// All takes of one piece.
struct TakesPage: OpenPage {
    let work: String, player: Player
    nonisolated var page: String { work }

    var body: some View {
        let all = Takes.shared.of(work)
        PaperList {
            Section { TakeDots(entries: all).padding(.vertical, 6) }
            Section { ForEach(all.reversed()) { TakeRow(entry: $0, player: player) } }
        }
        .font(.title3)
        .navigationTitle("Performed")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#endif

/// The settings behind the gear.
struct PerformRows: Rowed {
    @Stored var settings
    private var first: Performing { Settings.first.performing }

    var rows: some Part {
        Section("Cold start") {
            Toggle("On the home screen", "“Cold start” stands there until the first key of the day.", isOn: $settings.performing.isShown)
            Toggle("Automatic practice begins with it", "Then the first area of the day is the cold start.", isOn: $settings.performing.isFirst)
            Number("A piece is in work for", "The app takes a piece that you worked on in the last days. Of several it takes the one whose cold start is longest ago.", usual: first.recent, $settings.performing.recent, 1...90) { counted($0, "day") }
            Number("A weak bar becomes a place to begin after", "When your cold start breaks in the same bar on so many days, “Starting anywhere” begins there, too.", usual: first.breaks, $settings.performing.breaks, 2...10) { counted($0, "day") }
        }
        Section("What is said of a take") {
            Seconds("A stop is longer than", "So much more time than the music asks for.", usual: first.stop, $settings.performing.stop, least: 0.5)
            Seconds("At a fermata, a rest or the end of a section", "There you may take your time. Only a longer wait is a stop.", usual: first.pause, $settings.performing.pause, least: 0.5, most: 20)
            Number("Going back or leaving out: from", "So many chords again, or left out, are more than a slip of the finger.", usual: first.again, $settings.performing.again, 2...10) { counted($0, "chord") }
            Number("Most of the notes: from", "A whole piece with so many notes right counts as played in Repertoire.", usual: first.good, $settings.performing.good, 50...100) { "\($0) of 100" }
            Number("The tempo held up to", "How much the tempo may change from the first third to the last one. More than this is called faster or slower, less than this but more than 5% a little faster or slower. It never decides whether the take went well.", usual: first.held, $settings.performing.held, 5...100, step: 5) { "\($0)% change" }
            Seconds("The take is over after", "So much silence after the last note.", usual: first.silence, $settings.performing.silence, least: 1)
        }
        Section("Steps") {
            Number("A step is done after", "It has to go well on so many days.", usual: Settings.first.performRule.known, $settings.performRule.known, 1...20) { counted($0, "good day") }
            Number("It opens the next one after", nil, usual: Settings.first.performRule.firm, $settings.performRule.firm, 1...20) { counted($0, "good day") }
            Number("Back after", "The time until a step that is done comes again in Automatic practice.", usual: Settings.first.performRule.days, $settings.performRule.days, 1...365) { counted($0, "day") }
            Factor("Longer each time", nil, usual: Settings.first.performRule.dayGrowth, $settings.performRule.dayGrowth, 1...5) { "\($0) times as long" }
            Number("In Automatic practice the result stands for", nil, usual: first.shown, $settings.performing.shown, 3...60) { "\($0) s" }
        }
        Section("One take") {
            Factor("Easier than what you read by", nil, usual: first.below, $settings.performing.below, 0...8) { "\($0) levels" }
            Number("Bars, at least", nil, usual: first.shortest, $settings.performing.shortest, 4...settings.performing.longest, spins: true) { "\($0)" }
            Number("Bars, at most", nil, usual: first.longest, $settings.performing.longest, settings.performing.shortest...32, spins: true) { "\($0)" }
        }
        Section("Going on") {
            Number("Something happens", nil, usual: first.times, $settings.performing.times, 1...6) { counted($0, "time") }
            Toggle("The page goes dark", nil, isOn: $settings.performing.darkens)
            Toggle("Somebody coughs", nil, isOn: $settings.performing.coughs)
            Seconds("The page is dark for", nil, usual: first.dark, $settings.performing.dark, least: 1, most: 60)
            Number("The next bar has to come within", nil, usual: first.within, $settings.performing.within, 1...8) { counted($0, "bar") }
        }
        Section("Starting anywhere") {
            Number("Places in a piece, about", nil, usual: first.places, $settings.performing.places, 2...20) { "\($0)" }
            Number("Places in one turn", nil, usual: first.starts, $settings.performing.starts, 1...12) { "\($0)" }
            Number("Of them have to go well", nil, usual: first.startsGood, $settings.performing.startsGood, 1...12) { "\($0)" }
            Seconds("Begun within", nil, usual: first.begin, $settings.performing.begin, least: 1, most: 30)
            Number("Then without a stop", nil, usual: first.bars, $settings.performing.bars, 2...32) { counted($0, "bar") }
        }
        Section("Several pieces") {
            Number("Pieces at first", nil, usual: first.few, $settings.performing.few, 2...settings.performing.many) { "\($0)" }
            Number("Pieces later", nil, usual: first.many, $settings.performing.many, settings.performing.few...12) { "\($0)" }
            Number("Minutes at first, at least", nil, usual: first.minutesFew, $settings.performing.minutesFew, 1...60) { "\($0) min" }
            Number("Minutes later, at least", nil, usual: first.minutesMany, $settings.performing.minutesMany, 1...120) { "\($0) min" }
            Number("A recital, at least", nil, usual: first.recital, $settings.performing.recital, 5...120, step: 5) { "\($0) min" }
            Number("In a hall somebody coughs about every", nil, usual: first.cough, $settings.performing.cough, 5...300, step: 5) { "\($0) s" }
            Number("Loudness of the hall", nil, usual: first.loud, $settings.performing.loud, 10...100, step: 10) { "\($0)%" }
        }
    }
}
