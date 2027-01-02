import SwiftUI

/// The page on which a take is played: the notes, or only the title, and nothing on them. The first key begins it. What came of it stands there afterwards.
struct TakePage: OpenPage {
    /// How it was opened: the step and the piece may change on it.
    nonisolated let page: String
    @Environment(Midi.self) private var midi
    @Environment(Statistics.self) private var statistics
    @Environment(\.dismiss) private var dismiss
    /// Nothing: an ordinary take, for its own sake.
    @State private var step: Performing.Step?
    let player: Player
    let courses: Courses
    let practice: Practice?
    /// The piece that was chosen by hand.
    @State private var own: String?
    @State private var performer: Performer?
    /// As the session steers them, or those of the app.
    @State private var settings = Store.shared.settings
    @State private var plates: [String: Plate] = [:]
    @State private var part: SightReader.Part?
    /// The bars that were put into Automatic practice.
    @State private var added: Set<Range<Int>> = []
    @State private var chooses = false

    init(step: Performing.Step?, player: Player, courses: Courses, practice: Practice? = nil, own: String? = nil) {
        page = [step?.rawValue ?? "", own ?? ""].joined(separator: " ")
        (_step, self.player, self.courses, self.practice, _own) = (State(initialValue: step), player, courses, practice, State(initialValue: own))
    }

    private var limits: Performing { settings.performing }

    var body: some View {
        VStack(spacing: 0) {
            if let performer {
                head(performer)
                if performer.phase == .over { result(performer) } else { TakeStage(performer: performer, settings: settings, plate: plates[performer.music.id]) }
                // Their room stays there: nothing moves with the first key.
                if step != nil {
                    LeaveButtons(nil) { performer.say($0 ?? .easy) { (step, own) = ($0, nil); make() } }
                        .padding(.vertical, 10).opacity(performer.phase == .playing ? 0 : 1).disabled(performer.phase == .playing)
                }
            } else { Color.clear }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onPaper()
        .overlay {
            if midi.connected == nil { Text("Keyboard disconnected").font(.title).padding(24).background(.regularMaterial, in: .capsule) }
        }
        .navigationTitle(practice == nil ? performer?.music.title ?? "" : "Automatic practice")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let performer, performer.phase == .ready || performer.phase == .playing {
                Button("Done") { performer.close() }.disabled(performer.phase != .playing)
            }
            if let practice { Button("End") { practice.end() } }
        }
        // The pedals and all keys are played with: none of them pauses. What came of a take is put away by the one that starts.
        .onAct { act in
            guard act == .start, practice != nil, performer?.phase == .over else { return false }
            finish()
            return true
        }
        // While it is open no key begins the take.
        .sheet(isPresented: $chooses, onDismiss: { make() }) { if let piece = performer?.music.work { TakeBars(piece: piece) } }
        .navigationDestination(item: $part) { Same(SightReadingView(player, statistics, courses.passages, settings, waiting: settings.waitForPedal, part: $0)) }
        .task(id: performer?.music.id) { await engrave() }
        .task(id: performer?.phase) {
            guard practice != nil, performer?.phase == .over, (try? await Task.sleep(for: .seconds(limits.shown))) != nil else { return }
            finish()
        }
        .onAppear {
            settings = practice?.settings ?? Store.shared.settings
            UIApplication.shared.isIdleTimerDisabled = true
            if performer == nil { statistics.begin(.performing); make() }
        }
        .onDisappear {
            if practice == nil { UIApplication.shared.isIdleTimerDisabled = false }
            // The page after this one has the keys already.
            if performer?.phase != .over { listen(false) }
            performer?.leave()
        }
    }

    // MARK: Around the take

    /// `again`: the same music once more; else the app chooses it, or takes what was chosen by hand.
    private func make(_ again: [Performer.Music]? = nil) {
        performer?.leave()
        let levels = courses.keys.levels, level = levels.isEmpty ? courses.keys.level("") : levels.values.reduce(0, +) / Double(levels.count)
        let music = again ?? Takes.shared.music(step, limits, own: own, level: level, days: step.map { courses.performing[$0.rawValue].steps } ?? 0).map { own -> Performer.Music in
            guard let work = own.work else { return own }
            // The repeats and letters of a piece from before the app kept them.
            Pieces.shared.complete(work.id)
            return Pieces.shared[work.id].map { Performer.Music($0, isHeart: own.isHeart) } ?? own
        }
        guard !music.isEmpty else {
            log.error("take: no music")
            return practice?.finish(share: nil, isEmpty: true) ?? dismiss()
        }
        let new = Performer(step, music, limits, courses.performing, statistics, player)
        performer = new
        added = []
        // One that still stands there from before is no part of a performance; new ones wait for the next exercise elsewhere.
        Notices.shared.dismiss()
        listen(true)
        new.open()
        new.isOver = { listen(false) }
    }

    /// The keys and pedals go to the take, and the time of playing counts.
    private func listen(_ isOn: Bool) {
        guard isOn, let performer else {
            (midi.onKey, midi.onSustain) = (nil, nil)
            if let practice { practice.rest() } else { statistics.rest() }
            return
        }
        midi.onKey = { note, down, time, velocity in
            if down { statistics.notes.strike(note, velocity) }
            performer.key(note, down, at: time, velocity: velocity)
            if performer.phase == .playing { if let practice { practice.practise() } else { statistics.practise(.performing) } }
        }
        midi.onSustain = { performer.sustain($0, $1) }
    }

    private func finish() {
        guard let practice, practice.stage == .training, practice.isOver() else { return }
        practice.finish(share: performer.map { $0.isRight ? 1 : 0 })
    }

    private func engrave() async {
        guard let music = performer?.music, plates[music.id] == nil, !music.isHeart || music.work != nil else { return }
        let sheet = music.sheet.fitted
        do { plates[music.id] = try await Task.detached(priority: .userInitiated) { try Plate(sheet) }.value } catch { log.error("not shown: \(error, privacy: .public)") }
    }

    /// The name of the piece: a tap on it changes the piece and how it is played, until the first key.
    private func ways(_ performer: Performer) -> some View {
        Menu {
            let work = Takes.shared.inWork(limits), others = Pieces.shared.listed.filter { piece in !work.contains { $0.id == piece.id } }
            Section("Another piece") { ForEach(work) { choice($0) } }
            if !others.isEmpty { Menu("More pieces") { ForEach(others) { choice($0) } } }
            if let piece = performer.music.work {
                Section {
                    Button(performer.music.isHeart ? "Show the notes" : "By heart: only the title") { Takes.shared.turnHeart(piece.id); own = piece.id; make() }
                    Menu("How far") {
                        ForEach(piece.parts(performer.music.bars), id: \.self) { bars in
                            Button(piece.sheet.part(bars).capitalizedFirst, systemImage: bars == performer.music.bars ? "checkmark" : "") { Takes.shared.setBars(bars, of: piece.id); own = piece.id; make() }.disabled(Takes.shared.lacks(piece, bars) != nil)
                        }
                        Button("Choose the bars") { own = piece.id; listen(false); chooses = true }
                    }
                }
            }
        } label: {
            HStack { Text(title(performer)).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.6); Image(systemName: "chevron.down.circle").font(.title3).foregroundStyle(.secondary) }.foregroundStyle(Color.primary)
        }
        .accessibilityLabel("\(title(performer)), change")
        .allowsHitTesting(performer.phase == .ready)
    }

    private func choice(_ piece: Work) -> some View {
        let needed = Takes.shared.lacks(piece)
        return Button(piece.title + (needed.map { " · needs \($0) keys" } ?? ""), systemImage: piece.id == performer?.music.work?.id ? "checkmark" : "") {
            if step == .cold { Takes.shared.choose(piece.id) }
            own = piece.id
            make()
        }
        .disabled(needed != nil)
    }

    // MARK: What stands above the notes

    @ViewBuilder private func head(_ performer: Performer) -> some View {
        VStack(spacing: 2) {
            if performer.phase != .over, performer.step == .cold || performer.step == nil { ways(performer) } else {
                Text(performer.phase == .over ? performer.entries.count > 1 ? performer.isRight ? "It went well" : "Played" : performer.music.title : title(performer)).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.6)
            }
            if performer.phase != .over { Text(performer.landmark ?? task(performer)).font(.title3).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6) }
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.vertical, 10)
        .background(Color.card)
    }

    private func title(_ performer: Performer) -> String {
        if performer.step == .start {
            guard let place = performer.place else { return "Hands off the keys" }
            return "Begin in \(performer.music.sheet.name(place.bar..<place.bar + 1))" + (performer.music.sheet.landmark(place.bar).map { ": \($0)" } ?? "")
        }
        let music = performer.music
        return music.title + (music.bars.count < music.sheet.bars.count ? ", " + music.sheet.part(music.bars) : "")
    }

    /// The same words before and while it is played: nothing changes on the page with the first key.
    private func task(_ performer: Performer) -> String {
        let octaves = performer.octaves.map { $0 + ". " } ?? "", many = octaves + (performer.list.count > 1 ? "\(performer.number + 1) of \(performer.list.count). " : performer.step == .start ? "\(performer.turn + 1) of \(performer.starts.count). " : "")
        switch performer.step {
        case .on: return octaves + "Whatever happens, play on."
        case .start: return many + (performer.phase == .waiting ? "The place comes in a moment." : "Go on until the app names the next place.")
        case .listeners: return many + (performer.listener?.about ?? "")
        case .cold: return octaves + "The first key begins. From there on to the end, whatever happens."
        default: return many + "The first key begins. Play on to the end, whatever happens."
        }
    }

    // MARK: What came of it

    private func result(_ performer: Performer) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(performer.entries) { entry in
                    VStack(alignment: .leading, spacing: 8) {
                        if performer.entries.count > 1 { Text(entry.title).font(.title3).foregroundStyle(.secondary) }
                        Text(entry.line).font(.title.bold()).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("line")
                        Text(entry.more).font(.title3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        ListenButton(id: entry.id, player: player)
                    }
                }
                if performer.entries.count == 1, let entry = performer.entries.first, let piece = performer.music.work { offers(entry, piece) }
                HStack(spacing: 14) {
                    if practice != nil { Button("Go on") { finish() }.buttonStyle(.main) } else {
                        Button("Done") { dismiss() }.buttonStyle(.main)
                        if step == .take, own == nil { Button("Another one") { make() }.buttonStyle(.tall) }
                        // There is one cold start a day.
                        if step == .cold { if let piece = performer.music.work { Button("Once more today") { (step, own) = (nil, piece.id); make() }.buttonStyle(.tall) } }
                        else { Button("Once more") { make(performer.list) }.buttonStyle(.tall) }
                    }
                }
                if performer.entries.count == 1, let piece = performer.music.work {
                    let all = Takes.shared.of(piece.id)
                    if all.count > 1 { Divider(); TakeDots(entries: all) }
                    if let entry = performer.entries.first, !entry.verdict.slips.isEmpty, let plate = plates[piece.id] { lines(plate, entry.verdict.hard(of: piece.sheet.bars.count)) }
                }
            }
            .font(.title3).padding(24).frame(maxWidth: 900, alignment: .leading).frame(maxWidth: .infinity)
        }
    }

    /// The bars of the slips, for the work of the day.
    @ViewBuilder private func offers(_ entry: Takes.Entry, _ piece: Work) -> some View {
        let hard = entry.verdict.hard(of: piece.sheet.bars.count)
        if !hard.isEmpty, practice == nil {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(hard, id: \.self) { bars in
                    HStack(spacing: 14) {
                        Button("Practise \(piece.sheet.name(bars))", systemImage: "play.fill") { part = SightReader.Part(id: piece.id, bars: bars, tempo: max(10, piece.sheet.tempo * 60 / 100), isFree: false, repeats: false, pushes: true) }.buttonStyle(.main)
                        let isIn = added.contains(bars) || piece.excerpts.contains { $0.bars == bars && $0.isOn && $0.apart == nil }
                        Button(isIn ? "In Automatic practice" : "Also in Automatic practice", systemImage: isIn ? "checkmark" : "plus") {
                            Pieces.shared.add(bars, of: piece.id)
                            courses.passages.adopt(settings)
                            added.insert(bars)
                        }
                        .buttonStyle(.tall).disabled(isIn)
                    }
                }
            }
        }
    }

    /// Where the slips were, on the page.
    private func lines(_ plate: Plate, _ hard: [Range<Int>]) -> some View {
        VStack(spacing: 12) {
            ForEach(plate.engraving.lines.indices.filter { line in hard.contains { $0.overlaps(plate.engraving.lines[line]) } }, id: \.self) { number in
                SheetLine(plate: plate, number: number, tint: { bar in hard.contains { $0.contains(bar) } ? settings.color(.off).opacity(0.28) : nil })
            }
        }
    }
}

/// The notes without a mark on them; the page goes along by itself, a line at a time. By heart there is only the title.
private struct TakeStage: View {
    let performer: Performer, settings: Settings, plate: Plate?

    var body: some View {
        GeometryReader { area in
            ZStack {
                if performer.music.isHeart {
                    VStack(spacing: 10) {
                        Text(performer.music.title).font(.largeTitle.bold()).multilineTextAlignment(.center)
                        Text(performer.music.sheet.composer).font(.title2).foregroundStyle(.secondary)
                    }
                    .padding(32)
                } else if let plate {
                    let lines = plate.engraving.lines, begin = performer.place?.bar ?? performer.music.bars.lowerBound, first = line(begin, lines), now = line(performer.bar, lines), width = max(1, (area.size.width - 40) * Double(settings.lineSize) / 100)
                    // The line before the one that is played stays.
                    Lines(top: performer.landmark == nil ? max(first, now - 1) : now, end: lines.count, now: now, count: lines.count, seconds: settings.scroll, high: { Double(plate.engraving.piece.lines[$0].height) * width / SheetLine.width + 14 }) { number in
                        SheetLine(plate: plate, number: number, tint: { $0 == begin && (begin > 0 || performer.place != nil) && performer.phase == .ready ? Color.accentColor.opacity(0.18) : nil }).padding(.bottom, 14)
                    }
                    .frame(width: width).padding(.top, 16)
                } else { ProgressView() }
                if performer.isDark { Color(hex: 0x2B2823).accessibilityElement().accessibilityLabel("The page is dark") }
            }
            .frame(width: area.size.width, height: area.size.height)
        }
        .clipped()
        .contentShape(.rect)
        // For somebody who does not know where to go on.
        .onTapGesture { performer.help() }
        .accessibilityElement(children: .contain)
    }

    private func line(_ bar: Int, _ lines: [Range<Int>]) -> Int { lines.firstIndex { $0.contains(bar) } ?? 0 }
}
