import SwiftUI

/// What the editor opens: a new piece or one that is there, with the picture it was read from.
struct Draft: Identifiable {
    var work: Work
    var picture: UIImage?
    let isNew: Bool
    var id: String { work.id }

    init(_ work: Work, picture: UIImage? = nil, isNew: Bool) { (self.work, self.picture, self.isNew) = (work, picture, isNew) }

    // The system may end the app while it is in the background: what was not confirmed yet comes back when Pieces opens.
    private struct Unsaved: Codable { let work: Work, isNew: Bool }
    private static let file = URL.applicationSupportDirectory.appending(path: "draft.json")
    static func keep(_ work: Work, isNew: Bool) {
        do { try JSONEncoder().encode(Unsaved(work: work, isNew: isNew)).write(to: file, options: .atomic) } catch { log.error("draft not written: \(error, privacy: .public)") }
    }
    static func forget() { try? FileManager.default.removeItem(at: file) }
    static var kept: Draft? {
        guard let data = try? Data(contentsOf: file), let own = try? JSONDecoder().decode(Unsaved.self, from: data) else { return nil }
        log.notice("an unsaved draft comes back")
        return Draft(own.work, isNew: own.isNew)
    }
}

/// The picture above, below it what was read from it: every note can be changed before anything is saved.
struct SheetEditor: View {
    typealias Spot = Engraving.Spot
    enum Keys: String, CaseIterable { case change = "Keys change the note", write = "Keys write on" }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(Midi.self) private var midi
    let player: Player
    let draft: Draft
    @State private var sheet = Sheet()
    @State private var before: [(sheet: Sheet, chosen: Spot?)] = []
    @State private var after: [(sheet: Sheet, chosen: Spot?)] = []
    @State private var plate: Plate?
    @State private var chosen: Spot?
    @State private var keys = Keys.change
    /// What is written next.
    @State private var length = Sheet.Length()
    /// The keys pressed together, and when the first one was.
    @State private var chord: (keys: Set<Int>, time: Double, spot: Spot, sheet: Sheet)?
    @State private var picture: UIImage?
    @State private var progress: Double?
    @State private var problem: String?
    @State private var showsFacts = false
    @State private var leaves = false
    @State private var listening: (start: Double, tempo: Int, swung: Swung)?
    @State private var recorder: Recorder?
    @State private var zoom = 1.0
    @State private var isReady = false

    private var odd: [Int] { sheet.bars.indices.filter { sheet.excess($0) != 0 && !(sheet.bars[$0].ticks != nil) || sheet.bars[$0].isRepaired } }

    var body: some View {
        NavigationStack {
            GeometryReader { area in
                VStack(spacing: 0) {
                    if let picture {
                        original(picture, width: area.size.width).frame(height: area.size.height * (progress == nil ? 0.3 : 0.6))
                        Divider()
                    }
                    if let progress {
                        VStack(spacing: 16) {
                            Text("Reading the notes").font(.title2)
                            ProgressView(value: progress).frame(maxWidth: 420)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        notes
                        Divider()
                        tools.disabled(recorder != nil)
                    }
                }
            }
            .background(Color.paper)
            .navigationTitle(sheet.title.isEmpty ? "New piece" : sheet.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button("Cancel") { if before.isEmpty && !draft.isNew { close() } else { leaves = true } }
                    Button("Undo", systemImage: "arrow.uturn.backward") { undo() }.disabled(before.isEmpty)
                    Button("Redo", systemImage: "arrow.uturn.forward") { redo() }.disabled(after.isEmpty)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if progress == nil {
                        Button("Title, key, metre") { showsFacts = true }
                        Button(listening == nil ? "Listen" : "Stop", systemImage: listening == nil ? "speaker.wave.2.fill" : "stop.fill") { listening == nil ? listen() : hush() }
                        Button("Confirm") { confirm() }.buttonStyle(.main).disabled(!hasNotes || recorder != nil)
                    }
                }
            }
            .confirmationDialog(draft.isNew ? "Leave without saving?" : "Leave without the changes?", isPresented: $leaves, titleVisibility: .visible) { Button("Leave", role: .destructive) { close() } }
            .sheet(isPresented: $showsFacts) { Facts(sheet: sheet, bar: chosen?.bar ?? 0) { new in edit { $0 = new } } }
            .alert("The picture was not read", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {
                Button("Write it by hand") {}
                Button("Cancel", role: .cancel) { close() }
            } message: { Text(problem ?? "") }
        }
        .interactiveDismissDisabled()
        .task { await open() }
        .onChange(of: scenePhase) {
            guard scenePhase == .background, isReady, hasNotes, progress == nil else { return }
            var work = draft.work
            work.sheet = sheet
            Draft.keep(work, isNew: draft.isNew)
        }
        .task(id: sheet) { await engrave() }
        .onDisappear {
            hush()
            recorder?.stop()
        }
    }

    private var hasNotes: Bool { sheet.bars.contains { $0.voices.contains { $0.events.contains { !$0.pitches.isEmpty } } } }

    private func open() async {
        guard !isReady else { return }
        isReady = true
        picture = draft.picture
        sheet = draft.work.sheet
        if draft.work.source == .hand, draft.isNew { (keys, chosen) = (.write, Spot(bar: 0, voice: 0, event: 0, pitch: nil)) }
        midi.onKey = { key, down, time, _ in
            if let recorder { recorder.key(key, down, time) } else if down { press(key, time) }
        }
        // One that was read page after page has its notes already.
        guard draft.isNew, let picture, sheet.bars.isEmpty else { return }
        progress = 0
        let upright = PhotoReader.upright(picture)
        self.picture = upright
        do {
            sheet = try await PhotoReader.read(upright) { share in
                Task { @MainActor in if progress != nil { progress = share } }
                return true
            }
        } catch {
            log.error("picture not read: \(error, privacy: .public)")
            problem = (error as? Sheet.Unfit)?.description ?? "No music was found in it."
            sheet.bars = [Sheet.Bar(clefs: [.treble, .bass], time: Sheet.Time(), sharps: 0)]
            (keys, chosen) = (.write, Spot(bar: 0, voice: 0, event: 0, pitch: nil))
        }
        progress = nil
    }

    private func engrave() async {
        guard !sheet.bars.isEmpty else { return }
        let own = sheet.fitted
        let made = await Task.detached(priority: .userInitiated) { try? Plate(own, empty: true) }.value
        if !Task.isCancelled, let made { plate = made }
    }

    /// The keys are free before the page below takes them.
    private func close() {
        hush()
        Draft.forget()
        midi.onKey = nil
        dismiss()
    }

    /// Only now something is saved.
    private func confirm() {
        // Bars that nothing was written into, at the end.
        while sheet.bars.count > 1, sheet.bars.last!.voices.allSatisfy({ $0.events.allSatisfy(\.pitches.isEmpty) }) { sheet.bars.removeLast() }
        var work = Pieces.shared[draft.work.id] ?? draft.work
        for bar in sheet.bars.indices { sheet.bars[bar].isRepaired = false }
        work.take(sheet.fitted)
        // A passage by itself is practised from now on; a longer piece when its bars are chosen.
        if draft.isNew, work.excerpts.isEmpty, sheet.bars.count <= 8 { work.excerpts = [Excerpt(id: "\(work.id)/1", bars: 0..<sheet.bars.count)] }
        Pieces.shared.save(work)
        if draft.isNew, let data = picture?.jpegData(compressionQuality: 0.8) { Pieces.shared.save(picture: data, of: work.id) }
        close()
    }

    // MARK: Changes

    private func edit(_ change: (inout Sheet) -> Void) {
        var new = sheet
        change(&new)
        guard new != sheet else { return }
        remember(sheet, chosen)
        sheet = new
        if let chosen, sheet.event(chosen) == nil { self.chosen = nil }
    }

    private func undo() {
        guard let last = before.popLast() else { return }
        after.append((sheet, chosen))
        (sheet, chosen) = last
    }

    private func redo() {
        guard let next = after.popLast() else { return }
        before.append((sheet, chosen))
        (sheet, chosen) = next
    }

    private func remember(_ sheet: Sheet, _ chosen: Spot?) { (before, after) = ((before + [(sheet, chosen)]).suffix(200), []) }

    /// What the tools change: the chosen note, or while the keys write on the one written last.
    private var target: Spot? { keys == .write ? chosen.flatMap { sheet.written(before: $0) } : chosen }

    /// Keys within 0.15 s of the first one are one chord.
    private func press(_ key: Int, _ time: Double) {
        guard !showsFacts, progress == nil, let place = chosen else { return }
        if var open = chord, time - open.time < 0.15 {
            open.keys.insert(key)
            chord = open
        } else { chord = ([key], time, place, sheet) }
        guard let open = chord else { return }
        let isMore = open.keys.count > 1
        if keys == .change {
            if isMore { sheet = open.sheet } else { remember(open.sheet, open.spot) }
            sheet.set(open.spot, keys: Array(open.keys), length: length)
        } else {
            var new = open.sheet
            let sharps = new.sharps(at: open.spot.bar), next = new.write(open.keys.sorted().map { Sheet.Pitch(key: $0, sharps: sharps) }, length, at: open.spot)
            if !isMore { remember(open.sheet, open.spot) }
            (sheet, chosen) = (new, next)
        }
    }

    private func move(_ steps: Int) { if let chosen = target { edit { $0.move(chosen, steps: steps) } } }

    // MARK: The picture and the notes

    private func original(_ picture: UIImage, width: CGFloat) -> some View {
        ScrollViewReader { scroll in
            ScrollView([.horizontal, .vertical]) {
                let own = width * zoom, scale = own / picture.size.width
                Image(uiImage: picture).resizable().frame(width: own, height: picture.size.height * scale)
                    .overlay(alignment: .topLeading) {
                        // Where the chosen note was seen.
                        if let spot = chosen.flatMap({ sheet.event($0)?.spot }) {
                            Circle().stroke(Color.accentColor, lineWidth: 4).frame(width: 60, height: 60).position(x: spot.x * scale, y: spot.y * scale).id("spot")
                        }
                    }
            }
            .gesture(MagnifyGesture().onChanged { zoom = min(6, max(1, zoom * (1 + ($0.magnification - 1) / 12))) })
            .onChange(of: chosen) { if chosen.flatMap({ sheet.event($0)?.spot }) != nil { withAnimation(Settings.load().moving) { scroll.scrollTo("spot", anchor: .center) } } }
            .accessibilityLabel("Picture")
        }
    }

    private var notes: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 14) {
                    if let plate {
                        ForEach(plate.engraving.lines.indices, id: \.self) { number in
                            VStack(spacing: 2) {
                                SwingMarks(plate.engraving.piece, plate.engraving.piece.lines[number], width: SheetLine.width - Drawing.margin)
                                SheetLine(plate: plate, number: number, tint: tint, chosen: chosen.map { plate.notes($0) } ?? [], position: listening == nil && recorder == nil ? nil : position,
                                          tap: { spot, _ in if let spot { chosen = spot } }, drag: drag)
                            }
                            .id(number)
                        }
                    }
                }
                .padding(16)
            }
            .onChange(of: chosen?.bar) {
                guard let bar = chosen?.bar, let line = plate?.engraving.lines.firstIndex(where: { $0.contains(bar) }) else { return }
                withAnimation(Settings.load().moving) { scroll.scrollTo(line, anchor: .center) }
            }
        }
    }

    private func tint(_ bar: Int) -> Color? {
        guard sheet.bars.indices.contains(bar) else { return nil }
        return sheet.excess(bar) != 0 && sheet.bars[bar].ticks == nil || plate?.engraving.missing.contains(bar) == true ? .bad.opacity(0.22) : sheet.bars[bar].isRepaired ? .fair.opacity(0.22) : bar == chosen?.bar ? Color.track.opacity(0.4) : nil
    }

    @State private var dragged: (spot: Spot, sheet: Sheet)?
    private func drag(_ spot: Spot, _ steps: Int, _ ends: Bool) {
        if dragged == nil { (dragged, chosen) = ((spot, sheet), spot) }
        guard let start = dragged else { return }
        var new = start.sheet
        if steps != 0 { new.move(start.spot, steps: steps) }
        sheet = new
        if ends {
            if new != start.sheet { remember(start.sheet, start.spot) }
            dragged = nil
        }
    }

    // MARK: The tools

    private var tools: some View {
        let event = target.flatMap { sheet.event($0) }, own = keys == .write ? length : event?.length ?? length
        return VStack(spacing: 10) {
            Text(state).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                if !odd.isEmpty { Button { goToOdd() } label: { Label("\(odd.count) to look at", systemImage: "arrow.right").lineLimit(1) }.buttonStyle(.tall).fixedSize().accessibilityLabel("Next bar to look at") }
                Picker("Keys", nil, selection: $keys) { ForEach(Keys.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).fixedSize()
                Button { record() } label: { Label("Play it in time", systemImage: "record.circle").lineLimit(1) }.buttonStyle(.tall).fixedSize().disabled(midi.connected == nil)
            }
            HStack(spacing: 6) {
                ForEach(Array(zip([1, 2, 4, 8, 16, 32], ["Whole", "Half", "Quarter", "Eighth", "Sixteenth", "Thirty-second"])), id: \.0) { type, name in
                    tool(name, sign: [1: 0xECA2, 2: 0xECA3, 4: 0xECA5, 8: 0xECA7, 16: 0xECA9, 32: 0xECAB][type]!, on: own.type == type) { setLength { $0 = Sheet.Length(type: type, dots: $0.type == 0 ? 0 : $0.dots, actual: $0.actual, normal: $0.normal) } }
                }
                tool("Dot", sign: 0xECB7, on: own.dots > 0) { setLength { $0.dots = $0.dots > 0 ? 0 : 1 } }
                tool("Triplet", text: "3", on: own.isTuplet) {
                    if keys == .write { length = Sheet.Length(type: length.type, dots: length.dots, actual: length.isTuplet ? 1 : 3, normal: length.isTuplet ? 1 : 2) } else if let chosen { edit { $0.triplet(chosen) } }
                }
                Divider().frame(height: 36)
                tool("Rest", sign: 0xE4E5, on: keys == .change && event?.pitches.isEmpty == true) { rest() }
                tool("Tie", text: "Tie", on: event?.pitches.contains(where: \.isTied) == true) { if let chosen = target { let on = event?.pitches.contains(where: \.isTied) != true; edit { $0.changePitches(chosen) { $0.isTied = on } } } }
                tool("Slur", text: "Slur", on: (event?.slurBegins ?? 0) > 0) { slur() }
                tool("Staccato", text: "Stacc.", on: event?.marks.contains("staccato") == true) { if let chosen = target { edit { $0.change(chosen) { $0.marks.formSymmetricDifference(["staccato"]) } } } }
            }
            HStack(spacing: 6) {
                tool("Higher", image: "arrow.up") { move(1) }
                tool("Lower", image: "arrow.down") { move(-1) }
                tool("Octave higher", image: "arrow.up.to.line") { move(7) }
                tool("Octave lower", image: "arrow.down.to.line") { move(-7) }
                ForEach([-1, 0, 1], id: \.self) { alter in
                    let isOn = event.map { event in !event.pitches.isEmpty && event.pitches.indices.filter { target?.pitch == nil || target?.pitch == $0 }.allSatisfy { event.pitches[$0].alter == alter } } ?? false
                    tool(["Flat", "Natural", "Sharp"][alter + 1], sign: [0xE260, 0xE261, 0xE262][alter + 1], on: isOn) { if let chosen = target { edit { $0.changePitches(chosen) { $0.alter = alter } } } }
                }
                Divider().frame(height: 36)
                tool("Other hand", text: "Hand", on: event?.pitches.first?.isAcross == true) { if let chosen = target { edit { $0.changePitches(chosen) { $0.isAcross.toggle() } } } }
                tool("Note after it", image: "plus") {
                    guard let chosen else { return }
                    var next = chosen
                    edit { next = $0.insert(after: chosen) }
                    self.chosen = next
                }
                tool("Delete", image: "trash") { delete() }
                bars
            }
        }
        .font(.title3)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Color.card)
    }

    private var bars: some View {
        Menu {
            let bar = chosen?.bar ?? max(0, sheet.bars.count - 1)
            Button("Add a bar after it") { edit { $0.insertBar(after: bar) } }
            Button("Add another voice for the right hand") { edit { $0.bars[bar].voices.append(Sheet.Voice(staff: 0, events: [Sheet.Event(length: Sheet.Length(type: 0))])) } }
            Button("Add another voice for the left hand") { edit { $0.bars[bar].voices.append(Sheet.Voice(staff: 1, events: [Sheet.Event(length: Sheet.Length(type: 0))])) } }
            ForEach(0...1, id: \.self) { staff in
                Menu(staff == 0 ? "Clef of the upper staff" : "Clef of the lower staff") {
                    Button("Treble") { edit { $0.setClef(Sheet.Clef(staff: staff), at: bar) } }
                    Button("Bass") { edit { $0.setClef(Sheet.Clef(staff: staff, sign: "F", line: 4), at: bar) } }
                }
            }
            Button("Delete the bar", role: .destructive) { edit { $0.deleteBar(bar) } }.disabled(sheet.bars.count < 2)
        } label: { Text("Bar").frame(maxWidth: .infinity, minHeight: 48).background(Color.paper, in: .rect(cornerRadius: 8)) }
    }

    private func tool(_ name: String, sign: UInt16? = nil, text: String? = nil, image: String? = nil, on: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Group {
                if let sign {
                    Canvas { context, size in
                        let path = Glyph.path(sign), box = path.boundingRect, scale = min(9, 0.62 * size.height / max(box.height, 1.4))
                        context.translateBy(x: size.width / 2, y: size.height / 2)
                        context.scaleBy(x: scale, y: scale)
                        context.fill(path.offsetBy(dx: -box.midX, dy: -box.midY), with: .foreground)
                    }
                } else if let image { Image(systemName: image) } else { Text(text ?? name).lineLimit(1).minimumScaleFactor(0.6) }
            }
            .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48)
            .background(on ? Color.button : Color.paper, in: .rect(cornerRadius: 8))
            .foregroundStyle(Color.primary)
        }
        .buttonStyle(.plain)
        .disabled(chosen == nil && keys == .change)
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var state: String {
        guard let chosen, sheet.bars.indices.contains(chosen.bar) else { return "Tap a note to change it." + (midi.connected == nil ? " Keyboard disconnected" : "") }
        let bar = sheet.bars[chosen.bar], excess = bar.ticks == nil ? sheet.excess(chosen.bar) : 0
        let fault = excess == 0 ? (bar.isRepaired ? ": made to fit with a triplet, please compare" : "") : ": \(Self.words(abs(excess))) too \(excess > 0 ? "long" : "short")"
        return "Bar \(chosen.bar + 1)\(fault)" + (midi.connected == nil ? ". Keyboard disconnected" : keys == .write ? ", press the next notes" : "")
    }

    private static func words(_ ticks: Int) -> String {
        let named = [1920: "a whole note", 1440: "a dotted half", 960: "a half", 720: "a dotted quarter", 480: "a quarter", 360: "a dotted eighth", 240: "an eighth", 160: "a triplet eighth", 120: "a sixteenth", 80: "a triplet sixteenth", 60: "a thirty-second"]
        return named[ticks] ?? "\((Double(ticks) / 480).formatted(.number.precision(.fractionLength(0...2)))) quarters"
    }

    private func goToOdd() {
        let next = odd.first { $0 > chosen?.bar ?? -1 } ?? odd.first
        if let next { chosen = Spot(bar: next, voice: 0, event: 0, pitch: nil) }
    }

    private func setLength(_ how: (inout Sheet.Length) -> Void) {
        if keys == .write { return how(&length) }
        guard let chosen else { return }
        edit { $0.change(chosen) { event in
            if event.length.type == 0 { event.length = Sheet.Length(type: 0) }
            how(&event.length)
        } }
    }

    /// In place of the note, or written on.
    private func rest() {
        guard let chosen else { return }
        if keys == .write {
            var next = chosen
            edit { next = $0.write([], length, at: chosen) }
            self.chosen = next
        } else { edit { $0.change(chosen) { $0.pitches = [] } } }
    }

    /// While the keys write on, the last note becomes a rest again and is written once more.
    private func delete() {
        guard let own = target else { return }
        edit { if keys == .write { $0.change(own) { ($0.pitches, $0.marks) = ([], []) } } else { $0.delete(own) } }
        if keys == .write { chosen = own }
    }

    /// From the chosen note to the next one; while the keys write on, from the last but one to the last.
    private func slur() {
        guard let own = target, let from = keys == .write ? sheet.written(before: own) : own, let to = keys == .write ? own : sheet.event(after: own) else { return }
        edit { sheet in
            let isOn = (sheet.event(from)?.slurBegins ?? 0) > 0
            sheet.change(from) { $0.slurBegins = isOn ? 0 : 1 }
            sheet.change(to) { $0.slurEnds = max(0, $0.slurEnds + (isOn ? -1 : 1)) }
        }
    }

    // MARK: Quiz, and playing in time

    private func listen() {
        let own = sheet.fitted
        do {
            let start = try player.perform(own.sounding(tempo: own.tempo))
            listening = (start, own.tempo, own.swung(tempo: own.tempo))
            Task {
                try? await Task.sleep(for: .seconds(start - SightReader.now + Double(own.begins.last!) / 8 / Double(own.tempo)))
                if listening?.start == start { listening = nil }
            }
        } catch { log.error("not played: \(error, privacy: .public)") }
    }

    private func hush() {
        guard listening != nil else { return }
        listening = nil
        player.stop()
    }

    private func position(_ date: Date) -> Double? {
        if let recorder { return recorder.tick(SightReader.now).map { $0 + Double(plate?.begins[min(recorder.bar, (plate?.begins.count ?? 1) - 1)] ?? 0) } }
        return listening.map { $0.swung.written((SightReader.now - $0.start) * 8 * Double($0.tempo)) }
    }

    private func record() {
        hush()
        let bar = chosen?.bar ?? 0
        recorder = Recorder(player, bar: bar, tempo: sheet.tempo, time: sheet.time(at: bar))
    }

    private func stopRecording() {
        guard let recorder else { return }
        recorder.stop()
        self.recorder = nil
        edit { $0.write(played: recorder.played, from: recorder.bar) }
    }
}

/// Notes the keys while the metronome beats, after one bar of counting.
@MainActor
final class Recorder {
    let bar: Int
    private let player: Player, start: Double, tick: Double
    private var open: [Int: Double] = [:]
    private(set) var played: [Sheet.Played] = []
    private var task: Task<Void, Never>?

    init(_ player: Player, bar: Int, tempo: Int, time: Sheet.Time) {
        (self.player, self.bar, tick) = (player, bar, 1 / (8 * Double(tempo)))
        let first = Settings(), isCompound = Piece.isCompound(time.beats, time.unit), beat = isCompound ? 5760 / time.unit : min(480, 1920 / time.unit)
        let parts = Ticks.parts(Double(beat) * tick, [isCompound ? 3 : 2], isCompound: isCompound, first), whole = time.ticks, tick = tick, start = SightReader.now + 0.5 + Double(whole) * tick
        self.start = start
        player.startClicks(1, weak: 0.6, between: Float(first.betweenBeat) / 100)
        task = Task {
            var next = -whole
            while !Task.isCancelled {
                while start + Double(next) * tick < SightReader.now + 0.5 {
                    player.click(at: start + Double(next) * tick, strong: next % whole == 0)
                    for part in 1..<parts { player.click(at: start + Double(next + part * beat / parts) * tick, strong: false, between: true) }
                    next += beat
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    /// Where the beat stands, from the first bar's beginning; nothing while it counts.
    func tick(_ time: Double) -> Double? { time < start ? nil : (time - start) / tick }

    func key(_ key: Int, _ down: Bool, _ time: Double) {
        let at = (time - start) / tick
        if down { open[key] = at } else if let on = open.removeValue(forKey: key), on > -120 { played.append(Sheet.Played(key: key, on: max(0, on), off: at)) }
    }

    func stop() {
        task?.cancel()
        player.stopClicks()
        for (key, on) in open where on > -120 { played.append(Sheet.Played(key: key, on: max(0, on), off: on + 480)) }
        open = [:]
    }
}

/// Title, tempo, key and metre.
private struct Facts: View {
    @Environment(\.dismiss) private var dismiss
    @State var sheet: Sheet
    let bar: Int
    let done: (Sheet) -> Void
    @State private var isHere = false

    private var from: Int { isHere ? bar : 0 }

    var body: some View {
        NavigationStack {
            PaperForm {
                Section {
                    TextField("Title", text: $sheet.title)
                    TextField("Composer", text: $sheet.composer)
                    Number("Tempo", nil, usual: nil, $sheet.tempo, 20...300, step: 2) { Piece.tempo($0, sheet.time(at: 0).beats, sheet.time(at: 0).unit) }
                }
                Section {
                    if bar > 0 { Toggle("From bar \(bar + 1) on, not from the beginning", nil, isOn: $isHere) }
                    Picker("Mode", nil, selection: $sheet.isMinor) {
                        Text("Major").tag(false)
                        Text("Minor").tag(true)
                    }
                    .pickerStyle(.segmented)
                    LabeledContent("Key") {
                        Picker("", nil, selection: Binding { sheet.sharps(at: from) } set: { sheet.setSharps($0, at: from) }) {
                            ForEach(-7...7, id: \.self) { own in Text("\(MusicKey(rawValue: own + (sheet.isMinor ? 22 : 7)).name) (\(own == 0 ? "no signs" : "\(abs(own)) \(own > 0 ? "♯" : "♭")"))").tag(own) }
                        }
                        .pickerStyle(.menu)
                    }
                    Number("Beats in a bar", nil, usual: nil, Binding { sheet.time(at: from).beats } set: { sheet.setTime(Sheet.Time(beats: $0, unit: sheet.time(at: from).unit), at: from) }, 1...15) { "\($0)" }
                    LabeledContent("Each beat") {
                        Picker("Each beat", nil, selection: Binding { sheet.time(at: from).unit } set: { sheet.setTime(Sheet.Time(beats: sheet.time(at: from).beats, unit: $0), at: from) }) {
                            Text("Half").tag(2)
                            Text("Quarter").tag(4)
                            Text("Eighth").tag(8)
                            Text("Sixteenth").tag(16)
                        }
                        .pickerStyle(.segmented).fixedSize()
                    }
                } footer: { Text("Another key changes the signature; the notes keep their pitch.") }
            }
            .font(.title3)
            .navigationTitle("Title, key, metre")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") {
                    done(sheet)
                    dismiss()
                }
            }
        }
        .presentationSizing(.page)
    }
}
