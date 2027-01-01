import PhotosUI
import SwiftUI

/// From a page, or from a piece that is there, to an exercise from a few of its bars: they are chosen as everywhere (BarChoice.swift), and only these are read, corrected and kept.
struct FewBars: View {
    typealias Source = BarSource

    @Environment(\.dismiss) private var dismiss
    let player: Player
    let from: Source
    /// In Pieces the whole page can become a piece instead.
    var hasWhole = false
    /// It is kept; `true`: it begins now.
    let done: (Work, _ starts: Bool) -> Void
    @State private var desk: FewBarsDesk

    init(player: Player, from: Source, hasWhole: Bool = false, done: @escaping (Work, _ starts: Bool) -> Void) {
        (self.player, self.from, self.hasWhole, self.done) = (player, from, hasWhole, done)
        _desk = State(initialValue: FewBarsDesk(from))
    }

    var body: some View {
        if let draft = desk.draft {
            SheetEditor(player: player, draft: draft) { saved, starts in
                guard desk.leaves(saved) else { return }
                if let saved { finish(saved, starts) } else { dismiss() }
            }
        } else {
            NavigationStack {
                Group {
                    switch from {
                    case .picture(let picture): PageBars(picture, desk, whole: hasWhole ? { desk.takeWhole(picture) } : nil)
                    case .pieces: PieceChoice { Pieces.shared.save($0); finish($0, $1) }
                    case .draft: Color.clear
                    }
                }
                .onPaper()
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            }
            .interactiveDismissDisabled()
        }
    }

    private func finish(_ work: Work, _ starts: Bool) {
        dismiss()
        done(work, starts)
    }
}

/// A page in its picture, with its bars.
private struct PageBars: View {
    let whole: (() -> Void)?
    @State private var desk: PageDesk
    @State private var places = BarPlaces()

    init(_ picture: UIImage, _ way: FewBarsDesk, whole: (() -> Void)?) {
        self.whole = whole
        _desk = State(initialValue: PageDesk(picture, way.seen, hasWhole: whole != nil) { way.draft = $0 })
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                if let page = desk.page { Image(uiImage: page).resizable().aspectRatio(contentMode: .fit).accessibilityLabel("Picture").overlay { marks(page.size) } }
            }
            .clipped()
            Divider()
            if let empty = desk.empty { Text(empty).font(.title3).frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.top, 12).background(Color.card) }
            state.font(.title3).frame(maxWidth: .infinity, minHeight: 56).padding(.horizontal, 20).padding(.vertical, 12).background(Color.card)
        }
        .navigationTitle(desk.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await desk.look() }
        .task(id: desk.chosen) { await desk.prepare() }
        .onDisappear { desk.stop() }
        .alert("The bars were not read", isPresented: Binding { desk.problem != nil } set: { if !$0 { desk.problem = nil } }) {
            Button("Choose others") { desk.chosen = nil }
            Button("Write them by hand") { desk.writeByHand() }
        } message: { Text(desk.problem ?? "") }
    }

    private func marks(_ size: CGSize) -> some View {
        let bars = desk.bars, chosen = desk.chosen
        return GeometryReader { area in
            let scale = area.size.width / size.width
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(0..<(bars?.count ?? 0), id: \.self) { bar in
                    let box = box(bar, scale, size), isIn = chosen?.contains(bar) == true
                    RoundedRectangle(cornerRadius: 6).fill(isIn ? Color.accentColor.opacity(0.22) : .clear).stroke(isIn ? Color.accentColor : .accentColor.opacity(0.3), lineWidth: isIn ? 2 : 1)
                        .frame(width: max(1, box.width - 3), height: max(1, box.height - 3)).offset(x: box.minX + 1.5, y: box.minY + 1.5)
                }
            }
            .stands(in: places, Dictionary(uniqueKeysWithValues: (0..<(bars?.count ?? 0)).map { ($0, box($0, 1 / size.width, size)) }))
            .choosesBars($desk.chosen, places) { "Bar \($0 + 1) in the picture" }
        }
    }
    private func box(_ bar: Int, _ scale: CGFloat, _ size: CGSize) -> CGRect { desk.bars!.box(bar).intersection(CGRect(origin: .zero, size: size)).applying(CGAffineTransform(scaleX: scale, y: scale)) }

    @ViewBuilder private var state: some View {
        switch desk.row {
        case .chosen(let count):
            HStack(spacing: 20) {
                if desk.isAsked {
                    Text("Reading \(counted(count, "bar"))")
                    ProgressView(value: desk.progress ?? 0).frame(maxWidth: 320)
                    Button("Stop") { desk.isAsked = false }.buttonStyle(.tall)
                } else {
                    Text("Drag an end to change the choice.").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Read \(counted(count, "bar"))") { desk.ask() }.buttonStyle(.main)
                }
            }
        case .looks:
            HStack(spacing: 20) {
                if let progress = desk.progress {
                    Text("Looking for the bars in the notes")
                    ProgressView(value: progress).frame(maxWidth: 320)
                } else {
                    ProgressView()
                    Text("Looking for the bars")
                }
                if let whole { Button("The whole piece", action: whole).buttonStyle(.tall) }
            }
        case .nothing:
            HStack(spacing: 20) {
                Text(PhotoReader.nothingRead).frame(maxWidth: .infinity, alignment: .leading)
                if let whole { Button("The whole piece", action: whole).buttonStyle(.tall) }
                Button("Write them by hand") { desk.writeByHand() }.buttonStyle(.tall)
            }
        case .whole:
            HStack(spacing: 16) {
                Button { whole?() } label: { choice("The whole piece", "Read, corrected and kept in Learn a piece") }.buttonStyle(.bordered)
                Button { desk.isFew = true } label: { choice("Only some bars", "An exercise in every key; no piece is added") }.buttonStyle(.bordered)
            }
        case .tap: Text("Tap a bar. For several, rest your finger on the first one and draw to the last one.")
        }
    }

    private func choice(_ title: String, _ text: String) -> some View {
        VStack(spacing: 2) {
            Text(title).bold()
            Text(text).font(.callout).foregroundStyle(.secondary)
        }
        .lineLimit(2).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 52)
        .accessibilityElement(children: .ignore).accessibilityLabel(title)
    }

}

/// One of the pieces, and in its notes the bars.
private struct PieceChoice: View {
    @State private var search = ""
    let done: (Work, Bool) -> Void

    var body: some View {
        let all = Pieces.shared.listed
        if all.count == 1 { page(all[0]) } else {
            PaperList {
                ForEach(FewBarsDesk.pieces(search)) { piece in
                    NavigationLink { Same(page(piece)) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(piece.title)
                            Text(FewBarsDesk.about(piece)).font(.body).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .font(.title3)
            .searchable(text: $search, prompt: "Title or composer")
            .navigationTitle("From which piece?")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func page(_ piece: Work) -> some OpenPage { PieceBars(piece) { bars in if let bars { KeepButtons(isReady: true) { done(piece.exercise(bars), $0) } } } }
}

/// The notes of a piece, in which bars are chosen. Below them stands which, and what is done with them.
struct PieceBars<Buttons: View>: OpenPage {
    let piece: Work
    nonisolated var page: String { piece.id }
    let buttons: (Range<Int>?) -> Buttons
    @State private var plate: Plate?
    @State private var isBad = false
    @State private var places = BarPlaces()
    @State private var chosen: Range<Int>?

    init(_ piece: Work, chosen: Range<Int>? = nil, @ViewBuilder buttons: @escaping (Range<Int>?) -> Buttons) { (self.piece, self.buttons, _chosen) = (piece, buttons, State(initialValue: chosen)) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                if let plate {
                    LazyVStack(spacing: 16) {
                        ForEach(plate.engraving.lines.indices, id: \.self) { number in
                            SheetLine(plate: plate, number: number, tint: { chosen?.contains($0) == true ? .accentColor.opacity(0.18) : nil }).stands(in: places)
                        }
                    }
                    .choosesBars($chosen, places) { piece.sheet.name($0..<$0 + 1).capitalizedFirst }
                    .padding(20)
                } else if isBad { Text("This score cannot be shown.").padding(60) } else { ProgressView().padding(60) }
            }
            .clipped()
            Divider()
            HStack(spacing: 16) {
                Text(chosen.map { piece.sheet.name($0).capitalizedFirst } ?? "Tap a bar. For several, rest your finger on the first one and draw to the last one.").frame(maxWidth: .infinity, alignment: chosen == nil ? .center : .leading)
                buttons(chosen)
            }
            .font(.title3).frame(minHeight: 56).padding(.horizontal, 20).padding(.vertical, 12).background(Color.card)
        }
        .onPaper()
        .navigationTitle(piece.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let sheet = piece.sheet.fitted
            plate = await Task.detached(priority: .userInitiated) { try? Plate(sheet) }.value
            isBad = plate == nil
        }
    }
}

/// The end of the way to an exercise: it begins at once, or it is only kept. `keep`: whether it begins.
struct KeepButtons: View {
    @Environment(Midi.self) private var midi
    let isReady: Bool
    let keep: (Bool) -> Void

    var body: some View {
        // Without a keyboard it can only be kept.
        if midi.connected == nil { Button("Done") { keep(false) }.buttonStyle(.main).fixedSize().disabled(!isReady) } else {
            Button("Done") { keep(false) }.disabled(!isReady)
            Button("Practise") { keep(true) }.buttonStyle(.main).fixedSize().disabled(!isReady)
        }
    }
}

// MARK: In Technique

/// A picture from the photo library.
private struct PictureWay: View {
    let own: OwnExercises
    @State private var photo: PhotosPickerItem?

    var body: some View {
        PhotosPicker(selection: $photo, matching: .images) { PiecesView.Way(title: "Photo or screenshot", image: "photo") }.buttonStyle(.plain)
            .onChange(of: photo) {
                guard let photo else { return }
                Task {
                    await own.take(photo: { try await photo.loadTransferable(type: Data.self) })
                    self.photo = nil
                }
            }
    }
}

/// The first rows of Technique: the ways to a new exercise, and those that are there.
struct OwnExercisesRows: View {
    @Environment(Midi.self) private var midi
    @Bindable var own: OwnExercises
    /// The passages, among which they are practised.
    let course: Course
    let settings: Settings
    @State private var pieces = Pieces.shared

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Make an exercise from your music").bold()
                    Explanation(about: "Choose the bars in the picture of a page. Only these are read and corrected. They are practised here and in Automatic practice, in every key.")
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], spacing: 12) {
                    if PhotoReader.isThere {
                        if Scanner.isThere { way("Camera", "camera") { own.showsCamera = true } }
                        PictureWay(own: own)
                    }
                    if !pieces.listed.isEmpty { way("From one of your pieces", "music.note.list") { own.source = .pieces } }
                    way("Write by hand", "square.and.pencil") { own.source = .hand }
                }
            }
            .padding(.vertical, 6)
        }
        if !pieces.exercises.isEmpty { Section("Your exercises") { ForEach(pieces.exercises) { work in ForEach(work.excerpts) { row($0, of: work) } } } }
    }

    private func way(_ title: String, _ image: String, _ go: @escaping () -> Void) -> some View { Button(action: go) { PiecesView.Way(title: title, image: image) }.buttonStyle(.plain) }

    private func row(_ excerpt: Excerpt, of work: Work) -> some View {
        let isOpen = course.hasWork(excerpt.id)
        return HStack(spacing: 12) {
            Button { own.opened = work.id } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(work.name(excerpt)).foregroundStyle(Color.primary)
                    Text(OwnExercises.about(excerpt, of: work, course)).font(.body).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain)
            Menu {
                Button("Change notes", systemImage: "pencil") { own.change(work) }
                Button("Delete", systemImage: "trash", role: .destructive) { own.leaving = excerpt.id }
            } label: { Image(systemName: "ellipsis.circle").font(.title2).frame(width: 44, height: 44) }
                .accessibilityLabel("More for \(work.name(excerpt))")
            Button(isOpen ? "Start" : "Play it anyway") { own.begin(excerpt.id, course, anyway: !isOpen) }.buttonStyle(.main).disabled(midi.connected == nil).accessibilityLabel(isOpen ? "Start \(work.name(excerpt))" : "Play \(work.name(excerpt)) anyway")
        }
        .padding(.vertical, 4)
        .deletes(work.title, "Its progress goes with it.", id: excerpt.id, leaving: $own.leaving) { own.delete(work, course, settings) }
    }
}

/// The pages that stand above Technique for them.
struct OwnExercisesPages: ViewModifier {
    @Bindable var own: OwnExercises
    let player: Player
    let statistics: Statistics
    let course: Course
    let settings: Settings

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $own.showsCamera) { Scanner { (own.showsCamera, own.source) = (false, .picture($0)) }.ignoresSafeArea() }
            .fullScreenCover(item: $own.source) { source in FewBars(player: player, from: source) { own.keep($0, $1, course, settings) } }
            .fullScreenCover(item: $own.changed, onDismiss: { course.adopt(settings) }) { SheetEditor(player: player, draft: $0) }
            .navigationDestination(isPresented: $own.plays) { Same(SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal, anyway: own.anyway)) }
            .navigationDestination(item: $own.opened) { Same(PieceView(player: player, statistics: statistics, course: course, id: $0)) }
            .alert("Not opened", isPresented: Binding { own.problem != nil } set: { if !$0 { own.problem = nil } }) {} message: { Text(own.problem ?? "") }
            .onAppear { own.appear(course, settings) }
    }
}
