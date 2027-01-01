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
    @State private var photo: PhotosPickerItem?
    @State private var originals = Originals.shared
    @State private var desk: PiecesDesk

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
        _desk = State(initialValue: PiecesDesk(course))
    }

    var body: some View {
        SetUpPage(player, statistics, course, $settings, errorsBy: "passage", isEmpty: desk.isEmpty, isCovered: desk.isCovered, note: desk.note, calls: desk.calls) {
            Section { new } header: { Text("New") } footer: { Text(desk.help) }
            if desk.hasCourse {
                Section("Practised in every key") {
                    CourseView(course: course).padding(.vertical, 6)
                    ForEach(pieces.listed) { piece in ForEach(piece.excerpts) { row($0, of: piece) } }
                }
            } else if desk.hasPassages {
                Section("Practised in every key") { ForEach(pieces.listed) { piece in ForEach(piece.excerpts) { row($0, of: piece) } } }
            }
            if !pieces.listed.isEmpty {
                Section("Pieces") {
                    ForEach(pieces.listed) { piece in
                        NavigationLink { Same(PieceView(player: player, statistics: statistics, course: course, id: piece.id)) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(piece.title)
                                    Text(desk.about(piece)).font(.body).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let weak = desk.weak(piece) { Text(weak).foregroundStyle(.fairText) }
                            }
                        }
                        .deletes(piece.title, "Its passages and their progress go with it.", id: piece.id, leaving: $desk.leaving) { desk.delete(piece) }
                    }
                }
            }
            if !originals.loose.isEmpty {
                Section {
                    ForEach(originals.loose) { one in
                        Button { desk.pages = one } label: { Named(Words(one.title, desk.about(one)), stacked: true) }
                            .deletes(one.title, "The pages go.", id: "pages-" + one.id, leaving: $desk.leaving) { originals.delete(one) }
                    }
                } header: { Text("Pages from files") } footer: { Text("To print as they are, or to read their notes.") }
            }
            if !pieces.listed.isEmpty {
                Section {
                    NavigationLink("Options while playing") { Same(OptionsPage()) }.padding(.vertical, 6)
                } footer: { Text("Bars that disappear, the other hand by the app, another key, dynamics, melody and pedal.") }
            }
        }
        .sheet(item: $desk.shelf) { shelf in ShelfView(shelf: shelf) { desk.open($0, of: shelf) } }
        .fullScreenCover(isPresented: $desk.showsCamera) { Scanner { picture in desk.read(picture) }.ignoresSafeArea() }
        .fullScreenCover(item: $desk.draft, onDismiss: { desk.adopt() }) { SheetEditor(player: player, draft: $0) }
        .fullScreenCover(item: $desk.page, onDismiss: { desk.adopt() }) { source in FewBars(player: player, from: source, hasWhole: true) { desk.keep($0, $1) } }
        .fullScreenCover(isPresented: $desk.showsChords, onDismiss: { desk.adopt() }) { ChordsView(player: player) }
        .sheet(item: $desk.pages, onDismiss: { desk.adopt() }) { own in NavigationStack { ScorePages(taken: own, player: player, close: { desk.pages = nil }) { desk.done($0) } }.presentationSizing(.page) }
        .navigationDestination(item: $desk.opened) { Same(PieceView(player: player, statistics: statistics, course: course, id: $0)) }
        .fileImporter(isPresented: $desk.showsFiles, allowedContentTypes: PiecesView.types) { desk.take($0) }
        .alert("Not opened", isPresented: Binding { desk.problem != nil } set: { if !$0 { desk.problem = nil } }) {} message: { Text(desk.problem ?? "") }
        .onChange(of: photo) {
            guard let photo else { return }
            Task {
                await desk.take(photo: { try await photo.loadTransferable(type: Data.self) })
                self.photo = nil
            }
        }
        .onChange(of: Inbox.shared.file, initial: true) { desk.takeInbox() }
        .onAppear { desk.appear() }
    }

    static let types: [UTType] = [.image, .pdf, .xml, .zip] + ["musicxml", "mxl"].compactMap { UTType(filenameExtension: $0) }

    @ViewBuilder private var new: some View {
        Tiles {
            if PhotoReader.isThere {
                if Scanner.isThere { way("Camera", "camera") { desk.showsCamera = true } }
                PhotosPicker(selection: $photo, matching: .images) { Way(title: "Photo or screenshot", image: "photo") }.buttonStyle(.plain)
                PasteButton(payloadType: Pasted.self) { items in if let picture = items.first?.picture { Task { @MainActor in desk.read(picture) } } }.labelStyle(.titleAndIcon).buttonBorderShape(.roundedRectangle(radius: 10)).controlSize(.large)
                    // The system draws it; behind it stands the tile of the others.
                    .frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity).background(Color.track.opacity(0.5), in: .rect(cornerRadius: 10))
            }
            way("From Files", "folder") { desk.showsFiles = true }
            way("Write by hand", "square.and.pencil") { desk.write() }
            way("Play chords", "pianokeys") { desk.showsChords = true }
            ForEach(pieces.shelves) { shelf in way(shelf.title, shelf.id == "Own" ? "books.vertical" : "book.closed") { desk.shelf = shelf } }
        }
        .padding(.vertical, 6)
    }

    private func way(_ title: String, _ image: String, _ go: @escaping () -> Void) -> some View { Button(action: go) { Way(title: title, image: image) }.buttonStyle(.plain) }

    struct Way: View {
        let title: String, image: String
        var body: some View {
            // A `Label` in a list says that it needs no more room than its picture.
            HStack(spacing: 10) {
                Image(systemName: image).accessibilityHidden(true)
                Text(title)
            }
            .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity)
                .background(Color.track.opacity(0.5), in: .rect(cornerRadius: 10)).foregroundStyle(Color.accentColor)
        }
    }

    private func row(_ excerpt: Excerpt, of piece: Work) -> some View {
        Toggle(Words(piece.name(excerpt), nil), isOn: Binding { excerpt.isOn } set: { desk.turn(excerpt, of: piece, $0) }) {
            VStack(alignment: .leading, spacing: 2) {
                Text(piece.name(excerpt))
                Text(desk.about(excerpt, of: piece)).font(.body).foregroundStyle(.secondary)
            }
        }
        .deletes(piece.name(excerpt), "Its progress goes with it.", id: excerpt.id, leaving: $desk.leaving) { desk.delete(excerpt, of: piece) }
    }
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
        NavigationStack {
            PaperList {
                ForEach(shelf.parts(search)) { part in
                    if let name = part.heading { Section(name) { ForEach(part.entries) { row($0, shelf.beside($0)) } } } else { ForEach(part.entries) { row($0, shelf.beside($0)) } }
                }
            }
            .font(.title3)
            .searchable(text: $search, prompt: "Title or composer")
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
    @State private var places = BarPlaces()
    @State private var desk: PieceDesk

    init(player: Player, statistics: Statistics, course: Course, id: String) {
        (self.player, self.statistics, self.course, self.id) = (player, statistics, course, id)
        _desk = State(initialValue: PieceDesk(id, course, player))
    }

    private var isConnected: Bool { midi.connected != nil }
    private var piece: Work? { pieces[id] }

    var body: some View {
        VStack(spacing: 0) {
            if let piece {
                controls(piece)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if !desk.changes.isEmpty { later(piece) } else if desk.isOld { older }
                        if let plate {
                            let takes = Takes.shared.of(id)
                            if !takes.isEmpty {
                                NavigationLink { Same(TakesPage(work: id, player: player)) } label: { TakeDots(entries: takes).padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: 16)).contentShape(.rect) }
                                    .buttonStyle(.plain)
                            }
                            if let missing = PieceDesk.missing(plate.engraving.missing, of: piece) { Text(missing).foregroundStyle(.secondary) }
                            LazyVStack(spacing: 16) {
                                ForEach(plate.engraving.lines.indices, id: \.self) { number in
                                    let line = SheetLine(plate: plate, number: number, tint: { tint($0, piece) }, position: desk.listening == nil ? nil : { _ in desk.position(plate.begins) }, cursor: settings.cursor)
                                    VStack(spacing: 2) {
                                        SwingMarks(plate.engraving.piece, plate.engraving.piece.lines[number], width: SheetLine.width - Drawing.margin)
                                        SheetLine.Numbers(line: line, shown: settings.playing.numbers, name: { piece.sheet.number($0) })
                                        line.stands(in: places)
                                    }
                                }
                            }
                            .choosesBars(Binding { desk.chosen } set: { desk.choose($0) }, places) { piece.sheet.name($0..<$0 + 1).capitalizedFirst }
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
            if desk.original != nil {
                Menu("Print", systemImage: "printer") {
                    Button("The app's version", systemImage: "music.note") { desk.prints = true }
                    Button("The original pages", systemImage: "doc.richtext") { desk.showsPages = true }
                }
            } else { Button("Print", systemImage: "printer") { desk.prints = true } }
            Button("Scores", systemImage: "books.vertical") { desk.showsScores = true }
            SettingsButton(shows: $desk.showsSettings)
            Button("Options") { desk.showsOptions = true }
            Button("Change notes") { if let piece { desk.change(piece) } }
        }
        .sheet(isPresented: $desk.showsSettings) { SettingsMenu(subject: .passages) }
        .sheet(isPresented: $desk.showsOptions) {
            NavigationStack { OptionsPage().toolbar { Button("Done") { desk.showsOptions = false } } }
        }
        .sheet(isPresented: $desk.prints) { if let piece { PrintSheet(piece) } }
        .sheet(isPresented: $desk.showsPages) { if let original = desk.original { NavigationStack { ScorePages(taken: original, player: player, close: { desk.showsPages = false }) { desk.show($0) } }.presentationSizing(.page) } }
        .sheet(isPresented: $desk.showsScores) { if let piece { ScoresSheet(piece: piece, player: player) { desk.show($0) } } }
        .navigationDestination(item: $desk.other) { Same(PieceView(player: player, statistics: statistics, course: course, id: $0)) }
        .navigationDestination(item: $desk.part) { Same(SightReadingView(player, statistics, course, settings, waiting: false, part: $0)) }
        .modifier(ReturnCount(work: id, isPlayed: desk.part != nil))
        .fullScreenCover(item: $desk.draft, onDismiss: { course.adopt(settings) }) { SheetEditor(player: player, draft: $0) }
        .task(id: piece?.sheet) { await engrave() }
        .task(id: piece) { await desk.look() }

        .onPedal(.start) { desk.pedal(isConnected) }
        .onAppear {
            pieces.complete(id)
        }
        .onDisappear { desk.hush() }
    }

    /// What the app reads better by now in the picture that the notes were read from.
    private func later(_ piece: Work) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(desk.later(piece), id: \.self) { Text($0) }
            HStack(spacing: 12) {
                Button(desk.lookWord, systemImage: "doc.viewfinder") { desk.look(at: piece) }.buttonStyle(.tall)
                if let word = desk.backWord { Button(word, systemImage: "arrow.uturn.backward") { Task { await desk.settle(takesBack: true) } }.buttonStyle(.tall) }
                Button(desk.leaveWord, systemImage: "checkmark") { Task { await desk.settle(takesBack: false) } }.buttonStyle(.tall)
            }
        }
        .font(.title3)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: 16))
    }

    private var older: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("The app reads photos better than on the day when it read this one. If you let it read the photo again, your notes stay as they are, and you choose bar by bar.")
            if let progress = desk.progress { ProgressView(value: progress).frame(maxWidth: 420) } else { Button("Read the photo again", systemImage: "arrow.clockwise") { Task { await desk.readAgain() } }.buttonStyle(.tall) }
        }
        .font(.title3)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: 16))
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
                HStack(spacing: 28) { how; what(piece); often(piece); swing(piece) }
                VStack(spacing: 10) {
                    HStack(spacing: 28) { how; swing(piece) }
                    HStack(spacing: 28) { what(piece); often(piece) }
                }
                VStack(spacing: 10) {
                    HStack(spacing: 28) { how; swing(piece) }
                    HStack(spacing: 28) { what(piece) }
                    HStack(spacing: 28) { often(piece) }
                }
                VStack(spacing: 10) {
                    HStack(spacing: 28) { how }
                    HStack(spacing: 28) { what(piece) }
                    HStack(spacing: 28) { often(piece) }
                    swing(piece)
                }
                Flow(gap: 12) { how; what(piece); often(piece); swing(piece) }
            }
            VStack(alignment: .leading, spacing: 4) {
                if !settings.playing.isFree, !piece.sheet.givesTempo(at: desk.bars.isEmpty ? 0 : desk.bars.lowerBound) { Explanation(about: "Tempo: The score gives no number: \(piece.sheet.metres[0].tempo(Sheet().tempo)) is the app's.") }
                ForEach([Words.free, .pushes] + (piece.canSwing ? [.swung] : []), id: \.name) { Explanation(about: "\($0.name): \($0.about!)") }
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
        BareNumber("Tempo", nil, $settings.playing.tempo, 20...150, step: 5) { "\($0)% (\(desk.shown(desk.tempo).prefix { $0 != " " }))" }.opacity(settings.playing.isFree ? 0 : 1).disabled(settings.playing.isFree)
    }

    @ViewBuilder private func swing(_ piece: Work) -> some View {
        if piece.canSwing {
            Chip(title: Words.swung.name, on: piece.isSwung) { desk.turnSwing(piece) }
            .frame(width: 84)
        }
    }

    @ViewBuilder private func what(_ piece: Work) -> some View {
        Picker("Hands", nil, selection: $desk.hand) {
            Text("Both").tag(2)
            Text("Right").tag(0)
            Text("Left").tag(1)
        }
        .pickerStyle(.segmented).fixedSize()
        HStack(spacing: 4) {
            Text("Key")
            Picker("Key", nil, selection: $desk.sharps) {
                Text("\(piece.sheet.key(at: 0).name), its own").tag(Int?.none)
                ForEach(-7...7, id: \.self) { own in Text(MusicKey(rawValue: own + (piece.sheet.isMinor ? 22 : 7)).name).tag(Int?.some(own)) }
            }
        }
        .fixedSize()
    }

    @ViewBuilder private func often(_ piece: Work) -> some View {
        Menu {
            Picker("How often", nil, selection: $settings.playing.times) { ForEach(Playing.Times.allCases, id: \.self) { Text($0.rawValue) } }
        } label: { Label(settings.playing.times.rawValue, systemImage: "repeat").frame(minWidth: 244, alignment: .leading) }
            .fixedSize()
        if piece.sheet.hasRepeats(desk.bars) { Toggle("Repeats as printed", nil, isOn: $settings.playing.asPrinted).fixedSize() }
    }

    private func actions(_ piece: Work) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if desk.chosen == nil {
                if piece.weak.isEmpty { Text("Tap a bar to choose it. For a passage, rest your finger on its first bar and draw to the last one.").foregroundStyle(.secondary) } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            Text("Goes wrong again and again:")
                            ForEach(piece.weak, id: \.self) { bars in Button(piece.sheet.name(bars).capitalizedFirst) { desk.chosen = bars }.buttonStyle(.tall) }
                        }
                    }
                    Text("The colour of a bar stands for its last three plays: green 95% right or more, yellow 75% or more, red less. One that was too slow makes it yellow; two that were slow, or under 90%, make it red.").foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 14) {
                    Text(piece.sheet.name(desk.bars).capitalizedFirst).bold()
                    Button("All bars") { desk.chosen = nil }.buttonStyle(.tall)
                    ForEach(piece.sheet.finds(desk.bars).prefix(3)) { find in
                        if let material = find.material, let form = find.form {
                            if find.repeats == 1, Figures.name("\(material):\(form.short)") != nil {
                                Menu(find.name, systemImage: "figure.strengthtraining.traditional") {
                                    Button("As an exercise") { desk.train(material, form, 1) }
                                    Button("In easier music") { desk.train(material, form, 1, inPieces: true) }
                                }
                                .buttonStyle(.tall)
                            } else { Button(find.name, systemImage: "figure.strengthtraining.traditional") { desk.train(material, form, find.repeats) }.buttonStyle(.tall) }
                        } else if let ratio = find.ratio {
                            Button(find.name, systemImage: "metronome") { desk.train(ratio) }.buttonStyle(.tall)
                        } else { Text(find.name).foregroundStyle(.secondary) }
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.7)
            }
            if desk.chosen != nil, desk.picture != nil { Button("Compare with the page", systemImage: "doc.viewfinder") { desk.change(piece) }.buttonStyle(.tall) }
            if let own = desk.accompaniment { Button("Use the left hand under other chords", systemImage: "pianokeys") { desk.use(own) }.buttonStyle(.tall) }
            if let message = desk.message { Text(message).foregroundStyle(.secondary) }
            if let lacks = desk.lacksWords(piece) { Text(lacks).foregroundStyle(.secondary) }
            if desk.rests { Text("It had its turn today and rests until tomorrow.").foregroundStyle(.secondary) }
            if let best = desk.fastest(piece) { Text(best).foregroundStyle(.secondary) }
            HStack(spacing: 16) {
                Button { desk.listening == nil ? desk.listen(piece) : desk.hush() } label: { Label(desk.listening == nil ? "Listen" : "Stop", systemImage: desk.listening == nil ? "speaker.wave.2.fill" : "stop.fill").frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 6) }.buttonStyle(.bordered)
                Button { desk.play(isConnected) } label: { Label(desk.playWord(isConnected), systemImage: "play.fill").frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 6) }.buttonStyle(.main).disabled(!desk.canPlay(piece, isConnected))
                NavigationLink { Same(BesidePage(piece: id, player: player)) } label: { Label("Side by side", systemImage: "person.2").frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 6) }.buttonStyle(.bordered)
                Button { desk.practise(piece) } label: { Label(desk.isPractised(piece) ? "Practised in every key" : "Practise in every key", systemImage: desk.isPractised(piece) ? "checkmark" : "plus").frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 6) }
                    .buttonStyle(.bordered).disabled(desk.isPractised(piece))
                Menu {
                    ForEach([1, 2], id: \.self) { octaves in
                        Button(octaves == 1 ? "One octave apart" : "Two octaves apart", systemImage: desk.isPractised(piece, octaves) ? "checkmark" : "plus") { desk.practise(piece, octaves) }.disabled(!desk.canPractise(piece, octaves))
                    }
                } label: { Label("Upper line in both hands", systemImage: "equal").frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 6) }
                    .buttonStyle(.bordered).menuOrder(.fixed)
            }
            .lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 14)
        .navigationDestination(item: $desk.drill) { Same(SightReadingView(player, statistics, Course($0.subject, $0.settings), $0.settings, waiting: false)) }
    }

    /// Chosen bars, else how the last plays of a bar went.
    private func tint(_ bar: Int, _ piece: Work) -> Color? { desk.chosen?.contains(bar) == true ? .accentColor.opacity(0.18) : desk.went(bar, piece).map { settings.color($0).opacity(0.28) } }
}
