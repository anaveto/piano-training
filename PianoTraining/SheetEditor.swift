import SwiftUI

/// What the editor opens: a new piece or one that is there, with the picture it was read from.
struct Draft: Identifiable {
    var work: Work
    var picture: UIImage?
    /// What the app corrected in the reading.
    var fixes = ScanFixes()
    /// The names that the piece may have.
    var names: [KnownPiece.Name] = []
    /// The number of its reading in the log.
    var photo: Int?
    /// The bars that are chosen when it opens.
    var bars: Range<Int>?
    let isNew: Bool
    var id: String { work.id }

    init(_ work: Work, picture: UIImage? = nil, fixes: ScanFixes = ScanFixes(), names: [KnownPiece.Name] = [], photo: Int? = nil, bars: Range<Int>? = nil, isNew: Bool) { (self.work, self.picture, self.fixes, self.names, self.photo, self.bars, self.isNew) = (work, picture, fixes, names, photo, bars, isNew) }

    // The system may end the app while it is in the background: what was not confirmed yet comes back when Pieces opens.
    private struct Unsaved: Codable { let work: Work, isNew: Bool }
    private static let file = URL.applicationSupportDirectory.appending(path: "draft.json"), image = URL.applicationSupportDirectory.appending(path: "draft.jpg")
    static func keep(_ work: Work, isNew: Bool) {
        do {
            // A new app has no folder yet when a draft is the first thing that it keeps.
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try JSONEncoder().encode(Unsaved(work: work, isNew: isNew)).write(to: file, options: .atomic)
        } catch { log.error("draft not written: \(error, privacy: .public)") }
    }
    /// The picture beside it, once.
    static func keep(_ picture: UIImage) {
        Task.detached(priority: .utility) { do { try picture.jpegData(compressionQuality: 0.8)?.write(to: image, options: .atomic) } catch { log.error("picture of the draft not written: \(error, privacy: .public)") } }
    }
    static func forget() { for own in [file, image] { try? FileManager.default.removeItem(at: own) } }
    static var kept: Draft? {
        guard let data = try? Data(contentsOf: file), let own = try? JSONDecoder().decode(Unsaved.self, from: data) else { return nil }
        log.notice("an unsaved draft comes back")
        return Draft(own.work, picture: UIImage(contentsOfFile: image.path), isNew: own.isNew)
    }
}

/// The picture and what was read from it, line beside line: notes, chords or whole bars are chosen, and one tap changes them all, before anything is saved.
struct SheetEditor: View {
    typealias Spot = Engraving.Spot
    enum Keys: String, CaseIterable { case change = "Keys change the note", write = "Keys write on" }
    /// What is written with letters: its sign, and the text at first.
    private struct Entry: Identifiable { let id: String; var text = "" }
    /// The music as it was engraved, and its lines by the lines of the picture.
    private struct Page {
        struct Row { var frame: CGRect?, lines: [Int] }
        let plate: Plate, rows: [Row]
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(Midi.self) private var midi
    static let nothingRead = "No notes were found in it. Take each page by itself, from straight above and so close that it fills the picture, and wait until its lines are sharp."
    let player: Player
    let draft: Draft
    /// Where it is a part of another page: what was saved, and whether it begins at once.
    var leave: ((_ saved: Work?, _ starts: Bool) -> Void)?
    @State private var sheet = Sheet()
    @State private var before: [Moment] = []
    @State private var after: [Moment] = []
    @State private var page: Page?
    /// What is chosen; while the keys write on, `cursor` is the place that is written next.
    @State private var pick = Pick()
    @State private var cursor: Spot?
    @State private var hand = 2
    /// A tap adds to what is chosen.
    @State private var adds = false
    /// The note that was chosen before this one, a finger that rests on the notes, and where the lines are for it.
    @State private var earlier: Spot?
    @State private var holding: Hold?
    @State private var places = BarPlaces()
    @State private var lines = Lines()
    /// A sign that goes from the chosen note to the one that is tapped next.
    @State private var span: (id: String, from: Spot)?
    @State private var group: NoteSign.Group? = .notes
    @State private var said: String?
    /// So many of the chosen notes have got their finger.
    @State private var fingered = 0
    /// The note that got its finger last, and the one to which the next finger goes as well.
    @State private var lately: Spot?
    @State private var joined: Spot?
    @State private var entry: Entry?
    @State private var keys = Keys.change
    /// What is written next.
    @State private var length = Sheet.Length()
    /// The keys pressed together, and when the first one was.
    @State private var chord: (keys: Set<Int>, time: Double, spot: Spot, sheet: Sheet)?
    @State private var picture: UIImage?
    @State private var progress: Double?
    @State private var problem: String?
    /// The number of the reading in the log; and a page of it that is blurred, with the question whether it is read all the same.
    @State private var photo: Int?
    @State private var blurredPage: Int?
    @State private var goesOn: CheckedContinuation<Bool, Never>?
    @State private var showsFacts = false
    @State private var showsSigns = false
    @State private var leaves = false
    @State private var listening: (start: Double, clock: Sheet.Clock)?
    @State private var recorder: Recorder?
    @State private var isReady = false
    /// A bar that the page scrolls to.
    @State private var goal: Int?
    /// What the app corrected by itself, where it is not sure, and which of them is looked at.
    @State private var fixes = ScanFixes()
    @State private var names: [KnownPiece.Name] = []
    @State private var looked = 0
    @State private var correctsScans = Store.shared.settings.correctsScans
    /// The picture stands beside the notes, not above them: on its side, and upright.
    @AppStorage("editorBesideAcross") private var besideAcross = true
    @AppStorage("editorBesideUpright") private var besideUpright = false
    @State private var isAcross = false
    @State private var width = 1000.0
    private var isBeside: Bool { isAcross ? besideAcross : besideUpright }

    private struct Hold { let spot: Spot, before: Spot?; var isMoved = false }
    private final class Lines { var frames: [Int: CGRect] = [:] }
    private struct Moment { let sheet: Sheet, pick: Pick, cursor: Spot?, fixes: ScanFixes }

    private var odd: [Int] { sheet.bars.indices.filter { sheet.excess($0) != 0 && !(sheet.bars[$0].ticks != nil) || sheet.bars[$0].isRepaired } }
    private var isScan: Bool { picture != nil }

    var body: some View {
        NavigationStack {
            GeometryReader { area in
                VStack(spacing: 0) {
                    if let progress {
                        if let picture { Image(uiImage: picture).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: area.size.height * 0.6).accessibilityLabel("Picture") }
                        VStack(spacing: 16) {
                            // On the page itself: an alert that comes while the page still opens is lost.
                            if let blurredPage {
                                Text("Page \(blurredPage) is blurred").font(.title2)
                                Text("Its lines are too soft: notes, slurs and fingers would be read wrong. Hold the iPad still, straight above the page, until the lines are sharp.").multilineTextAlignment(.center).frame(maxWidth: 520)
                                HStack(spacing: 16) {
                                    Button("Take it again") { answer(false) }.buttonStyle(.main)
                                    Button("Read it as it is") { answer(true) }.buttonStyle(.tall)
                                }
                            } else {
                                Text("Reading the notes").font(.title2)
                                ProgressView(value: progress).frame(maxWidth: 420)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        if isScan { name }
                        notes(isBeside: isScan && isBeside)
                            .overlay(alignment: .bottom) {
                                // What the last tap did, or why it did nothing.
                                if let said { Text(said).padding(.horizontal, 16).padding(.vertical, 8).background(Color.card, in: .capsule).overlay { Capsule().stroke(Color.track) }.padding(.horizontal, 12).padding(.bottom, 8).allowsHitTesting(false).accessibilityIdentifier("Said") }
                            }
                        Divider()
                        tools.disabled(recorder != nil)
                    }
                }
                .onChange(of: area.size, initial: true) { (isAcross, width) = (area.size.width > area.size.height, area.size.width) }
            }
            .onPaper()
            .background { typed }
            .background { arrows }
            .navigationTitle(!sheet.title.isEmpty ? sheet.title : !draft.isNew ? draft.work.title : draft.work.isExercise == true ? "New exercise" : "New piece")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button("Cancel") { if before.isEmpty && !draft.isNew { close() } else { leaves = true } }
                        .confirmationDialog(draft.isNew ? "Leave without saving?" : "Leave without the changes?", isPresented: $leaves, titleVisibility: .visible) { Button("Leave", role: .destructive) { close() } }
                    Button("Undo", systemImage: "arrow.uturn.backward") { undo() }.disabled(before.isEmpty).keyboardShortcut("z")
                    Button("Redo", systemImage: "arrow.uturn.forward") { redo() }.disabled(after.isEmpty).keyboardShortcut("z", modifiers: [.command, .shift])
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if progress == nil {
                        Button("What the signs mean", systemImage: "info.circle") { showsSigns = true }
                        if isScan {
                            Button(isBeside ? "Picture above the notes" : "Picture beside the notes", systemImage: isBeside ? "rectangle.split.1x2" : "rectangle.split.2x1") { if isAcross { besideAcross.toggle() } else { besideUpright.toggle() } }
                        }
                        // An exercise has two buttons for its end, and needs their room.
                        if draft.work.isExercise == true { Button("Title, key, metre", systemImage: "character.cursor.ibeam") { showsFacts = true } } else { Button("Title, key, metre") { showsFacts = true } }
                        Button(listening == nil && recorder == nil ? "Listen" : "Stop", systemImage: listening == nil && recorder == nil ? "speaker.wave.2.fill" : "stop.fill") { recorder != nil ? stopRecording() : listening == nil ? listen() : hush() }
                        if draft.work.isExercise == true, draft.isNew, leave != nil { KeepButtons(isReady: hasNotes && recorder == nil) { confirm(starts: $0) } } else { Button("Done") { confirm() }.buttonStyle(.main).fixedSize().disabled(!hasNotes || recorder != nil) }
                    }
                }
            }
            .sheet(isPresented: $showsFacts) { Facts(sheet: sheet, bar: first?.bar ?? 0, follows: isScan) { new in Touched.name = "Title, key, metre"; edit { $0 = new } } }
            .sheet(isPresented: $showsSigns) { NavigationStack { SignsPage(showsWays: true).toolbar { Button("Done") { showsSigns = false } } }.presentationSizing(.page) }
            .alert("The picture was not read", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {
                Button("Write it by hand") {}
                Button("Cancel", role: .cancel) { close() }
            } message: { Text(problem ?? "") }
            .alert(entry.flatMap { NoteSign.named[$0.id]?.name } ?? "", isPresented: Binding { entry != nil } set: { if !$0 { entry = nil } }) {
                TextField(entry?.id == "tuplet" ? "11 : 8" : entry.flatMap { NoteSign.named[$0.id]?.text } ?? "", text: Binding { entry?.text ?? "" } set: { entry?.text = $0 })
                    // As they stand on the page: only names and tempo words begin with a large letter.
                    .textInputAutocapitalization(["tempo", "movement", "harmony", "rehearsal"].contains(entry?.id) ? .sentences : .never).autocorrectionDisabled()
                Button("Write") { Touched.name = "Write “\(entry?.text ?? "")”, \(entry?.id ?? "")"; write() }.keyboardShortcut(.defaultAction)
                Button("Cancel", role: .cancel) {}
            } message: { Text(entry.flatMap { own in NoteSign.named[own.id].map { $0.meaning + (own.id == "tuplet" ? "" : " Without a text it goes.") } } ?? "") }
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

    /// Title and composer of a page, as they were found; a tap offers the others that it may have.
    private var name: some View {
        Menu {
            ForEach(names.filter { $0.title != sheet.title || $0.composer != sheet.composer }, id: \.self) { own in Button([own.title, own.composer].filter { !$0.isEmpty }.joined(separator: ", ")) { Touched.name = "The piece's name"; edit { ($0.title, $0.composer) = (own.title, own.composer) } } }
            Button("Another name", systemImage: "square.and.pencil") { showsFacts = true }
        } label: {
            HStack(spacing: 6) {
                Text(sheet.title.isEmpty ? "Which piece is it?" : sheet.title).foregroundStyle(.primary)
                if !sheet.composer.isEmpty { Text(sheet.composer).foregroundStyle(.secondary) }
                Image(systemName: "chevron.down").font(.caption)
            }
            .lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, minHeight: 32).padding(.horizontal, 16)
        }
        .accessibilityIdentifier("Name of the piece")
    }

    private var hasNotes: Bool { sheet.bars.contains { $0.voices.contains { $0.events.contains { !$0.pitches.isEmpty } } } }

    private func open() async {
        guard !isReady else { return }
        isReady = true
        picture = draft.picture
        (sheet, fixes, names, photo) = (draft.work.sheet, draft.fixes, draft.names, draft.photo)
        if isScan { for bar in sheet.bars.indices { sheet.bars[bar].joinSigns() } }
        if let bars = draft.bars { (pick, goal) = (Pick(bars: bars), bars.lowerBound) }
        note("opens, \(draft.isNew ? "new" : "to change notes"), \(draft.work.source.rawValue), \(sheet.bars.count) bars\(draft.bars.map { ", chosen \(sheet.name($0))" } ?? "")\(picture == nil ? "" : ", with its picture")")
        if draft.work.source == .hand, draft.isNew { (keys, cursor) = (.write, Spot(bar: 0, voice: 0, event: 0, pitch: nil)) }
        midi.onKey = { key, down, time, _ in
            if let recorder { recorder.key(key, down, time) } else if down { press(key, time) }
        }
        guard draft.isNew, let picture else { return }
        // One that was read page after page has its notes already.
        if sheet.bars.isEmpty {
            progress = 0
            let pages = PhotoReader.pages(of: picture), count = pages.count
            self.picture = PhotoReader.joined(pages)
            do {
                let found = try await PhotoReader.read(count, from: picture.pageBoxes.isEmpty ? "a picture" : "the camera", keepsEmpty: true, blurred: { page in
                    await withCheckedContinuation { (answer: CheckedContinuation<Bool, Never>) in (blurredPage, goesOn) = (page, answer) }
                }) { page, share in
                    Task { @MainActor in if let now = progress { progress = max(now, (Double(page) + share) / Double(count)) } }
                    return true
                } page: { pages[$0] }
                (sheet, fixes, names, photo, self.picture) = (found.sheet, found.fixes, found.names, found.number, PhotoReader.joined(found.pages))
                if !found.empty.isEmpty { said = "No notes were found on page \(found.empty.map(String.init).joined(separator: ", "))." }
            } catch is CancellationError { return close() } catch {
                log.error("picture not read: \(error, privacy: .public)")
                problem = Self.nothingRead
                sheet.bars = [Sheet.Bar(clefs: [.treble, .bass], time: Sheet.Time(), sharps: 0)]
                (keys, cursor) = (.write, Spot(bar: 0, voice: 0, event: 0, pitch: nil))
            }
            progress = nil
        }
        if let picture = self.picture { Draft.keep(picture) }
        // The reading has them made; without the switch they wait.
        if !correctsScans { fixes.set(false, in: &sheet) }
    }

    private func answer(_ goes: Bool) {
        goesOn?.resume(returning: goes)
        (goesOn, blurredPage) = (nil, nil)
    }

    private func engrave() async {
        guard !sheet.bars.isEmpty else { return }
        let own = sheet.fitted, rows = picture.map { own.rows(in: $0.size) } ?? []
        let made = await Task.detached(priority: .userInitiated) { () -> Plate? in do { return try Plate(own, most: rows.isEmpty ? 4 : 8, empty: true, stops: Set(rows.map(\.bars.lowerBound))) } catch { log.error("editor, the page is not drawn: \(error), \((try? JSONEncoder().encode(own)).map { log.keep($0, "sheet.json") } ?? "not kept")"); return nil } }.value
        guard !Task.isCancelled, let made else { return }
        let lines = made.engraving.lines
        page = Page(plate: made, rows: rows.contains { $0.frame != nil } ? rows.map { row in Page.Row(frame: row.frame, lines: lines.indices.filter { row.bars.contains(lines[$0].lowerBound) }) } : lines.indices.map { Page.Row(frame: nil, lines: [$0]) })
    }

    /// The keys are free before the page below takes them.
    private func close(_ saved: Work? = nil, starts: Bool = false) {
        // The question about a blurred page is still open: its answer closes.
        if goesOn != nil { return answer(false) }
        hush()
        Draft.forget()
        midi.onKey = nil
        if let leave { leave(saved, starts) } else { dismiss() }
    }

    /// Only now something is saved.
    private func confirm(starts: Bool = false) {
        note("Confirm, \(sheet.bars.count) bars, \(before.count) steps")
        // Not in the sheet of the page, which is drawn once more while it closes, with what is chosen in it.
        var sheet = sheet
        // Bars that nothing was written into, at the end.
        while sheet.bars.count > 1, sheet.bars.last!.isBare { sheet.bars.removeLast() }
        var work = Pieces.shared[draft.work.id] ?? draft.work
        for bar in sheet.bars.indices { (sheet.bars[bar].isRepaired, sheet.bars[bar].repair) = (false, nil) }
        sheet.sortChords()
        work.take(sheet.fitted)
        // A passage by itself is practised from now on; a longer piece when its bars are chosen.
        if draft.isNew, work.excerpts.isEmpty, sheet.bars.count <= 8 || work.isExercise == true { work.excerpts = [Excerpt(id: "\(work.id)/1", bars: 0..<sheet.bars.count)] }
        work.photo = photo ?? work.photo
        Pieces.shared.save(work)
        if let photo {
            log.notice("photo \(photo): became the piece \(work.id), \(sheet.bars.count) bars")
        }
        if draft.isNew, let data = picture?.jpegData(compressionQuality: 0.8) { Pieces.shared.save(picture: data, of: work.id) }
        close(work, starts: starts)
    }

    // MARK: Changes

    /// One line for each step: by what, and what stood there and what came. For a piece from a photo with that photo's number.
    private func note(_ text: String) { log.notice("editor \(draft.work.id)\((photo ?? draft.work.photo).map { ", photo \($0)" } ?? ""): \(text)") }
    private func change(from old: Sheet, by name: String? = nil) { note("\(name ?? Touched.name): \(sheet.told(from: old))") }
    /// A button or a gesture that does nothing says why, on the page and in the log.
    private func refuse(_ text: String) {
        said = text
        note("\(Touched.name) did nothing, \(state): \(text)")
    }

    private func edit(_ change: (inout Sheet) throws -> Void) {
        var new = sheet
        do { try change(&new) } catch {
            return refuse((error as? Pick.Refusal)?.text ?? "\(error)")
        }
        take(new)
    }

    private func take(_ new: Sheet, pick chosen: Pick? = nil, saying text: String? = nil) {
        said = text
        guard new != sheet else { return note("\(Touched.name) changed nothing, \(state)\(text.map { ": " + $0 } ?? "")") }
        let old = sheet
        defer { change(from: old) }
        remember()
        fixes.follow(from: sheet, to: new)
        sheet = new
        if let chosen { pick = chosen }
        if let range = pick.bars, range.upperBound > sheet.bars.count { pick = Pick() }
        pick.notes = pick.notes.filter { sheet.event($0) != nil }
        if let cursor, sheet.event(cursor) == nil { self.cursor = nil }
    }

    private func remember() { (before, after) = ((before + [now]).suffix(200), []) }
    private var now: Moment { Moment(sheet: sheet, pick: pick, cursor: cursor, fixes: fixes) }
    private func restore(_ own: Moment) { (sheet, pick, cursor, fixes, said) = (own.sheet, own.pick, own.cursor, own.fixes, nil) }

    private func undo() {
        guard let last = before.popLast() else { return }
        after.append(now)
        let old = sheet
        restore(last)
        change(from: old, by: "Undo")
    }

    private func redo() {
        guard let next = after.popLast() else { return }
        before.append(now)
        let old = sheet
        restore(next)
        change(from: old, by: "Redo")
    }

    /// What the tools change: all that is chosen, or while the keys write on the note written last.
    private var target: Pick { keys == .write ? Pick(Set([cursor.flatMap { sheet.written(before: $0) }].compactMap { $0 })) : pick }
    /// The first note of it.
    private var first: Spot? {
        let own = keys == .write ? cursor : sheet.chosen(pick, rests: true).first?.spot ?? pick.bars.map { Spot(bar: $0.lowerBound, voice: 0, event: 0, pitch: nil) }
        return own.flatMap { sheet.bars.indices.contains($0.bar) ? $0 : nil }
    }

    /// One tap on a sign. One that goes from note to note asks for its end where a single note is chosen.
    private func put(_ id: String) {
        // The same sign once more: no end is asked for.
        if span?.id == id {
            (span, said) = (nil, nil)
            return note("\(Touched.name) no longer waits")
        }
        if keys == .change, ["slur", "crescendo", "diminuendo", "pedal"].contains(id), pick.bars == nil, pick.notes.count == 1, span == nil, !sheet.has(id, pick), let from = pick.notes.first {
            (span, said) = ((id, from), "Tap the note where it ends.")
            return note("\(Touched.name) waits for the note where it ends, \(state)")
        }
        span = nil
        guard isScan, let sign = ["treble": "G", "bass": "F"][id], let picture else { return put(id, rereads: false) }
        // Whether the notes move with the clef stands in the picture; one that holds there already changes nothing.
        var other = sheet
        if (try? other.put(id, on: target)) != nil, other == sheet { return refuse("It is the \(id) clef there already.") }
        let own = sheet, on = target
        Task {
            let keeps = await Task.detached(priority: .userInitiated) { own.keepsPlaces(on, under: sign, in: picture.size, picture: picture.cgImage) }.value ?? true
            if sheet == own, target == on { put(id, rereads: keeps, saying: keeps ? " The notes keep their places." : " The notes keep their keys.") }
        }
    }

    private func put(_ id: String, rereads: Bool, saying more: String = "") {
        var new = sheet
        do {
            let out = try new.put(id, on: target, rereads: rereads, onwards: isScan && keys == .change)
            take(new, pick: keys == .change ? out.choice : nil, saying: out.text.map { $0 + more })
        } catch { refuse((error as? Pick.Refusal)?.text ?? "\(error)") }
    }

    /// A finger for the chosen note, and on to the next one; of several chosen notes one after the other.
    private func put(finger: Int) {
        if let spot = joined {
            joined = nil
            guard finger > 0 else { return }
            return edit { $0.changeNotes(Pick([spot])) { $1.finger = ($1.finger.map { $0 + "-" } ?? "") + "\(finger)" } }
        }
        let all = sheet.chosen(target).flatMap { own in sheet.event(own.spot)!.pitches.indices.filter { own.pitches?.contains($0) ?? true }.map { Spot(bar: own.spot.bar, voice: own.spot.voice, event: own.spot.event, pitch: $0) } }
        guard !all.isEmpty else { return refuse("Choose notes first.") }
        let spot = all[min(fingered, all.count - 1)]
        lately = finger == 0 ? nil : spot
        var new = sheet
        new.changeNotes(Pick([spot])) { $1.finger = finger == 0 || $1.finger == "\(finger)" && all.count == 1 ? nil : "\(finger)" }
        let done = fingered + 1
        if all.count == 1 {
            take(new, pick: finger == 0 || keys == .write ? nil : next(after: spot).map { Pick([$0]) }, saying: keys == .write ? nil : "Type the fingers one after the other.")
        } else { take(new, saying: done < all.count ? "Finger \(done + 1) of \(all.count)" : "All \(all.count) fingers are there."); fingered = done % all.count }
    }

    /// One finger after the other on the key that has got one: the next one goes there, too.
    private func join() {
        guard joined == nil, let lately, sheet.event(lately) != nil else { return joined = nil }
        (joined, said) = (lately, "The next finger takes over the same key.")
    }

    /// The next note of a chord, or of the voice.
    private func next(after spot: Spot) -> Spot? {
        if let pitch = spot.pitch, let event = sheet.event(spot), pitch + 1 < event.pitches.count { return Spot(bar: spot.bar, voice: spot.voice, event: spot.event, pitch: pitch + 1) }
        return sheet.follower(spot).map { Spot(bar: $0.bar, voice: $0.voice, event: $0.event, pitch: 0) }
    }

    private func tuplet(_ actual: Int, _ normal: Int) { if keys == .write { (length.actual, length.normal) = (actual, normal) } else { let on = pick; edit { $0.tuplet(actual, normal, on: on) } } }

    private func write() {
        guard let entry else { return }
        let text = entry.text.trimmingCharacters(in: .whitespaces)
        if entry.id == "tuplet" {
            let own = text.split { !$0.isNumber }.compactMap { Int($0) }
            guard own.count == 2, own.allSatisfy((1...64).contains) else { return refuse("Two numbers from 1 to 64, such as 11 : 8.") }
            return tuplet(own[0], own[1])
        }
        if entry.id == "metronome" {
            let time = sheet.time(at: first?.bar ?? 0), number = Int(text.filter(\.isNumber)) ?? 0
            guard text.isEmpty || (10...400).contains(number) else { return refuse("A number from 10 to 400.") }
            edit { try $0.write("metronome", text.isEmpty ? "" : Piece.isCompound(time.beats, time.unit) ? time.unit == 8 ? "quarter." : "eighth." : time.unit == 2 ? "half" : "quarter", max(1, number), on: target) }
        } else { edit { try $0.write(entry.id, text, on: target) } }
    }

    /// Fingers and the delete key of a keyboard with letters: buttons that nobody sees.
    private var typed: some View {
        Group {
            ForEach(0...5, id: \.self) { finger in Button("") { Touched.name = "Typed \(finger)"; put(finger: finger) }.keyboardShortcut(KeyEquivalent(Character("\(finger)")), modifiers: []) }
            Button("") { Touched.name = "Typed -"; join() }.keyboardShortcut("-", modifiers: [])
            Button("") { Touched.name = "Delete key"; delete() }.keyboardShortcut(.delete, modifiers: [])
        }
        .opacity(0).allowsHitTesting(false).accessibilityHidden(true).disabled(progress != nil || recorder != nil)
    }

    private var arrows: some View {
        ArrowKeys(isOn: progress == nil && recorder == nil && entry == nil && !showsFacts && !showsSigns) { key in
            switch key {
            case UIKeyCommand.inputRightArrow: go(1)
            case UIKeyCommand.inputLeftArrow: go(-1)
            case UIKeyCommand.inputUpArrow: Touched.name = "Arrow up"; move(1)
            default: Touched.name = "Arrow down"; move(-1)
            }
        }
    }

    /// To the note after or before the chosen one in its voice.
    private func go(_ way: Int) {
        guard keys == .change, let own = sheet.chosen(pick, rests: true).first else { return }
        let all = sheet.chosen(Pick(bars: 0..<sheet.bars.count), rests: true).filter { $0.spot.voice == own.spot.voice }.map(\.spot)
        guard let at = all.firstIndex(of: own.spot), all.indices.contains(at + way) else { return }
        (pick, fingered, goal, said) = (Pick([all[at + way]]), 0, all[at + way].bar, nil)
    }

    /// Keys within 0.15 s of the first one are one chord.
    private func press(_ key: Int, _ time: Double) {
        guard !showsFacts, progress == nil, let place = keys == .write ? cursor : sheet.chosen(pick, rests: true).first.map({ own in Spot(bar: own.spot.bar, voice: own.spot.voice, event: own.spot.event, pitch: own.pitches?.count == 1 ? own.pitches!.first : nil) }) else { return }
        if var open = chord, time - open.time < 0.15 {
            open.keys.insert(key)
            chord = open
        } else { chord = ([key], time, place, sheet) }
        guard let open = chord else { return }
        defer { change(from: open.sheet, by: "Piano keys \(open.keys.sorted().map(String.init).joined(separator: " "))") }
        let isMore = open.keys.count > 1
        if !isMore { remember() }
        said = nil
        if keys == .change {
            if isMore { sheet = open.sheet }
            sheet.set(open.spot, keys: Array(open.keys), length: length)
        } else {
            var new = open.sheet
            let sharps = new.sharps(at: open.spot.bar), next = new.write(open.keys.sorted().map { Sheet.Pitch(key: $0, sharps: sharps) }, length, at: open.spot)
            (sheet, cursor, goal) = (new, next, next.bar)
        }
    }

    private func move(_ steps: Int) { let on = target; edit { try $0.move(on, steps: steps) } }

    // MARK: The picture and the notes

    private func notes(isBeside: Bool) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: isBeside ? 10 : 18) {
                    if let page { ForEach(page.rows.indices, id: \.self) { number in row(page, page.rows[number], isBeside).id(number) } }
                }
                .padding(12)
                .choosesBars(Binding { keys == .change ? pick.bars : nil } set: { choose($0) }, places, name: { sheet.name($0..<$0 + 1).capitalizedFirst }, other: hold)
            }
            .clipped()
            .onChange(of: [goal ?? -1, page == nil ? 0 : 1]) {
                guard let bar = goal, let page, let row = page.rows.firstIndex(where: { $0.lines.contains { page.plate.engraving.lines[$0].contains(bar) } }) else { return }
                withAnimation(Store.shared.settings.moving) { scroll.scrollTo(row, anchor: .center) }
                goal = nil
            }
            // The line of a chosen note is seen whole, with its picture.
            .onChange(of: pick) { log.detail("editor: chosen \(pick.isEmpty ? "nothing" : "\(state)\(first.flatMap { sheet.event($0)?.name }.map { ", first \($0)" } ?? "")")") }
            .onChange(of: first?.bar) {
                guard goal == nil, holding == nil, let bar = first?.bar, let page, let row = page.rows.firstIndex(where: { $0.lines.contains { page.plate.engraving.lines[$0].contains(bar) } }) else { return }
                withAnimation(Store.shared.settings.moving) { scroll.scrollTo(row) }
            }
        }
    }

    @ViewBuilder private func row(_ page: Page, _ row: Page.Row, _ isBeside: Bool) -> some View {
        let reading = VStack(spacing: 6) { ForEach(row.lines, id: \.self) { line(page.plate, $0) } }
        if let frame = row.frame, let image = picture?.cgImage {
            let bars = row.lines.first.flatMap { first in row.lines.last.map { page.plate.engraving.lines[first].lowerBound..<page.plate.engraving.lines[$0].upperBound } } ?? 0..<0
            let own = (keys == .write ? Pick(Set([cursor].compactMap { $0 })) : pick), spots = sheet.chosen(own, rests: true).filter { bars.contains($0.spot.bar) }.compactMap { sheet.event($0.spot)?.spot }
            let ground = own.bars == nil || spots.isEmpty ? nil : spots.reduce(CGRect(origin: spots[0], size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }.insetBy(dx: -0.012 * frame.width, dy: -0.012 * frame.width).intersection(frame)
            let scan = ScanLine(picture: image, frame: frame, marks: own.bars == nil ? spots : [], ground: ground) { place in
                if let spot = sheet.spot(near: place, within: 0.05 * frame.width, in: bars) { tap(spot, spot.bar) }
            }
            if isBeside {
                HStack(spacing: 10) {
                    scan.frame(maxWidth: .infinity)
                    reading.frame(maxWidth: .infinity)
                }
            } else { VStack(spacing: 4) { scan; reading } }
        } else { reading }
    }

    private func line(_ plate: Plate, _ number: Int) -> some View {
        let own = sheetLine(plate, number)
        return VStack(spacing: 0) {
            SwingMarks(plate.engraving.piece, plate.engraving.piece.lines[number], width: SheetLine.width - Drawing.margin)
            SheetLine.Numbers(line: own, chosen: keys == .change ? pick.bars : nil, name: { sheet.number($0) }) { choose(.tapped($0, pick.bars)) }
            own.stands(in: places).overlay { spoken(plate, number) }.onGeometryChange(for: CGRect.self) { $0.frame(in: .named(BarPlaces.space)) } action: { lines.frames[number] = $0 }
        }
    }

    /// Each note by its name and place, for those who do not see the page.
    private func spoken(_ plate: Plate, _ number: Int) -> some View {
        let line = plate.engraving.piece.lines[number], heads = Dictionary(line.heads.map { (plate.engraving.spots[$0.note].place, $0) }) { a, _ in a }.sorted { $0.key < $1.key }
        return GeometryReader { area in
            let scale = area.size.width / SheetLine.width
            ForEach(heads, id: \.key) { place, head in
                if let event = sheet.event(place.spot) {
                    let staff = sheet.bars[place.bar].voices[place.voice].staff, voice = sheet.lane(place.bar, place.voice).number
                    Color.clear.frame(width: 16, height: 16).accessibilityElement()
                        .accessibilityLabel("\(event.name), \(sheet.name(place.bar..<place.bar + 1)), \(staff == 0 ? "right" : "left") hand\(voice > 0 ? ", voice \(voice + 1)" : ""), \(place.event + 1)")
                        .offset(x: (Double(head.x) + 0.6 * Drawing.space + Drawing.margin) * scale - 8, y: Double(head.y) * scale - 8)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func sheetLine(_ plate: Plate, _ number: Int) -> SheetLine {
        let moves: ((Date) -> Double?)? = listening == nil && recorder == nil ? nil : position
        let handle: Engraving.Spot? = keys == .change && pick.bars == nil && pick.notes.count == 1 && !adds && span == nil ? pick.notes.first : nil
        return SheetLine(plate: plate, number: number, tint: tint, chosen: marked(plate), position: moves, tap: { spot, bar in tap(spot, bar) }, fillsRests: keys == .write, handle: handle, drag: drag)
    }

    /// A finger that rests on a note chooses from there to where it goes; without moving, from the note that was chosen before. Elsewhere it chooses bars.
    private func hold(_ point: CGPoint, _ phase: Pull.Phase) -> Bool {
        func far(_ frame: CGRect) -> Double { max(0, frame.minY - point.y, point.y - frame.maxY) }
        guard keys == .change, let page, let place = lines.frames.filter({ page.plate.engraving.lines.indices.contains($0.key) }).min(by: { far($0.value) < far($1.value) }) else { return false }
        let at = CGPoint(x: point.x - place.value.minX, y: point.y - place.value.minY)
        let line = sheetLine(page.plate, place.key), hit = line.hit(at, width: place.value.width, reach: phase == .began ? 2.5 : 12)
        switch phase {
        case .began:
            // A note that is being moved keeps the finger.
            if dragged != nil { return true }
            // In a chosen bar only right on a note: beside it the bars are meant.
            guard place.value.contains(point), let spot = pick.bars?.contains(hit.bar) == true ? line.hit(at, width: place.value.width, reach: 1.2).spot : hit.spot else { return false }
            (said, fingered, span) = (nil, 0, nil)
            holding = Hold(spot: spot, before: pick.bars == nil && pick.notes.count == 1 ? pick.notes.first : nil)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            pick = Pick([spot])
        case .moved: if let own = holding, let to = hit.spot, to != own.spot { holding?.isMoved = true; pick = sheet.choice(from: own.spot, to: to) }
        case .ended:
            if let own = holding, !own.isMoved, let from = own.before, from.place != own.spot.place { pick = sheet.choice(from: from, to: own.spot) }
            (holding, earlier) = (nil, nil)
        }
        return true
    }

    private func marked(_ plate: Plate) -> Set<Int> {
        let all = keys == .write ? Pick(Set([cursor].compactMap { $0 })) : pick
        if all.isEmpty { return [] }
        if all.bars != nil {
            let own = Set(sheet.chosen(all).map(\.spot))
            return Set(plate.engraving.spots.indices.filter { let spot = plate.engraving.spots[$0]; return own.contains(Spot(bar: spot.bar, voice: spot.voice, event: spot.event, pitch: nil)) })
        }
        return Set(plate.engraving.spots.indices.filter { let spot = plate.engraving.spots[$0]; return all.notes.contains(spot) || all.notes.contains(Spot(bar: spot.bar, voice: spot.voice, event: spot.event, pitch: nil)) })
    }

    private func tint(_ bar: Int) -> Color? {
        guard sheet.bars.indices.contains(bar) else { return nil }
        if sheet.excess(bar) != 0 && sheet.bars[bar].ticks == nil || page?.plate.engraving.missing.contains(bar) == true { return .bad.opacity(0.22) }
        if sheet.bars[bar].isRepaired || fixes.items.contains(where: { $0.isDoubt && !$0.isMade && $0.change.bars.contains(bar) }) { return .fair.opacity(0.22) }
        if fixes.items.contains(where: { $0.isMade && $0.change.bars.contains(bar) }) { return .good.opacity(0.2) }
        return pick.bars?.contains(bar) == true || keys == .write && bar == cursor?.bar ? Color.track.opacity(0.4) : nil
    }

    /// One note; the same once more: its whole chord. With "Several" each tap adds, or takes away. Beside the notes: the bar.
    private func tap(_ spot: Spot?, _ bar: Int) {
        (said, fingered) = (nil, 0)
        if keys == .write { if let spot { cursor = spot }; return }
        guard let spot else { return choose(.tapped(bar, pick.bars)) }
        if let span {
            pick = sheet.choice(from: span.from, to: spot)
            self.span = nil
            Touched.name = "\(NoteSign.named[span.id]?.name ?? span.id) up to a tapped note"
            return put(span.id)
        }
        if adds {
            var own = pick.bars == nil ? pick.notes : Set(sheet.chosen(pick).map(\.spot))
            if own.remove(spot) == nil { own.insert(spot) }
            pick = Pick(own)
        } else if pick.notes == [spot], spot.pitch != nil { pick = Pick([Spot(bar: spot.bar, voice: spot.voice, event: spot.event, pitch: nil)]) } else {
            earlier = pick.bars == nil && pick.notes.count == 1 ? pick.notes.first : nil
            pick = Pick([spot])
        }
    }

    /// Whole bars, of the hand that was last asked for; none: nothing is chosen.
    private func choose(_ bars: Range<Int>?) {
        if keys == .write { keys = .change }
        (said, fingered, span, earlier) = (nil, 0, nil, nil)
        pick = bars.map { Pick(bars: $0, hand: hand) } ?? Pick()
    }

    @State private var dragged: (spot: Spot, sheet: Sheet)?
    private func drag(_ spot: Spot, _ steps: Int, _ ends: Bool) {
        guard holding == nil || dragged != nil else { return }
        if dragged == nil {
            dragged = (spot, sheet)
            if keys == .write { cursor = spot } else if !pick.notes.contains(spot) { pick = Pick([spot]) }
        }
        guard let start = dragged else { return }
        var new = start.sheet
        if steps != 0 { new.move(start.spot, steps: steps) }
        if ends {
            sheet = start.sheet
            Touched.name = "Dragged by \(steps) steps"
            take(new)
            dragged = nil
        } else { sheet = new }
    }

    // MARK: The tools

    private var tools: some View {
        VStack(spacing: 8) {
            if isScan, draft.isNew { corrected }
            // What stands at the chosen place goes between the state and its buttons where all of it has room there, else in a row of its own: no name is cut off or
            // hidden by a button. Upright that row is always there, so that the buttons above it stay in place.
            if width < 1100 { status(false); here } else if standing.isEmpty { status(false) } else { ViewThatFits(in: .horizontal) { status(true); VStack(spacing: 8) { status(false); here } } }
            // What is put in or taken out most often stands here in any case.
            if width < 700 { LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 6)], spacing: 6) { most } } else { HStack(spacing: 6) { most } }
            Sideways(isOn: width < 700) {
                ForEach(NoteSign.Group.allCases, id: \.self) { own in
                    Button { group = group == own ? nil : own } label: {
                        Text(own.rawValue).font(.callout.weight(group == own ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, width < 700 ? 12 : 0).frame(maxWidth: .infinity, minHeight: 34).background(group == own ? Color.button : Color.track.opacity(0.4), in: .capsule).contentShape(.capsule)
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(group == own ? .isSelected : [])
                }
            }
            if group == .keys { keyboard } else if let group { LazyVGrid(columns: [GridItem(.adaptive(minimum: group == .order || group == .words || group == .bars ? 82 : 46), spacing: 6)], spacing: 6) { buttons(group) }.id(group).frame(minHeight: isAcross ? 44 : 94, alignment: .top) }
        }
        .font(.title3)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color.card)
    }

    @ViewBuilder private var most: some View {
        signs(quick)
        SignButton("Delete", image: "trash") { delete() }.disabled(first == nil)
    }

    /// What is chosen, and what can be done with it as a whole; with the names of what stands there, if they are to be in the same row.
    @ViewBuilder private func status(_ isWhole: Bool) -> some View {
        let words = Text(state).accessibilityIdentifier("State"), buttons = HStack(spacing: 8) { asWhole }
        if isWhole {
            HStack(spacing: 8) { words.lineLimit(1); things; Spacer(minLength: 0); buttons }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { words.lineLimit(2).frame(minWidth: 150, idealWidth: 150, maxWidth: .infinity, alignment: .leading); buttons }
                VStack(alignment: .leading, spacing: 8) { words.lineLimit(2); ScrollView(.horizontal, showsIndicators: false) { buttons } }
            }
        }
    }
    @ViewBuilder private var asWhole: some View {
        if let bar = first?.bar, sheet.bars[bar].ticks == nil, sheet.excess(bar) != 0 { Button("Make it fit") { Touched.name = "Make it fit"; var new = sheet; let done = new.fit(bar); take(new, saying: done ?? "Nothing fits by itself: please compare with the page.") }.buttonStyle(.tall).fixedSize() }
        if keys == .change, pick.bars != nil {
            Picker("Hands", nil, selection: Binding { pick.hand } set: { (hand, pick.hand) = ($0, $0) }) {
                Text("Both").tag(2)
                Text("Right").tag(0)
                Text("Left").tag(1)
            }
            .pickerStyle(.segmented).fixedSize()
        } else if keys == .change, pick.bars == nil, let first, sheet.event(first)?.isGrace == true {
            // Before the way up to it, for which there is the finger that rests and draws, too.
            Toggle("Stroke at all small notes", nil, isOn: Binding { sheet.hasStrokes } set: { on in Touched.name = "Stroke at all small notes"; edit { $0.stroke(on) } }).toggleStyle(.button).buttonStyle(.bordered).fixedSize()
        } else if keys == .change, let earlier, pick.notes.count == 1, let own = pick.notes.first, own.place != earlier.place {
            Button("Choose up to here") { (pick, self.earlier) = (sheet.choice(from: earlier, to: own), nil) }.buttonStyle(.tall).fixedSize()
        } else if keys == .change, !pick.isEmpty { Button("All like this") { (pick, fingered) = (sheet.alike(pick), 0) }.buttonStyle(.tall).fixedSize() }
        if keys == .change { Toggle("Several", nil, isOn: $adds).toggleStyle(.button).buttonStyle(.bordered).fixedSize() }
        if !odd.isEmpty { Button { goToOdd() } label: { Label("\(odd.count) to look at", systemImage: "arrow.right").lineLimit(1) }.buttonStyle(.tall).fixedSize().accessibilityLabel("Next bar to look at") }
    }

    /// For notes, and for bars.
    private var quick: [String] {
        keys == .change && pick.bars != nil ? ["repeat", "repeat-begin", "repeat-end", "ending-1", "ending-2", "light-light", "light-heavy", "movement", "tempo", "words", "8va", "8vb"]
            : ["slur", "tie", "grace-short", "trill-mark", "arpeggiate", "8va", "8vb", "crescendo", "diminuendo", "flat", "natural", "sharp", "words"]
    }
    /// The words that stand most often in the scores of the most listed pieces (work/repertoire, signs.json), the most frequent first.
    private static let frequent = ["cresc.", "dim.", "rit.", "a tempo", "dolce", "legato", "simile", "m.d.", "m.s.", "sempre", "sotto voce", "con forza", "una corda", "tre corde", "stretto", "sempre legato", "espressivo", "legatissimo", "leggiero", "sostenuto"]
    private static let written = ["loudness": "mfp…", "ending": "⌈3.…", "words": "Words…", "tempo": "Tempo…", "metronome": "♩ =…", "harmony": "Chord…", "rehearsal": "Letter…", "movement": "Name…"]
    private var standing: [Standing] { keys == .change ? sheet.standing(pick) : [] }

    /// What stands at the chosen place: a tap takes it away, each thing by itself.
    private var here: some View { ScrollView(.horizontal, showsIndicators: false) { things }.frame(height: 40) }
    private var things: some View {
        HStack(spacing: 6) {
            ForEach(standing) { own in
                Button { let on = pick; Touched.name = "Take away “\(own.name)”"; edit { $0.take(away: own, of: on) } } label: { Label(own.name, systemImage: "xmark").labelStyle(Crossed()) }.buttonStyle(.plain).accessibilityLabel("Take away: \(own.name)")
            }
        }
        .fixedSize()
    }
    /// A row that goes sideways where it is too narrow.
    private struct Sideways<Content: View>: View {
        let isOn: Bool
        @ViewBuilder let content: Content
        var body: some View { if isOn { ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 6) { content } } } else { HStack(spacing: 6) { content } } }
    }
    private struct Crossed: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 6) { configuration.title.lineLimit(1); configuration.icon.font(.footnote.bold()).foregroundStyle(.secondary) }.font(.callout).padding(.horizontal, 12).frame(minHeight: 40).background(Color.button.opacity(0.55), in: .capsule).contentShape(.capsule)
        }
    }

    /// What the keys of the piano do.
    private var keyboard: some View {
        (width < 700 ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))) {
            Picker("Keys", nil, selection: $keys) { ForEach(Keys.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).fixedSize()
                .onChange(of: keys) { if keys == .write { cursor = sheet.chosen(pick, rests: true).first?.spot ?? Spot(bar: sheet.bars.count - 1, voice: 0, event: 0, pitch: nil) } else { pick = Pick(Set([cursor].compactMap { $0 })) } }
            Button("Play it in time", systemImage: "record.circle") { record() }.buttonStyle(.tall).disabled(midi.connected == nil)
        }
        .frame(maxWidth: .infinity, minHeight: isAcross ? 44 : 94, alignment: .topLeading)
    }

    private func signs(_ ids: [String]) -> some View {
        let on = target
        return ForEach(ids, id: \.self) { id in
            // Without its dots in the row of narrow buttons, where the letters would shrink below 13 points.
            if let text = Self.written[id] { SignButton(NoteSign.named[id]!.name, text: ids == quick ? text.replacingOccurrences(of: "…", with: "") : text) { entry = Entry(id: id, text: written(id)) } } else { SignButton(NoteSign.named[id]!, isOn: !on.isEmpty && sheet.has(id, on)) { put(id) } }
        }
    }

    @ViewBuilder private func buttons(_ group: NoteSign.Group) -> some View {
        let rest = NoteSign.group(group).map(\.id).filter { !quick.contains($0) }
        switch group {
        case .notes: lengths
        case .octaves:
            signs(rest)
        case .fingers:
            ForEach(1...5, id: \.self) { finger in SignButton(NoteSign.named["finger-\(finger)"]!, isOn: !target.isEmpty && sheet.has("finger-\(finger)", target)) { put(finger: finger) } }
            SignButton("Change of finger", text: "4 – 5", isOn: joined != nil) { join() }
            SignButton("No finger", text: "none") { put(finger: 0) }
        case .words:
            signs(rest)
            ForEach(Self.frequent, id: \.self) { word in SignButton(word, text: word) { let on = target; edit { try $0.write("words", word, on: on) } }.disabled(first == nil) }
        case .bars: bars
        case .keys: EmptyView()
        default: signs(rest)
        }
    }

    /// The word that stands there already.
    private func written(_ id: String) -> String {
        if id == "ending" { return sheet.bars(of: target).flatMap { sheet.bars[$0.lowerBound].ending } ?? "" }
        if id == "loudness" { return sheet.standing(target).lazy.compactMap { if case .sign(let bar, let place) = $0.what { sheet.bars[bar].signs![place] } else { nil } }.first { $0.isLoudness }?.name ?? "" }
        guard let own = sheet.chosen(target, rests: true).first ?? nil, let sign = sheet.bars[own.spot.bar].signs?.first(where: { $0.name == id && $0.tick == sheet.place(own.start).tick }) else { return "" }
        return id == "metronome" ? "\(sign.number)" : sign.text ?? ""
    }

    @ViewBuilder private var lengths: some View {
        let on = target, events = sheet.chosen(on, rests: true).compactMap { sheet.event($0.spot) }
        let all: ((Sheet.Event) -> Bool) -> Bool = { test in !events.isEmpty && events.allSatisfy(test) }
        ForEach(Array(zip([1, 2, 4, 8, 16, 32], ["Whole", "Half", "Quarter", "Eighth", "Sixteenth", "Thirty-second"])), id: \.0) { type, name in
            SignButton(name, glyphs: [[1: 0xECA2, 2: 0xECA3, 4: 0xECA5, 8: 0xECA7, 16: 0xECA9, 32: 0xECAB][type]!], isOn: keys == .write ? length.type == type : all { $0.length.type == type }) { setLength { $0 = Sheet.Length(type: type, dots: $0.type == 0 ? 0 : $0.dots, actual: $0.actual, normal: $0.normal) } }
        }
        SignButton("Dot", glyphs: [0xECB7], isOn: keys == .write ? length.dots > 0 : all { $0.length.dots > 0 }) { let isOn = keys == .write ? length.dots > 0 : all { $0.length.dots > 0 }; setLength { $0.dots = isOn ? 0 : 1 } }
        SignButton("Triplet", text: "3", isOn: keys == .write ? length.isTuplet : all { $0.length.isTuplet }) {
            if keys == .write { length = Sheet.Length(type: length.type, dots: length.dots, actual: length.isTuplet ? 1 : 3, normal: length.isTuplet ? 1 : 2) } else if on.bars == nil, on.notes.count == 1, let spot = first { edit { $0.triplet(spot) } } else { edit { $0.tuplet(3, 2, on: on) } }
        }
        Menu {
            ForEach([(2, 3), (4, 3), (5, 4), (6, 4), (7, 4), (7, 8), (9, 8), (10, 8), (11, 8), (13, 8)], id: \.0.hashValue) { actual, normal in
                Button("\(actual) in the time of \(normal)") { Touched.name = "Tuplet \(actual) : \(normal)"; tuplet(actual, normal) }
            }
            Button("Other numbers") { entry = Entry(id: "tuplet") }
        } label: { Text("5 : 4").font(.callout).frame(maxWidth: .infinity, minHeight: 44).background(Color.paper, in: .rect(cornerRadius: 8)).foregroundStyle(Color.primary) }
            .accessibilityLabel("Tuplet")
        SignButton("Rest", glyphs: [0xE4E5], isOn: keys == .change && all { $0.pitches.isEmpty }) { rest() }
        SignButton("Higher", image: "arrow.up") { move(1) }
        SignButton("Lower", image: "arrow.down") { move(-1) }
        SignButton("Octave higher", image: "arrow.up.to.line") { move(7) }
        SignButton("Octave lower", image: "arrow.down.to.line") { move(-7) }
        signs(["join", "separate", "double-sharp", "flat-flat", "treble", "bass"])
        SignButton("Earlier", image: "arrow.left") { shift(false) }
        SignButton("Later", image: "arrow.right") { shift(true) }
        SignButton("Note above it", text: "+ note") { var chosen = on; var new = sheet; chosen = new.addNotes(on); take(new, pick: keys == .change ? chosen : nil) }
        SignButton("Note after it", image: "plus") {
            guard let own = keys == .write ? cursor : first else { return refuse("Choose a note first.") }
            var new = sheet
            let next = new.insert(after: own)
            take(new, pick: Pick([next]))
            if keys == .write { cursor = next }
        }
        SignButton("Other hand", text: "Hand", isOn: all { $0.pitches.first?.isAcross == true }) { let isOn = all { $0.pitches.first?.isAcross == true }; edit { $0.changeNotes(on) { $1.isAcross = !isOn } } }
    }

    @ViewBuilder private var bars: some View {
        let range = sheet.bars(of: keys == .write ? Pick(Set([cursor].compactMap { $0 })) : pick), last = (range?.upperBound ?? sheet.bars.count) - 1
        SignButton("Delete the bar", text: range.map { $0.count > 1 ? "Delete \($0.count) bars" : "Delete the bar" } ?? "Delete the bar") { if let range { edit { try $0.deleteBars(range) }; pick = Pick() } }.disabled(range == nil)
        SignButton("The piece begins here", text: "Begins here") { if let range, range.lowerBound > 0 { edit { try $0.deleteBars(0..<range.lowerBound) }; pick = Pick() } }.disabled(range?.lowerBound ?? 0 == 0)
        SignButton("The piece ends here", text: "Ends here") { if let range { edit { try $0.deleteBars(range.upperBound..<$0.bars.count) } } }.disabled(range == nil || last + 1 == sheet.bars.count)
        SignButton("Add a bar after it", text: "Bar after it") { edit { $0.insertBar(after: last) } }
        SignButton("Add another voice for the right hand", text: "Voice, right") { voice(0, last) }
        SignButton("Add another voice for the left hand", text: "Voice, left") { voice(1, last) }
    }

    private func voice(_ staff: Int, _ bar: Int) {
        edit { $0.bars[bar].voices.append(Sheet.Voice(staff: staff, events: [Sheet.Event(length: Sheet.Length(type: 0))])) }
        pick = Pick([Spot(bar: bar, voice: sheet.bars[bar].voices.count - 1, event: 0, pitch: nil)])
    }

    /// The switch, and what the app did by itself: each change by itself can be looked at and taken back.
    private var corrected: some View {
        let shown = fixes.items.indices.filter { fixes.items[$0].isDoubt || correctsScans }, now = shown.isEmpty ? nil : shown[min(looked, shown.count - 1)]
        let row = width < 1100 ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))
        return row {
            HStack(spacing: 10) {
                Toggle(NoteSign.fixing.name, nil, isOn: Binding { correctsScans } set: { on in
                    let old = sheet
                    remember()
                    (correctsScans, looked) = (on, 0)
                    fixes.set(on, in: &sheet)
                    change(from: old, by: "The app's own corrections \(on ? "on" : "off")")
                    Store.shared.settings.correctsScans = on
                }).font(.callout).fixedSize(horizontal: width >= 500, vertical: true)
                AboutSwitch(text: NoteSign.fixing.text)
            }
            if let now {
                let item = fixes.items[now]
                let words = Text(item.words(in: sheet) + (item.isMade || item.isDoubt ? "" : " Taken back.")).font(.callout).lineLimit(2).minimumScaleFactor(0.7).accessibilityIdentifier("Change")
                let buttons = HStack(spacing: 10) {
                    // A doubt about a whole bar is only a place to look at.
                    if !item.change.notes.isEmpty || item.change.swap != nil {
                        Button(item.isMade ? "Take back" : item.isDoubt ? "Correct it" : "Make it again") {
                            let old = sheet
                            remember()
                            fixes.toggle(now, in: &sheet)
                            change(from: old, by: "\(item.isMade ? "Take back" : "Correct it") “\(item.words(in: sheet))”")
                            look(item.change)
                        }
                        .buttonStyle(.tall).fixedSize()
                    }
                    if item.isDoubt, !item.isMade {
                        Button("It is right") {
                            remember()
                            fixes.leave(now)
                            note("It is right: “\(item.words(in: sheet))”")
                        }
                        .buttonStyle(.tall).fixedSize()
                    }
                    Button { looked = (min(looked, shown.count - 1) + 1) % shown.count; look(fixes.items[shown[looked]].change) } label: { Label("\(min(looked, shown.count - 1) + 1) of \(shown.count)", systemImage: "chevron.right") }.buttonStyle(.tall).fixedSize().accessibilityLabel("Next change")
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { words.frame(minWidth: 150, idealWidth: 150, maxWidth: .infinity, alignment: .leading); buttons }
                    VStack(alignment: .leading, spacing: 6) { words; buttons }
                }
            } else { Text(correctsScans ? "Nothing was plain enough to be changed." : "").font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }
        }
    }

    private func look(_ change: ScanRepair.Change) { (keys, pick, goal, said) = (.change, Pick(bars: change.bars.lowerBound..<change.bars.upperBound + 1, hand: change.staff), change.bars.lowerBound, nil) }

    private var state: String {
        guard let first, sheet.bars.indices.contains(first.bar) else { return "Tap a note or a bar." }
        let bar = sheet.bars[first.bar], excess = bar.ticks == nil ? sheet.excess(first.bar) : 0
        let loose = excess == 0 ? [] : sheet.looseTuplets(first.bar).compactMap { sheet.event($0)?.name }
        let fault = excess == 0 ? (bar.isRepaired ? bar.repair?.hasPrefix("not certain") == true ? ": \(bar.repair!). Please compare" : ": changed until it added up (\(bar.repair ?? "lengths")). Please compare" : "") : !loose.isEmpty ? ": \(loose.joined(separator: ", ")) part of a triplet that lacks a note" : ": \(Self.words(abs(excess))) too \(excess > 0 ? "long" : "short")"
        if keys == .change, let range = sheet.bars(of: pick), pick.bars != nil || pick.notes.count > 1 {
            return pick.bars != nil ? sheet.name(range).capitalizedFirst + (range.count == 1 ? fault : "") : "\(pick.notes.count) notes in \(sheet.name(range))"
        }
        return sheet.name(first.bar..<first.bar + 1).capitalizedFirst + fault + (keys == .write ? midi.connected == nil ? ". Keyboard disconnected" : ", press the next notes" : "")
    }

    private static func words(_ ticks: Int) -> String {
        let named = [1920: "a whole note", 1440: "a dotted half", 960: "a half", 720: "a dotted quarter", 480: "a quarter", 360: "a dotted eighth", 240: "an eighth", 160: "a triplet eighth", 120: "a sixteenth", 80: "a triplet sixteenth", 60: "a thirty-second"]
        return named[ticks] ?? "\((Double(ticks) / 480).formatted(.number.precision(.fractionLength(0...2)))) quarters"
    }

    private func goToOdd() {
        let next = odd.first { $0 > first?.bar ?? -1 } ?? odd.first
        if let next { (keys, pick, goal, said) = (.change, Pick(bars: next..<next + 1), next, nil) }
    }

    private func setLength(_ how: (inout Sheet.Length) -> Void) {
        if keys == .write { return how(&length) }
        let on = pick
        edit { sheet in for own in sheet.chosen(on, rests: true) { sheet.change(own.spot) { how(&$0.length) } } }
    }

    /// In place of the note, or written on.
    private func rest() {
        if keys == .write {
            guard let cursor else { return }
            var new = sheet
            let next = new.write([], length, at: cursor)
            take(new)
            (self.cursor, goal) = (next, next.bar)
        } else { let on = pick; edit { sheet in for own in sheet.chosen(on) { sheet.change(own.spot) { ($0.pitches, $0.marks) = ([], []) } } } }
    }

    private func shift(_ later: Bool) {
        var new = sheet
        do { let next = try new.shift(target, later: later); take(new, pick: keys == .change ? next : nil) } catch { refuse((error as? Pick.Refusal)?.text ?? "\(error)") }
    }

    /// Notes, or whole bars; of the bars of one hand its notes. While the keys write on, the last note becomes a rest again and is written once more.
    private func delete() {
        let on = target
        if keys == .write {
            guard let own = on.notes.first else { return }
            edit { $0.change(own) { ($0.pitches, $0.marks) = ([], []) } }
            cursor = own
        } else if let range = pick.bars, pick.hand == 2 {
            edit { try $0.deleteBars(range) }
            if said == nil { pick = Pick() }
        } else { edit { $0.delete(on) } }
    }

    // MARK: Quiz, and playing in time

    private func listen() {
        let own = sheet.fitted
        do {
            let clock = own.clock(tempo: own.tempo), start = try player.perform(own.sounding(tempo: own.tempo))
            listening = (start, clock)
            Task {
                try? await Task.sleep(for: .seconds(start - SightReader.now + clock.end))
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
        if let recorder { return recorder.tick(SightReader.now).map { $0 + Double(page?.plate.begins[min(recorder.bar, (page?.plate.begins.count ?? 1) - 1)] ?? 0) } }
        return listening.map { $0.clock.tick(SightReader.now - $0.start) }
    }

    private func record() {
        hush()
        let bar = first?.bar ?? 0
        recorder = Recorder(player, Store.shared.settings, bar: bar, tempo: sheet.tempo, metre: sheet.metres[bar])
    }

    private func stopRecording() {
        guard let recorder else { return }
        recorder.stop()
        self.recorder = nil
        Touched.name = "Play it in time, \(recorder.played.count) notes"
        edit { $0.write(played: recorder.played, from: recorder.bar) }
    }
}

/// What a switch does, behind an info button.
private struct AboutSwitch: View {
    let text: String
    @State private var isShown = false
    var body: some View {
        Button("What it does", systemImage: "info.circle") { isShown = true }.labelStyle(.iconOnly)
            .popover(isPresented: $isShown) { Text(text).padding(20).frame(width: 380).fixedSize(horizontal: false, vertical: true).presentationBackground(Color.paper) }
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

    init(_ player: Player, _ settings: Settings, bar: Int, tempo: Int, metre: Metre) {
        (self.player, self.bar, tick) = (player, bar, 1 / (8 * Double(tempo)))
        let beats = Beats(metre), whole = metre.ticks, tick = tick, start = SightReader.now + 0.5 + Double(whole) * tick
        self.start = start
        player.startClicks(settings)
        task = Task {
            var next = -metre.lengths.count
            while !Task.isCancelled {
                while case let beat = beats[next], start + Double(beat.tick) * tick < SightReader.now + 0.5 {
                    player.click(at: start + Double(beat.tick) * tick, strong: beat.isStrong)
                    for part in Ticks.places(beat, Double(beat.length) * tick, [], settings) { player.click(at: start + Double(part) * tick, strong: false, between: true) }
                    next += 1
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    /// Where the beat stands, from the first bar's beginning; nothing while it counts.
    func tick(_ time: Double) -> Double? { time < start ? nil : (time - start) / tick }

    func key(_ key: Int, _ down: Bool, _ time: Double) {
        let at = (time - start) / tick
        // Struck again, it ends what it still held.
        if let on = open.removeValue(forKey: key), on > -120 { played.append(Sheet.Played(key: key, on: max(0, on), off: at)) }
        if down { open[key] = at }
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
    /// Where a picture shows the notes, another signature changes them, not their places.
    @State var follows: Bool
    let done: (Sheet) -> Void
    @State private var isHere = false
    /// As it was when the page opened.
    @State private var before: Sheet?
    @State private var leaves = false

    private var from: Int { isHere ? bar : 0 }
    private var isChanged: Bool { before.map { $0 != sheet } ?? false }

    var body: some View {
        NavigationStack {
            PaperForm {
                Section {
                    TextField("Title", text: $sheet.title)
                    TextField("Composer", text: $sheet.composer)
                    Tempo("Tempo", nil, usual: nil, $sheet.tempo, 20...300) { sheet.metres[0].tempo($0) }
                }
                Section {
                    if bar > 0 { Toggle("From \(sheet.name(bar..<bar + 1)) on, not from the beginning", nil, isOn: $isHere) }
                    Picker("Mode", nil, selection: $sheet.isMinor) {
                        Text("Major").tag(false)
                        Text("Minor").tag(true)
                    }
                    .pickerStyle(.segmented)
                    LabeledContent("Key") {
                        Picker("", nil, selection: Binding { sheet.sharps(at: from) } set: { sheet.setSharps($0, at: from, follows: follows) }) {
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
                    Toggle("Notes follow the key", "Another key also changes the notes that have no sign of their own, as where the page's key was misread. Off: every note keeps its pitch.", isOn: $follows)
                }
            }
            .font(.title3)
            .navigationTitle("Title, key, metre")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if isChanged { leaves = true } else { dismiss() } }
                        .confirmationDialog("Leave without the changes?", isPresented: $leaves, titleVisibility: .visible) { Button("Leave", role: .destructive) { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        done(sheet)
                        dismiss()
                    }
                }
            }
        }
        .interactiveDismissDisabled(isChanged)
        .onAppear { if before == nil { before = sheet } }
        .presentationSizing(.page)
    }
}

/// The arrows of a keyboard with letters. iPadOS keeps them for itself where a key command does not ask to come first, and `keyboardShortcut` never asks. It listens while no field is open: a field moves its cursor with them.
private struct ArrowKeys: UIViewRepresentable {
    let isOn: Bool, press: (String) -> Void

    func makeUIView(context: Context) -> Ear { Ear() }
    func updateUIView(_ ear: Ear, context: Context) {
        (ear.isOn, ear.press) = (isOn, press)
        // After the update: what listened until now may answer with one of its own.
        DispatchQueue.main.async { ear.listen() }
    }

    final class Ear: UIView {
        var isOn = false, press: (String) -> Void = { _ in }
        override var canBecomeFirstResponder: Bool { isOn }
        override var keyCommands: [UIKeyCommand]? {
            [UIKeyCommand.inputRightArrow, UIKeyCommand.inputLeftArrow, UIKeyCommand.inputUpArrow, UIKeyCommand.inputDownArrow].map { input in
                let own = UIKeyCommand(input: input, modifierFlags: [], action: #selector(pressed))
                own.wantsPriorityOverSystemBehavior = true
                return own
            }
        }
        override func didMoveToWindow() { listen() }
        func listen() { if isOn, window != nil, !isFirstResponder { becomeFirstResponder() } }
        @objc private func pressed(_ own: UIKeyCommand) { if isOn, let input = own.input { press(input) } }
    }
}
