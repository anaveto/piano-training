import PhotosUI
import SwiftUI
import Vision

extension PieceSearch.Picture {
    init(_ picture: UIImage) {
        let pages = PhotoReader.pages(of: picture)
        self.init(count: pages.count, words: { await PieceSearch.words(pages[0]).map(\.text) }, sheet: { progress in try await PhotoReader.read(pages.count, from: "What is this piece", progress: progress) { pages[$0] }.sheet })
    }
}

extension PieceSearch {
    func look(at picture: UIImage) { look { Picture(picture) } }

    /// The lines of text in the upper part of the page.
    nonisolated static func words(_ picture: UIImage) async -> [KnownPiece.Line] {
        await Task.detached(priority: .userInitiated) {
            guard let image = picture.cgImage else { return [] }
            let request = VNRecognizeTextRequest()
            (request.recognitionLevel, request.usesLanguageCorrection, request.minimumTextHeight) = (.accurate, false, 0.006)
            request.recognitionLanguages = ["en-US", "de-DE", "fr-FR", "it-IT", "ru-RU"]
            do { try VNImageRequestHandler(cgImage: image).perform([request]) } catch { log.error("words not read: \(error, privacy: .public)") }
            return KnownPiece.lines((request.results ?? []).compactMap { found in found.topCandidates(1).first.map { ($0.string, $0.confidence, found.boundingBox) } })
        }.value
    }
}

extension KnownPiece {
    /// With what the app holds: its collection, its list and its scores. `pages`: one below the other, as the notes have their places. `isQuiet`: nobody waits for it.
    @MainActor static func look(_ sheet: Sheet, _ fixes: ScanFixes, _ unclear: [Sheet.Place], _ pages: [UIImage], isQuiet: Bool = false) async -> Found {
        let shelf = Pieces.shared.scores
        var words: [Line] = []
        if let first = pages.first { words = await PieceSearch.words(first) }
        let pictures = pictures(pages.map { ($0.cgImage, $0.size.height) })
        let began = Date()
        let found = await Task.detached(priority: isQuiet ? .utility : .userInitiated) { [words, pictures] in
            look(sheet, fixes, unclear, words: words, pictures: pictures, identifier: Identifier(PieceSearch.file), list: .shared, cores: isQuiet ? 1 : 4) { score($0, in: shelf) }
        }.value
        log.notice("known piece: \(found.names.first?.title ?? "none", privacy: .public), \(found.fixes.items.count { $0.change.kind == .known }) bars by it, after \(Date().timeIntervalSince(began)) s")
        return found
    }
}

/// "What is this piece?": some of it is played or photographed, and the pieces that it may be from stand in a list, the likeliest first.
struct IdentifyView: OpenPage {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let courses: Courses
    @State private var desk = IdentifyDesk()
    @State private var photo: PhotosPickerItem?
    private var search: PieceSearch { desk.search }

    var body: some View {
        PaperList {
            Section { ways } footer: { if let hint = desk.hint { Text(hint) } }
            if let problem = search.problem { Section { Text(problem).foregroundStyle(.secondary) } }
            if search.phase == .done { results }
        }
        .font(.title3)
        .safeAreaInset(edge: .top, spacing: 0) { if let own = desk.told { Added(own: own, undo: desk.undo, open: desk.open) } }
        .navigationDestination(item: $desk.opened) { id in Same(RepertoirePiece(player: player, statistics: statistics, course: courses.passages, id: id)).onAppear { desk.isBelow = true } }
        .onPaper()
        .navigationTitle("What is this piece?")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $desk.isNaming) { NameView(list: Repertoire.shared.list) { work, title, composer in desk.name(work, title, composer) } }
        .fullScreenCover(isPresented: $desk.showsCamera) { Scanner { picture in show(picture) }.ignoresSafeArea() }
        .onChange(of: photo) {
            guard let photo else { return }
            self.photo = nil
            Task { if let data = try? await photo.loadTransferable(type: Data.self), let picture = UIImage(data: data) { show(picture) } }
        }
        .onAppear {
            desk.appear()
            midi.onKey = { key, down, time, _ in search.key(key, down, time) }
        }
        .onDisappear {
            midi.onKey = nil
            UIApplication.shared.isIdleTimerDisabled = false
            desk.disappear(player)
        }
        .onChange(of: search.phase == .recording) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
        .onChange(of: midi.connected == nil) { _, isGone in desk.keyboard(isGone: isGone) }
    }

    // MARK: Play or show it

    @ViewBuilder private var ways: some View {
        switch search.phase {
        case .recording:
            HStack {
                Label("Recording", systemImage: "record.circle").foregroundStyle(.badText)
                Spacer()
                Button("Stop", systemImage: "stop.fill") { search.stop() }.buttonStyle(.main)
            }
        case .reading(let share): ProgressView(value: share) { Text("Reading the notes") }
        case .searching: HStack(spacing: 12) { ProgressView(); Text("Searching") }
        case .empty, .done:
            if midi.connected == nil { Label("Keyboard disconnected", systemImage: "pianokeys").foregroundStyle(.secondary) }
            HStack(spacing: 16) {
                if desk.goesOn { Button("Record more", systemImage: "record.circle") { desk.record(more: true, player) }.buttonStyle(.main).disabled(midi.connected == nil) }
                Button(desk.begin, systemImage: "record.circle") { desk.record(more: false, player) }.buttonStyle(.main).disabled(midi.connected == nil)
                Spacer(minLength: 0)
                if PhotoReader.isThere {
                    if Scanner.isThere { Button("Camera", systemImage: "camera") { desk.photograph(player) }.buttonStyle(.tall) }
                    PhotosPicker(selection: $photo, matching: .images) { Label("Photo", systemImage: "photo") }.buttonStyle(.tall)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private func show(_ picture: UIImage) { desk.show(player) { .init(picture) } }

    // MARK: What it may be

    @ViewBuilder private var results: some View {
        if let (own, says) = desk.heading {
            Section { row(own) } header: { Text("By the heading") } footer: { Text(says) }
        }
        if let (title, matches) = desk.likely {
            Section { rows(matches) } header: { Text(title) } footer: { Text("The play button lets you hear the passage that fits.") }
        }
        // Above the others, whose list is as long as the collection.
        if search.hasNotes {
            Section {
                if desk.offersEveryKey { Button("Search in every key", systemImage: "arrow.up.arrow.down") { desk.everyKey(player) } }
                Button("It is another piece", systemImage: "square.and.pencil") { desk.askName(player) }
            } header: { if let advice = desk.advice { Text(advice).textCase(nil).font(.title3) } } footer: { Text("Name a piece that is not here, and the next search finds it by what you played or photographed.") }
        }
        if let (title, matches) = desk.others { Section { rows(matches) } header: { Text(title) } } else if desk.isTooFew { Section { Text("Too few notes to search with.").foregroundStyle(.secondary) } }
    }

    private func rows(_ matches: ArraySlice<Identifier.Match>) -> some View { ForEach(matches, id: \.piece) { row(desk.row($0)) } }

    private func row(_ own: IdentifyDesk.Row) -> some View {
        let words = HStack(spacing: 12) {
            if let match = own.match {
                let isOn = desk.playing == match.piece
                Button { desk.play(match, player) } label: { Image(systemName: isOn ? "stop.circle" : "play.circle").font(.title2).frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(.borderless).accessibilityLabel(isOn ? "Stop" : "Play")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(own.title)
                if !own.more.isEmpty { Text(own.more).font(.body).foregroundStyle(.secondary) }
                if let warning = own.warning { Text(warning).font(.body).foregroundStyle(.fairText) }
            }
            Spacer(minLength: 0)
            if let state = desk.state(own) { Text(state).font(.body).foregroundStyle(.goodText) } else { AddButton { desk.add(own) } }
        }
        return NavigationLink { Same(RepertoirePiece(player: player, statistics: statistics, course: courses.passages, id: own.id, named: (own.title, own.composer))).onAppear { desk.isBelow = true } } label: { words }
    }
}

/// The name of a piece that was not found: one of the list, or as it is written.
private struct NameView: View {
    @Environment(\.dismiss) private var dismiss
    let list: PieceList
    let take: (ListedPiece?, String, String) -> Void
    @State private var name = PieceName()

    var body: some View {
        let (title, composer) = name.written, found = name.found(in: list)
        NavigationStack {
            PaperList {
                Section {
                    TextField("Title", text: $name.title, prompt: Text("Title").foregroundStyle(.secondary))
                    TextField("Composer", text: $name.composer, prompt: Text("Composer").foregroundStyle(.secondary))
                }
                if !title.isEmpty { Section { Button("Add “\(title)” as it is written") { take(nil, title, composer); dismiss() } } }
                if !found.isEmpty {
                    Section("In the list") {
                        ForEach(found) { work in
                            Button { take(work, "", ""); dismiss() } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(work.title)
                                    Text("\(list.composer(work)) · \(work.levels)").font(.body).foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .font(.title3)
            .autocorrectionDisabled()
            .navigationTitle("Which piece is it?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationSizing(.page)
    }
}
