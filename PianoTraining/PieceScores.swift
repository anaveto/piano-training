import PhotosUI
import SwiftUI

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
    @State private var originals = Originals.shared

    private var list: ScoreList { ScoreList(desk: desk, piece: piece, listed: listed, hasParts: hasParts, own: own, use: use) }

    var body: some View {
        let list = list, all = list.all, used = list.used, hasReady = list.ready != nil, notes = all.filter { $0.kind != .pages }, pages = all.filter { $0.kind == .pages }
        if hasReady || !all.isEmpty {
            Section("Score") {
                if hasReady || used != nil {
                    Button("Work on it", systemImage: "music.note") { open(used, true) }
                    Button("Print the app's version", systemImage: "printer") { list.printOut() }
                }
                if let best = list.original { Button("Print the original pages", systemImage: "printer") { desk.pages = best } }
            }
            Section {
                if let readyID = list.readyID { line(id: readyID, title: "In the app", detail: list.readyDetail, isUsed: list.usesReady) { open(readyID, false) } use: { list.chooseReady() } }
                ForEach(notes) { one in
                    line(id: one.work ?? one.id, title: one.kind == .reading ? "Notes read from pages" : "Notes from a file", detail: list.detail(one), isUsed: used == one.work) { open(one.work, false) } use: { if let work = one.work { list.choose(work) } }
                        .deletes("Notes from \(one.place)", "Its passages and their progress go with it.", id: one.id, leaving: Bindable(desk).leaving) { originals.delete(one) }
                }
                ForEach(pages) { one in
                    Button { desk.pages = one } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "doc.richtext").frame(width: 30)
                            Named(Words("Original pages", list.detail(one)), stacked: true)
                        }
                    }
                    .deletes("Pages from \(one.place)", "Notes that were read from them stay.", id: one.id, leaving: Bindable(desk).leaving) { originals.delete(one) }
                }
            } header: { Text("Scores of this piece") } footer: { Text("Everything you get stays here until you swipe it away. The marked notes are the ones that “Work on it” and “Print the app's version” take.") }
        }
        Section {
            way(.imslp, piece.page == nil ? "Search there. Scans of printed editions, free" : "Its page there. Scans of printed editions, free")
            way(.museScore, (piece.museScore ?? "").isEmpty ? "Search there. Downloads need a subscription" : "A version that fits. Downloads need a subscription")
            way(.archive, list.archived)
            Menu {
                ForEach([ScorePlace.mutopia, .musopen, .freeScores, .bavarian, .web]) { place in Button(place.rawValue) { desk.finder = place } }
            } label: { row("Other places", "Mutopia, Musopen, free-scores.com, Bavarian State Library, any page of the web", "globe") }
            Button { desk.showsFiles = true } label: { row("Open a file", "PDF, MusicXML or a picture", "folder") }
            if Scanner.isThere { Button { desk.showsCamera = true } label: { row("Photograph the pages", "From your own book", "camera") } }
            PhotosPicker(selection: Bindable(desk).photos, matching: .images) { row("Choose pictures of the pages", "From your photos", "photo.on.rectangle") }
        } header: { Text(all.isEmpty && !hasReady ? "Get a score" : "Get another score") } footer: { Text(list.advice) }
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

    /// Notes: the circle says which are in use, and the row opens them.
    private func line(id: String, title: String, detail: String, isUsed: Bool, open: @escaping () -> Void, use: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Button(action: use) { Image(systemName: isUsed ? "largecircle.fill.circle" : "circle").frame(width: 30, height: 44).contentShape(.rect) }
                .buttonStyle(.borderless).accessibilityLabel(isUsed ? "In use" : "Use these notes").accessibilityAddTraits(isUsed ? .isSelected : [])
            Button(action: open) { Named(Words(title, detail), stacked: true).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }.buttonStyle(.borderless)
        }
        .id(id)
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

    private var owner: ScoreOwner { ScoreOwner(piece: piece) }

    var body: some View {
        let owner = owner, own = owner.asked
        NavigationStack {
            PaperList {
                PieceScores(desk: desk, piece: own, listed: owner.listed, own: owner.own, open: { id, _ in if let work = owner.open(id, on: desk) { show(work) } }) { owner.use($0) }
            }
            .font(.title3)
            .navigationTitle("Scores")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .opensScores(desk, of: own, player: player) { owner.use($0.id); show($0) }
        }
        .presentationSizing(.page)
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
            .sheet(item: $desk.printed) { PrintSheet($0) }
            .fullScreenCover(isPresented: $desk.showsCamera) { Scanner(take: { _ in }, takeEach: { desk.take($0, from: "Camera", for: piece) }).ignoresSafeArea() }
            .fileImporter(isPresented: $desk.showsFiles, allowedContentTypes: PiecesView.types) { desk.take($0, for: piece, done: done) }
            .onChange(of: desk.photos) {
                guard !desk.photos.isEmpty else { return }
                let chosen = desk.photos
                desk.photos = []
                Task { await desk.take(photos: chosen.map { photo in { try? await photo.loadTransferable(type: Data.self) } }, for: piece) }
            }
            .alert("Not opened", isPresented: Binding { desk.problem != nil } set: { if !$0 { desk.problem = nil } }) {} message: { Text(desk.problem ?? "") }
    }
}
