import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The page of the pieces: what is practised of them, and how new ones come in.
struct PiecesView: View {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let course: Course
    @Stored var settings
    @State private var pieces = Pieces.shared
    @State private var started = false
    @State private var byPedal = false
    @State private var showsSettings = false
    @State private var showsProgress = false
    @State private var showsFiles = false
    @State private var shelf: Pieces.Shelf?
    @State private var showsCamera = false
    @State private var showsChords = false
    @State private var photo: PhotosPickerItem?
    @State private var draft: Draft?
    /// Pages from a file, to print or to read.
    @State private var pages: Taken?
    /// A piece that opens by itself.
    @State private var opened: String?
    @State private var originals = Originals.shared
    @State private var problem: String?
    @State private var leaving: String?
    /// A picture of which all bars are wanted, or only some; and the exercise that was made of these.
    @State private var page: FewBars.Source?
    @State private var made: String?

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    /// Every passage had its turn today.
    private var isDone: Bool { !course.own.isEmpty && !course.own.contains(where: course.hasWork) }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                Section { new } header: { Text("New") } footer: { Text(made.map { "“\($0)” is kept in Scales and exercises, under “Your exercises”." } ?? "Add a piece and mark the bars that go wrong: you practise them here, and in Automatic practice, in every key.") }
                if !course.own.isEmpty {
                    Section("Practised in every key") {
                        CourseView(course: course).padding(.vertical, 6)
                        ForEach(pieces.listed) { piece in ForEach(piece.excerpts) { row($0, of: piece) } }
                    }
                } else if pieces.listed.contains(where: { !$0.excerpts.isEmpty }) {
                    Section("Practised in every key") { ForEach(pieces.listed) { piece in ForEach(piece.excerpts) { row($0, of: piece) } } }
                }
                if !pieces.listed.isEmpty {
                    Section("Pieces") {
                        ForEach(pieces.listed) { piece in
                            NavigationLink { Same(PieceView(player: player, statistics: statistics, course: course, id: piece.id)) } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(piece.title)
                                        Text([piece.sheet.composer, piece.sheet.key(at: 0).name, "\(piece.sheet.bars.count) bar\(piece.sheet.bars.count == 1 ? "" : "s")"].filter { !$0.isEmpty }.joined(separator: " · "))
                                            .font(.body).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if !piece.weak.isEmpty { Text("\(piece.weak.reduce(0) { $0 + $1.count }) weak").foregroundStyle(.fairText) }
                                }
                            }
                            .deletes(piece.title, "Its passages and their progress go with it.", id: piece.id, leaving: $leaving) {
                                pieces.delete(piece.id)
                                course.forget(passages: [piece.id + "/"])
                                course.adopt(settings)
                            }
                        }
                    }
                }
                if !originals.loose.isEmpty {
                    Section {
                        ForEach(originals.loose) { one in
                            Button { pages = one } label: { Named(Words(one.title, [one.place, one.count.map { counted($0, "page") } ?? "", one.added.formatted(date: .abbreviated, time: .omitted)].filter { !$0.isEmpty }.joined(separator: " · ")), stacked: true) }
                                .deletes(one.title, "The pages go.", id: "pages-" + one.id, leaving: $leaving) { originals.delete(one) }
                        }
                    } header: { Text("Pages from files") } footer: { Text("To print as they are, or to read their notes.") }
                }
                if !pieces.listed.isEmpty {
                    Section {
                        NavigationLink("Options while playing") { OptionsPage() }.padding(.vertical, 6)
                    } footer: { Text("Bars that disappear, the other hand by the app, another key, dynamics, melody and pedal.") }
                }
                if !statistics.allTime(.passages).isEmpty {
                    Section("Errors by passage") { ErrorsView(subject: .passages, rows: settings.passageErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6) }
                }
            }
            .font(.title3)
            if isDone { Text("Everything rests until tomorrow.").font(.title3).foregroundStyle(.secondary) }
            StartButton(settings: settings, isDisabled: course.own.isEmpty || isDone || midi.connected == nil, isCovered: draft != nil || page != nil || pages != nil || showsSettings || showsProgress || shelf != nil || showsFiles || showsCamera || showsChords) { (byPedal, started) = ($0, true) }
        }
        .onPaper()
        .navigationTitle(Subject.passages.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { AboutButton(.passages, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsMenu(subject: course.subject) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .passages, color: settings.color(.wrong)) }
        .sheet(item: $shelf) { shelf in ShelfView(shelf: shelf) { open($0, of: shelf) } }
        .fullScreenCover(isPresented: $showsCamera) { Scanner { picture in read(picture) }.ignoresSafeArea() }
        .fullScreenCover(item: $draft, onDismiss: { course.adopt(settings) }) { SheetEditor(player: player, draft: $0) }
        .fullScreenCover(item: $page, onDismiss: { course.adopt(settings) }) { source in FewBars(player: player, from: source, hasWhole: true) { keep($0, $1) } }
        .fullScreenCover(isPresented: $showsChords, onDismiss: { course.adopt(settings) }) { ChordsView(player: player) }
        .sheet(item: $pages, onDismiss: { course.adopt(settings) }) { own in NavigationStack { ScorePages(taken: own, player: player, close: { pages = nil }) { read in
            pages = nil
            // Notes that came out of the file are there to be played; the pages above have to be gone first.
            if read.source == .file { Task { try? await Task.sleep(for: .seconds(0.6)); opened = read.id } }
        } }.presentationSizing(.page) }
        .navigationDestination(item: $opened) { Same(PieceView(player: player, statistics: statistics, course: course, id: $0)) }
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: PiecesView.types) { result in
            do { take(try result.get()) } catch {
                log.error("file not opened: \(error)")
                problem = "The file was not opened: \(error.localizedDescription)"
            }
        }
        .alert("Not opened", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {} message: { Text(problem ?? "") }
        .navigationDestination(isPresented: $started) { Same(SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal)) }
        .onChange(of: settings) {
            course.adopt(settings)
        }
        .onChange(of: photo) {
            guard let photo else { return }
            Task {
                do {
                    guard let data = try await photo.loadTransferable(type: Data.self), let picture = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
                    read(picture)
                } catch { problem = "The picture was not opened: \(error.localizedDescription)" }
                self.photo = nil
            }
        }
        .onChange(of: Inbox.shared.file, initial: true) {
            guard let file = Inbox.shared.file else { return }
            Inbox.shared.file = nil
            take(file)
        }
        .onAppear {
            course.adopt(settings)
            course.focus(on: nil)
            if draft == nil, page == nil, let left = Draft.kept, left.work.isExercise != true { draft = left }
            Inbox.shared.isOpen = true
        }
    }

    static let types: [UTType] = [.image, .pdf, .xml, .zip] + ["musicxml", "mxl"].compactMap { UTType(filenameExtension: $0) }

    @ViewBuilder private var new: some View {
        LazyVGrid(columns: Array(repeating: GridItem(spacing: 12), count: 3), spacing: 12) {
            if PhotoReader.isThere {
                if Scanner.isThere { way("Camera", "camera") { showsCamera = true } }
                PhotosPicker(selection: $photo, matching: .images) { Way(title: "Photo or screenshot", image: "photo") }.buttonStyle(.plain)
                PasteButton(payloadType: Pasted.self) { items in if let picture = items.first?.picture { Task { @MainActor in read(picture) } } }.labelStyle(.titleAndIcon).buttonBorderShape(.roundedRectangle(radius: 10)).controlSize(.large)
                    // The system draws it; behind it stands the tile of the others.
                    .frame(maxWidth: .infinity, minHeight: 52).background(Color.track.opacity(0.5), in: .rect(cornerRadius: 10))
            }
            way("From Files", "folder") { showsFiles = true }
            way("Write by hand", "square.and.pencil") {
                var sheet = Sheet()
                sheet.bars = [Sheet.Bar(clefs: [.treble, .bass], time: Sheet.Time(), sharps: 0)]
                draft = Draft(Work(id: Pieces.newID(), sheet: sheet, source: .hand), isNew: true)
            }
            way("Play chords", "pianokeys") { showsChords = true }
            ForEach(pieces.shelves) { shelf in way(shelf.title, shelf.id == "Own" ? "books.vertical" : "book.closed") { self.shelf = shelf } }
        }
        .padding(.vertical, 6)
    }

    private func way(_ title: String, _ image: String, _ go: @escaping () -> Void) -> some View { Button(action: go) { Way(title: title, image: image) }.buttonStyle(.plain) }

    struct Way: View {
        let title: String, image: String
        var body: some View {
            Label(title, systemImage: image).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 52)
                .background(Color.track.opacity(0.5), in: .rect(cornerRadius: 10)).foregroundStyle(Color.accentColor)
        }
    }

    private func row(_ excerpt: Excerpt, of piece: Work) -> some View {
        let items = pieces.items(of: excerpt, piece).filter(settings.playing.takes), known = items.filter { course[$0].stage == .known }.count, clean = course.pace(of: excerpt.id)
        let keys = Set(pieces.items(of: excerpt, piece).compactMap { Int($0.split(separator: ":").last!) }).count
        return Toggle(Words(piece.name(excerpt), nil), isOn: Binding { excerpt.isOn } set: { on in
            var piece = piece
            if let index = piece.excerpts.firstIndex(where: { $0.id == excerpt.id }) { piece.excerpts[index].isOn = on }
            pieces.save(piece)
            course.adopt(settings)
        }) {
            VStack(alignment: .leading, spacing: 2) {
                Text(piece.name(excerpt))
                Text("\(known) of \(items.count) known · \(clean == 0 ? "not clean yet" : "clean at \(Int((clean * 100).rounded()))% of the tempo")" + (keys == 15 ? "" : keys == 0 ? " · off the keyboard" : " · in \(keys) of 15 keys: the others would leave the keyboard")).font(.body).foregroundStyle(.secondary)
            }
        }
        .swipeActions {
            Button("Delete", role: .destructive) {
                var piece = piece
                piece.excerpts.removeAll { $0.id == excerpt.id }
                pieces.save(piece)
                course.forget(passages: [excerpt.id + ":"])
                course.adopt(settings)
            }
        }
    }

    private func open(_ entry: Pieces.Shelf.Entry, of shelf: Pieces.Shelf) {
        do { _ = try pieces.open(entry, of: shelf) } catch {
            log.error("\(entry.title, privacy: .public): \(error, privacy: .public)")
            problem = "“\(entry.title)” cannot be shown."
        }
        // An exercise that is practised in every key at once is there to be started.
        if entry.whole == true { course.adopt(settings) }
    }

    /// A file from Files or from another app: a score or a picture.
    private func take(_ url: URL) {
        let secured = url.startAccessingSecurityScopedResource()
        defer {
            if secured { url.stopAccessingSecurityScopedResource() }
            // The system's copy of a file that another app handed over.
            if url.deletingLastPathComponent().lastPathComponent == "Inbox" { try? FileManager.default.removeItem(at: url) }
        }
        var data = Data()
        do {
            data = try Data(contentsOf: url)
            if let picture = UIImage(data: data) {
                log.notice("file taken in: \(url.lastPathComponent), \(data.count) bytes, a picture of \(Int(picture.size.width)) x \(Int(picture.size.height))")
                return read(picture)
            }
            if let own = PDFDocument(data: data), own.pageCount > 0 {
                log.notice("file taken in: \(url.lastPathComponent), \(data.count) bytes, a PDF of \(own.pageCount) pages")
                return pages = try originals.take(pages: data, url.lastPathComponent, from: "Files", for: ScorePiece(title: url.deletingPathExtension().lastPathComponent, composer: ""))
            }
            _ = try originals.take(notes: data, url.lastPathComponent, from: "Files", for: ScorePiece(title: url.deletingPathExtension().lastPathComponent, composer: ""))
        } catch {
            log.error("file not taken in: \(url.lastPathComponent), \(data.count) bytes\(data.isEmpty ? "" : ", kept as " + log.keep(data, url.lastPathComponent)): \(error)")
            problem = "\(url.lastPathComponent): \((error as? Sheet.Unfit)?.description ?? error.localizedDescription)"
        }
    }

    /// The picture, with the choice of all of it or only some of its bars.
    private func read(_ picture: UIImage) {
        showsCamera = false
        guard PhotoReader.isThere else { return problem = "This copy of the app has no reader of pictures." }
        page = .picture(picture)
    }

    private func keep(_ work: Work, _ starts: Bool) {
        course.adopt(settings)
        guard work.isExercise == true else { return }
        made = work.title
        guard starts, let own = work.excerpts.first else { return }
        course.focus(on: own.id)
        // The page above has to be gone first.
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            (byPedal, started) = (false, true)
        }
    }
}

/// A file that another app handed over.
@MainActor @Observable
final class Inbox {
    static let shared = Inbox()
    var file: URL?
    /// The list of pieces is there and takes it.
    @ObservationIgnored var isOpen = false
}

private struct Pasted: Transferable {
    let picture: UIImage
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { data in
            guard let picture = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
            return Pasted(picture: picture)
        }
    }
}

/// Ready scores, by title, or by composer where they stand in that order.
private struct ShelfView: View {
    @Environment(\.dismiss) private var dismiss
    let shelf: Pieces.Shelf
    let open: (Pieces.Shelf.Entry) -> Void
    @State private var search = ""

    var body: some View {
        let found = search.isEmpty ? shelf.entries : shelf.entries.filter { ($0.title + " " + $0.composer + " " + $0.heading).localizedStandardContains(search) }
        NavigationStack {
            PaperList {
                if shelf.id == "Own" { ForEach(found) { row($0, $0.composer) } } else {
                    ForEach(shelf.headings.filter { name in found.contains { $0.heading == name } }, id: \.self) { name in
                        Section(name) { ForEach(found.filter { $0.heading == name }) { row($0, $0.group == nil ? "" : $0.composer) } }
                    }
                }
            }
            .font(.title3)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Title or composer")
            .navigationTitle(shelf.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationSizing(.page)
    }

    private func row(_ entry: Pieces.Shelf.Entry, _ composer: String) -> some View {
        Button {
            open(entry)
            dismiss()
        } label: {
            HStack {
                Text(entry.title).foregroundStyle(.primary)
                Spacer()
                Text(composer).foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// A piece: played, listened to, and its passages chosen by a finger.
struct PieceView: OpenPage {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let course: Course
    let id: String
    nonisolated var page: String { id }
    @State private var pieces = Pieces.shared
    @Stored var settings
    @State private var plate: Plate?
    @State private var problem: String?
    @State private var marked: Range<Int>?
    @State private var places = BarPlaces()
    @State private var hand = 2
    @State private var sharps: Int?
    @State private var part: SightReader.Part?
    @State private var drill: Exercise?
    @State private var draft: Draft?
    @State private var listening: (start: Double, bars: Range<Int>, clock: Sheet.Clock)?
    @State private var message: String?
    @State private var showsSettings = false
    @State private var showsOptions = false
    @State private var prints = false
    @State private var showsPages = false
    @State private var showsScores = false
    /// Other notes of the piece, opened from its scores.
    @State private var other: String?
    /// What a later version of the app read otherwise in its picture; whether it would have to be read anew for that, and how far that is.
    @State private var changes: [ScanKept.Change] = []
    @State private var isOld = false
    @State private var progress: Double?

    /// An exercise of Technique for what a passage needs.
    private struct Exercise: Hashable {
        let settings: Settings
        static func == (a: Exercise, b: Exercise) -> Bool { a.settings == b.settings }
        func hash(into hasher: inout Hasher) { hasher.combine(settings.technique.materials) }
    }

    private var piece: Work? { pieces[id] }
    /// The pages that its notes were read from.
    private var original: Taken? { piece.flatMap(Originals.shared.pages) }
    private func show(_ new: Work) {
        (showsPages, showsScores) = (false, false)
        if new.id != id { other = new.id }
    }
    /// Bars that a change of the notes took away are no longer chosen.
    private var chosen: Range<Int>? {
        get { marked.map { $0.clamped(to: 0..<(piece?.sheet.bars.count ?? 0)) }.flatMap { $0.isEmpty ? nil : $0 } }
        nonmutating set { marked = newValue }
    }
    private var bars: Range<Int> { chosen ?? 0..<(piece?.sheet.bars.count ?? 0) }
    /// Of the first bar that is played.
    private var tempo: Int { max(10, Int((piece.map { $0.sheet.speed(at: bars.isEmpty ? 0 : bars.lowerBound) } ?? 60) * Double(settings.playing.tempo) / 100)) }

    var body: some View {
        VStack(spacing: 0) {
            if let piece {
                controls(piece)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if !changes.isEmpty { later(piece) } else if isOld { older }
                        if let plate {
                            let missing = plate.engraving.missing.sorted()
                            if let bar = missing.first {
                                Text((missing.count == 1 ? piece.sheet.name(bar..<bar + 1).capitalizedFirst + " is" : "Bars \(missing.map { "\(piece.sheet.number($0))" }.joined(separator: ", ")) are") + " missing here. The app has noted why.").foregroundStyle(.secondary)
                            }
                            LazyVStack(spacing: 16) {
                                ForEach(plate.engraving.lines.indices, id: \.self) { number in
                                    let line = SheetLine(plate: plate, number: number, tint: { tint($0, piece) }, position: listening == nil ? nil : position, cursor: settings.cursor)
                                    VStack(spacing: 2) {
                                        SwingMarks(plate.engraving.piece, plate.engraving.piece.lines[number], width: SheetLine.width - Drawing.margin)
                                        SheetLine.Numbers(line: line, shown: settings.playing.numbers, name: { piece.sheet.number($0) })
                                        line.stands(in: places)
                                    }
                                }
                            }
                            .choosesBars(Binding { chosen } set: { (chosen, message) = ($0, nil) }, places) { piece.sheet.name($0..<$0 + 1).capitalizedFirst }
                        } else if let problem { Text(problem) } else { ProgressView().frame(maxWidth: .infinity).padding(60) }
                    }
                    .padding(20)
                }
                // After a keyboard in a sheet the music else goes on under the buttons below (iPadOS 27.2, held across).
                .clipped()
                Divider()
                actions(piece)
            }
        }
        .onPaper()
        .navigationTitle(piece?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            NavigationLink("Step by step") { Same(LearningView(player: player, statistics: statistics, course: course, id: id)) }
            if original != nil {
                Menu("Print", systemImage: "printer") {
                    Button("The app's version", systemImage: "music.note") { prints = true }
                    Button("The original pages", systemImage: "doc.richtext") { showsPages = true }
                }
            } else { Button("Print", systemImage: "printer") { prints = true } }
            Button("Scores", systemImage: "books.vertical") { showsScores = true }
            SettingsButton(shows: $showsSettings)
            Button("Options") { showsOptions = true }
            Button("Change notes") { if let piece { draft = Draft(piece, picture: UIImage(contentsOfFile: pieces.picture(id).path), bars: chosen, isNew: false) } }
        }
        .sheet(isPresented: $showsSettings) { SettingsMenu(subject: .passages) }
        .sheet(isPresented: $showsOptions) {
            NavigationStack { OptionsPage().toolbar { Button("Done") { showsOptions = false } } }
        }
        .sheet(isPresented: $prints) { if let piece { PrintSheet(piece) } }
        .sheet(isPresented: $showsPages) { if let original { NavigationStack { ScorePages(taken: original, player: player, close: { showsPages = false }) { show($0) } }.presentationSizing(.page) } }
        .sheet(isPresented: $showsScores) { if let piece { ScoresSheet(piece: piece, player: player) { show($0) } } }
        .navigationDestination(item: $other) { Same(PieceView(player: player, statistics: statistics, course: course, id: $0)) }
        .navigationDestination(item: $part) { Same(SightReadingView(player, statistics, course, settings, waiting: false, part: $0)) }
        .fullScreenCover(item: $draft, onDismiss: { course.adopt(settings) }) { SheetEditor(player: player, draft: $0) }
        .task(id: piece?.sheet) { await engrave() }
        .task(id: piece) { await look() }

        .onPedal { if draft == nil, !showsOptions, !showsSettings, !prints, !showsPages, !showsScores, piece != nil { play() } }
        .onAppear {
            pieces.complete(id)
        }
        .onDisappear { hush() }
    }

    // MARK: What the app reads better by now

    private func look() async {
        guard let piece, piece.source == .picture else { return }
        let own = await pieces.reading(id)?.changes ?? [], isOld = await PhotoReader.isOld(piece)
        if !Task.isCancelled { (changes, self.isOld) = (own, isOld) }
    }

    /// Which bars were corrected, and which are only read otherwise: the user looks at them, takes them back, or is content.
    private func later(_ piece: Work) -> some View {
        let made = changes.filter(\.isMade), offered = changes.filter { !$0.isMade }
        return VStack(alignment: .leading, spacing: 12) {
            if !made.isEmpty { Text("The app reads this page better now. It corrected \(piece.sheet.names(made)).") }
            if !offered.isEmpty { Text("\(made.isEmpty ? "The app now reads" : "It also reads") \(piece.sheet.names(offered)) otherwise. \(offered.count == 1 ? "It stays as you have it" : "They stay as you have them"), and you choose bar by bar.") }
            HStack(spacing: 12) {
                Button("Look at \(changes.count == 1 ? "it" : "them")", systemImage: "doc.viewfinder") { draft = Draft(piece, picture: UIImage(contentsOfFile: pieces.picture(id).path), bars: changes[0].bar..<changes[0].bar + 1, isNew: false) }.buttonStyle(.tall)
                if !made.isEmpty { Button(made.count == 1 ? "Take it back" : "Take all back", systemImage: "arrow.uturn.backward") { settle(takesBack: true) }.buttonStyle(.tall) }
                Button(made.isEmpty ? "Leave all as it is" : "All right", systemImage: "checkmark") { settle(takesBack: false) }.buttonStyle(.tall)
            }
        }
        .font(.title3)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: 16))
    }

    private func settle(takesBack: Bool) { Task { await pieces.settle(id, takesBack: takesBack); await look() } }

    private var older: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("The app reads photos better than on the day when it read this one. If you let it read the photo again, your notes stay as they are, and you choose bar by bar.")
            if let progress { ProgressView(value: progress).frame(maxWidth: 420) } else { Button("Read the photo again", systemImage: "arrow.clockwise") { readAgain() }.buttonStyle(.tall) }
        }
        .font(.title3)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: 16))
    }

    private func readAgain() {
        progress = 0
        Task {
            do {
                try await PhotoReader.readAgain(id) { share in
                    Task { @MainActor in if progress != nil { progress = share } }
                    return true
                }
                if await pieces.reading(id)?.changes == nil { message = "The app reads it as you have it." }
            } catch {
                log.error("\(id) not read again: \(error, privacy: .public)")
                message = "No notes were found in the photo this time. Your piece stays as it is."
            }
            progress = nil
            await look()
        }
    }

    private func engrave() async {
        guard let sheet = piece?.sheet.fitted else { return }
        let made = await Task.detached(priority: .userInitiated) { Result { try Plate(sheet) } }.value
        switch made {
        case .success(let new): (plate, problem) = (new, nil)
        case .failure(let error): 
            log.error("not shown: \(error, privacy: .public)")
            (plate, problem) = (nil, "This score cannot be shown.")
        }
    }

    private func controls(_ piece: Work) -> some View {
        VStack(spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 28) { how; what(piece); often(piece) }
                VStack(spacing: 10) {
                    HStack(spacing: 28) { how }
                    HStack(spacing: 28) { what(piece); often(piece) }
                }
                VStack(spacing: 10) {
                    HStack(spacing: 28) { how }
                    HStack(spacing: 28) { what(piece) }
                    HStack(spacing: 28) { often(piece) }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                ForEach([Words.free, .pushes], id: \.name) { Explanation(about: "\($0.name): \($0.about!)") }
            }
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 10)
    }

    @ViewBuilder private var how: some View {
        Picker("Beat", nil, selection: $settings.playing.isFree) {
            Text("Metronome").tag(false)
            Text("Free tempo").tag(true)
        }
        .pickerStyle(.segmented).fixedSize()
        // Its place stays, so that nothing beside it moves.
        BareNumber("Tempo", nil, $settings.playing.tempo, 20...150, step: 5) { "\($0)% (\(shown(tempo).prefix { $0 != " " }))" }.opacity(settings.playing.isFree ? 0 : 1).disabled(settings.playing.isFree)
    }

    @ViewBuilder private func what(_ piece: Work) -> some View {
        Picker("Hands", nil, selection: $hand) {
            Text("Both").tag(2)
            Text("Right").tag(0)
            Text("Left").tag(1)
        }
        .pickerStyle(.segmented).fixedSize()
        HStack(spacing: 4) {
            Text("Key")
            Picker("Key", nil, selection: $sharps) {
                Text("\(piece.sheet.key(at: 0).name), its own").tag(Int?.none)
                ForEach(-7...7, id: \.self) { own in Text(MusicKey(rawValue: own + (piece.sheet.isMinor ? 22 : 7)).name).tag(Int?.some(own)) }
            }
        }
        .fixedSize()
    }

    @ViewBuilder private func often(_ piece: Work) -> some View {
        Menu {
            Picker("How often", nil, selection: times) { ForEach(Times.allCases, id: \.self) { Text($0.rawValue) } }
        } label: { Label(times.wrappedValue.rawValue, systemImage: "repeat").frame(minWidth: 244, alignment: .leading) }
            .fixedSize()
        if piece.sheet.hasRepeats(bars) { Toggle("Repeats as printed", nil, isOn: $settings.playing.asPrinted).fixedSize() }
    }

    private enum Times: String, CaseIterable { case once = "Once", again = "Again and again", faster = "Get faster when perfect" }
    /// Only with the metronome there is a speed to push.
    private var times: Binding<Times> {
        Binding { settings.playing.pushes && !settings.playing.isFree ? .faster : settings.playing.repeats ? .again : .once } set: {
            (settings.playing.repeats, settings.playing.pushes) = ($0 == .again, $0 == .faster)
            if $0 == .faster { settings.playing.isFree = false }
        }
    }
    /// By the beats of the first bar that is played.
    private func shown(_ tempo: Int) -> String { (piece?.sheet.metres[bars.lowerBound].tempo(tempo)) ?? "\(tempo) quarter notes a minute" }

    private func part(at tempo: Int) -> SightReader.Part {
        SightReader.Part(id: id, bars: bars, tempo: tempo, sharps: sharps, hand: hand == 2 ? nil : hand, isFree: settings.playing.isFree, repeats: settings.playing.repeats, pushes: settings.playing.pushes, asPrinted: settings.playing.asPrinted)
    }

    /// It was pushed to its limit today, each of its movements.
    private var rests: Bool { settings.playing.pushes && !settings.playing.isFree && (piece.map { part(at: tempo).movements(of: $0.sheet) } ?? []).allSatisfy { Speeds.shared.rests($0.speed, 0) } }
    private func fastest(_ piece: Work) -> String? {
        let all = part(at: tempo).movements(of: piece.sheet), best = all.compactMap { own in
            Speeds.shared.best[own.speed + ":0"].map { best in
                let name = all.count > 1 ? piece.sheet.movements.first { $0.contains(own.bars.lowerBound) }.flatMap(piece.sheet.name(ofMovement:)).map { "\($0) " } ?? "" : ""
                return "\(name)\(piece.sheet.metres[own.bars.lowerBound].tempo(best.tempo)), \(best.at.formatted(date: .abbreviated, time: .omitted))"
            }
        }
        return best.isEmpty ? nil : "Fastest clean: " + best.joined(separator: " · ")
    }

    private func actions(_ piece: Work) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if chosen == nil {
                if piece.weak.isEmpty { Text("Tap a bar to choose it. For a passage, rest your finger on its first bar and draw to the last one.").foregroundStyle(.secondary) } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            Text("Goes wrong again and again:")
                            ForEach(piece.weak, id: \.self) { bars in Button(piece.sheet.name(bars).capitalizedFirst) { chosen = bars }.buttonStyle(.tall) }
                        }
                    }
                }
            } else {
                HStack(spacing: 14) {
                    Text(piece.sheet.name(bars).capitalizedFirst).bold()
                    Button("All bars") { chosen = nil }.buttonStyle(.tall)
                    if chosen != nil {
                        ForEach(piece.sheet.finds(bars).prefix(3)) { find in
                            if let material = find.material, let form = find.form { Button(find.name, systemImage: "figure.strengthtraining.traditional") { train(material, form, find.repeats) }.buttonStyle(.tall) } else { Text(find.name).foregroundStyle(.secondary) }
                        }
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.7)
            }
            if chosen != nil, let page = UIImage(contentsOfFile: pieces.picture(id).path) {
                Button("Compare with the page", systemImage: "doc.viewfinder") { draft = Draft(piece, picture: page, bars: chosen, isNew: false) }.buttonStyle(.tall)
            }
            if chosen?.count == 1, let bar = chosen?.lowerBound, let own = Accompaniment(piece.sheet, bar: bar, id: "\(id)/\(bar)"), !settings.harmony.own.contains(where: { $0.id == own.id }) {
                Button("Use the left hand under other chords", systemImage: "pianokeys") { use(own) }.buttonStyle(.tall)
            }
            if let message { Text(message).foregroundStyle(.secondary) }
            if let best = fastest(piece) { Text(best).foregroundStyle(.secondary) }
            HStack(spacing: 16) {
                Button { listening == nil ? listen(piece) : hush() } label: { Label(listening == nil ? "Listen" : "Stop", systemImage: listening == nil ? "speaker.wave.2.fill" : "stop.fill").frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 6) }.buttonStyle(.bordered)
                Button { play() } label: { Label(rests ? "Rests until tomorrow" : midi.connected == nil ? "Keyboard disconnected" : "Play", systemImage: "play.fill").frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 6) }.buttonStyle(.main).disabled(rests)
                Button { practise(piece) } label: { Label(isPractised(piece) ? "Practised in every key" : "Practise in every key", systemImage: isPractised(piece) ? "checkmark" : "plus").frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 6) }
                    .buttonStyle(.bordered).disabled(isPractised(piece))
                Menu {
                    ForEach([1, 2], id: \.self) { octaves in
                        Button(octaves == 1 ? "One octave apart" : "Two octaves apart", systemImage: isPractised(piece, octaves) ? "checkmark" : "plus") { practise(piece, octaves) }.disabled(isPractised(piece, octaves) || !piece.fits(bars, octaves))
                    }
                } label: { Label("Theme in both hands", systemImage: "equal").frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 6) }
                    .buttonStyle(.bordered).menuOrder(.fixed)
            }
            .lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 14)
        .navigationDestination(item: $drill) { Same(SightReadingView(player, statistics, Course(.technique, $0.settings), $0.settings, waiting: false)) }
    }

    /// Chosen bars, else how the last plays of a bar went.
    private func tint(_ bar: Int, _ piece: Work) -> Color? {
        if chosen?.contains(bar) == true { return .accentColor.opacity(0.18) }
        guard let plays = piece.plays[bar]?.suffix(3), !plays.isEmpty else { return nil }
        let share = plays.reduce(0) { $0 + $1.share } / Double(plays.count)
        return settings.color(piece.isWeak(bar) || share < 0.75 ? .wrong : share < 0.95 || plays.contains(where: \.isSlow) ? .off : .right).opacity(0.28)
    }

    private func isPractised(_ piece: Work, _ apart: Int? = nil) -> Bool { piece.excerpts.contains { $0.bars == bars && $0.isOn && $0.apart == apart } }

    /// `apart`: its theme in both hands, so many octaves apart.
    private func practise(_ piece: Work, _ apart: Int? = nil) {
        guard !bars.isEmpty else { return }
        pieces.add(bars, of: id, apart: apart)
        course.adopt(settings)
        message = "\(piece.sheet.name(bars).capitalizedFirst)\(apart == nil ? "" : ", its theme in both hands"): in every key from now on, under “\(piece.isExercise == true ? "Scales and exercises" : "Learn a piece")” and in Automatic practice."
    }

    /// Its left hand goes under progressions, and under tunes in the same metre.
    private func use(_ own: Accompaniment) {
        settings.harmony.own.append(own)
        message = own.ticks == 1920 ? "The left hand of bar \(chosen!.lowerBound + 1) now comes in Progressions and Lead sheets, with the notes of each chord." : "The left hand of bar \(chosen!.lowerBound + 1) now comes in Lead sheets in the same metre, with the notes of each chord."
    }

    private func play() {
        if rests { return }
        hush()
        guard midi.connected != nil, !bars.isEmpty else { return }
        part = part(at: tempo)
    }

    private func train(_ material: String, _ form: Drill.Form, _ repeats: Int) {
        hush()
        var own = settings
        own.autoTechnique = false
        (own.technique.materials, own.technique.forms, own.technique.drill.repeats) = ([material], [form], repeats)
        drill = Exercise(settings: own)
    }

    private func listen(_ piece: Work) {
        do {
            let order = piece.sheet.order(bars).map { $0 - bars.lowerBound }
            var sheet = piece.sheet.fitted.excerpt(bars)
            sheet.tempo = Int(piece.sheet.speed(at: bars.lowerBound).rounded())
            if let sharps { sheet = try sheet.transposed(to: sharps) }
            let start = try player.perform(sheet.sounding(tempo: tempo, staff: hand == 2 ? nil : hand, order: order)), own = bars, clock = sheet.clock(tempo: tempo, order: order)
            listening = (start, own, clock)
            Task {
                try? await Task.sleep(for: .seconds(start - SightReader.now + clock.end))
                if listening?.start == start { listening = nil }
            }
        } catch {
            log.error("not played: \(error, privacy: .public)")
            message = "The iPad cannot play it just now."
        }
    }

    private func hush() {
        guard listening != nil else { return }
        listening = nil
        player.stop()
    }

    private func position(_ date: Date) -> Double? {
        guard let listening, let plate else { return nil }
        let tick = listening.clock.tick(SightReader.now - listening.start) + Double(plate.begins[listening.bars.lowerBound])
        return tick < Double(plate.begins[listening.bars.upperBound]) ? tick : nil
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
