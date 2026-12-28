import PDFKit
import PhotosUI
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
    @State private var choosing: Task<Void, Never>?
    @State private var isChosen = false
    /// How often "More pieces" was tapped, and one; nothing more fits.
    @State private var turns = 1
    @State private var isAll = false
    @State private var centre: Double?
    /// Likes and dislikes as the suggestions were made with them, and weak areas that the user left out.
    @State private var liking = Liking()
    @State private var leftOut: [Trained] = []
    @State private var text = ""
    @State private var found: (works: [ListedPiece], bare: [PieceList.Bare], isSure: Bool) = ([], [], false)
    /// Of what was found, what is shown: the 60 best of each kind, or sorted and filtered all of them.
    @State private var shown: (works: [ListedPiece], bare: [PieceList.Bare]) = ([], [])
    @State private var order = Kept.defaults(PieceOrder.self, "repertoireOrder") ?? PieceOrder()
    @State private var searchOrder = Kept.defaults(PieceOrder.self, "searchOrder") ?? PieceOrder()
    /// What the libraries know of a search for which the list has nothing; no answer yet while they are asked.
    @State private var online: PieceLookup.Answer?
    @State private var isAsking = false
    @State private var takes = false
    @State private var gives: Paper?
    @State private var message: String?
    @State private var unclear: [Repertoire.Unclear] = []
    @State private var leaving: String?

    private var list: PieceList { mine.list }

    var body: some View {
        PaperList {
            if !text.isEmpty { results } else {
                if PieceSearch.isThere { NavigationLink("What is this piece?") { IdentifyView(player: player, statistics: statistics, courses: courses) } }
                if PieceList.isThere {
                    next
                    NavigationLink { MostListedView(player: player, statistics: statistics, courses: courses, centre: centre) } label: { Named(Words("Most listed pieces", "What exam boards and teachers name most often, level by level.")) }
                }
                if !mine.due.isEmpty {
                    // One at a time, and only while the day has room for what comes back.
                    let now = Returning.shared.isOpen ? Array(mine.due.prefix(1)) : [], rest = mine.due.count - now.count
                    Section {
                        ForEach(now) { row($0) }
                        if rest > 0 { Text(now.isEmpty ? "\(counted(rest, "piece")) kept ready can wait: what comes back has had its share of today." : "\(counted(rest, "more piece")) after that, as far as the day's share goes.").foregroundStyle(.secondary) }
                    } header: { Text("To play again") } footer: { Text("Pieces you want to keep ready, the longest overdue first. “Step by step” begins with the hardest bars, then comes the whole piece. After how many days each comes back is set on its page.") }
                }
                let sorted = order.arranged(mine.all.sorted { (mine.composer($0), mine.title($0)) < (mine.composer($1), mine.title($1)) }, mine.facts)
                if !mine.all.isEmpty { Section { OrderRow(order: $order, usual: "By composer", shown: sorted.count, all: mine.all.count) } header: { Text("Your pieces") } }
                ForEach([OwnPiece.State.learning, .want, .can, .once]) { state in
                    let own = sorted.filter { $0.state == state }
                    if !own.isEmpty { Section(state.rawValue) { ForEach(own) { row($0) } } }
                }
                if mine.all.isEmpty { Section { Text("Your pieces go here. Search for one above and add it, or import a list from a file.").foregroundStyle(.secondary) } }
            }
        }
        .font(.title3)
        // Below the bar: in it the field would push the names of the two pages aside, which stand in the middle on both.
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Composer, title or number")
        .autocorrectionDisabled()
        .background(Color.paper)
        .navigationTitle("Repertoire")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if PieceList.isThere { NavigationLink { BooksView(player: player, statistics: statistics, course: courses.passages) } label: { Text("My books") } }
            Menu("More", systemImage: "ellipsis.circle") {
                Button("Import a file", systemImage: "square.and.arrow.down") { takes = true }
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
            (online, isAsking) = (nil, false)
            // Not at each letter while typing fast.
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            let list = list, text = text
            var found = await Task.detached { list.search(text, most: .max) }.value
            guard !Task.isCancelled else { return }
            // By the user's own title, too.
            let own = mine.corrected(matching: text)
            (found.works, found.isSure) = (own + found.works.filter { work in !own.contains(work) }, found.isSure || !own.isEmpty)
            self.found = found
            arrange()
            if !text.isEmpty { log.notice("repertoire search “\(text, privacy: .public)”: \(found.works.count) pieces, \(found.bare.count) bare titles; first \(found.works.prefix(3).map(\.id).joined(separator: ", "), privacy: .public)") }
            await look(text)
        }
        .onAppear { choose() }
        .onChange(of: wish) {
            Kept.set(wish, "nextPieces")
            turns = 1
            choose()
        }
        .onChange(of: order) { Kept.set(order, "repertoireOrder") }
        .onChange(of: searchOrder) {
            Kept.set(searchOrder, "searchOrder")
            arrange()
        }
        .onChange(of: SkillMap.shared.isRead) { choose() }
        .onChange(of: Books.shared.pieces) { choose() }
        .onChange(of: mine.taste) { choose() }
    }

    // MARK: Next pieces

    private var next: some View {
        Section {
            ForEach(picks) { pick in
                NavigationLink { page(pick.work.id, isSight: pick.isSight) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pick.work.title)
                        Text([mine.composer(pick.work), pick.work.levels, Books.shared.names(with: pick.id)].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                        Text(pick.reason).font(.body).foregroundStyle(.goodText)
                        let marks = liking.marks(pick.work, list)
                        if !marks.isEmpty { Flow(gap: 6) { ForEach(marks.prefix(5), id: \.tag) { TagMark(name: $0.tag.name, likes: $0.likes) } }.padding(.top, 2) }
                    }
                }
                // Without the role `.destructive`: the list would take the row away by itself, and the next ones, coming in the middle of that, would leave a hole.
                .swipeActions { Button("Not this one") { mine.refuse(pick.id); choose(moves: true) }.tint(.badText) }
            }
            if !picks.isEmpty { if isAll { Text("Nothing more fits what is chosen here.").foregroundStyle(.secondary) } else { Button("More pieces", systemImage: "plus.circle") { turns += 1; choose(moves: true) } } }
            if picks.isEmpty { Text(isChosen ? wish.fromBooks ?? false ? "Nothing in your books fits what is chosen here." : "Nothing fits what is chosen here." : "Looking…").foregroundStyle(.secondary) }
            // What needs work is said also where the user left it out.
            ForEach(leftOut, id: \.self) { area in
                HStack {
                    Text("\(area.name) needs work, but you left it out.").foregroundStyle(.secondary)
                    Spacer()
                    Button("Bring it back") { mine.taste.choices[PieceTag(.trains, area.rawValue).id] = nil }.buttonStyle(.borderless)
                }
            }
            let paused = mine.taste.choices.filter { $0.value == .paused }.keys.compactMap(PieceTag.init(id:)).filter { tag in !leftOut.contains { $0.rawValue == tag.value && tag.group == .trains } }.sorted { $0.name < $1.name }
            if !paused.isEmpty {
                Flow {
                    Text("Not for now:").foregroundStyle(.secondary).padding(.vertical, 4)
                    ForEach(paused) { tag in Button { mine.taste.choices[tag.id] = nil } label: { Label(tag.name, systemImage: "xmark").font(.callout).padding(.horizontal, 10).padding(.vertical, 5).background(Color.track.opacity(0.5), in: .capsule) }.buttonStyle(.plain).accessibilityLabel("Bring back \(tag.name)") }
                }
            }
            Number("Easier or harder", "The app looks for pieces that you can learn soon. One step makes them about one level easier or harder.", usual: nil, $wish.shift, -5...5) {
                $0 == 0 ? "as it suits you" : "\(abs($0)) step\(abs($0) == 1 ? "" : "s") \($0 < 0 ? "easier" : "harder")"
            }
            if let centre { AimLevel(wish: $wish, centre: centre) }
            Picker("To learn in", "How long one piece may take you. Days: short, easier pieces. Months: long, harder ones.", selection: $wish.stay) { ForEach(NextPieces.Stay.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.menu)
            WorkOn(wish: $wish, kinds: list.kinds)
            Toggle("Also pieces without this", "Of most pieces it is not known what they train, and often not how long they are. On: some of these come too, about as hard as the others.", isOn: Binding { wish.unknown ?? false } set: { wish.unknown = $0 ? true : nil })
            if !Books.shared.all.isEmpty { Toggle("Only from my books", "Only pieces in the books under “My books” come. Off: any piece of the list.", isOn: Binding { wish.fromBooks ?? false } set: { wish.fromBooks = $0 }) }
            Chosen("Period", nil, ListedPiece.Era.allCases.map(\.rawValue), $wish.eras, none: "All") { ListedPiece.Era(rawValue: $0)!.name }
            if !mine.unwanted.isEmpty || !mine.seen.isEmpty { NavigationLink { SwipedView(player: player, statistics: statistics, course: courses.passages) } label: { LabeledContent { Text("\(mine.unwanted.count + mine.seen.count)") } label: { Named(Words("Swiped away", "Also what you read at sight. Bring a piece back and it can be suggested again.")) } } }
            NavigationLink { TasteView() } label: { LabeledContent { Text(mine.taste.isOn ? mine.ratings.isEmpty ? "No ratings yet" : "\(mine.ratings.count) rated" : "Off") } label: { Named(Words("Your taste", "What you like and dislike, from your ratings or set by hand. Pieces that you would like come first; what needs work stays.")) } }
        } header: { Text("Next pieces") } footer: { Text("Short pieces that train your weakest areas, easy enough to learn soon. Swipe a piece away and it does not come until you bring it back.") }
    }

    /// `moves`: seen, as a row goes and the next one comes.
    private func choose(moves: Bool = false) {
        guard PieceList.isThere else { return }
        let keys = courses.keys.levels.values, reads = keys.isEmpty ? nil : Scale.reading.level(keys.reduce(0, +) / Double(keys.count))
        let next = NextPieces(list: list, own: mine.all, unwanted: mine.unwanted, seen: mine.seen, liking: mine.liking, weak: NextPieces.weak(SkillMap.shared.report.lines), reads: reads, day: Date.days(since: 2001), shifts: OwnLevels(mine.all, .shared, level: mine.level), corrections: mine.corrections, within: wish.fromBooks ?? false && !Books.shared.all.isEmpty ? Books.shared.pieces : nil), wish = wish, turns = turns
        liking = next.liking
        leftOut = wish.focus.isEmpty && wish.aims == nil ? next.weak.prefix(4).map(\.area).filter { next.liking.hidden.contains(PieceTag(.trains, $0.rawValue)) } : []
        choosing?.cancel()
        choosing = Task {
            let (new, isAll) = await Task.detached(priority: .userInitiated) { next.picks(wish, turns: turns) }.value
            guard !Task.isCancelled else { return }
            if new.map(\.id) != picks.map(\.id) {
                log.notice("next pieces around level \(wish.aim(next.centre).formatted(.number.precision(.fractionLength(1)))), reads \(reads?.formatted(.number.precision(.fractionLength(1))) ?? "nothing yet", privacy: .public), wish \(wish.shift) \(wish.stay.rawValue, privacy: .public) \((wish.focus.map(\.rawValue) + (wish.aims ?? [])).joined(separator: "+"), privacy: .public); weakest \(next.weak.prefix(5).map { "\($0.area.rawValue) \($0.share.map { "\(Int(100 * $0))%" } ?? "unknown")" }.joined(separator: ", "), privacy: .public)")
                for pick in new { log.notice("  \(pick.id, privacy: .public) for \(pick.area?.rawValue ?? "sight reading", privacy: .public), play \(pick.work.play ?? 0), read \(pick.work.read ?? 0), trains it \(pick.area.map(pick.work.strength) ?? 0)") }
            }
            withAnimation(moves ? .default : nil) { (picks, isChosen, centre, self.isAll) = (new, true, next.centre, isAll) }
        }
    }


    // MARK: Rows

    private func row(_ own: OwnPiece) -> some View {
        NavigationLink { page(own.id) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(mine.title(own))
                Text([mine.composer(own), mine.work(own.id)?.levels ?? own.level.map { own.isGuessed == true ? "to play about \(Int($0.rounded()))" : "to play \($0.formatted(.number.precision(.fractionLength(1))))" } ?? "", own.played.max().map { "played \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "", own.book]
                    .filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
            }
        }
        .deletes(mine.title(own), own.loss, word: "Remove", id: own.id, leaving: $leaving) { mine.remove(own.id) }
    }

    private func arrange() {
        shown = searchOrder.isUsual ? (Array(found.works.prefix(60)), Array(found.bare.prefix(60))) : (searchOrder.arranged(found.works.map(mine.shown), mine.facts), searchOrder.arranged(found.bare, mine.facts))
    }

    @ViewBuilder private var results: some View {
        if !(found.works.isEmpty && found.bare.isEmpty) { Section { OrderRow(order: $searchOrder, usual: "Best match first", shown: shown.works.count + shown.bare.count, all: found.works.count + found.bare.count) } }
        if found.works.isEmpty, found.bare.isEmpty, !isAsking, online?.pieces.isEmpty ?? true { Section { Text(nothing).foregroundStyle(.secondary) } }
        if !shown.works.isEmpty {
            Section {
                ForEach(shown.works.map(mine.shown)) { work in
                    NavigationLink { page(work.id) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(work.title)
                                Text([mine.composer(work), work.of ?? "", work.levels, Books.shared.names(with: work.id)].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let own = mine[work.id] { Text(own.state.rawValue).font(.body).foregroundStyle(.goodText) } else {
                                AddButton { mine.add(work) }
                            }
                        }
                    }
                }
            }
        }
        if !shown.bare.isEmpty {
            Section {
                ForEach(shown.bare) { one in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(one.title)
                            Text([list.name(one.c), one.level.map { "to play about \(Int($0.rounded()))" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                        }
                        Spacer()
                        AddButton { hand(one.title, list.name(one.c), one.level) }
                    }
                }
            } header: { Text("Not graded by anyone") }
        }
        if isAsking { Section { HStack { Text("Looking online …"); Spacer(); ProgressView() }.foregroundStyle(.secondary) } }
        if let online, !online.pieces.isEmpty {
            Section {
                ForEach(online.pieces) { one in
                    let level = list.guess(one.title, by: one.composer)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(one.title)
                            Text([one.composer, level.map { "to play about \(Int($0.rounded()))" } ?? "", one.book.isEmpty ? "" : "in “\(one.book)”", one.library].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                        }
                        Spacer()
                        AddButton { hand(one.title, one.composer, level) }
                    }
                }
            } header: { Text("Found online") } footer: { Text("These pieces are not in the app's own list. The words of your search went to \(PieceLookup.names), nothing else.") }
        }
        // Whatever was found, it may be another one.
        Section { Button("Add “\(text)” by hand") { hand(text, "") } }
    }

    private var nothing: String {
        guard let online else { return "Nothing found." }
        return online.silent.count == PieceLookup.open.count ? "Nothing found here. No library answered: is the iPad online?" : "Nothing found, here or online."
    }

    /// Where the list has no piece with all the words, the libraries are asked once the typing has ended.
    private func look(_ text: String) async {
        guard !found.isSure, !PieceLookup.words(text).isEmpty else { return }
        isAsking = true
        try? await Task.sleep(for: .milliseconds(700))
        guard !Task.isCancelled else { return }
        let began = Date(), answer = await PieceLookup.shared.pieces(text)
        guard !Task.isCancelled else { return }
        log.notice("online search “\(text, privacy: .public)”: \(answer.pieces.count) pieces in \(Int(1000 * Date().timeIntervalSince(began))) ms, silent: \(answer.silent.joined(separator: ", "), privacy: .public); first \(answer.pieces.prefix(3).map(\.id).joined(separator: ", "), privacy: .public)")
        (online, isAsking) = (answer, false)
    }

    private func page(_ id: String, isSight: Bool = false) -> some View { RepertoirePiece(player: player, statistics: statistics, course: courses.passages, id: id, isSight: isSight) }

    private func hand(_ title: String, _ composer: String, _ level: Double? = nil) {
        mine.put(OwnPiece(id: "own-" + Pieces.newID(), title: title, composer: composer, level: level, isGuessed: level == nil ? nil : true))
        text = ""
    }

    // MARK: Files

    private func give(whole: Bool) {
        do { gives = Paper(data: whole ? try mine.whole() : Data(("\u{FEFF}" + mine.table()).utf8), type: whole ? .json : .commaSeparatedText) } catch {
            log.error("repertoire not given out: \(error)")
            message = "Not saved: \(error.localizedDescription)"
        }
    }

    private func take(_ result: Result<URL, Error>) {
        do {
            let url = try result.get(), secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url), taken = mine.take(data)
            log.notice("list taken in: \(url.lastPathComponent), \(data.count) bytes, \(taken.count) pieces, unclear \(taken.unclear.map(\.line))\(taken.count > 0 && taken.unclear.isEmpty ? "" : ", kept as " + log.keep(data, url.lastPathComponent))")
            unclear = taken.unclear
            if taken.unclear.isEmpty, taken.count == 0 { message = "No piece was found in the file." }
            if taken.count > 0 {
                Notices.shared.add(.init(id: "imported", text: "\(taken.count) piece\(taken.count == 1 ? "" : "s") imported", icon: "checkmark.circle"))
                Notices.shared.gap(breakAfter: 0)
            }
            choose()
        } catch {
            log.error("list not opened: \(error)")
            message = "The file was not opened: \(error.localizedDescription)"
        }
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

/// What Next pieces is set to: the weakest areas, or any of the areas, manners, styles and kinds.
private struct WorkOn: View {
    @Binding var wish: NextPieces.Wish
    let kinds: [String]

    var body: some View {
        Labeled("Work on", "What the pieces train. “Your weakest areas”: where the least was right so far. Or what you choose: several at once, also rubato and cantabile, which go by the kind of piece, and any style.") {
            Menu(said) {
                Button("Your weakest areas") { (wish.focus, wish.aims) = ([], nil) }
                toggle(.sight)
                Menu("In the notes") { ForEach(Trained.allCases, id: \.self) { area in Toggle(area.name, nil, isOn: Binding { wish.focus.contains(area) } set: { if $0 { wish.focus.insert(area) } else { wish.focus.remove(area) } }) } }
                Menu("In the playing") { toggle(.rubato); toggle(.cantabile) }
                Menu("Styles") { ForEach(PieceAim.styles.filter(kinds.contains), id: \.self) { toggle(.kind($0)) } }
                Menu("Kinds of pieces") { ForEach(kinds.filter { !PieceAim.styles.contains($0) }, id: \.self) { toggle(.kind($0)) } }
            }
            // The app's own switch would stand there as grey rows that cannot be chosen.
            .toggleStyle(.automatic)
            .menuActionDismissBehavior(.disabled)
        }
    }

    private func toggle(_ aim: PieceAim) -> some View {
        Toggle(aim.name, nil, isOn: Binding { wish.aims?.contains(aim.id) ?? false } set: { on in
            var aims = wish.aims ?? []
            if on { aims.insert(aim.id) } else { aims.remove(aim.id) }
            wish.aims = aims.isEmpty ? nil : aims
        })
    }

    private var said: String {
        let names = Trained.allCases.filter(wish.focus.contains).map(\.name) + (wish.aims ?? []).compactMap(PieceAim.init(id:)).map(\.name).sorted()
        return names.isEmpty ? "Your weakest areas" : names.joined(separator: ", ")
    }
}

/// Several of a few, chosen in a menu that stays open.
struct Chosen<Value: Hashable>: View {
    let words: Words, all: [Value], none: String, name: (Value) -> String
    @Binding var chosen: Set<Value>

    init(_ title: String, _ about: String?, _ all: [Value], _ chosen: Binding<Set<Value>>, none: String, name: @escaping (Value) -> String) { (words, self.all, _chosen, self.none, self.name) = (Words(title, about), all, chosen, none, name) }

    var body: some View {
        Labeled(words) {
            Menu {
                Button(none) { chosen = [] }
                ForEach(all, id: \.self) { one in
                    Toggle(name(one), nil, isOn: Binding { chosen.contains(one) } set: { if $0 { chosen.insert(one) } else { chosen.remove(one) } })
                }
            } label: {
                // As the system draws the menu of a picker.
                HStack(spacing: 4) { Text(chosen.isEmpty ? none : all.filter(chosen.contains).map(name).joined(separator: ", ")); Image(systemName: "chevron.up.chevron.down").imageScale(.small) }.font(.body)
            }
            // The app's own switch would stand there as grey rows that cannot be chosen.
            .toggleStyle(.automatic)
            .menuActionDismissBehavior(.disabled)
        }
    }
}

/// The time that a piece kept ready takes, once it has come back, belongs to the day's share for what comes back.
struct ReturnCount: ViewModifier {
    let work: String, isPlayed: Bool
    @State private var isBack = false

    func body(content: Content) -> some View {
        content.onChange(of: isPlayed) {
            if isPlayed {
                isBack = Repertoire.shared.isDue(work: work)
                if isBack { Returning.shared.count(isBack: false) }
            } else if isBack {
                isBack = false
                Returning.shared.count(isBack: true)
            }
        }
    }
}

private extension OwnPiece {
    /// The days on which it was played, the book and the remarks are kept nowhere else.
    var isKept: Bool { !played.isEmpty || !book.isEmpty || !note.isEmpty }
    var loss: String { isKept ? "The days on which you played it, its book and your remarks go with it." : "Nothing else goes with it." }
}

/// Puts a piece on the user's list.
struct AddButton: View {
    let add: () -> Void

    var body: some View {
        Button(action: add) { Image(systemName: "plus.circle").frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(.borderless).accessibilityLabel("Add")
    }
}

/// The lines of a file that fit several pieces or none.
private struct UnclearView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var lines: [Repertoire.Unclear]
    @State private var leaves = false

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
                        Button("Leave out", role: .destructive) { done(line) }.foregroundStyle(.badText)
                    }
                }
            }
            .font(.title3)
            .navigationTitle("Which piece is it?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") { leaves = true }
                    .confirmationDialog("Leave out the other \(lines.count == 1 ? "line" : "\(lines.count) lines")?", isPresented: $leaves, titleVisibility: .visible) { Button("Leave out", role: .destructive) { lines = []; dismiss() } }
            }
        }
        .presentationSizing(.page)
        // Drawn down, it would lose the lines that are left.
        .interactiveDismissDisabled()
    }

    private func done(_ line: Repertoire.Unclear) { lines.removeAll { $0.id == line.id } }
}

/// One piece: its levels, what it trains, how far the user is with it, and the way to its score.
struct RepertoirePiece: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    let id: String
    /// It is read once or twice and not learned: it goes on no list.
    var isSight = false
    @State private var mine = Repertoire.shared
    @State private var opened: String?
    @State private var problem: String?
    @State private var leaves = false
    @State private var finder: ScoreFinder.Place?
    /// The pages of the user's own book: from the camera, from pictures, from a file.
    @State private var showsCamera = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var showsFiles = false
    @State private var isPhotographed = false
    /// Easier (-1), alike and harder pieces.
    @State private var like: [Int: [ListedPiece]] = [:]
    @State private var printed: PrintSheet?
    /// Movements, or the pieces of a set.
    @State private var parts: [ListedPiece] = []

    private var work: ListedPiece? { mine.work(id) }
    private var own: OwnPiece? { mine[id] }
    private var title: String { work?.title ?? own?.title ?? "" }
    private var composer: String { work.map(mine.composer) ?? own?.composer ?? "" }

    var body: some View {
        PaperList {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title2.bold())
                    Text([composer, work?.of ?? "", work?.era?.name ?? "", work?.bars.map { "\($0) bars" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(.secondary)
                }
                if let level = work?.playing { LabeledContent("Level to play", value: level) }
                if let play = work?.play, let shift = OwnLevels(mine.all, .shared, level: mine.level).shift[id] {
                    LabeledContent { Text("about \((play + shift).formatted(.number.precision(.fractionLength(1))))") } label: { Named(Words("For you", shift > 0 ? "It took you more practice than other pieces of its level. Next pieces counts with it." : "It took you less practice than other pieces of its level. Next pieces counts with it.")) }
                }
                if let level = work?.reading { LabeledContent("Level to read", value: level) }
                if let work {
                    let trains = Trained.allCases.filter { work.strength($0) >= 75 }.sorted { work.strength($0) > work.strength($1) }
                    if !trains.isEmpty { LabeledContent("Trains", value: trains.prefix(mine.corrections[work.id]?.trains == nil ? 5 : trains.count).map(\.name).joined(separator: ", ")) }
                    NavigationLink("Correct the piece") { CorrectionView(id: work.id) }
                }
            }
            Section {
                Picker("Status", "How far you are with this piece. What you can play or once played tells the app how hard the next ones may be.", selection: Binding { own?.state } set: { set($0) }) {
                    Text("Not on your list").tag(OwnPiece.State?.none)
                    ForEach(OwnPiece.State.allCases) { Text($0.rawValue).tag(OwnPiece.State?.some($0)) }
                }
                .pickerStyle(.menu)
                .confirmationDialog("Remove “\(title)” from your list?", isPresented: $leaves, titleVisibility: .visible) { Button("Remove", role: .destructive) { mine.remove(id) } } message: { Text(own?.loss ?? "") }
                if let moved = own?.moved, moved.isUndone != true { Said("Since \(moved.day.formatted(date: .long, time: .omitted)), because you \(moved.isThrough ? "played it from beginning to end" : "tapped “Work on it”").", "Undo") { mine.undoMove(id) } }
                if mine.unwanted.contains(id) { Said("Swiped away: it is not suggested.", "Bring back") { mine.bringBack(id) } }
                if let own {
                    if own.isPlayed(on: .practice) { Said("Played today", "Undo") { mine.takeBack(id, .practice) } } else { Button("Played today") { mine.played(id) } }
                    NavigationLink { DaysView(id: id) } label: { LabeledContent("Days and dates", value: own.played.max().map { "last played \($0.formatted(date: .long, time: .omitted))" } ?? "no day yet") }
                    KeepReady(own: own) { change($0) }
                    if work == nil {
                        TextField("Title", text: text(\.title), prompt: Text("Title").foregroundStyle(.secondary))
                        TextField("Composer", text: text(\.composer), prompt: Text("Composer").foregroundStyle(.secondary))
                        OwnLevel("Level to play", "How hard the piece is to play, on the scale of the whole app: 12 is the hardest. It helps the app to choose the next ones.", Binding { own.level } set: { new in change { ($0.level, $0.isGuessed) = (new, false) } })
                        if own.isGuessed == true { Text("The app's estimate, from the composer and the title. Set it if you know better.").font(.body).foregroundStyle(.secondary) }
                        Chosen("Trains", nil, Trained.allCases, Binding { Set((mine.corrections[id]?.trains ?? []).compactMap(Trained.init(rawValue:))) } set: { new in mine.correct(id) { $0.trains = new.isEmpty ? nil : Set(new.map(\.rawValue)) } }, none: "Not set") { $0.name }
                    }
                    TextField("Book", text: text(\.book), prompt: Text("Book").foregroundStyle(.secondary))
                    TextField("Remarks", text: text(\.note), prompt: Text("Remarks").foregroundStyle(.secondary), axis: .vertical)
                }
            }
            if let work { RatingSection(work: work) }
            Section {
                if work?.isTyped ?? false || own?.work.flatMap({ Pieces.shared[$0] }) != nil {
                    Button("Work on it", systemImage: "music.note") { open() }
                    Button("Print", systemImage: "printer") { printOut() }
                }
                if let page = work?.page {
                    if ScoreFinder.readsScans { Button("Get it from IMSLP", systemImage: "doc.richtext") { finder = .imslp(page) } } else { Link(destination: ScoreFinder.address(page)) { Label("Scans at IMSLP, to look at or print", systemImage: "doc.richtext") } }
                }
                if !hasNotes, PhotoReader.isThere {
                    if Scanner.isThere { Button("Photograph the pages", systemImage: "camera") { showsCamera = true } }
                    PhotosPicker(selection: $photos, matching: .images) { Label("Choose pictures of them", systemImage: "photo.on.rectangle") }
                    Button("Open a file", systemImage: "folder") { showsFiles = true }
                }
                // By hand, so only where nothing else has it.
                if !hasNotes, !parts.contains(where: \.isTyped), work?.page == nil || !ScoreFinder.readsScans, work?.museScore != "" {
                    Button(work?.museScore == nil ? "Search for it at MuseScore" : "Get it from MuseScore", systemImage: "magnifyingglass") { finder = .museScore(work?.museScore) }
                }
            } header: { Text("Score") } footer: {
                if let there = work.flatMap(Pieces.shared.score) { Text(there.shelf.id == "Own" ? "In the app: “\(there.entry.title)” of your own scores." : "In the app: \(there.entry.source ?? "a free file").") } else if own?.work.flatMap({ Pieces.shared[$0] }) == nil {
                    Text(without)
                }
            }
            if !parts.isEmpty {
                Section("Its parts") { ForEach(parts) { part in
                    NavigationLink { RepertoirePiece(player: player, statistics: statistics, course: course, id: part.id) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mine.shown(part).title)
                            Text(mine.shown(part).levels + (part.isTyped ? " · score in the app" : "")).font(.body).foregroundStyle(.secondary)
                        }
                    }
                } }
            }
            let books = Books.shared.books(with: id)
            if !books.isEmpty { Section("In your books") { ForEach(books) { book in NavigationLink { BookPage(player: player, statistics: statistics, course: course, id: book.id) } label: { Text([book.name, book.detail].filter { !$0.isEmpty }.joined(separator: " · ")) } } } }
            if work != nil {
                ForEach([(-1, "Easier, of the same kind"), (0, "More like this"), (1, "Harder, of the same kind")], id: \.0) { way, name in
                    if let all = like[way], !all.isEmpty { Section(name) { ForEach(all) { other in
                        NavigationLink { RepertoirePiece(player: player, statistics: statistics, course: course, id: other.id) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mine.shown(other).title)
                                Text("\(mine.composer(other)) · \(mine.shown(other).levels)").font(.body).foregroundStyle(.secondary)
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
        .onAppear { parts = mine.list.parts(of: id) }
        .task {
            guard let work, like.isEmpty else { return }
            let list = mine.list
            like = await Task.detached { Dictionary(uniqueKeysWithValues: [-1, 0, 1].map { ($0, list.like(work, $0)) }) }.value
        }
        .sheet(item: $finder) { place in
            ScoreFinder(title: title, composer: composer, place: place, isAlone: isPhotographed || !mine.list.works.contains { $0.id != id && $0.page != nil && $0.page == work?.page }, isKnown: true, player: player) { tie($0) }
            .presentationSizing(.page)
        }
        .fullScreenCover(isPresented: $showsCamera) { Scanner(take: { _ in }, takeEach: { read($0) }).ignoresSafeArea() }
        .onChange(of: photos) {
            guard !photos.isEmpty else { return }
            let chosen = photos
            photos = []
            Task {
                var pages: [UIImage] = []
                for one in chosen { if let data = try? await one.loadTransferable(type: Data.self), let page = UIImage(data: data) { pages.append(page) } }
                read(pages)
            }
        }
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: PiecesView.types) { result in
            switch result {
            case .success(let file): take(file)
            case .failure(let error): problem = error.localizedDescription
            }
        }
        .sheet(item: $printed) { $0 }
        .navigationDestination(item: $opened) { PieceView(player: player, statistics: statistics, course: course, id: $0) }
        .alert("Not opened", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {} message: { Text(problem ?? "") }
    }

    private var hasNotes: Bool { work?.isTyped ?? false || own?.work.flatMap { Pieces.shared[$0] } != nil }
    /// What there is where the app has no notes: no more than is known.
    private var without: String {
        if parts.contains(where: \.isTyped) { return "The scores are with its parts below." }
        if work?.page != nil, ScoreFinder.readsScans { return "The app has no notes of this piece. It reads them from the pages at IMSLP." }
        return "The app has no notes of this piece" + (PhotoReader.isThere ? ". It reads them from your book, from pictures of the pages or from a file" : work?.page != nil ? ", and this version cannot read them from a scan. Print the scan and play from it" : ". Play it from your book")
            + (work?.museScore == nil ? ". Whether MuseScore has it is not known: the button searches there." : work?.museScore == "" ? ". It was not found at MuseScore." : ", or take the file from MuseScore.")
    }

    /// The score that came in belongs to this piece from now on.
    private func tie(_ new: Work) {
        if own == nil, let work { mine.add(work, .learning) }
        change { $0.work = new.id }
        opened = new.id
    }

    /// The pages of a book, all of them this piece.
    private func read(_ pages: [UIImage]) {
        showsCamera = false
        let all = PDFDocument()
        for page in pages { if let page = PDFPage(image: PhotoReader.upright(page, most: 2600)) { all.insert(page, at: all.pageCount) } }
        guard all.pageCount > 0 else { return problem = "The pictures cannot be opened." }
        log.notice("repertoire: \(all.pageCount) pictures of pages for \(id, privacy: .public)")
        (isPhotographed, finder) = (true, .file(all))
    }

    private func take(_ file: URL) {
        let secured = file.startAccessingSecurityScopedResource()
        defer { if secured { file.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: file)
            log.notice("repertoire: file \(file.lastPathComponent), \(data.count) bytes, for \(id, privacy: .public)")
            if let picture = UIImage(data: data) { return read([picture]) }
            if let pages = PDFDocument(data: data), pages.pageCount > 0 { return (isPhotographed, finder) = (false, .file(pages)) }
            var sheet = try Sheet(file: data)
            (sheet.title, sheet.composer) = (title, composer)
            let new = Work(id: Pieces.newID(), sheet: sheet, source: .file)
            Pieces.shared.save(new)
            tie(new)
        } catch {
            log.error("repertoire: file \(file.lastPathComponent) not taken in: \(error)")
            problem = "\(file.lastPathComponent): \((error as? Sheet.Unfit)?.description ?? error.localizedDescription)"
        }
    }

    private func change(_ how: (inout OwnPiece) -> Void) {
        guard var own else { return }
        how(&own)
        mine.put(own)
    }
    private func text(_ part: WritableKeyPath<OwnPiece, String>) -> Binding<String> { Binding { own?[keyPath: part] ?? "" } set: { new in change { $0[keyPath: part] = new } } }

    private func set(_ state: OwnPiece.State?) {
        guard let state else { return if own?.isKept == true { leaves = true } else { mine.remove(id) } }
        if let work { mine.add(work, state) } else { change { mine.move(&$0, state) } }
    }

    /// As it is worked on, or the score of the list.
    private func printOut() {
        if let there = own?.work.flatMap({ Pieces.shared[$0] }) { return printed = PrintSheet(there) }
        guard let (entry, shelf) = work.flatMap(Pieces.shared.score) else {
            log.error("no score to print of \(id): \(Pieces.shared.scores?.entries.count ?? 0) scores are here")
            return problem = "The score is not in this copy of the app."
        }
        log.notice("print \(entry.id, privacy: .public) of \(shelf.id, privacy: .public)")
        printed = PrintSheet(entry, of: shelf)
    }

    /// Opens it in Pieces: the one that is there, or the score of the list for the first time.
    private func open() {
        if let there = own?.work, Pieces.shared[there] != nil { return opened = there }
        guard let work, let (entry, shelf) = Pieces.shared.score(of: work) else {
            log.error("no score to open of \(id): \(Pieces.shared.scores?.entries.count ?? 0) scores are here")
            return problem = "The score is not in this copy of the app."
        }
        do {
            let piece = try Pieces.shared.open(entry, of: shelf)
            log.notice("work on \(work.id, privacy: .public): score \(entry.id, privacy: .public) of \(shelf.id, privacy: .public), \(piece.sheet.bars.count) bars")
            if isSight, own == nil { mine.readAtSight(id) } else { mine.begin(work, in: piece.id) }
            opened = piece.id
        } catch {
            log.error("\(entry.title, privacy: .public): \(error, privacy: .public)")
            problem = "“\(entry.title)” cannot be shown."
        }
    }
}
