import SwiftUI
import UniformTypeIdentifiers

#if !RULES
/// What a tap that added a piece did, over the list wherever it stands, and the way to the piece.
struct Added: View {
    let own: OwnPiece
    let undo: () -> Void, open: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.goodText)
            Text("“\(own.title)” is in your repertoire: \(own.state.rawValue).").frame(maxWidth: .infinity, alignment: .leading)
            Button("Undo") { undo() }.buttonStyle(.tall)
            Button("Open") { open() }.buttonStyle(.main)
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(Color.card)
        .overlay(alignment: .bottom) { Divider() }
    }
}

/// The page of the repertoire: what comes next, the user's own pieces, and the search in all others.
struct RepertoireView: View {
    let player: Player
    let statistics: Statistics
    let courses: Courses
    @Environment(\.horizontalSizeClass) private var size
    @State private var desk = RepertoireDesk()
    @State private var showsSettings = false
    @State private var takes = false
    @State private var leaving: String?
    var body: some View {
        PaperList {
            if !desk.text.isEmpty { results } else {
                if PieceSearch.isThere { NavigationLink("What is this piece?") { Same(IdentifyView(player: player, statistics: statistics, courses: courses)) } }
                if PieceList.isThere {
                    next
                    NavigationLink { Same(MostListedView(player: player, statistics: statistics, courses: courses, centre: desk.centre)) } label: { Named(Words("Most listed pieces", "What exam boards and teachers name most often, level by level.")) }
                }
                if let (now, rest) = desk.back {
                    Section {
                        ForEach(now) { row($0) }
                        if let rest { Text(rest).foregroundStyle(.secondary) }
                    } header: { Text("To play again") } footer: { Text("Pieces you want to keep ready, the longest overdue first. “Step by step” begins with the hardest bars, then comes the whole piece. Each time, they come back later.") }
                }
                ForEach(desk.groups, id: \.state) { state, own in Section(state.rawValue) { ForEach(own) { row($0) } } }
                if desk.isNew { Section { Text("Your pieces go here. Search for one above and add it, or import a list from a file.").foregroundStyle(.secondary) } }
            }
        }
        .font(.title3)
        // Below the bar: in it the field would push the names of the two pages aside, which stand in the middle on both.
        .searchable(text: $desk.text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Composer, title or number")
        .autocorrectionDisabled()
        .onPaper()
        .safeAreaInset(edge: .top, spacing: 0) { if let own = desk.told { Added(own: own, undo: desk.undo, open: desk.open) } }
        .navigationDestination(item: $desk.opened) { page($0) }
        .navigationTitle("Repertoire")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            SettingsButton(shows: $showsSettings)
            if PieceList.isThere { NavigationLink { Same(BooksView(player: player, statistics: statistics, course: courses.passages)) } label: {
                // In a narrow window the words would push the name of the page out of the bar, and with it the way to the other pages.
                if size == .compact { Label("My books", systemImage: "books.vertical").labelStyle(.iconOnly) } else { Text("My books") }
            } }
            Menu("More", systemImage: "ellipsis.circle") {
                Button("Import a file", systemImage: "square.and.arrow.down") { takes = true }
                Button("Save everything", systemImage: "doc") { desk.give(whole: true) }
                Button("Save as a table", systemImage: "tablecells") { desk.give(whole: false) }
            }
        }
        .fileImporter(isPresented: $takes, allowedContentTypes: [.json, .commaSeparatedText, .tabSeparatedText, .plainText]) { desk.take($0, courses) }
        .fileExporter(isPresented: Binding { desk.gives != nil } set: { if !$0 { desk.gives = nil } }, document: desk.gives, contentType: desk.gives?.type ?? .json, defaultFilename: "Repertoire \(Date.now.formatted(.iso8601.year().month().day()))") { desk.given($0) }
        .alert(desk.message ?? "", isPresented: Binding { desk.message != nil } set: { if !$0 { desk.message = nil } }) {}
        .sheet(isPresented: Binding { !desk.unclear.isEmpty } set: { if !$0 { desk.leaveOutAll() } }) { UnclearView(desk: desk) }
        .task(id: desk.text) { await desk.search() }
        .onAppear { Repertoire.shared.weigh { Pieces.shared[$0]?.sheet }; desk.choose(courses) }
        .onChange(of: desk.basis) { desk.choose(courses) }
        .sheet(isPresented: $showsSettings) { SettingsMenu(page: PieceList.isThere ? "Repertoire" : nil) }
    }

    // MARK: Next pieces

    private var next: some View {
        Section {
            ForEach(desk.picks) { pick in
                NavigationLink { page(pick.work.id, isSight: pick.isSight) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pick.work.title)
                        Text(desk.line(pick)).font(.body).foregroundStyle(.secondary)
                        Text(pick.reason).font(.body).foregroundStyle(.goodText)
                        let marks = desk.marks(pick)
                        if !marks.isEmpty { Flow(gap: 6) { ForEach(marks, id: \.tag) { TagMark(name: $0.tag.name, likes: $0.likes) } }.padding(.top, 2) }
                    }
                }
                // Without the role `.destructive`: the list would take the row away by itself, and the next ones, coming in the middle of that, would leave a hole.
                .swipeActions { Button("Not this one") { desk.refuse(pick, courses) }.tint(.badText) }
            }
            if let without = desk.without { Text(without).foregroundStyle(.secondary) }
            // What needs work is said also where the user left it out.
            ForEach(desk.leftOut, id: \.self) { area in
                Beside { Text("\(area.name) needs work, but you left it out.").foregroundStyle(.secondary) } content: {
                    Button("Bring it back") { desk.bringBack(area) }.buttonStyle(.borderless)
                }
            }
            let paused = desk.paused
            if !paused.isEmpty {
                // No Label: in a list its words keep to the width that the list gives them, here one letter.
                Flow {
                    Text("Not for now:").foregroundStyle(.secondary).padding(.vertical, 4)
                    ForEach(paused) { tag in Button { desk.bringBack(tag) } label: { HStack(spacing: 6) { Image(systemName: "xmark").imageScale(.small); Text(tag.name) }.font(.callout).padding(.horizontal, 10).padding(.vertical, 5).background(Color.track.opacity(0.5), in: .capsule) }.buttonStyle(.plain).accessibilityLabel("Bring back \(tag.name)") }
                }
            }
            WishRows()
        } header: { Text("Next pieces") } footer: { Text("Short pieces that train your weakest areas, about two thirds as hard as the hardest that you play, so that each is learned soon. Harder ones: “Level” above. Swipe a piece away and it does not come back.") }
    }

    // MARK: Rows

    private func row(_ own: OwnPiece) -> some View {
        NavigationLink { page(own.id) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(own.title)
                Text(desk.line(own)).font(.body).foregroundStyle(.secondary)
            }
        }
        .deletes(own.title, own.loss, word: "Remove", id: own.id, leaving: $leaving) { desk.remove(own) }
    }

    @ViewBuilder private var results: some View {
        let found = desk.found
        if let (says, text) = desk.nothing {
            Section {
                if let says { Text(says).foregroundStyle(.secondary) }
                Button("Add “\(text)” by hand") { desk.hand(text, "") }
            }
        }
        if !found.works.isEmpty {
            Section {
                ForEach(found.works) { work in
                    NavigationLink { page(work.id) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(work.title)
                                Text(desk.line(work)).font(.body).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let state = desk.state(work.id) { Text(state).font(.body).foregroundStyle(.goodText) } else {
                                AddButton { desk.add(work) }
                            }
                        }
                    }
                }
            }
        }
        if !found.bare.isEmpty {
            Section {
                ForEach(found.bare) { one in
                    let own = desk.piece(one)
                    NavigationLink { Same(RepertoirePiece(player: player, statistics: statistics, course: courses.passages, id: own.id, named: (own.title, own.composer))) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(one.title)
                                Text(desk.line(one)).font(.body).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let state = desk.state(own.id) { Text(state).font(.body).foregroundStyle(.goodText) } else {
                                AddButton { desk.add(one) }
                            }
                        }
                    }
                }
            } header: { Text("Not graded by anyone") } footer: { if let words = desk.guessed { Text(words) } }
        }
        if desk.isAsking { Section { HStack { Text("Looking online …"); Spacer(); ProgressView() }.foregroundStyle(.secondary) } }
        if let online = desk.online, !online.pieces.isEmpty {
            Section {
                ForEach(online.pieces) { one in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(one.title)
                            Text(desk.line(one)).font(.body).foregroundStyle(.secondary)
                        }
                        Spacer()
                        AddButton { desk.add(one) }
                    }
                }
            } header: { Text("Found online") } footer: { Text("These pieces are not in the app's own list. The words of your search went to \(PieceLookup.names), nothing else.") }
        }
    }

    private func page(_ id: String, isSight: Bool = false) -> some View { Same(RepertoirePiece(player: player, statistics: statistics, course: courses.passages, id: id, isSight: isSight)) }
}
#endif

/// What Next pieces is set to: the weakest areas, or any of the areas, manners, styles and kinds.
private struct WorkOn: Row {
    @Binding var wish: NextPieces.Wish
    let words = Words("Work on", "What the pieces train. “Your weakest areas”: where the least was right so far. Or what you choose: several at once, also rubato and cantabile, which go by the kind of piece, and any style.")
    // They are gathered from the whole list: only a search needs them, no page that opens.
    var said: [String] { Desk.isListing ? Trained.allCases.map(\.name) + ([.sight, .rubato, .cantabile] + Repertoire.shared.list.kinds.map(PieceAim.kind)).map(\.name) : [] }

    #if !RULES
    var body: some View {
        let list = Repertoire.shared.list
        Labeled(words) {
            Menu(wish.chosen) {
                Button("Your weakest areas") { wish.takeWeakest() }
                toggle(.sight)
                Menu("In the notes") { ForEach(Trained.allCases, id: \.self) { area in Toggle(area.name, nil, isOn: $wish[area]) } }
                Menu("In the playing") { toggle(.rubato); toggle(.cantabile) }
                Menu("Styles") { ForEach(list.styles, id: \.self) { toggle(.kind($0)) } }
                Menu("Kinds of pieces") { ForEach(list.otherKinds, id: \.self) { toggle(.kind($0)) } }
            }
            // The app's own switch would stand there as grey rows that cannot be chosen.
            .toggleStyle(.automatic)
            .menuActionDismissBehavior(.disabled)
        }
    }

    private func toggle(_ aim: PieceAim) -> some View { Toggle(aim.name, nil, isOn: $wish[aim]) }
    #endif
}

/// Several of a few, chosen in a menu that stays open.
struct Chosen<Value: Hashable>: Row {
    var said: [String] { all.map(name) }
    let words: Words, all: [Value], none: String, name: (Value) -> String
    @Binding var chosen: Set<Value>

    init(_ title: String, _ about: String?, _ all: [Value], _ chosen: Binding<Set<Value>>, none: String, name: @escaping (Value) -> String) { (words, self.all, _chosen, self.none, self.name) = (Words(title, about), all, chosen, none, name) }

    var says: String { chosen.isEmpty ? none : all.filter(chosen.contains).map(name).joined(separator: ", ") }
    func isOn(_ one: Value) -> Binding<Bool> { Binding { chosen.contains(one) } set: { if $0 { chosen.insert(one) } else { chosen.remove(one) } } }

    #if !RULES
    var body: some View {
        Labeled(words) {
            Menu {
                Button(none) { chosen = [] }
                ForEach(all, id: \.self) { one in
                    Toggle(name(one), nil, isOn: isOn(one))
                }
            } label: {
                // As the system draws the menu of a picker.
                HStack(spacing: 4) { Text(says); Image(systemName: "chevron.up.chevron.down").imageScale(.small) }.font(.body)
            }
            // The app's own switch would stand there as grey rows that cannot be chosen.
            .toggleStyle(.automatic)
            .menuActionDismissBehavior(.disabled)
        }
    }
    #endif
}

#if !RULES
/// The time that a piece kept ready takes, once it has come back, belongs to the day's share for what comes back.
struct ReturnCount: ViewModifier {
    let work: String, isPlayed: Bool
    @State private var time = ReturnTime()

    func body(content: Content) -> some View {
        content.onChange(of: isPlayed) { time.turn(isPlayed: isPlayed, work) }
    }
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
    @Bindable var desk: RepertoireDesk
    @State private var leaves = false

    var body: some View {
        NavigationStack {
            PaperList {
                ForEach(desk.unclear) { line in
                    Section(line.line) {
                        ForEach(line.found) { work in
                            Button("\(Repertoire.shared.list.composer(work)): \(work.title)") { desk.settle(line, work) }
                        }
                        Button("Add as it is written") { desk.settle(line, nil) }
                        Button("Leave out", role: .destructive) { desk.leaveOut(line) }.foregroundStyle(.badText)
                    }
                }
            }
            .font(.title3)
            .navigationTitle("Which piece is it?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") { leaves = true }
                    .confirmationDialog(desk.asksToLeave, isPresented: $leaves, titleVisibility: .visible) { Button("Leave out", role: .destructive) { desk.leaveOutAll(); dismiss() } }
            }
        }
        .presentationSizing(.page)
        // Drawn down, it would lose the lines that are left.
        .interactiveDismissDisabled()
    }
}
#endif

extension OwnPiece {
    /// The number of a piece that the list has none for: always the same one for the same name.
    static func id(_ title: String, _ composer: String) -> String {
        let name = (PieceList.split(composer) + ["/"] + PieceList.split(title)).joined(separator: " ")
        return "own-" + String(name.utf8.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }, radix: 16)
    }
}

#if !RULES
/// One piece: its levels, what it trains, how far the user is with it, and its scores.
struct RepertoirePiece: OpenPage {
    let player: Player
    let statistics: Statistics
    let course: Course
    let id: String
    /// It is read once or twice and not learned: it goes on no list.
    var isSight = false
    /// Its name, where it is in no list.
    var named: (title: String, composer: String)?
    nonisolated var page: String { "\(id) \(isSight)" }
    @State private var mine = Repertoire.shared
    @State private var opened: String?
    @State private var leaves = false
    @State private var desk = ScoreDesk()
    /// Easier (-1), alike and harder pieces.
    @State private var like: [Int: [ListedPiece]] = [:]
    /// Movements, or the pieces of a set.
    @State private var parts: [ListedPiece] = []

    private var entry: RepertoireEntry { RepertoireEntry(id: id, isSight: isSight, named: named, mine: mine) }
    private var piece: ScorePiece { ScorePiece(id: id, title: entry.title, composer: entry.composer, page: entry.address, museScore: entry.work?.museScore) }

    var body: some View {
        let entry = entry, work = entry.work, title = entry.title
        PaperList {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title2.bold())
                    Text(entry.about).foregroundStyle(.secondary)
                }
                if let level = work?.playing { LabeledContent("Level to play", value: level) }
                if let guess = entry.guess { LabeledContent("Level to play, guessed", value: guess) }
                if let (level, why) = entry.forYou { LabeledContent { Text(level) } label: { Named(Words("For you", why)) } }
                if let level = work?.reading { LabeledContent("Level to read", value: level) }
                if let trains = entry.trains { LabeledContent("Trains", value: trains) }
            }
            Section {
                Picker("Status", "How far you are with this piece. What you can play or once played tells the app how hard the next ones may be.", selection: Binding { entry.own?.state } set: { if !entry.set($0) { leaves = true } }) {
                    Text("Not on your list").tag(OwnPiece.State?.none)
                    ForEach(OwnPiece.State.allCases) { Text($0.rawValue).tag(OwnPiece.State?.some($0)) }
                }
                .pickerStyle(.menu)
                .confirmationDialog("Remove “\(title)” from your list?", isPresented: $leaves, titleVisibility: .visible) { Button("Remove", role: .destructive) { mine.remove(id) } } message: { Text(entry.own?.loss ?? "") }
                if let own = entry.own {
                    Button("Played today") { mine.played(id) }.disabled(entry.isPlayedToday)
                    if let last = entry.lastPlayed { LabeledContent("Last played", value: last.formatted(date: .long, time: .omitted)) }
                    if let (isReady, back) = entry.ready {
                        Toggle("Keep it ready", "The piece comes back to be played again: first after 7 days, then after twice as long each time.", isOn: Binding { isReady } set: { entry.keep(ready: $0) })
                        if let back { LabeledContent("Comes back", value: back.formatted(date: .long, time: .omitted)) }
                    }
                    if entry.isOwn {
                        TextField("Title", text: text(\.title), prompt: Text("Title").foregroundStyle(.secondary))
                        TextField("Composer", text: text(\.composer), prompt: Text("Composer").foregroundStyle(.secondary))
                        OwnLevel("Level to play", "How hard the piece is to play, on the scale of the whole app: 12 is the hardest. 1 to 8 are about the grades of the exams of the Associated Board (ABRSM), 9 to 11 its diplomas. It helps the app to choose the next ones.", Binding { own.level } set: { entry.set(level: $0) }, shown: own.playing)
                        if let words = entry.estimated { Text(words).font(.body).foregroundStyle(.secondary) }
                    }
                    TextField("Book", text: text(\.book), prompt: Text("Book").foregroundStyle(.secondary))
                    TextField("Remarks", text: text(\.note), prompt: Text("Remarks").foregroundStyle(.secondary), axis: .vertical)
                }
            }
            if let work { RatingSection(work: work) }
            if !parts.isEmpty {
                Section("Its parts") { ForEach(parts) { part in
                    NavigationLink { Same(RepertoirePiece(player: player, statistics: statistics, course: course, id: part.id)) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(part.title)
                            Text(RepertoireEntry.line(part)).font(.body).foregroundStyle(.secondary)
                        }
                    }
                } }
            }
            PieceScores(desk: desk, piece: piece, listed: work, hasParts: parts.contains(where: \.isTyped), own: entry.own?.work, open: { open($0, works: $1) }) { work in entry.change { $0.work = work } }
            let books = Books.shared.books(with: id)
            if !books.isEmpty { Section("In your books") { ForEach(books) { book in NavigationLink { Same(BookPage(player: player, statistics: statistics, course: course, id: book.id)) } label: { Text([book.name, book.detail].filter { !$0.isEmpty }.joined(separator: " · ")) } } } }
            if work != nil {
                ForEach(RepertoireEntry.ways, id: \.0) { way, name in
                    if let all = like[way], !all.isEmpty { Section(name) { ForEach(all) { other in
                        NavigationLink { Same(RepertoirePiece(player: player, statistics: statistics, course: course, id: other.id)) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(other.title)
                                Text(entry.line(other)).font(.body).foregroundStyle(.secondary)
                            }
                        }
                    } } }
                }
            }
        }
        .font(.title3)
        .onPaper()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { parts = mine.list.parts(of: id) }
        .task { if like.isEmpty { like = await entry.like() } }
        .opensScores(desk, of: piece, player: player) { tie($0) }
        .navigationDestination(item: $opened) { Same(PieceView(player: player, statistics: statistics, course: course, id: $0)) }
        .onChange(of: entry.own?.state, initial: true) { entry.known { Originals.shared.use(of: piece, nil) } }
        .onChange(of: entry.own?.work) { mine.weigh { Pieces.shared[$0]?.sheet } }
    }

    /// The notes that came in are the ones in use from now on, and they are shown.
    private func tie(_ new: Work) {
        entry.change { $0.work = new.id }
        opened = new.id
    }

    private func text(_ part: WritableKeyPath<OwnPiece, String>) -> Binding<String> { Binding { entry.own?[keyPath: part] ?? "" } set: { new in entry.change { $0[keyPath: part] = new } } }

    private func open(_ notes: String?, works: Bool) {
        switch entry.open(notes, works: works) {
        case .notes(let id): opened = id
        case .problem(let text): desk.problem = text
        }
    }
}
#endif

/// What the next pieces are to be like, kept by itself.
@MainActor @Observable final class Wishes {
    static let shared = Wishes()
    var wish = Kept.defaults(NextPieces.Wish.self, "nextPieces", "what you chose for new pieces") ?? NextPieces.Wish() { didSet { if wish != oldValue { Kept.set(wish, "nextPieces") } } }
}

/// The same as rows, on the page of Repertoire and in the menu.
struct WishRows: Rowed {
    var rows: some Part {
        @Bindable var wishes = Wishes.shared
        let mine = Repertoire.shared
            Number("Easier or harder", "The app looks for pieces that you can learn soon. One step makes them about one level easier or harder.", usual: nil, $wishes.wish.shift, -5...5) {
                $0 == 0 ? "as it suits you" : "\(abs($0)) step\(abs($0) == 1 ? "" : "s") \($0 < 0 ? "easier" : "harder")"
            }
            Menued("To learn in", "How long one piece may take you. Days: short, easier pieces. Months: long, harder ones.", NextPieces.Stay.allCases, $wishes.wish.stay, \.rawValue)
            WorkOn(wish: $wishes.wish)
            Only(!Books.shared.all.isEmpty) { Toggle("Only from my books", "Only pieces in the books under “My books” come. Off: any piece of the list.", isOn: Binding { wishes.wish.fromBooks ?? false } set: { wishes.wish.fromBooks = $0 }) }
            Chosen("Period", "The time in which the pieces were written.", ListedPiece.Era.allCases.map(\.rawValue), $wishes.wish.eras, none: "All") { ListedPiece.Era(rawValue: $0)!.name }
            Page("Your taste", "What you like and dislike, from your ratings or set by hand. Pieces that you would like come first; what needs work stays.",
                 detail: mine.taste.isOn ? mine.ratings.isEmpty ? "No ratings yet" : "\(mine.ratings.count) rated" : "Off", entries: { TasteRows().nodes }) { TasteView() }
    }
}
