import SwiftUI
import UniformTypeIdentifiers

/// The page of the repertoire: what comes next, the user's own pieces, and the search in all others.
struct RepertoireView: View {
    let player: Player
    let statistics: Statistics
    let courses: Courses
    @State private var mine = Repertoire.shared
    @State private var wish = Kept.defaults(NextPieces.Wish.self, "nextPieces") ?? NextPieces.Wish()
    @State private var picks: [NextPieces.Pick] = []
    @State private var text = ""
    @State private var found: (works: [ListedPiece], bare: [PieceList.Bare]) = ([], [])
    @State private var takes = false
    @State private var gives: Paper?
    @State private var message: String?
    @State private var unclear: [Repertoire.Unclear] = []

    private var list: PieceList { mine.list }

    var body: some View {
        PaperList {
            if !text.isEmpty { results } else {
                if PieceList.isThere {
                    next
                    Section { NavigationLink { BooksView(player: player, statistics: statistics, course: courses.passages) } label: { LabeledContent("My books", value: Books.shared.all.isEmpty ? "" : "\(Books.shared.all.count)") } }
                }
                if !mine.due.isEmpty {
                    Section { ForEach(mine.due) { row($0) } } header: { Text("To play again today") } footer: { Text("Pieces that are to stay ready. After each time they come back later.") }
                }
                ForEach([OwnPiece.State.learning, .want, .can, .once]) { state in
                    let own = mine.all.filter { $0.state == state }.sorted { ($0.composer, $0.title) < ($1.composer, $1.title) }
                    if !own.isEmpty { Section(state.rawValue) { ForEach(own) { row($0) } } }
                }
                if mine.all.isEmpty { Section { Text("Your pieces stand here. Search for one above and add it, or take in a list from a file.").foregroundStyle(.secondary) } }
            }
        }
        .font(.title3)
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Composer, title or number")
        .autocorrectionDisabled()
        .background(Color.paper)
        .navigationTitle("Repertoire")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu("Files", systemImage: "square.and.arrow.up.on.square") {
                Button("Take in a file", systemImage: "square.and.arrow.down") { takes = true }
                Button("Save everything", systemImage: "doc") { give(whole: true) }
                Button("Save as a table", systemImage: "tablecells") { give(whole: false) }
            }
        }
        .fileImporter(isPresented: $takes, allowedContentTypes: [.json, .commaSeparatedText, .tabSeparatedText, .plainText]) { take($0) }
        .fileExporter(isPresented: Binding { gives != nil } set: { if !$0 { gives = nil } }, document: gives, contentType: gives?.type ?? .json, defaultFilename: "Repertoire \(Date.now.formatted(.iso8601.year().month().day()))") {
            if case .failure(let error) = $0 { message = "Not saved: \(error.localizedDescription)" }
        }
        .alert(message ?? "", isPresented: Binding { message != nil } set: { if !$0 { message = nil } }) {}
        .sheet(isPresented: Binding { !unclear.isEmpty } set: { if !$0 { unclear = [] } }) { UnclearView(lines: $unclear) }
        .task(id: text) {
            // Not at each letter while typing fast.
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            let list = list, text = text
            let found = await Task.detached { list.search(text) }.value
            if !Task.isCancelled { self.found = found }
        }
        .onAppear { choose() }
        .onChange(of: wish) {
            UserDefaults.standard.set(try? JSONEncoder().encode(wish), forKey: "nextPieces")
            choose()
        }
        .onChange(of: SkillMap.shared.isRead) { choose() }
        .onChange(of: Books.shared.pieces) { choose() }
    }

    // MARK: Next pieces

    private var next: some View {
        Section {
            ForEach(picks) { pick in
                NavigationLink { page(pick.work.id) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pick.work.title)
                        Text([list.composer(pick.work), pick.work.levels, Books.shared.names(with: pick.id)].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                        Text(pick.reason).font(.body).foregroundStyle(.goodText)
                    }
                }
                .swipeActions { Button("Not this one", role: .destructive) { mine.refuse(pick.id); choose() } }
            }
            if picks.isEmpty { Text("Nothing fits what is chosen here.").foregroundStyle(.secondary) }
            LabeledContent("Easier or harder") {
                Stepper(wish.shift == 0 ? "as it suits you" : "\(abs(wish.shift)) step\(abs(wish.shift) == 1 ? "" : "s") \(wish.shift < 0 ? "easier" : "harder")", value: $wish.shift, in: -5...5).fixedSize()
            }
            Picker("To learn in", selection: $wish.stay) { ForEach(NextPieces.Stay.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.menu)
            Chosen("Work on", Trained.allCases, $wish.focus, none: "Your weakest areas") { $0.name }
            if !Books.shared.all.isEmpty { Toggle("Only from my books", isOn: Binding { wish.fromBooks ?? false } set: { wish.fromBooks = $0 }) }
            Chosen("Time", ListedPiece.Era.allCases.map(\.rawValue), $wish.eras, none: "All") { ListedPiece.Era(rawValue: $0)!.name }
        } header: { Text("Next pieces") } footer: { Text("Short pieces that train what goes least well, easy enough to be learned soon. Swipe a piece away and it does not come again.") }
    }

    private func choose() {
        guard PieceList.isThere else { return }
        let keys = courses.keys.levels.values, reads = keys.isEmpty ? nil : NextPieces.scale(reading: keys.reduce(0, +) / Double(keys.count))
        picks = NextPieces(list: list, own: mine.all, unwanted: mine.unwanted, weak: NextPieces.weak(SkillMap.shared.report.lines), reads: reads, day: Date.days(since: 2001), within: wish.fromBooks ?? false && !Books.shared.all.isEmpty ? Books.shared.pieces : nil).picks(wish)
    }


    // MARK: Rows

    private func row(_ own: OwnPiece) -> some View {
        NavigationLink { page(own.id) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(own.title)
                Text([own.composer, list[own.id]?.levels ?? own.level.map { "to play \($0.formatted(.number.precision(.fractionLength(1))))" } ?? "", own.played.max().map { "played \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "", own.book]
                    .filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
            }
        }
        .swipeActions { Button("Take off the list", role: .destructive) { mine.remove(own.id) } }
    }

    @ViewBuilder private var results: some View {
        if found.works.isEmpty, found.bare.isEmpty {
            Section {
                Text("Nothing found.").foregroundStyle(.secondary)
                Button("Add “\(text)” by hand") { hand(text, "") }
            }
        }
        if !found.works.isEmpty {
            Section {
                ForEach(found.works) { work in
                    NavigationLink { page(work.id) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(work.title)
                                Text([list.composer(work), work.of ?? "", work.levels, Books.shared.names(with: work.id)].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let own = mine[work.id] { Text(own.state.rawValue).font(.body).foregroundStyle(.goodText) } else {
                                Button("Add", systemImage: "plus.circle") { mine.add(work) }.labelStyle(.iconOnly).buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
        }
        if !found.bare.isEmpty {
            Section {
                ForEach(found.bare) { one in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(one.title)
                            Text(list.name(one.c)).font(.body).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Add", systemImage: "plus.circle") { hand(one.title, list.name(one.c)) }.labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
            } header: { Text("Without a level") }
        }
    }

    private func page(_ id: String) -> some View { RepertoirePiece(player: player, statistics: statistics, course: courses.passages, id: id) }

    private func hand(_ title: String, _ composer: String) {
        mine.put(OwnPiece(id: "own-" + Pieces.newID(), title: title, composer: composer))
        text = ""
    }

    // MARK: Files

    private func give(whole: Bool) {
        do { gives = Paper(data: whole ? try mine.whole() : Data(("\u{FEFF}" + mine.table()).utf8), type: whole ? .json : .commaSeparatedText) } catch { message = "Not saved: \(error.localizedDescription)" }
    }

    private func take(_ result: Result<URL, Error>) {
        do {
            let url = try result.get(), secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
            let taken = mine.take(try Data(contentsOf: url))
            unclear = taken.unclear
            if taken.unclear.isEmpty { message = taken.count == 0 ? "No piece was found in the file." : "\(taken.count) piece\(taken.count == 1 ? "" : "s") taken in." }
            choose()
        } catch { message = "The file was not opened: \(error.localizedDescription)" }
    }

    /// What goes into a file.
    struct Paper: FileDocument {
        static let readableContentTypes: [UTType] = [.json, .commaSeparatedText]
        let data: Data, type: UTType
        init(data: Data, type: UTType) { (self.data, self.type) = (data, type) }
        init(configuration: ReadConfiguration) throws { (data, type) = (configuration.file.regularFileContents ?? Data(), configuration.contentType) }
        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
    }
}

extension NextPieces {
    /// A reading level of the extracts, 1 to 10, on the scale of the pieces (work: data/levels/app-curves.json, `reading`).
    static func scale(reading level: Double) -> Double {
        let curve: [(Double, Double)] = [(0, 0), (1, 0.5), (1.75, 1), (2.35, 2), (3.15, 3), (4.1, 4), (5.1, 5), (5.75, 6), (6.2, 7), (6.8, 8), (7.65, 9), (8.65, 10), (9.3, 11), (10, 12)]
        guard let after = curve.firstIndex(where: { $0.0 > level }) else { return 12 }
        guard after > 0 else { return 0 }
        let (a, b) = (curve[after - 1], curve[after])
        return a.1 + (b.1 - a.1) * (level - a.0) / (b.0 - a.0)
    }
}

/// Several of a few, chosen in a menu that stays open.
private struct Chosen<Value: Hashable>: View {
    let title: String, all: [Value], none: String, name: (Value) -> String
    @Binding var chosen: Set<Value>

    init(_ title: String, _ all: [Value], _ chosen: Binding<Set<Value>>, none: String, name: @escaping (Value) -> String) { (self.title, self.all, _chosen, self.none, self.name) = (title, all, chosen, none, name) }

    var body: some View {
        LabeledContent(title) {
            Menu(chosen.isEmpty ? none : all.filter(chosen.contains).map(name).joined(separator: ", ")) {
                Button(none) { chosen = [] }
                ForEach(all, id: \.self) { one in
                    Toggle(name(one), isOn: Binding { chosen.contains(one) } set: { if $0 { chosen.insert(one) } else { chosen.remove(one) } })
                }
            }
            .menuActionDismissBehavior(.disabled)
        }
    }
}

/// The lines of a file that fit several pieces or none.
private struct UnclearView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var lines: [Repertoire.Unclear]

    var body: some View {
        NavigationStack {
            PaperList {
                ForEach(lines) { line in
                    Section(line.line) {
                        ForEach(line.found) { work in
                            Button("\(Repertoire.shared.list.composer(work)): \(work.title)") { Repertoire.shared.add(work, line.state ?? .once); done(line) }
                        }
                        Button("Add as it is written") {
                            Repertoire.shared.put(OwnPiece(id: "own-" + Pieces.newID(), state: line.state ?? .once, title: line.line, composer: ""))
                            done(line)
                        }
                        Button("Leave out", role: .destructive) { done(line) }
                    }
                }
            }
            .font(.title3)
            .navigationTitle("Which piece is it?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { lines = []; dismiss() } }
        }
        .presentationSizing(.page)
    }

    private func done(_ line: Repertoire.Unclear) { lines.removeAll { $0.id == line.id } }
}

/// One piece: its levels, what it trains, how far the user is with it, and the way to its score.
struct RepertoirePiece: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    let id: String
    @State private var mine = Repertoire.shared
    @State private var opened: String?
    @State private var problem: String?

    private var work: ListedPiece? { mine.list[id] }
    private var own: OwnPiece? { mine[id] }
    private var title: String { work?.title ?? own?.title ?? "" }
    private var composer: String { work.map(mine.list.composer) ?? own?.composer ?? "" }

    var body: some View {
        PaperList {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title2.bold())
                    Text([composer, work?.of ?? "", work?.era?.name ?? "", work?.bars.map { "\($0) bars" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(.secondary)
                }
                if let level = work?.playing { LabeledContent("Level to play", value: level) }
                if let level = work?.reading { LabeledContent("Level to read", value: level) }
                if let work {
                    let trains = Trained.allCases.filter { work.strength($0) >= 75 }.sorted { work.strength($0) > work.strength($1) }
                    if !trains.isEmpty { LabeledContent("Trains", value: trains.prefix(5).map(\.name).joined(separator: ", ")) }
                }
            }
            Section {
                Picker("Status", selection: Binding { own?.state } set: { set($0) }) {
                    Text("Not on your list").tag(OwnPiece.State?.none)
                    ForEach(OwnPiece.State.allCases) { Text($0.rawValue).tag(OwnPiece.State?.some($0)) }
                }
                if let own {
                    Button("Played today") { mine.played(id) }.disabled(own.played.contains { Calendar.current.isDate($0, inSameDayAs: .practice) })
                    if let last = own.played.max() { LabeledContent("Last played", value: last.formatted(date: .long, time: .omitted)) }
                    if own.state == .can {
                        Toggle("Keep it ready", isOn: Binding { own.pause != nil } set: { on in change { $0.pause = on ? 7 : nil } })
                        if let due = own.due { LabeledContent("Comes back", value: due.formatted(date: .long, time: .omitted)) }
                    }
                    TextField("Book", text: text(\.book))
                    TextField("Remarks", text: text(\.note), axis: .vertical)
                }
            }
            Section {
                if work?.isTyped ?? false || own?.work.flatMap({ Pieces.shared[$0] }) != nil { Button("Work on it", systemImage: "music.note") { open() } }
                if let page = work?.page, let url = URL(string: "https://imslp.org/wiki/" + (page.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "")) {
                    Link(destination: url) { Label("Scans at IMSLP", systemImage: "doc.richtext") }
                }
            } header: { Text("Score") }
            let books = Books.shared.books(with: id)
            if !books.isEmpty { Section("In your books") { ForEach(books) { book in NavigationLink { BookPage(player: player, statistics: statistics, course: course, id: book.id) } label: { Text([book.name, book.detail].filter { !$0.isEmpty }.joined(separator: " · ")) } } } }
            if let work {
                ForEach([(-1, "Easier, of the same kind"), (0, "More like this"), (1, "Harder, of the same kind")], id: \.0) { way, name in
                    let all = mine.list.like(work, way)
                    if !all.isEmpty { Section(name) { ForEach(all) { other in
                        NavigationLink { RepertoirePiece(player: player, statistics: statistics, course: course, id: other.id) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(other.title)
                                Text("\(mine.list.composer(other)) · \(other.levels)").font(.body).foregroundStyle(.secondary)
                            }
                        }
                    } } }
                }
            }
        }
        .font(.title3)
        .background(Color.paper)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { PieceView(player: player, statistics: statistics, course: course, id: $0) }
        .alert("Not opened", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {} message: { Text(problem ?? "") }
    }

    private func change(_ how: (inout OwnPiece) -> Void) {
        guard var own else { return }
        how(&own)
        mine.put(own)
    }
    private func text(_ part: WritableKeyPath<OwnPiece, String>) -> Binding<String> { Binding { own?[keyPath: part] ?? "" } set: { new in change { $0[keyPath: part] = new } } }

    private func set(_ state: OwnPiece.State?) {
        guard let state else { return mine.remove(id) }
        if let work { mine.add(work, state) } else { change { mine.move(&$0, state) } }
    }

    /// Opens it in Pieces: the one that is there, or the score of the list for the first time.
    private func open() {
        if let there = own?.work, Pieces.shared[there] != nil { return opened = there }
        guard let work, let entry = Pieces.shared.scores?.entries.first(where: { $0.id == work.id }), let shelf = Pieces.shared.scores else { return problem = "The score is not in this copy of the app." }
        do {
            let piece = try Pieces.shared.open(entry, of: shelf)
            if own == nil || own?.state == .want { mine.add(work, .learning) }
            change { $0.work = piece.id }
            opened = piece.id
        } catch {
            log.error("\(entry.title, privacy: .public): \(error, privacy: .public)")
            problem = "“\(entry.title)” cannot be shown."
        }
    }
}
