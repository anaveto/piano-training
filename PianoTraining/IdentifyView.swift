import PhotosUI
import SwiftUI
import Vision

/// What was played or photographed, and the pieces that it may be from.
@MainActor @Observable
final class PieceSearch {
    enum Phase: Equatable { case empty, recording, reading(Double), searching, done }
    /// What the list came from: the bound for a picture is another one.
    enum Origin { case keys, picture }

    private(set) var phase = Phase.empty
    private(set) var heard = Heard()
    private(set) var matches: [Identifier.Match] = []
    /// How many at the top are likely.
    private(set) var likely = 0
    private(set) var origin = Origin.keys
    /// By the words above the music, with its place among the matches.
    private(set) var named: (work: ListedPiece, match: Identifier.Match?, fits: Bool)?
    private(set) var problem: String?
    /// Also in the other eleven keys.
    private(set) var isEveryKey = false
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var read: [Identifier.Note] = []

    /// Read while the user plays, and given back when the page is left.
    @ObservationIgnored private(set) var identifier: Identifier?
    @ObservationIgnored private var loading: Task<Identifier?, Never>?
    private func load() { if loading == nil { loading = Task.detached(priority: .userInitiated) { Identifier(Self.file) } } }
    nonisolated static let file = Bundle.main.url(forResource: "Identify", withExtension: "notes")
    nonisolated static var isThere: Bool { file != nil }

    /// What the user named after an earlier search.
    private(set) var known = Known.read()

    func piece(_ match: Identifier.Match) -> Identifier.Piece {
        guard match.piece < 0 else { return identifier!.pieces[match.piece] }
        let own = known[-1 - match.piece]
        return .init(id: own.id, composer: own.composer, title: own.title, source: .checked)
    }
    func notes(_ match: Identifier.Match) -> [Identifier.Note] { identifier?.notes(match, known: match.item < 0 ? known.map(\.score) : []) ?? [] }

    /// The next search finds it.
    func name(_ id: String, _ title: String, _ composer: String) {
        let notes = origin == .keys ? heard.notes : read
        guard !notes.isEmpty else { return }
        known.append(Known(id: id, title: title, composer: composer, notes))
        do { try Known.write(known) } catch { log.error("named piece not written: \(error, privacy: .public)") }
        find(notes)
    }
    var hasNotes: Bool { !(origin == .keys ? heard.notes : read).isEmpty }

    func record(more: Bool) {
        work?.cancel()
        if !more { (heard, matches, named, likely) = (Heard(), [], nil, 0) }
        heard.begin()
        load()
        (phase, origin, problem, isEveryKey) = (.recording, .keys, nil, false)
    }

    func key(_ key: Int, _ down: Bool, _ time: Double) { if phase == .recording { heard.key(key, down, time) } }

    func stop() {
        guard phase == .recording else { return }
        heard.end()
        log.notice("what is this piece: \(self.heard.notes.count) notes played")
        find(heard.notes)
    }

    func everyKey() {
        isEveryKey = true
        find(origin == .keys ? heard.notes : read)
    }

    func leave() {
        work?.cancel()
        (phase, matches, identifier, loading) = (.empty, [], nil, nil)
    }

    private func find(_ notes: [Identifier.Note], headings: [String] = []) {
        work?.cancel()
        phase = .searching
        load()
        let shifts = isEveryKey ? Array(-6...6) : [0], isPage = origin == .picture, known = known, began = Date(), loading = loading
        work = Task {
            guard let own = await loading?.value else { (phase, problem) = (.done, "This copy of the app has no collection to search in."); return }
            let (found, words) = await Task.detached(priority: .userInitiated) { (own.find(notes, isPage: isPage, shifts: shifts, known: known.map(\.score)), Heading(headings).work(in: .shared)) }.value
            guard !Task.isCancelled else { return }
            (identifier, matches) = (own, found)
            likely = Likelihood.likely(found, notes, isPage: isPage)
            if let work = words ?? named?.work {
                // It stands above the others, once. Where only one of the two says which piece of a set it is, that one counts.
                let place = matches.prefix(max(20, likely)).firstIndex { match in piece(match).id.map { $0 == work.id || $0.hasPrefix(work.id + "-") || work.id.hasPrefix($0 + "-") } ?? false }
                let match = place.map { matches.remove(at: $0) }, heard = match.flatMap { piece($0).id }.flatMap { PieceList.shared[$0] }
                named = (heard.map { $0.id.count > work.id.count ? $0 : work } ?? work, match, place.map { $0 < likely } ?? false)
                if named!.fits { likely -= 1 }
            }
            phase = .done
            log.notice("what is this piece: \(self.matches.count) matches, \(self.likely) likely, after \(Date().timeIntervalSince(began)) s")
        }
    }

    func look(at picture: UIImage) {
        work?.cancel()
        (heard, matches, named, likely, problem, origin, isEveryKey, phase) = (Heard(), [], nil, 0, nil, .picture, false, .reading(0))
        load()
        work = Task {
            let upright = PhotoReader.upright(picture)
            async let words = Self.words(upright)
            var sheet: Sheet?
            do {
                sheet = try await PhotoReader.read(upright) { share in
                    Task { @MainActor in if case .reading = self.phase { self.phase = .reading(share) } }
                    return true
                }
            } catch { log.error("picture not read: \(error, privacy: .public)") }
            let headings = await words
            guard !Task.isCancelled else { return }
            read = (sheet?.sounding(tempo: 60) ?? []).map { Identifier.Note(time: $0.on, key: $0.key, length: $0.off - $0.on) }
            if read.isEmpty { problem = "No music was found in the picture." }
            find(read, headings: headings)
        }
    }

    /// The lines of text in the upper part of the page.
    private nonisolated static func words(_ picture: UIImage) async -> [String] {
        await Task.detached(priority: .userInitiated) {
            guard let image = picture.cgImage else { return [] }
            let request = VNRecognizeTextRequest()
            (request.recognitionLevel, request.usesLanguageCorrection, request.minimumTextHeight) = (.accurate, false, 0.006)
            request.recognitionLanguages = ["en-US", "de-DE", "fr-FR", "it-IT", "ru-RU"]
            do { try VNImageRequestHandler(cgImage: image).perform([request]) } catch { log.error("words not read: \(error, privacy: .public)") }
            return (request.results ?? []).filter { $0.boundingBox.maxY > 0.6 }.sorted { ($1.boundingBox.maxY, $0.boundingBox.minX) < ($0.boundingBox.maxY, $1.boundingBox.minX) }.compactMap { $0.topCandidates(1).first?.string }
        }.value
    }
}

/// "What is this piece?": some of it is played or photographed, and the pieces that it may be from stand in a list, the likeliest first.
struct IdentifyView: View {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let courses: Courses
    @State private var search = PieceSearch()
    @State private var mine = Repertoire.shared
    @State private var playing: Int?
    /// How often something was played: the end of an earlier one says nothing.
    @State private var turn = 0
    @State private var opened: String?
    @State private var showsCamera = false
    @State private var photo: PhotosPickerItem?
    @State private var isNaming = false

    private var list: PieceList { mine.list }

    var body: some View {
        PaperList {
            Section { ways } footer: { if search.phase == .empty { Text("Play some of the piece, from any place, as long as you like. 40 notes or more find it best. For a picture the first lines of the music are enough.") } }
            if let problem = search.problem { Section { Text(problem).foregroundStyle(.secondary) } }
            if search.phase == .done { results }
        }
        .font(.title3)
        .background(Color.paper)
        .navigationTitle("What is this piece?")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { RepertoirePiece(player: player, statistics: statistics, course: courses.passages, id: $0) }
        .sheet(isPresented: $isNaming) { NameView(list: list) { work, title, composer in name(work, title, composer) } }
        .fullScreenCover(isPresented: $showsCamera) { Scanner { picture in show(picture) }.ignoresSafeArea() }
        .onChange(of: photo) {
            guard let photo else { return }
            self.photo = nil
            Task { if let data = try? await photo.loadTransferable(type: Data.self), let picture = UIImage(data: data) { show(picture) } }
        }
        .onAppear { midi.onKey = { key, down, time, _ in search.key(key, down, time) } }
        .onDisappear {
            midi.onKey = nil
            UIApplication.shared.isIdleTimerDisabled = false
            player.stop()
            playing = nil
            // The page of a piece lies above this one.
            if opened == nil { search.leave() }
        }
        .onChange(of: search.phase == .recording) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
        .onChange(of: midi.connected == nil) { _, isGone in if isGone { search.stop() } }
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
                if !search.heard.notes.isEmpty, search.origin == .keys { Button("Record more", systemImage: "record.circle") { record(more: true) }.buttonStyle(.main).disabled(midi.connected == nil) }
                Button(search.heard.notes.isEmpty ? "Record" : "Record anew", systemImage: "record.circle") { record(more: false) }.buttonStyle(.main).disabled(midi.connected == nil)
                Spacer(minLength: 0)
                if PhotoReader.isThere {
                    if Scanner.isThere { Button("Camera", systemImage: "camera") { player.stop(); showsCamera = true }.buttonStyle(.tall) }
                    PhotosPicker(selection: $photo, matching: .images) { Label("Photo", systemImage: "photo") }.buttonStyle(.tall)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private func record(more: Bool) {
        player.stop()
        playing = nil
        search.record(more: more)
    }

    private func show(_ picture: UIImage) {
        showsCamera = false
        player.stop()
        playing = nil
        search.look(at: picture)
    }

    // MARK: What it may be

    @ViewBuilder private var results: some View {
        if let named = search.named {
            Section { row(named.work.id, named.work.title, list.composer(named.work), detail(named.work), named.match, nil) } header: { Text("By the heading") } footer: { Text(named.fits ? "The music fits too." : "Only the words say so: the music was not recognised.") }
        }
        if search.likely > 0 {
            Section { rows(search.matches.prefix(search.likely)) } header: { Text(search.likely == 1 ? "Likely" : "Likely, the best first") } footer: { Text("Tap a piece to hear the passage that fits.") }
        }
        // Above the others, whose list is as long as the collection.
        if search.hasNotes {
            Section {
                if !search.isEveryKey, !search.matches.isEmpty, !isFound { Button("Search in every key", systemImage: "arrow.up.arrow.down") { player.stop(); search.everyKey() } }
                Button("It is another piece", systemImage: "square.and.pencil") { player.stop(); isNaming = true }
            } header: { if !isFound { Text(advice).textCase(nil).font(.title3) } } footer: { Text("Give a piece that is not here its name, and the next search finds it by what you played or photographed.") }
        }
        let others = search.matches.dropFirst(search.likely)
        if !others.isEmpty { Section { rows(others) } header: { Text(isFound ? "Unlikely from here on" : "Not certain, the best first") } } else if !isFound { Section { Text("Too few notes to search with.").foregroundStyle(.secondary) } }
    }

    private var isFound: Bool { search.likely > 0 || search.named?.fits ?? false }

    private var advice: String {
        search.origin == .picture ? "None of them fits well: the piece may be missing here, as most film and pop music is." : search.heard.notes.count < 40 ? "\(search.heard.notes.count) note\(search.heard.notes.count == 1 ? " is" : "s are") few. Record more, or tap a piece to hear whether it is the one."
            : "None of them fits well: the piece may be missing here, as most film and pop music is. Tap one to hear the passage that fits best."
    }

    private func rows(_ matches: ArraySlice<Identifier.Match>) -> some View {
        ForEach(matches, id: \.piece) { match in
            let piece = search.piece(match), work = piece.id.flatMap { list[$0] }
            row(work?.id ?? (match.piece < 0 ? piece.id : nil), work?.title ?? piece.title, work.map(list.composer) ?? piece.composer, work.map(detail) ?? "", match, piece.source)
        }
    }

    /// What it is a part of, and its levels.
    private func detail(_ work: ListedPiece) -> String { [work.of ?? "", work.levels].filter { !$0.isEmpty }.joined(separator: " · ") }

    private func row(_ id: String?, _ title: String, _ composer: String, _ detail: String, _ match: Identifier.Match?, _ source: Identifier.Piece.Source?) -> some View {
        HStack(spacing: 16) {
            Button { if let match { play(match) } } label: {
                HStack(spacing: 12) {
                    if let match { Image(systemName: playing == match.piece ? "stop.circle" : "play.circle").font(.title2).foregroundStyle(Color.accentColor) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).foregroundStyle(.primary)
                        let more = [composer, detail].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !more.isEmpty { Text(more).font(.body).foregroundStyle(.secondary) }
                        if source == .unsure { Text("The name is not checked").font(.body).foregroundStyle(.fairText) }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            HStack(spacing: 0) {
                if let id, let own = mine[id] { Text(own.state.rawValue).font(.body).foregroundStyle(.goodText) } else { AddButton { add(id, title, composer) } }
                if let id { Button { opened = id } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(.borderless).accessibilityLabel("About the piece") }
            }
        }
    }

    private func play(_ match: Identifier.Match) {
        if playing == match.piece { player.stop(); return playing = nil }
        let notes = search.notes(match)
        guard let last = notes.map({ $0.time + $0.length }).max() else { return }
        do { _ = try player.perform(notes.map { Sheet.Sounding(key: $0.key, on: $0.time, off: $0.time + $0.length) }) } catch { return log.error("not played: \(error, privacy: .public)") }
        (playing, turn) = (match.piece, turn + 1)
        Task { [turn] in
            try? await Task.sleep(for: .seconds(last + 0.3))
            if self.turn == turn { playing = nil }
        }
    }

    private func name(_ work: ListedPiece?, _ title: String, _ composer: String) {
        let own = work.map { mine.add($0) } ?? OwnPiece(id: "own-" + Pieces.newID(), title: title, composer: composer)
        if work == nil { mine.put(own) }
        search.name(own.id, own.title, own.composer)
    }

    private func add(_ id: String?, _ title: String, _ composer: String) {
        if let work = id.flatMap({ list[$0] }) { mine.add(work) } else { mine.put(OwnPiece(id: "own-" + Pieces.newID(), title: title, composer: composer)) }
    }
}

/// The name of a piece that was not found: one of the list, or as it is written.
private struct NameView: View {
    @Environment(\.dismiss) private var dismiss
    let list: PieceList
    let take: (ListedPiece?, String, String) -> Void
    @State private var title = ""
    @State private var composer = ""

    var body: some View {
        let title = title.trimmingCharacters(in: .whitespaces), composer = composer.trimmingCharacters(in: .whitespaces), found = title.count < 3 ? [] : list.search("\(composer) \(title)", most: 20).works
        NavigationStack {
            PaperList {
                Section {
                    TextField("Title", text: $title, prompt: Text("Title").foregroundStyle(.secondary))
                    TextField("Composer", text: $composer, prompt: Text("Composer").foregroundStyle(.secondary))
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
            .toolbar { Button("Cancel") { dismiss() } }
        }
        .presentationSizing(.page)
    }
}
