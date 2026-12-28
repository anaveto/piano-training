import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// What lies open over the page of a piece for its scores.
@MainActor @Observable
final class ScoreDesk {
    var finder: ScorePlace?
    var pages: Taken?
    var printed: PrintSheet?
    var showsCamera = false
    var showsFiles = false
    var photos: [PhotosPickerItem] = []
    var problem: String?
    /// The score that is asked about before it goes.
    var leaving: String?
    let archive = ArchiveSearch()
}

/// The scores of a piece: what is in the app, what came in, and every way to another one. All ways are there at every piece, before a score is there and after it.
struct PieceScores: View {
    let desk: ScoreDesk
    let piece: ScorePiece
    /// The piece of the list, and whether the scores are with its parts.
    var listed: ListedPiece?
    var hasParts = false
    /// The notes that the user's own list names.
    let own: String?
    /// Opens the notes, those of a piece in Pieces or the ready score of the list: to work on them, or only to look.
    let open: (_ notes: String?, _ works: Bool) -> Void
    /// These notes are used from now on.
    let use: (String) -> Void
    @State private var pieces = Pieces.shared
    @State private var originals = Originals.shared

    private var ready: (entry: Pieces.Shelf.Entry, shelf: Pieces.Shelf)? { listed.flatMap(pieces.score) }
    private var readyID: String? { ready.map { $0.shelf.id.lowercased() + "-" + $0.entry.id } }
    /// The piece in Pieces that is in use; nothing where that is the ready score, which nobody opened yet.
    private var used: String? { originals.use(of: piece, own) }
    private var all: [Taken] { originals.of(piece) + originals.earlier(piece, own) }

    var body: some View {
        let all = all, used = used, notes = all.filter { $0.kind != .pages }, pages = all.filter { $0.kind == .pages }
        if ready != nil || !all.isEmpty {
            Section("Score") {
                if ready != nil || used != nil {
                    Button("Work on it", systemImage: "music.note") { open(used, true) }
                    Button("Print the app's version", systemImage: "printer") { printOut(used) }
                }
                if let best = original(used, pages) { Button("Print the original pages", systemImage: "printer") { desk.pages = best } }
            }
            Section {
                if let ready, let readyID { line(id: readyID, title: "In the app", detail: ready.shelf.id == "Own" ? "“\(ready.entry.title)” of your own scores" : ready.entry.source ?? "a free file", isUsed: used == nil || used == readyID) { open(readyID, false) } use: { choose(ready) } }
                ForEach(notes) { one in
                    line(id: one.work ?? one.id, title: one.kind == .reading ? "Notes read from pages" : "Notes from a file", detail: detail(one), isUsed: used == one.work) { open(one.work, false) } use: { if let work = one.work { use(work); if let id = piece.id { originals.use(work, for: id) } } }
                        .deletes("Notes from \(one.place)", "Its passages and their progress go with it.", id: one.id, leaving: Bindable(desk).leaving) { originals.delete(one) }
                }
                ForEach(pages) { one in
                    Button { desk.pages = one } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "doc.richtext").frame(width: 30)
                            Named(Words("Original pages", detail(one)), stacked: true)
                        }
                    }
                    .deletes("Pages from \(one.place)", "Notes that were read from them stay.", id: one.id, leaving: Bindable(desk).leaving) { originals.delete(one) }
                }
            } header: { Text("Scores of this piece") } footer: { Text("Everything you get stays here until you swipe it away. The marked notes are the ones that “Work on it” and “Print the app's version” take.") }
        }
        Section {
            way(.imslp, piece.page == nil ? "Search there. Scans of printed editions, free" : "Its page there. Scans of printed editions, free")
            way(.museScore, (piece.museScore ?? "").isEmpty ? "Search there. Downloads need a subscription" : "A version that fits. Downloads need a subscription")
            way(.archive, archived)
            Menu {
                ForEach([ScorePlace.mutopia, .musopen, .freeScores, .bavarian, .web]) { place in Button(place.rawValue) { desk.finder = place } }
            } label: { row("Other places", "Mutopia, Musopen, free-scores.com, Bavarian State Library, any page of the web", "globe") }
            Button { desk.showsFiles = true } label: { row("Open a file", "PDF, MusicXML or a picture", "folder") }
            if Scanner.isThere { Button { desk.showsCamera = true } label: { row("Photograph the pages", "From your own book", "camera") } }
            PhotosPicker(selection: Bindable(desk).photos, matching: .images) { row("Choose pictures of the pages", "From your photos", "photo.on.rectangle") }
        } header: { Text(all.isEmpty && ready == nil ? "Get a score" : "Get another score") } footer: { Text(advice) }
        .task(id: piece) { if desk.archive.count == nil { desk.archive.look(ScoreWords(title: piece.title, composer: piece.composer)) } }
    }

    // MARK: Rows

    private func way(_ place: ScorePlace, _ about: String) -> some View { Button { desk.finder = place } label: { row(place.rawValue, about, "magnifyingglass") } }

    private func row(_ title: String, _ about: String, _ image: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: image).frame(width: 30)
            Named(Words(title, about), stacked: true)
        }
    }

    private var archived: String {
        switch desk.archive.state {
        case .asking: "Scans from libraries, free. Searching"
        case .found: desk.archive.count == 0 ? "Scans from libraries, free. Nothing with this title; other words can be tried" : "\(counted(desk.archive.count ?? 0, "scan")) from libraries, free"
        case .failed: "Scans from libraries, free. It did not answer"
        }
    }

    private func detail(_ one: Taken) -> String {
        [one.place, one.name, one.count.map { counted($0, "page") } ?? "", one.work.flatMap { pieces[$0] }.map { counted($0.sheet.bars.count, "bar") } ?? "", one.added.formatted(date: .abbreviated, time: .shortened)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Notes: the circle says which are in use, and the row opens them.
    private func line(id: String, title: String, detail: String, isUsed: Bool, open: @escaping () -> Void, use: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Button(action: use) { Image(systemName: isUsed ? "largecircle.fill.circle" : "circle").frame(width: 30, height: 44).contentShape(.rect) }
                .buttonStyle(.borderless).accessibilityLabel(isUsed ? "In use" : "Use these notes").accessibilityAddTraits(isUsed ? .isSelected : [])
            Button(action: open) { Named(Words(title, detail), stacked: true).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }.buttonStyle(.borderless)
        }
        .id(id)
    }

    /// What the app takes for the best, and what each kind of file is good for.
    private var advice: String {
        let best = ready != nil ? "The app's pick is the score that is in the app: it needs no download, plays and prints."
            : hasParts ? "The app's pick: the scores that are with its parts below."
            : piece.page != nil ? "The app's pick is IMSLP, an urtext edition there: it has what the composer wrote, and old complete editions are free."
            : !(piece.museScore ?? "").isEmpty ? "The app's pick is MuseScore: a version there was found to fit."
            : "The app knows no score of it for certain; the searches look by its name."
        return best + " All others can be taken as well.\n\nPDF is for printing: the pages come out as they were published. MusicXML is for playing, practising and correcting in the app: it holds the notes themselves. The app can also read the notes from a PDF or a picture, with mistakes that you correct."
    }

    // MARK: Print

    /// The pages of the notes in use, else those that came last.
    private func original(_ used: String?, _ pages: [Taken]) -> Taken? { used.flatMap { pieces[$0] }.flatMap(originals.pages) ?? pages.first }

    private func printOut(_ used: String?) {
        if let there = used.flatMap({ pieces[$0] }) { return desk.printed = PrintSheet(there) }
        guard let (entry, shelf) = ready else { return desk.problem = "The score is not in this copy of the app." }
        log.notice("print \(entry.id, privacy: .public) of \(shelf.id, privacy: .public)")
        desk.printed = PrintSheet(entry, of: shelf)
    }

    private func choose(_ ready: (entry: Pieces.Shelf.Entry, shelf: Pieces.Shelf)) {
        do {
            let work = try pieces.open(ready.entry, of: ready.shelf)
            use(work.id)
            if let id = piece.id { originals.use(work.id, for: id) }
        } catch {
            log.error("\(ready.entry.title): \(error)")
            desk.problem = "“\(ready.entry.title)” cannot be shown."
        }
    }
}

/// The scores of a piece that is open, over its page.
struct ScoresSheet: View {
    let piece: Work
    let player: Player
    /// Notes to be shown in its place.
    let show: (Work) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var desk = ScoreDesk()

    /// The piece on the page Repertoire that these notes belong to.
    private var belongs: String? {
        Repertoire.shared.all.first { $0.work == piece.id }?.id ?? Originals.shared.all.first { $0.work == piece.id }?.piece
            ?? (piece.id.hasPrefix("repertoire-") ? String(piece.id.dropFirst(11)) : nil)
    }

    var body: some View {
        let list = Repertoire.shared.list, listed = belongs.flatMap { list[$0] }, title = listed?.title ?? piece.sheet.title, composer = listed.map(list.composer) ?? piece.sheet.composer
        let own = ScorePiece(id: belongs, title: title, composer: composer, page: listed?.page ?? list.page(title: title, composer: composer), museScore: listed?.museScore)
        NavigationStack {
            PaperList {
                PieceScores(desk: desk, piece: own, listed: listed, own: belongs.flatMap { Repertoire.shared[$0]?.work } ?? piece.id, open: { id, _ in open(id, listed) }) { use($0) }
            }
            .font(.title3)
            .navigationTitle("Scores")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .opensScores(desk, of: own, player: player) { use($0.id); show($0) }
        }
        .presentationSizing(.page)
    }

    private func open(_ id: String?, _ listed: ListedPiece?) {
        if let there = id.flatMap({ Pieces.shared[$0] }) { return show(there) }
        guard let (entry, shelf) = listed.flatMap(Pieces.shared.score) else { return desk.problem = "The score is not in this copy of the app." }
        do { show(try Pieces.shared.open(entry, of: shelf)) } catch {
            log.error("\(entry.title): \(error)")
            desk.problem = "“\(entry.title)” cannot be shown."
        }
    }

    private func use(_ work: String) {
        guard let id = belongs, var own = Repertoire.shared[id] else { return }
        own.work = work
        Repertoire.shared.put(own)
    }
}

extension View {
    /// The pages, places, camera and files that the scores of a piece open. `done`: notes came in, ready in Pieces.
    func opensScores(_ desk: ScoreDesk, of piece: ScorePiece, player: Player, done: @escaping (Work) -> Void) -> some View { modifier(ScoreSheets(desk: desk, piece: piece, player: player, done: done)) }
}

private struct ScoreSheets: ViewModifier {
    @Bindable var desk: ScoreDesk
    let piece: ScorePiece
    let player: Player
    let done: (Work) -> Void

    func body(content: Content) -> some View {
        content
            .sheet(item: $desk.finder) { ScoreFinder(piece, at: $0, player: player, done: done).presentationSizing(.page) }
            .sheet(item: $desk.pages) { pages in NavigationStack { ScorePages(taken: pages, player: player, close: { desk.pages = nil }) { desk.pages = nil; done($0) } }.presentationSizing(.page) }
            .sheet(item: $desk.printed) { $0 }
            .fullScreenCover(isPresented: $desk.showsCamera) { Scanner(take: { _ in }, takeEach: { take($0, from: "Camera") }).ignoresSafeArea() }
            .fileImporter(isPresented: $desk.showsFiles, allowedContentTypes: PiecesView.types) { result in
                switch result {
                case .success(let file): take(file)
                case .failure(let error): desk.problem = error.localizedDescription
                }
            }
            .onChange(of: desk.photos) {
                guard !desk.photos.isEmpty else { return }
                let chosen = desk.photos
                desk.photos = []
                Task {
                    var pictures: [UIImage] = []
                    for one in chosen { if let data = try? await one.loadTransferable(type: Data.self), let picture = UIImage(data: data) { pictures.append(picture) } }
                    take(pictures, from: "Photos")
                }
            }
            .alert("Not opened", isPresented: Binding { desk.problem != nil } set: { if !$0 { desk.problem = nil } }) {} message: { Text(desk.problem ?? "") }
    }

    /// The pages of a book, each picture as sharp as a print needs it.
    private func take(_ pictures: [UIImage], from place: String) {
        desk.showsCamera = false
        do { desk.pages = try Originals.shared.take(pictures: pictures.map { PhotoReader.upright($0, most: 3500) }, from: place, for: piece) } catch {
            log.error("\(pictures.count) pictures for \(piece.title) not taken in: \(error)")
            desk.problem = "The pictures cannot be opened."
        }
    }

    private func take(_ file: URL) {
        let secured = file.startAccessingSecurityScopedResource()
        defer { if secured { file.stopAccessingSecurityScopedResource() } }
        var data = Data()
        do {
            data = try Data(contentsOf: file)
            if let picture = UIImage(data: data) { return take([picture], from: "Files") }
            if data.prefix(1024).range(of: Data("%PDF-".utf8)) != nil { return desk.pages = try Originals.shared.take(pages: data, file.lastPathComponent, from: "Files", for: piece) }
            done(try Originals.shared.take(notes: data, file.lastPathComponent, from: "Files", for: piece))
        } catch {
            log.error("file for \(piece.title) not taken in: \(file.lastPathComponent), \(data.count) bytes\(data.isEmpty ? "" : ", kept as " + log.keep(data, file.lastPathComponent)): \(error)")
            desk.problem = "\(file.lastPathComponent): \((error as? Sheet.Unfit)?.description ?? error.localizedDescription)"
        }
    }
}
