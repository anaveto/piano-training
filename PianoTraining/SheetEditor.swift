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
    /// What is kept of its reading.
    var kept: ScanKept?
    /// The bars that are chosen when it opens.
    var bars: Range<Int>?
    let isNew: Bool
    var id: String { work.id }

    init(_ work: Work, picture: UIImage? = nil, fixes: ScanFixes = ScanFixes(), names: [KnownPiece.Name] = [], photo: Int? = nil, kept: ScanKept? = nil, bars: Range<Int>? = nil, isNew: Bool) { (self.work, self.picture, self.fixes, self.names, self.photo, self.kept, self.bars, self.isNew) = (work, picture, fixes, names, photo, kept, bars, isNew) }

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
    /// A finger that rests on the notes, and where the lines are for it.
    @State private var holding: Hold?
    @State private var places = BarPlaces()
    @State private var lines = Lines()
    @State private var zoom = Zoom()
    @State private var calm: Calm?
    /// "From here to…" waits for the last note.
    @State private var waits = false
    /// What is chosen from one note to another, or from one bar to another, and which of its ends moves.
    @State private var reach: (from: Spot, to: Spot, pick: Pick)?
    /// The time from which steps up and down began, and the bar that the last step led to.
    @State private var column: (pick: Pick, tick: Int)?
    @State private var seen: Seen?
    /// The number of a group and its time, where the user steps to another one before it is made; and whether it stands inside of another.
    @State private var wish: (actual: Int?, normal: Int?) = (nil, nil)
    @State private var isInside = false
    /// A sign that goes from the chosen note to the one that is tapped next.
    @State private var span: (id: String, from: Spot)?
    @State private var group: NoteSign.Group? = .notes
    @State private var said: String?
    /// So many of the chosen notes have got their finger.
    @State private var fingered = 0
    /// The note that got its finger last, and what stands between that finger and the next one: "-" for a change on the key, "+" for both at once.
    @State private var lately: Spot?
    @State private var joined: String?
    @State private var entry: Entry?
    @State private var keys = Keys.change
    /// What is written next.
    @State private var length = Sheet.Length()
    /// The keys pressed together, and when the first one was.
    @State private var chord: (keys: Set<Int>, time: Double, spot: Spot, sheet: Sheet, pick: Pick)?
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
    /// The reading as it is kept with the piece, and with it what a later version read otherwise.
    @State private var kept: ScanKept?
    @State private var looked = 0
    @State private var correctsScans = Store.shared.settings.correctsScans
    /// The picture stands beside the notes, not above them: on its side, and upright.
    @AppStorage("editorBesideAcross") private var besideAcross = true
    @AppStorage("editorBesideUpright") private var besideUpright = false
    @State private var isAcross = false
    @State private var width = 1000.0
    private var isBeside: Bool { isAcross ? besideAcross : besideUpright }

    private struct Hold { let spot: Spot, before: Spot?; var isMoved = false }
    /// What was chosen, and what waited for a note, when a finger came to rest.
    private struct Calm { let pick: Pick, keys: Keys, cursor: Spot?, span: (id: String, from: Spot)?, waits: Bool, said: String? }
    @MainActor @Observable fileprivate final class Lines { var places = Places<Int>(); var frames: [Int: CGRect] { places.frames } }
    private struct Seen: Equatable { let count: Int, bar: Int }
    /// `left`: what was chosen when the step was done.
    private struct Moment { let name: String, sheet: Sheet, cursor: Spot?, fixes: ScanFixes, pick: Pick; var left: Pick? }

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
            .alert(entry.flatMap { ["tuplet": "Group of any number", "fingers": "Fingers"][$0.id] ?? NoteSign.named[$0.id]?.name } ?? "", isPresented: Binding { entry != nil } set: { if !$0 { entry = nil } }) {
                TextField(entry.flatMap { ["tuplet": "22, or 22 : 16", "fingers": "3-2-1, or 2+1"][$0.id] ?? NoteSign.named[$0.id]?.text } ?? "", text: Binding { entry?.text ?? "" } set: { entry?.text = $0 })
                    // As they stand on the page: only names and tempo words begin with a large letter.
                    .textInputAutocapitalization(["tempo", "movement", "harmony", "rehearsal"].contains(entry?.id) ? .sentences : .never).autocorrectionDisabled()
                Button("Write") { Touched.name = "Write “\(entry?.text ?? "")”, \(entry?.id ?? "")"; write() }.keyboardShortcut(.defaultAction)
                Button("Cancel", role: .cancel) {}
            } message: { Text(entry.flatMap { own in ["tuplet": "How many notes: 22. With a second number, in the time of how many: 22 : 16.", "fingers": "As they stand on the page: 3-2-1 one after the other on the key, 2+1 both at once. Without a number they go."][own.id] ?? NoteSign.named[own.id].map { $0.meaning + " Without a text it goes." } } ?? "") }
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
        (sheet, fixes, names, photo, kept) = (draft.work.sheet, draft.fixes, draft.names, draft.photo, draft.kept)
        Pieces.shared.edited = draft.work.id
        if !draft.isNew, let own = await Pieces.shared.reading(draft.work.id), let changes = own.changes {
            (kept, fixes) = (own, ScanFixes(changes, in: sheet))
            looked = fixes.items.firstIndex { item in draft.bars.map { $0.overlaps(Range(item.change.bars)) } ?? false } ?? 0
        }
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
                (sheet, fixes, names, photo, kept, self.picture) = (found.sheet, found.fixes, found.names, found.number, found.kept, PhotoReader.joined(found.pages))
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
        // From here on every difference is the user's.
        if var own = kept {
            (own.bars, own.isPlain) = (sheet.confirmed.alike, correctsScans ? nil : true)
            Pieces.shared.keep(own, of: draft.work.id)
        }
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
        Pieces.shared.edited = nil
        // What was kept of its reading goes, too.
        if saved == nil, draft.isNew { Pieces.shared.delete(draft.work.id) }
        midi.onKey = nil
        if let leave { leave(saved, starts) } else { dismiss() }
    }

    /// Only now something is saved.
    private func confirm(starts: Bool = false) {
        note("Confirm, \(sheet.bars.count) bars, \(before.count) steps")
        // Not in the sheet of the page, which is drawn once more while it closes, with what is chosen in it.
        let sheet = sheet.confirmed
        var work = Pieces.shared[draft.work.id] ?? draft.work
        // Bars that the app read otherwise later, and that the user took back or let it correct, keep what was played in them.
        work.take(sheet, keeping: Set(fixes.items.filter { $0.change.kind == .later }.flatMap { Array($0.change.bars) }))
        // A passage by itself is practised from now on; a longer piece when its bars are chosen.
        if draft.isNew, work.excerpts.isEmpty, sheet.bars.count <= 8 || work.isExercise == true { work.excerpts = [Excerpt(id: "\(work.id)/1", bars: 0..<sheet.bars.count)] }
        work.photo = photo ?? work.photo
        Pieces.shared.save(work)
        if !draft.isNew, var own = kept, let changes = own.changes {
            let left = fixes.open(of: changes)
            own.changes = left.isEmpty ? nil : left
            Pieces.shared.keep(own, of: work.id)
        }
        if let photo {
            log.notice("photo \(photo): became the piece \(work.id), \(sheet.bars.count) bars")
        }
        if draft.isNew, let data = picture?.jpegData(compressionQuality: 0.8) { Pieces.shared.save(picture: data, of: work.id) }
        close(work, starts: starts)
    }

    // MARK: Changes

    /// One line for each step: by what, and what stood there and what came. For a piece from a photo with that photo's number.
    private func note(_ text: String) { log.notice("editor \(draft.work.id)\((photo ?? draft.work.photo).map { ", photo \($0)" } ?? ""): \(text)") }
    private func change(from old: Sheet, by name: String? = nil) {
        if !before.isEmpty { before[before.count - 1].left = pick }
        note("\(name ?? Touched.name): \(sheet.told(from: old))")
    }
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

    /// What is chosen stays chosen, whatever changes; in place of a note that is gone, the one that stands there now.
    private func take(_ new: Sheet, pick chosen: Pick? = nil, saying text: String? = nil) {
        said = text
        guard new != sheet else { return note("\(Touched.name) changed nothing, \(state)\(text.map { ": " + $0 } ?? "")") }
        let old = sheet
        remember()
        fixes.follow(from: old, to: new)
        sheet = new
        follow(from: old)
        if let chosen { pick = chosen }
        change(from: old)
    }

    private func follow(from old: Sheet) {
        let isLate = column?.pick == pick
        pick = sheet.follow(pick, from: old)
        if isLate { column?.pick = pick }
        cursor = cursor.flatMap { sheet.follow($0, from: old) }.map { Spot(bar: $0.bar, voice: $0.voice, event: $0.event, pitch: nil) }
        lately = lately.flatMap { sheet.follow($0, from: old) }
        span = span.flatMap { own in sheet.follow(own.from, from: old).map { (own.id, $0) } }
        (waits, reach, wish) = (false, nil, (nil, nil))
    }

    private func remember() { (before, after) = ((before + [now(Touched.name)]).suffix(200), []) }
    private func now(_ name: String) -> Moment { Moment(name: name, sheet: sheet, cursor: cursor, fixes: fixes, pick: pick) }
    /// The choice stays where it is, too: the page says what came back. Where the step itself had to choose another note, as beside a deleted one, the note of before
    /// is chosen again, unless the user has gone elsewhere since. What is written goes on from where it was. Returns the way back.
    private func restore(_ own: Moment, by name: String) -> Moment {
        var back = now(own.name)
        (sheet, fixes) = (own.sheet, own.fixes)
        follow(from: back.sheet)
        if back.pick == own.left { pick = own.pick }
        if keys == .write { cursor = own.cursor }
        back.left = pick
        note("\(name): \(sheet.told(from: back.sheet))")
        said = "\(name): \(own.name)."
        return back
    }

    private func undo() {
        guard let last = before.popLast() else { return }
        after.append(restore(last, by: "Undone"))
    }

    private func redo() {
        guard let next = after.popLast() else { return }
        before.append(restore(next, by: "Made again"))
    }

    /// What the tools change: all that is chosen, or while the keys write on the note written last.
    private var target: Pick { keys == .write ? Pick(Set([cursor.flatMap { sheet.written(before: $0) }].compactMap { $0 })) : pick }
    /// The first note of it.
    private var first: Spot? {
        let own = keys == .write ? cursor : sheet.chosen(pick, rests: true).first?.spot ?? pick.bars.map { Spot(bar: $0.lowerBound, voice: 0, event: 0, pitch: nil) }
        return own.flatMap { sheet.bars.indices.contains($0.bar) ? $0 : nil }
    }

    /// One tap on a sign. One that goes from note to note asks for its end where a single note is chosen: the next tap on a note is it, or the same sign once more
    /// after the arrows went to it.
    private func put(_ id: String) {
        if let own = span, own.id == id {
            if keys == .change, pick.bars == nil, pick.notes.count == 1, let to = pick.notes.first, to.place != own.from.place { return end(own, at: to) }
            (span, said) = (nil, nil)
            return note("\(Touched.name) no longer waits")
        }
        if keys == .change, ["slur", "crescendo", "diminuendo", "pedal", "pedal-line"].contains(id), pick.bars == nil, pick.notes.count == 1, span == nil, !sheet.has(id, pick), let from = pick.notes.first {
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

    /// The sign from the note where it began up to this one. What is chosen stays.
    private func end(_ own: (id: String, from: Spot), at spot: Spot) {
        span = nil
        let on = sheet.choice(from: own.from, to: spot)
        Touched.name = "\(NoteSign.named[own.id]?.name ?? own.id) up to a note"
        edit { _ = try $0.put(own.id, on: on) }
    }

    /// The keys that are chosen, one by one, and the one of them whose finger the buttons show: the only one, or the one that got its finger last.
    private var fingers: (keys: [Spot], now: Spot?) {
        let all = sheet.chosen(target).flatMap { own in sheet.event(own.spot)!.pitches.indices.filter { own.pitches?.contains($0) ?? true }.map { Spot(bar: own.spot.bar, voice: own.spot.voice, event: own.spot.event, pitch: $0) } }
        return (all, all.count == 1 ? all[0] : lately.flatMap { all.contains($0) ? $0 : nil })
    }
    private func finger(_ spot: Spot?) -> String? { spot.flatMap { own in own.pitch.flatMap { sheet.event(own)?.pitches[$0].finger } } }

    /// The finger for the chosen note as it stands in print: 2, 2-1 for a change on the key, 2+1 for both at once. Of several chosen notes one after the other.
    private func put(finger text: String?) {
        let (all, now) = fingers, sign = joined
        joined = nil
        guard !all.isEmpty else { return refuse("Choose notes first.") }
        // Typed after a sign, it stands beside the one that is there.
        if let sign, let text, let now, let old = finger(now) { return edit { $0.changeNotes(Pick([now])) { $1.finger = old + sign + text } } }
        let spot = all[min(fingered, all.count - 1)], done = fingered + 1
        var new = sheet
        new.changeNotes(Pick([spot])) { $1.finger = $1.finger == text && all.count == 1 ? nil : text }
        if all.count == 1 { return take(new) }
        take(new, saying: done < all.count ? "Next is the finger for \(letter(all[done])), \(done + 1) of \(all.count)." : "All \(all.count) fingers are there.")
        (lately, fingered) = (text == nil ? nil : spot, done % all.count)
    }
    private func letter(_ spot: Spot) -> String { sheet.event(spot).flatMap { event in spot.pitch.map { Sheet.Event(pitches: [event.pitches[$0]]).name } } ?? "" }

    /// Typed: the next number stands beside the finger that is there.
    private func join(_ sign: String) {
        guard finger(fingers.now) != nil else { return refuse("Type a finger first, then \(sign) and the next one.") }
        (joined, said) = (sign, sign == "-" ? "The next finger takes over the same key." : "The next finger is on the key at the same time.")
    }

    /// The chosen notes as a group of so many; the number that they have already takes the group away.
    private func group(_ actual: Int, _ normal: Int? = nil) {
        if keys == .write {
            let isOn = normal == nil && length.groups.last?.actual == actual
            return length.groups = isOn ? [] : [Sheet.Group(actual: actual, normal: normal ?? usual(actual, length.type), unit: length.type)]
        }
        if normal == nil, !isInside, sheet.group(of: pick)?.actual == actual { return ungroup() }
        var new = sheet
        do {
            let text = try new.group(actual, inTimeOf: normal, inside: isInside ? true : nil, on: pick)
            take(new, saying: text)
            isInside = false
        } catch { refuse((error as? Pick.Refusal)?.text ?? "\(error)") }
    }
    private func usual(_ actual: Int, _ unit: Int) -> Int { Sheet.usual(actual, in: sheet.time(at: first?.bar ?? 0), unit: unit) }
    private func ungroup() { if keys == .write { length.groups = [] } else { let on = pick; edit { try $0.ungroup(on) } } }

    private func write() {
        guard let entry else { return }
        let text = entry.text.trimmingCharacters(in: .whitespaces)
        if entry.id == "tuplet" {
            let own = text.split { !$0.isNumber }.compactMap { Int($0) }
            guard (1...2).contains(own.count), own.allSatisfy((1...999).contains), own[0] > 1 else { return refuse("One number, such as 22, or two, such as 22 : 16.") }
            return group(own[0], own.count == 2 ? own[1] : nil)
        }
        if entry.id == "fingers" {
            let own = text.replacingOccurrences(of: "–", with: "-").filter { $0 != " " }, all = own.contains { !$0.isNumber } ? own : own.map(String.init).joined(separator: "-")
            guard all.isEmpty || all.wholeMatch(of: #/[1-5]([-+][1-5])*/#) != nil else { return refuse("Fingers from 1 to 5, such as 3-2-1 or 2+1.") }
            joined = nil
            return put(finger: all.isEmpty ? nil : all)
        }
        if entry.id == "metronome" {
            let time = sheet.time(at: first?.bar ?? 0), number = Int(text.filter(\.isNumber)) ?? 0
            guard text.isEmpty || (1...999).contains(number) else { return refuse("A number from 1 to 999.") }
            edit { try $0.write("metronome", text.isEmpty ? "" : Piece.isCompound(time.beats, time.unit) ? time.unit == 8 ? "quarter." : "eighth." : time.unit == 2 ? "half" : "quarter", max(1, number), on: target) }
        } else { edit { try $0.write(entry.id, text, on: target) } }
    }

    /// Fingers and the delete key of a keyboard with letters: buttons that nobody sees.
    private var typed: some View {
        Group {
            ForEach(0...5, id: \.self) { finger in Button("") { Touched.name = "Typed \(finger)"; put(finger: finger == 0 ? nil : "\(finger)") }.keyboardShortcut(KeyEquivalent(Character("\(finger)")), modifiers: []) }
            Button("") { Touched.name = "Typed -"; join("-") }.keyboardShortcut("-", modifiers: [])
            ForEach([EventModifiers(), .shift], id: \.rawValue) { more in Button("") { Touched.name = "Typed +"; join("+") }.keyboardShortcut("+", modifiers: more) }
            Button("") { Touched.name = "Delete key"; delete() }.keyboardShortcut(.delete, modifiers: [])
        }
        .opacity(0).allowsHitTesting(false).accessibilityHidden(true).disabled(progress != nil || recorder != nil)
    }

    /// The arrows alone go by note, and up and down move it; with more keys they do as the buttons; with the shift key they choose all up to there.
    private static let along: [(size: Step.Size, more: UIKeyModifierFlags)] = [(.note, []), (.beat, .alternate), (.bar, .command)]
    private static let upright: [(size: Step.Size, more: UIKeyModifierFlags)] = [(.note, .alternate), (.hand, .command), (.row, [.alternate, .command])]
    private var arrows: some View {
        ArrowKeys(isOn: progress == nil && recorder == nil && entry == nil && !showsFacts && !showsSigns, along: Self.along.map(\.more).flatMap { [$0, $0.union(.shift)] }, upright: [[]] + Self.upright.map(\.more)) { key, more in
            let isUpright = [UIKeyCommand.inputUpArrow, UIKeyCommand.inputDownArrow].contains(key), isOn = [UIKeyCommand.inputRightArrow, UIKeyCommand.inputDownArrow].contains(key)
            if let own = (isUpright ? Self.upright : Self.along).first(where: { $0.more == more.subtracting(.shift) }) { return go(Step(size: own.size, isUpright: isUpright, isOn: isOn), extends: more.contains(.shift)) }
            Touched.name = isOn ? "Arrow down" : "Arrow up"
            move(isOn ? -1 : 1)
        }
    }

    /// The rows of the page as they are drawn.
    private var rows: PageRows {
        guard let plate = page?.plate else { return PageRows(bars: [0..<sheet.bars.count]) { Double($1) } }
        return PageRows(bars: plate.engraving.lines) { plate.engraving.piece.lines[$0].x(Double($1)) }
    }

    /// A step of what is chosen. `extends`, or while "From here to…" waits: all from where it was up to there.
    private func go(_ step: Step, extends: Bool = false) {
        Touched.name = step.name
        if span == nil { said = nil }
        let start = places.bars.first ?? 0
        if keys == .write {
            let out = sheet.stepped(Pick(Set([cursor].compactMap { $0 })), step, rows: rows, seen: start)
            if let own = out.choice.notes.first { cursor = Spot(bar: own.bar, voice: own.voice, event: own.event, pitch: nil) }
            said = out.text
        } else if (extends || waits), !pick.isEmpty { extend(step) } else {
            let out = sheet.stepped(pick, step, rows: rows, seen: start, tick: step.isUpright && column?.pick == pick ? column?.tick : nil)
            if out.text == nil || out.choice != pick { pick = out.choice }
            (column, said) = ((pick, out.tick), out.text ?? said)
        }
        if let bar = (reach?.pick == pick ? reach?.to.bar : nil) ?? first?.bar { seen = Seen(count: (seen?.count ?? 0) + 1, bar: bar) }
    }

    /// The moving end of what is chosen goes on by a step.
    private func extend(_ step: Step) {
        if let range = pick.bars {
            let own: (from: Spot, to: Spot, pick: Pick) = reach?.pick == pick ? reach! : (Spot(bar: range.lowerBound, voice: 0, event: 0, pitch: nil), Spot(bar: range.upperBound - 1, voice: 0, event: 0, pitch: nil), pick)
            let out = sheet.stepped(Pick(bars: own.to.bar..<own.to.bar + 1, hand: pick.hand), step.isUpright ? Step(size: .row, isUpright: true, isOn: step.isOn) : Step(size: .bar, isUpright: false, isOn: step.isOn), rows: rows)
            guard let to = out.choice.bars?.lowerBound, out.text == nil else { return said = out.text }
            pick = Pick(bars: .bars(own.from.bar, to), hand: pick.hand)
            reach = (own.from, Spot(bar: to, voice: 0, event: 0, pitch: nil), pick)
        } else {
            guard let ends else { return }
            let own: (from: Spot, to: Spot, pick: Pick) = reach?.pick == pick ? reach! : step.isOn ? (ends.first, ends.last, pick) : (ends.last, ends.first, pick)
            let out = sheet.stepped(Pick([own.to]), step, rows: rows)
            guard let to = out.choice.notes.first, out.text == nil else { return said = out.text }
            choose(from: own.from, to: to)
        }
    }

    /// The first and the last chosen note.
    private var ends: (first: Spot, last: Spot)? {
        guard pick.bars == nil else { return nil }
        let all = sheet.chosen(pick, rests: true)
        return all.first.flatMap { first in all.last.map { last in all.count == 1 ? (pick.notes.first!, pick.notes.first!) : (first.spot, last.spot) } }
    }

    private func choose(from: Spot, to: Spot) {
        pick = from.place == to.place ? Pick([from]) : sheet.choice(from: from, to: to)
        reach = (from, to, pick)
    }

    /// Keys within 0.15 s of the first one are one chord.
    private func press(_ key: Int, _ time: Double) {
        guard !showsFacts, progress == nil, let place = keys == .write ? cursor : sheet.chosen(pick, rests: true).first.map({ own in Spot(bar: own.spot.bar, voice: own.spot.voice, event: own.spot.event, pitch: own.pitches?.count == 1 ? own.pitches!.first : nil) }) else { return }
        if var open = chord, time - open.time < 0.15 {
            open.keys.insert(key)
            chord = open
        } else { chord = ([key], time, place, sheet, pick) }
        guard let open = chord else { return }
        defer { change(from: open.sheet, by: "Piano keys \(open.keys.sorted().map(String.init).joined(separator: " "))") }
        let isMore = open.keys.count > 1
        if !isMore { remember() }
        said = nil
        if keys == .change {
            if isMore { (sheet, pick) = (open.sheet, open.pick) }
            sheet.set(open.spot, keys: Array(open.keys), length: length)
            follow(from: open.sheet)
            // Several keys took the place of the whole chord.
            if isMore, pick.bars == nil, pick.notes.count == 1 { pick = Pick([Spot(bar: open.spot.bar, voice: open.spot.voice, event: open.spot.event, pitch: nil)]) }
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
            ZoomPage(zoom: zoom, heads: (isBeside ? 2 : 1) * SheetLine.heads) {
                VStack(spacing: isBeside ? 10 : 18) {
                    if let page { ForEach(page.rows.indices, id: \.self) { number in row(page, page.rows[number], isBeside).id(number) } }
                }
                .padding(12)
                .overlay { Apart { handles } }
                .choosesBars(Binding { keys == .change ? pick.bars : nil } set: { choose($0) }, places, zoom, name: { sheet.name($0..<$0 + 1).capitalizedFirst }, other: hold)
            }
            .clipped()
            .onAppear { zoom.begins = giveBack }
            .onChange(of: [goal ?? -1, page == nil ? 0 : 1]) {
                guard let bar = goal, page != nil else { return }
                show(bar, scroll, .center)
                goal = nil
            }
            .onChange(of: seen) { if let bar = seen?.bar { show(bar, scroll) } }
            .onChange(of: pick) { (fingered, lately, joined, wish, isInside) = (0, nil, nil, (nil, nil), false) }
            // The line of a chosen note is seen whole, with its picture.
            .onChange(of: pick) { log.detail("editor: chosen \(pick.isEmpty ? "nothing" : "\(state)\(first.flatMap { sheet.event($0)?.name }.map { ", first \($0)" } ?? "")")") }
            // Larger, the line has no room as a whole: there the note itself is seen, also after a step inside of its bar.
            .onChange(of: first.map { zoom.isLarger ? $0 : Spot(bar: $0.bar, voice: 0, event: 0, pitch: nil) }) {
                guard goal == nil, holding == nil, pulled == nil, dragged == nil, !zoom.isPinched, let bar = first?.bar else { return }
                show(bar, scroll)
            }
        }
    }

    /// Scrolls to the line of a bar. On a larger page to the note that is chosen in it, or to the bar, and only when it is out of sight: a tap leaves the page where it is.
    private func show(_ bar: Int, _ scroll: ScrollViewProxy, _ anchor: UnitPoint? = nil) {
        guard let page, let row = page.rows.firstIndex(where: { $0.lines.contains { page.plate.engraving.lines[$0].contains(bar) } }) else { return }
        guard zoom.isLarger else { return withAnimation(Store.shared.settings.moving) { scroll.scrollTo(row, anchor: anchor) } }
        zoom.show(isSmooth: Store.shared.settings.moving != nil) {
            if pick.bars == nil, let spot = first, spot.bar == bar, let plate = self.page?.plate, let place = place(of: spot, plate) { return CGRect(origin: place, size: .zero).insetBy(dx: -Zoom.head / 2, dy: -Zoom.head / 2) }
            return places.frame(bar)
        } bring: { scroll.scrollTo(row, anchor: .center) }
    }

    /// A second finger makes the page larger: what the first one had begun is as if it had not been.
    private func giveBack() {
        if let own = dragged { (sheet, pick, dragged) = (own.sheet, own.pick, nil) }
        if let own = pulled { (pick, pulled) = (own.start, nil) }
        if let own = calm { (pick, keys, cursor, span, waits, said, calm, holding) = (own.pick, own.keys, own.cursor, own.span, own.waits, own.said, nil, nil) }
    }

    @ViewBuilder private func row(_ page: Page, _ row: Page.Row, _ isBeside: Bool) -> some View {
        let reading = VStack(spacing: 6) { ForEach(row.lines, id: \.self) { line(page.plate, $0) } }
        if let frame = row.frame, let image = picture?.cgImage {
            let scan = Near(ratio: frame.width / frame.height) { self.scan(page, row, image, frame) }.held(by: zoom, "picture \(row.lines.first ?? -1)")
            if isBeside {
                HStack(spacing: 10) {
                    scan.frame(maxWidth: .infinity)
                    reading.frame(maxWidth: .infinity)
                }
            } else { VStack(spacing: 4) { scan; reading } }
        } else { reading }
    }

    /// The line in the picture, with the places of the chosen notes.
    private func scan(_ page: Page, _ row: Page.Row, _ image: CGImage, _ frame: CGRect) -> some View {
        let bars = row.lines.first.flatMap { first in row.lines.last.map { page.plate.engraving.lines[first].lowerBound..<page.plate.engraving.lines[$0].upperBound } } ?? 0..<0
        let own = (keys == .write ? Pick(Set([cursor].compactMap { $0 })) : pick), spots = sheet.chosen(own, rests: true).filter { bars.contains($0.spot.bar) }.compactMap { sheet.event($0.spot)?.spot }
        let ground = own.bars == nil || spots.isEmpty ? nil : spots.reduce(CGRect(origin: spots[0], size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }.insetBy(dx: -0.012 * frame.width, dy: -0.012 * frame.width).intersection(frame)
        return ScanLine(picture: image, frame: frame, marks: own.bars == nil ? spots : [], ground: ground) { place in
            if let spot = sheet.spot(near: place, within: 0.05 * frame.width, in: bars) { tap(spot, spot.bar) }
        }
    }

    private func line(_ plate: Plate, _ number: Int) -> some View {
        let piece = plate.engraving.piece, line = piece.lines[number], swing = SwingMarks(piece, line, width: SheetLine.width - Drawing.margin)
        return VStack(spacing: 0) {
            Near(height: SheetLine.Numbers.height + (swing == nil ? 0 : SwingMarks.height)) {
                VStack(spacing: 0) {
                    swing
                    SheetLine.Numbers(line: sheetLine(plate, number), chosen: keys == .change ? pick.bars : nil, name: { sheet.number($0) }) { choose(.tapped($0, pick.bars)) }
                }
            }
            Near(ratio: SheetLine.width / Double(line.height)) { drawn(plate, number) }.held(by: zoom, "line \(number)")
        }
    }

    private func drawn(_ plate: Plate, _ number: Int) -> some View {
        let own = sheetLine(plate, number)
        return own.stands(in: places).background { ChosenGround(line: plate.engraving.piece.lines[number], spots: plate.engraving.spots, chosen: pick.bars == nil ? own.chosen : [], lane: lane) }.overlay { spoken(plate, number) }
            // One that is no longer there would answer for its old place when the page has another size.
            .placed(in: BarPlaces.space) { lines.places.stands(number, $0, $1) }
    }

    /// The hand and the voice of a note on the page, which may be older than the sheet.
    private func lane(_ spot: Spot) -> [Int] {
        guard sheet.bars.indices.contains(spot.bar), sheet.bars[spot.bar].voices.indices.contains(spot.voice) else { return [] }
        let own = sheet.lane(spot.bar, spot.voice)
        return [own.staff, own.number]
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
                        .accessibilityAddTraits(keys == .change && (pick.bars?.contains(place.bar) == true && (pick.hand == 2 || pick.hand == staff) || pick.notes.contains { $0.place == place }) ? .isSelected : [])
                        .offset(x: (Double(head.x) + 0.6 * Drawing.space + Drawing.margin) * scale - 8, y: Double(head.y) * scale - 8)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func sheetLine(_ plate: Plate, _ number: Int) -> SheetLine {
        SheetLine(plate: plate, number: number, tint: tint, chosen: marked(plate), position: listening == nil && recorder == nil ? nil : position, tap: { spot, bar in tap(spot, bar) }, fillsRests: keys == .write)
    }

    /// Handles at the chosen note, or at both ends of what goes from one note to another.
    @ViewBuilder private var handles: some View {
        if keys == .change, !adds, span == nil, let page, let ends {
            let all = pulled?.start ?? pick, isWhole = all.notes.count == 1 || sheet.choice(from: ends.first, to: ends.last) == all
            let places = isWhole ? (all.notes.count == 1 ? [ends.first] : [ends.first, ends.last]).compactMap { place(of: $0, page.plate) } : []
            NoteHandles(zoom: zoom, ends: places, step: 0.5 * Drawing.space * (lines.frames.values.first.map { Double($0.width) } ?? SheetLine.width) / SheetLine.width) { drag($0, $1) } draw: { pull($0, $1, $2) } tap: { point in
                guard let (line, at, width) = line(at: point) else { return }
                let hit = sheetLine(page.plate, line).hit(at, width: width, reach: 3)
                tap(hit.spot ?? pick.notes.first, hit.bar)
            }
        }
    }

    /// Where a note stands on the page.
    private func place(of spot: Spot, _ plate: Plate) -> CGPoint? {
        guard let number = plate.engraving.lines.firstIndex(where: { $0.contains(spot.bar) }), let frame = lines.frames[number] else { return nil }
        let line = plate.engraving.piece.lines[number], scale = frame.width / SheetLine.width
        guard let sign = line.glyphs.first(where: { $0.note >= 0 && ChosenGround.isNote($0.code) && plate.engraving.spots[$0.note].place == spot.place && (spot.pitch == nil || plate.engraving.spots[$0.note].pitch == spot.pitch) }) else { return nil }
        return CGPoint(x: frame.minX + (Double(sign.x) + 0.6 * Drawing.space + Drawing.margin) * scale, y: frame.minY + Double(sign.y) * scale)
    }

    /// The nearest line of notes to a place on the page, and the place in it.
    private func line(at point: CGPoint) -> (number: Int, place: CGPoint, width: Double)? {
        func far(_ frame: CGRect) -> Double { max(0, frame.minY - point.y, point.y - frame.maxY) }
        guard let page, let own = lines.frames.filter({ page.plate.engraving.lines.indices.contains($0.key) }).min(by: { far($0.value) < far($1.value) }) else { return nil }
        return (own.key, CGPoint(x: point.x - own.value.minX, y: point.y - own.value.minY), own.value.width)
    }

    /// A finger that goes sideways from an end of what is chosen: the other end stays, and all from there to the finger is chosen, in the same hand, or in both where
    /// the finger is on the other staff.
    private func pull(_ end: Int, _ point: CGPoint, _ isLast: Bool) {
        if zoom.isPinched { return }
        if pulled == nil, let ends { pulled = (end == 0 ? ends.last : ends.first, pick); (said, waits) = (nil, false) }
        defer { if isLast { pulled = nil; note("chosen with the finger: \(state)") } }
        guard let own = pulled, let page, let (number, at, width) = line(at: point) else { return }
        let plate = page.plate, line = plate.engraving.piece.lines[number], scale = width / SheetLine.width, y = at.y / scale, lane = sheet.lane(own.fixed.bar, own.fixed.voice)
        let isOther = lane.staff == 0 ? y > Double(line.staves[1]) : y < Double(line.staves[0]) + 4 * Drawing.space
        if let to = sheet.near(at.x / scale - Drawing.margin, staff: isOther ? 1 - lane.staff : lane.staff, number: isOther ? 0 : lane.number, in: plate.engraving.lines[number], x: { line.x(Double($0)) }) { choose(from: own.fixed, to: to) }
    }

    /// A finger that rests on a note chooses from there to where it goes; without moving, from the note that was chosen before. Elsewhere it chooses bars.
    private func hold(_ point: CGPoint, _ phase: Pull.Phase) -> Bool {
        switch phase {
        case .began: calm = Calm(pick: pick, keys: keys, cursor: cursor, span: span, waits: waits, said: said)
        case .moved: break
        case .ended: calm = nil
        case .broken: giveBack(); return true
        }
        guard keys == .change, let page, let (number, at, width) = line(at: point), let frame = lines.frames[number] else { return false }
        let line = sheetLine(page.plate, number), hit = line.hit(at, width: width, reach: phase == .began ? 2.5 : 12)
        switch phase {
        case .began:
            // A note that is being moved keeps the finger.
            if dragged != nil || pulled != nil { return true }
            // In a chosen bar only right on a note: beside it the bars are meant.
            guard frame.contains(point), let spot = pick.bars?.contains(hit.bar) == true ? line.hit(at, width: width, reach: 1.2).spot : hit.spot else { return false }
            (said, span, waits) = (nil, nil, false)
            holding = Hold(spot: spot, before: pick.bars == nil && pick.notes.count == 1 ? pick.notes.first : nil)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            pick = Pick([spot])
        case .moved: if let own = holding, let to = hit.spot, to != own.spot { holding?.isMoved = true; pick = sheet.choice(from: own.spot, to: to) }
        case .ended:
            if let own = holding, !own.isMoved, let from = own.before, from.place != own.spot.place { pick = sheet.choice(from: from, to: own.spot) }
            holding = nil
        case .broken: break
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

    /// One note; the same once more: its whole chord. After "From here to…" all up to it; with "Add single notes" each tap adds, or takes away. Beside the notes: the bar.
    private func tap(_ spot: Spot?, _ bar: Int) {
        said = nil
        if keys == .write { if let spot { cursor = spot }; return }
        guard let spot else { return choose(.tapped(bar, waits ? nil : pick.bars)) }
        if let span { return end(span, at: spot) }
        if waits { return reach(to: spot) }
        if adds {
            var own = pick.bars == nil ? pick.notes : Set(sheet.chosen(pick).map(\.spot))
            if own.remove(spot) == nil { own.insert(spot) }
            pick = Pick(own)
        } else { pick = Pick([pick.notes == [spot] && spot.pitch != nil ? Spot(bar: spot.bar, voice: spot.voice, event: spot.event, pitch: nil) : spot]) }
    }

    /// The other end after "From here to…", before or after what is chosen.
    private func reach(to spot: Spot) {
        waits = false
        if let range = pick.bars { return pick = Pick(bars: Swift.min(range.lowerBound, spot.bar)..<Swift.max(range.upperBound, spot.bar + 1), hand: pick.hand) }
        guard let ends, let from = sheet.chosen(Pick([spot]), rests: true).first?.start, let last = sheet.chosen(Pick([ends.last]), rests: true).first?.start else { return }
        choose(from: from < last ? ends.last : ends.first, to: spot)
    }

    /// Whole bars, of the hand that was last asked for; none: nothing is chosen.
    private func choose(_ bars: Range<Int>?) {
        if keys == .write { keys = .change }
        if waits, let bars, !pick.isEmpty {
            if pick.bars != nil { return reach(to: Spot(bar: bars.lowerBound, voice: 0, event: 0, pitch: nil)) }
            if let own = sheet.bars(of: pick) { waits = false; return pick = Pick(bars: Swift.min(own.lowerBound, bars.lowerBound)..<Swift.max(own.upperBound, bars.upperBound), hand: hand) }
        }
        (said, span, waits) = (nil, nil, false)
        pick = bars.map { Pick(bars: $0, hand: hand) } ?? Pick()
    }

    /// The choice that a finger widens: the end that stays, and what was chosen when it began.
    @State private var pulled: (fixed: Spot, start: Pick)?
    @State private var dragged: (pick: Pick, sheet: Sheet)?
    private func drag(_ steps: Int, _ ends: Bool) {
        guard !zoom.isPinched, holding == nil || dragged != nil else { return }
        if dragged == nil { dragged = (pick, sheet) }
        guard let start = dragged else { return }
        var new = start.sheet
        do { if steps != 0 { try new.move(start.pick, steps: steps) } } catch { new = sheet }
        if ends {
            (sheet, pick, dragged) = (start.sheet, start.pick, nil)
            Touched.name = "Dragged by \(steps) steps"
            take(new)
        } else { (sheet, pick) = (new, new.follow(start.pick, from: start.sheet)) }
    }

    // MARK: The tools

    private var tools: some View {
        VStack(spacing: 8) {
            if isScan && draft.isNew || !fixes.items.isEmpty { corrected }
            // What stands at the chosen place goes between the state and its buttons where all of it has room there, else in a row of its own: no name is cut off or
            // hidden by a button. Upright that row is always there, so that the buttons above it stay in place.
            if width < 1100 { status(false); here } else if standing.isEmpty { status(false) } else { ViewThatFits(in: .horizontal) { status(true); VStack(spacing: 8) { status(false); here } } }
            // What is put in or taken out most often stands here in any case.
            if width < 700 { LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 6)], spacing: 6) { most } } else { HStack(spacing: 6) { most } }
            FocusButtons(width: width) { go($0) }
            Sideways(isOn: width < 700) {
                ForEach(NoteSign.Group.allCases, id: \.self) { own in
                    Button { group = group == own ? nil : own } label: {
                        Text(own.rawValue).font(.callout.weight(group == own ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, width < 700 ? 12 : 0).frame(maxWidth: .infinity, minHeight: 34).background(group == own ? Color.button : Color.track.opacity(0.4), in: .capsule).contentShape(.capsule)
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(group == own ? .isSelected : [])
                }
            }
            if group == .keys { keyboard } else if group == .groups { grouping } else if let group { LazyVGrid(columns: [GridItem(.adaptive(minimum: group == .order || group == .words || group == .bars ? 82 : 46), spacing: 6)], spacing: 6) { buttons(group) }.id(group).frame(minHeight: isAcross ? 44 : 94, alignment: .top) }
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
            HStack(spacing: 8) { words.lineLimit(1); things; Spacer(minLength: 0); buttons; toLook }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { words.lineLimit(2).frame(minWidth: 150, idealWidth: 150, maxWidth: .infinity, alignment: .leading); buttons; toLook }
                VStack(alignment: .leading, spacing: 8) { words.lineLimit(2); HStack(spacing: 8) { ScrollView(.horizontal, showsIndicators: false) { buttons }; toLook } }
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
        }
        if keys == .change, !pick.isEmpty {
            Button("From here to…") {
                Touched.name = "From here to…"
                waits.toggle()
                said = waits ? "Tap the last one, before it or after it, or go there with the arrows." : nil
            }
            .buttonStyle(.tall).overlay { if waits { Capsule().stroke(Color.accentColor, lineWidth: 2) } }.fixedSize().accessibilityAddTraits(waits ? .isSelected : [])
        }
        if keys == .change { Toggle("Add single notes", nil, isOn: Binding { adds } set: { (adds, waits, said) = ($0, false, $0 ? "Each tap adds a note, or takes it out." : nil) }).toggleStyle(.button).buttonStyle(.bordered).fixedSize() }
        if keys == .change, !pick.isEmpty { Button("All like this") { pick = sheet.alike(pick) }.buttonStyle(.tall).fixedSize() }
        if let count = groupOffered { Button("Group of \(count)") { Touched.name = "Group of \(count)"; group(count) }.buttonStyle(.tall).fixedSize() }
        if keys == .change, pick.bars == nil, let first, sheet.event(first)?.isGrace == true {
            Toggle("Stroke at all small notes", nil, isOn: Binding { sheet.hasStrokes } set: { on in Touched.name = "Stroke at all small notes"; edit { $0.stroke(on) } }).toggleStyle(.button).buttonStyle(.bordered).fixedSize()
        }
    }

    /// At the end of the row, whatever stands before it: from one bar to the next it stays under the finger.
    @ViewBuilder private var toLook: some View {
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
            ForEach(1...5, id: \.self) { finger in SignButton(NoteSign.named["finger-\(finger)"]!, isOn: !target.isEmpty && sheet.has("finger-\(finger)", target)) { put(finger: "\(finger)") } }
            SignButton("No finger", text: "none") { put(finger: nil) }
            SignButton("Other fingers", text: "Other") { entry = Entry(id: "fingers", text: finger(fingers.now) ?? "") }
            // A change on the key in one tap, as it stands in print. In one grid no two keys may have the same id, or one of them is not drawn.
            let own = finger(fingers.now), changes = (1...5).flatMap { from in (1...5).filter { $0 != from }.map { (from, $0, "\(from)-\($0)") } }
            ForEach(changes, id: \.2) { from, to, both in SignButton("Finger \(from), then \(to)", text: "\(from)–\(to)", isOn: own == both) { put(finger: both) } }
        case .words:
            signs(rest)
            ForEach(Self.frequent, id: \.self) { word in SignButton(word, text: word) { let on = target; edit { try $0.write("words", word, on: on) } }.disabled(first == nil) }
        case .bars: bars
        case .keys, .groups: EmptyView()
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
        ForEach(Array(zip([1, 2, 4, 8, 16, 32, 64, 128], ["Whole", "Half", "Quarter", "Eighth", "Sixteenth", "Thirty-second", "Sixty-fourth", "128th"])), id: \.1) { type, name in
            SignButton(name, glyphs: [[1: 0xECA2, 2: 0xECA3, 4: 0xECA5, 8: 0xECA7, 16: 0xECA9, 32: 0xECAB, 64: 0xECAD, 128: 0xECAF][type]!], isOn: keys == .write ? length.type == type : all { $0.length.type == type }) { setLength { if $0.type == 0 { $0.dots = 0 }; $0.type = type } }
        }
        ForEach(Array(zip([1, 2], ["Dot", "Two dots"])), id: \.1) { dots, name in
            let isOn = keys == .write ? length.dots == dots : all { $0.length.dots == dots }
            SignButton(name, glyphs: Array(repeating: 0xECB7, count: dots), isOn: isOn) { setLength { $0.dots = isOn ? 0 : dots } }
        }
        SignButton("Rest", glyphs: [0xE4E5], isOn: keys == .change && all { $0.pitches.isEmpty }) { rest() }
        SignButton("Higher", image: "arrow.up") { move(1) }
        SignButton("Lower", image: "arrow.down") { move(-1) }
        SignButton("Octave higher", image: "arrow.up.to.line") { move(7) }
        SignButton("Octave lower", image: "arrow.down.to.line") { move(-7) }
        signs(["double-sharp", "flat-flat", "treble", "bass"])
        SignButton("Earlier", image: "arrow.left") { shift(false) }
        SignButton("Later", image: "arrow.right") { shift(true) }
        SignButton("Note above it", text: "+ note") { var new = sheet; _ = new.addNotes(on); take(new, saying: "It stands above the chosen one: “Note up” goes to it.") }
        SignButton("Note after it", image: "plus") {
            guard let own = keys == .write ? cursor : first else { return refuse("Choose a note first.") }
            var new = sheet
            let next = new.insert(after: own)
            take(new, saying: "It stands after the chosen one: “Note right” goes to it.")
            if keys == .write { cursor = next }
        }
        SignButton("Other hand", text: "Hand", isOn: all { $0.pitches.first?.isAcross == true }) { let isOn = all { $0.pitches.first?.isAcross == true }; edit { $0.changeNotes(on) { $1.isAcross = !isOn } } }
    }

    @ViewBuilder private var bars: some View {
        let range = sheet.bars(of: keys == .write ? Pick(Set([cursor].compactMap { $0 })) : pick), last = (range?.upperBound ?? sheet.bars.count) - 1
        SignButton("Delete the bar", text: range.map { $0.count > 1 ? "Delete \($0.count) bars" : "Delete the bar" } ?? "Delete the bar") { if let range { edit { try $0.deleteBars(range) } } }.disabled(range == nil)
        SignButton("The piece begins here", text: "Begins here") { if let range, range.lowerBound > 0 { edit { try $0.deleteBars(0..<range.lowerBound) } } }.disabled(range?.lowerBound ?? 0 == 0)
        SignButton("The piece ends here", text: "Ends here") { if let range { edit { try $0.deleteBars(range.upperBound..<$0.bars.count) } } }.disabled(range == nil || last + 1 == sheet.bars.count)
        SignButton("Add a bar after it", text: "Bar after it") { edit { $0.insertBar(after: last) } }
        SignButton("Add another voice for the right hand", text: "Voice, right") { voice(0, last) }
        SignButton("Add another voice for the left hand", text: "Voice, left") { voice(1, last) }
    }

    /// How many notes the chosen ones would be as one group, where they are not that already.
    private var groupOffered: Int? { keys == .change && pick.bars == nil && sheet.chosen(pick, rests: true).count > 1 ? sheet.offered(on: pick, inside: isInside) : nil }

    /// Notes as a group of any number: the one that they are themselves first, the usual ones beside it, every other one by steps or typed.
    private var grouping: some View {
        let isWritten = keys == .write, stands = isWritten ? length.groups.last : sheet.group(of: pick)
        let offer = isWritten ? stands : wish.actual.flatMap { sheet.offer($0, on: pick, inside: isInside ? true : nil) } ?? groupOffered.flatMap { _ in sheet.offer(on: pick, inside: isInside ? true : nil) } ?? stands ?? sheet.offer(3, on: pick)
        let count = wish.actual ?? offer?.actual ?? 3, time = wish.normal ?? offer?.normal ?? usual(count, offer?.unit ?? 8), unit = offer.map { $0.unit == 0 ? length.type : $0.unit } ?? 8
        let isOn = stands?.actual == count && wish.actual == nil && groupOffered == nil
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                SignButton("Group", text: "Group of \(count)", isOn: isOn) { group(count, wish.normal) }.frame(width: 118)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 6)], spacing: 6) {
                    ForEach(2...(width < 700 ? 7 : 13), id: \.self) { own in SignButton("Group of \(own)", text: "\(own)", isOn: stands?.actual == own) { group(own) } }
                }
                SignButton("Other numbers", text: "Other…") { entry = Entry(id: "tuplet") }.frame(width: 66)
            }
            let numbers = HStack(spacing: 6) {
                Stepped(name: "notes in the group", number: count) { wish = (max(2, count + $0), nil) }
                Text("in the time of").font(.callout).lineLimit(1).fixedSize()
                Stepped(name: "in the time", number: time) { way in
                    let new = max(1, time + way)
                    if isWritten { group(count, new) } else if stands != nil, wish.actual == nil, groupOffered == nil { let on = pick; edit { try $0.setTime(ofGroups: new, on: on) } } else { wish = (count, new) }
                }
                Text(Sheet.plural(unit, time)).font(.callout).lineLimit(1).minimumScaleFactor(0.7).frame(width: 96, alignment: .leading)
            }
            let others = HStack(spacing: 6) {
                SignButton("Group in the group", text: "Inside", isOn: isInside) { isInside.toggle(); said = isInside ? "The next group stands inside of the one that is there, or around it." : nil }
                let hasBracket = isWritten ? stands?.bracket == true : sheet.hasBracket(pick) == true
                SignButton("Bracket", isOn: hasBracket) { if isWritten { if var own = stands { own.bracket = !hasBracket; length.groups = [own] } } else { let on = pick; edit { try $0.setBracket(!hasBracket, on: on) } } }
                SignButton("No group", text: "No group") { ungroup() }
                signs(["join", "separate"])
            }
            if width < 760 { numbers.frame(maxWidth: .infinity, alignment: .leading); others } else { HStack(spacing: 6) { numbers; others } }
        }
        .frame(minHeight: 94, alignment: .top)
    }

    private struct Stepped: View {
        let name: String, number: Int
        let go: (Int) -> Void
        var body: some View {
            HStack(spacing: 0) {
                button(-1, "minus", "Fewer ")
                Text("\(number)").font(.title3.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6).frame(minWidth: 34).accessibilityLabel("\(number) \(name)")
                button(1, "plus", "More ")
            }
            .background(Color.button.opacity(0.55), in: .rect(cornerRadius: 8)).fixedSize()
        }
        private func button(_ way: Int, _ image: String, _ more: String) -> some View {
            Button { Touched.name = more + name; go(way) } label: { Image(systemName: image).frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(.plain).buttonRepeatBehavior(.enabled).accessibilityLabel(more + name)
        }
    }

    private func voice(_ staff: Int, _ bar: Int) {
        var new = sheet
        new.bars[bar].voices.append(Sheet.Voice(staff: staff, events: [Sheet.Event(length: Sheet.Length(type: 0))]))
        take(new, saying: "\(sheet.name(bar..<bar + 1).capitalizedFirst) has another voice for the \(staff == 0 ? "right" : "left") hand: a rest, which you can tap.")
    }

    /// The switch, and what the app did by itself: each change by itself can be looked at and taken back.
    private var corrected: some View {
        let shown = fixes.items.indices.filter { fixes.items[$0].isDoubt || correctsScans || fixes.items[$0].change.kind == .later }, now = shown.isEmpty ? nil : shown[min(looked, shown.count - 1)]
        let row = width < 1100 ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))
        return row {
            HStack(spacing: 10) {
                Toggle(NoteSign.fixing.name, nil, isOn: Binding { correctsScans } set: { on in
                    let old = sheet
                    remember()
                    (correctsScans, looked) = (on, 0)
                    fixes.set(on, in: &sheet)
                    follow(from: old)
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
                            follow(from: old)
                            change(from: old, by: "\(item.isMade ? "Take back" : "Correct it") “\(item.words(in: sheet))”")
                            goal = item.change.bars.lowerBound
                        }
                        .buttonStyle(.tall).fixedSize()
                    }
                    if item.isDoubt && !item.isMade || item.change.kind == .later && item.isMade && !item.isDoubt {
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
        let fault = excess == 0 ? (bar.isRepaired ? bar.repair?.hasPrefix("not certain") == true ? ": \(bar.repair!). Please compare" : ": changed until it added up (\(bar.repair ?? "lengths")). Please compare" : "") : !loose.isEmpty ? ": \(loose.joined(separator: ", ")) part of a group that lacks a note" : ": \(Self.words(abs(excess))) too \(excess > 0 ? "long" : "short")"
        if keys == .change { return sheet.said(of: pick) + (sheet.bars(of: pick)?.count == 1 ? fault : "") }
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
        } else if let range = pick.bars, pick.hand == 2 { edit { try $0.deleteBars(range) } } else {
            guard let own = sheet.chosen(on, rests: true).first else { return refuse("Choose notes or bars first.") }
            var new = sheet
            new.delete(on)
            // What stands there now.
            let events = new.bars[own.spot.bar].voices[own.spot.voice].events, place = events.indices.filter { events[$0].gap == nil }.min { abs($0 - own.spot.event) < abs($1 - own.spot.event) } ?? 0
            let pitch = own.pitches.flatMap { $0.min() }.map { min($0, events[place].pitches.count - 1) }
            take(new, pick: Pick([Spot(bar: own.spot.bar, voice: own.spot.voice, event: place, pitch: events[place].pitches.count == 1 ? 0 : pitch)]))
        }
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
                    Tempo("Tempo", nil, usual: nil, $sheet.tempo, 10...400) { sheet.metres[0].tempo($0) }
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
                    Number("Beats in a bar", nil, usual: nil, Binding { sheet.time(at: from).beats } set: { sheet.setTime(Sheet.Time(beats: $0, unit: sheet.time(at: from).unit), at: from) }, 1...32) { "\($0)" }
                    LabeledContent("Each beat") {
                        Picker("Each beat", nil, selection: Binding { sheet.time(at: from).unit } set: { sheet.setTime(Sheet.Time(beats: sheet.time(at: from).beats, unit: $0), at: from) }) {
                            Text("Whole").tag(1)
                            Text("Half").tag(2)
                            Text("Quarter").tag(4)
                            Text("Eighth").tag(8)
                            Text("Sixteenth").tag(16)
                            Text("Thirty-second").tag(32)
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

/// The arrows of a keyboard with letters, by themselves and with the keys that are named here. iPadOS keeps them for itself where a key command does not ask to come first, and `keyboardShortcut` never asks. It listens while no field is open: a field moves its cursor with them.
private struct ArrowKeys: UIViewRepresentable {
    let isOn: Bool, along: [UIKeyModifierFlags], upright: [UIKeyModifierFlags], press: (String, UIKeyModifierFlags) -> Void

    func makeUIView(context: Context) -> Ear { Ear() }
    func updateUIView(_ ear: Ear, context: Context) {
        (ear.isOn, ear.press) = (isOn, press)
        ear.keys = [UIKeyCommand.inputRightArrow, UIKeyCommand.inputLeftArrow].flatMap { key in along.map { (key, $0) } } + [UIKeyCommand.inputUpArrow, UIKeyCommand.inputDownArrow].flatMap { key in upright.map { (key, $0) } }
        // After the update: what listened until now may answer with one of its own.
        DispatchQueue.main.async { ear.listen() }
    }

    final class Ear: UIView {
        var isOn = false, keys: [(input: String, more: UIKeyModifierFlags)] = [], press: (String, UIKeyModifierFlags) -> Void = { _, _ in }
        override var canBecomeFirstResponder: Bool { isOn }
        override var keyCommands: [UIKeyCommand]? {
            keys.map { key in
                let own = UIKeyCommand(input: key.input, modifierFlags: key.more, action: #selector(pressed))
                own.wantsPriorityOverSystemBehavior = true
                return own
            }
        }
        override func didMoveToWindow() { listen() }
        func listen() { if isOn, window != nil, !isFirstResponder { becomeFirstResponder() } }
        @objc private func pressed(_ own: UIKeyCommand) { if isOn, let input = own.input { press(input, own.modifierFlags) } }
    }
}
