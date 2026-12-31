import PhotosUI
import SwiftUI

/// From a page, or from a piece that is there, to an exercise from a few of its bars: they are chosen as everywhere (BarChoice.swift), and only these are read, corrected and kept.
struct FewBars: View {
    enum Source: Identifiable {
        case picture(UIImage), pieces, draft(Draft)
        var id: String { switch self { case .picture(let picture): "picture \(ObjectIdentifier(picture).hashValue)"; case .pieces: "pieces"; case .draft(let draft): draft.id } }
        /// "Photo of 28 December", and the next one of that day "Photo of 28 December, 2".
        @MainActor static func name(_ kind: String) -> String {
            alone("\(kind) \(Date.now.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "en_GB"))))")
        }
        /// Two exercises from one page have two names.
        @MainActor static func alone(_ name: String) -> String {
            let names = Set(Pieces.shared.exercises.map(\.title))
            return names.contains(name) ? (2...).lazy.map { "\(name), \($0)" }.first { !names.contains($0) }! : name
        }
        /// Notes that are written by hand, or played.
        @MainActor static var hand: Source {
            var sheet = Sheet()
            sheet.title = name("Written on")
            sheet.bars = [Sheet.Bar(clefs: [.treble, .bass], time: Sheet.Time(), sharps: 0)]
            return .draft(Draft(Work(id: Pieces.newID(), sheet: sheet, source: .hand, isExercise: true), isNew: true))
        }
    }

    @Environment(\.dismiss) private var dismiss
    let player: Player
    let from: Source
    /// In Pieces the whole page can become a piece instead.
    var hasWhole = false
    /// It is kept; `true`: it begins now.
    let done: (Work, _ starts: Bool) -> Void
    /// What the editor shows.
    @State private var draft: Draft?
    /// What was found in the picture: who comes back from the editor sees it at once.
    @State private var seen = SeenPage()

    init(player: Player, from: Source, hasWhole: Bool = false, done: @escaping (Work, _ starts: Bool) -> Void) {
        (self.player, self.from, self.hasWhole, self.done) = (player, from, hasWhole, done)
        if case .draft(let own) = from { _draft = State(initialValue: own) }
    }

    var body: some View {
        if let draft {
            SheetEditor(player: player, draft: draft) { saved, starts in
                // Left without saving: other bars can be chosen in the photo; the whole piece is given up with it.
                if let saved { finish(saved, starts) } else if case .picture = from, draft.work.isExercise == true { self.draft = nil } else { dismiss() }
            }
        } else {
            NavigationStack {
                Group {
                    switch from {
                    case .picture(let picture): PageBars(picture: picture, seen: $seen, whole: hasWhole ? { draft = Draft(Work(id: Pieces.newID(), sheet: Sheet(), source: .picture), picture: picture, isNew: true) } : nil) { draft = $0 }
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

private struct SeenPage {
    /// The picture upright, as sharp as it is, and its words.
    var sharp: UIImage?
    var words: [KnownPiece.Line] = []
    /// The picture as it is shown, and in it the bars; nothing while they are looked for.
    var page: UIImage?
    var bars: PictureBars?
    /// The numbers of the pages without any.
    var empty: [Int] = []
}

/// A page in its picture, with its bars.
private struct PageBars: View {
    let picture: UIImage
    @Binding var seen: SeenPage
    var whole: (() -> Void)?
    let read: (Draft) -> Void
    private var page: UIImage? { seen.page }
    private var bars: PictureBars? { seen.bars }
    @State private var places = BarPlaces()
    @State private var chosen: Range<Int>?
    /// How far the reading is, of the bars or, where the drawing does not tell them, of the page.
    @State private var progress: Double?
    @State private var reading: (task: Task<Void, Never>, stop: Stop)?
    /// What was read of the bars that are chosen now: it begins as soon as the choice stands, and is shown when it is asked for.
    @State private var draft: Draft?
    @State private var isAsked = false
    @State private var problem: String?
    /// "Only some bars" was tapped, or a bar.
    @State private var isFew = false

    /// Tells the reader, which works beside this page, that nobody waits for it any more.
    private final class Stop: @unchecked Sendable {
        private let lock = NSLock()
        private var own = false
        var isSet: Bool { lock.withLock { own } }
        func set() { lock.withLock { own = true } }
    }

    /// Where a page is wider than this, nothing more of its bar lines is seen; two pages one below the other have the same width.
    private nonisolated static let wide = 2000.0
    private nonisolated static func upright(_ picture: UIImage, _ wide: Double) -> UIImage { PhotoReader.upright(picture, most: wide * max(1, picture.size.height / max(1, picture.size.width))) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                if let page { Image(uiImage: page).resizable().aspectRatio(contentMode: .fit).accessibilityLabel("Picture").overlay { marks(page.size) } }
            }
            .clipped()
            Divider()
            if !seen.empty.isEmpty { Text("No notes were found on page \(seen.empty.map(String.init).joined(separator: ", ")).").font(.title3).frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.top, 12).background(Color.card) }
            state.font(.title3).frame(maxWidth: .infinity, minHeight: 56).padding(.horizontal, 20).padding(.vertical, 12).background(Color.card)
        }
        .navigationTitle(whole == nil || isFew ? "Choose the bars" : "The photo")
        .navigationBarTitleDisplayMode(.inline)
        .task { await look() }
        .task(id: chosen) { await prepare() }
        .onDisappear { stop() }
        .alert("The bars were not read", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {
            Button("Choose others") { chosen = nil }
            Button("Write them by hand") { if case .draft(let own) = FewBars.Source.hand { read(own) } }
        } message: { Text(problem ?? "") }
    }

    private func marks(_ size: CGSize) -> some View {
        GeometryReader { area in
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
            .choosesBars($chosen, places) { "Bar \($0 + 1) in the picture" }
        }
    }
    private func box(_ bar: Int, _ scale: CGFloat, _ size: CGSize) -> CGRect { bars!.box(bar).intersection(CGRect(origin: .zero, size: size)).applying(CGAffineTransform(scaleX: scale, y: scale)) }

    @ViewBuilder private var state: some View {
        if let chosen {
            HStack(spacing: 20) {
                if isAsked {
                    Text("Reading \(counted(chosen.count, "bar"))")
                    ProgressView(value: progress ?? 0).frame(maxWidth: 320)
                    Button("Stop") { isAsked = false }.buttonStyle(.tall)
                } else {
                    Text("Drag an end to change the choice.").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Read \(counted(chosen.count, "bar"))") {
                        isAsked = true
                        show()
                    }.buttonStyle(.main)
                }
            }
        } else if bars == nil {
            HStack(spacing: 20) {
                if let progress {
                    Text("Looking for the bars in the notes")
                    ProgressView(value: progress).frame(maxWidth: 320)
                } else {
                    ProgressView()
                    Text("Looking for the bars")
                }
                if let whole { Button("The whole piece", action: whole).buttonStyle(.tall) }
            }
        } else if bars?.count == 0 {
            HStack(spacing: 20) {
                Text(SheetEditor.nothingRead).frame(maxWidth: .infinity, alignment: .leading)
                if let whole { Button("The whole piece", action: whole).buttonStyle(.tall) }
                Button("Write them by hand") { if case .draft(let own) = FewBars.Source.hand { read(own) } }.buttonStyle(.tall)
            }
        } else if let whole, !isFew {
            HStack(spacing: 16) {
                Button { whole() } label: { choice("The whole piece", "Read, corrected and kept in Learn a piece") }.buttonStyle(.bordered)
                Button { isFew = true } label: { choice("Only some bars", "An exercise in every key; no piece is added") }.buttonStyle(.bordered)
            }
        } else { Text("Tap a bar. For several, rest your finger on the first one and draw to the last one.") }
    }

    private func choice(_ title: String, _ text: String) -> some View {
        VStack(spacing: 2) {
            Text(title).bold()
            Text(text).font(.callout).foregroundStyle(.secondary)
        }
        .lineLimit(2).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 52)
        .accessibilityElement(children: .ignore).accessibilityLabel(title)
    }

    private func look() async {
        guard seen.bars == nil else { return }
        let own = picture, (picture, shown) = await Task.detached(priority: .userInitiated) { () -> (UIImage, UIImage) in
            // The camera may hand over a page on its side, and several in one go.
            let pages = own.pageBoxes.isEmpty ? [own] : PhotoReader.pages(of: own), turned = pages.enumerated().map { number, page in
                guard let image = Self.upright(page, Self.wide).cgImage, case let turns = ScanTurn.needed(image).turns, turns > 0, let all = PhotoReader.upright(page, most: 6000).cgImage, let turned = ScanTurn.turned(all, turns) else { return page }
                log.notice("page \(number + 1) is turned by \(turns) quarters")
                return UIImage(cgImage: turned)
            }
            let all = PhotoReader.joined(turned)
            return (all, Self.upright(all, Self.wide))
        }.value
        (seen.sharp, seen.page) = (picture, shown)
        Task { seen.words = await PieceSearch.words(shown) }
        let pages = picture.pageBoxes.map { $0.applying(CGAffineTransform(scaleX: shown.size.width / picture.size.width, y: shown.size.height / picture.size.height)) }
        let began = SightReader.now, found = await Task.detached(priority: .userInitiated) { shown.cgImage.map { PictureBars($0, pages: pages) } ?? PictureBars() }.value
        log.notice("\(found.count) bars in \(found.lines.count) lines found in the picture in \(SightReader.now - began) s")
        if found.count > 0 {
            seen.empty = found.empty(of: pages)
            return seen.bars = found
        }
        // Once the page is left nobody waits for them, and the whole piece is read already.
        guard !Task.isCancelled else { return }
        // The lines alone do not tell them: the notes do, after some seconds.
        progress = 0
        let stop = Stop()
        do {
            let found = try await withTaskCancellationHandler {
                try await PhotoReader.read(1, from: "a page whose bars are looked for", knows: false, progress: { _, share in
                    Task { @MainActor in if progress != nil { progress = share } }
                    return !stop.isSet
                }, page: { _ in shown })
            } onCancel: { stop.set() }
            seen.bars = PictureBars(found.sheet, in: shown.size)
        } catch where stop.isSet {} catch {
            log.error("no bars: \(error, privacy: .public)")
            seen.bars = PictureBars()
        }
        progress = nil
    }

    private func stop() {
        reading?.task.cancel()
        reading?.stop.set()
        (reading, draft, isAsked) = (nil, nil, false)
        if bars != nil { progress = nil }
    }

    /// Another choice: what was read of the last one goes, and a moment later these are read.
    private func prepare() async {
        stop()
        guard let chosen else { return }
        isFew = true
        guard (try? await Task.sleep(for: .seconds(0.6))) != nil, !Task.isCancelled, reading == nil else { return }
        read(chosen)
    }

    /// The editor, once it is asked for and there is something to show.
    private func show() {
        guard isAsked, let chosen else { return }
        if let own = draft { (draft, isAsked) = (nil, false); read(own) } else if reading == nil { read(chosen) }
    }

    /// Only the lines on which they stand are read, as sharp as the photo is, and of these only the chosen bars are kept.
    private func read(_ own: Range<Int>) {
        guard let bars, let page, let picture = seen.sharp else { return }
        progress = 0
        let stop = Stop()
        let cut = bars.cut(own, in: page.size), first = bars.head(for: own, in: page.size)
        reading = (Task {
            do {
                let (part, scale, head) = await Task.detached(priority: .userInitiated) { Self.part(cut, below: first, of: picture, shown: page.size) }.value
                let found = try await PhotoReader.read(1, from: "\(counted(own.count, "bar")) of a page", knows: false, progress: { _, share in
                    Task { @MainActor in if chosen == own, !stop.isSet { progress = share } }
                    return !stop.isSet
                }, page: { _ in part })
                let all = found.sheet
                guard !stop.isSet else { return }
                guard let few = bars.read(own, of: all, from: cut.origin, scale: scale, below: head) else { throw Sheet.Unfit("no notes in these bars") }
                log.notice("\(own.count) bars chosen, \(few.count) of \(all.bars.count) read are kept")
                var (sheet, fixes) = all.few(few, found.fixes)
                // A title stands over the music, not in it.
                let names = KnownPiece.names([], seen.words.filter { $0.y * page.size.height < bars.lines[0].frame.minY }, .shared)
                (sheet.title, sheet.composer) = (names.first.map { FewBars.Source.alone($0.title) } ?? FewBars.Source.name("Photo of"), names.first?.composer ?? "")
                let kept = await Task.detached(priority: .userInitiated) { Self.covered(part, cut, bars, own, scale, head) }.value
                guard !stop.isSet else { return }
                draft = Draft(Work(id: Pieces.newID(), sheet: sheet, source: .picture, isExercise: true), picture: kept, fixes: fixes, names: names, photo: found.number, isNew: true)
                show()
            } catch {
                guard !stop.isSet else { return }
                log.error("bars not read: \(error, privacy: .public)")
                let wasAsked = isAsked
                self.stop()
                // Nobody has asked yet: it is tried again then.
                if wasAsked { problem = SheetEditor.nothingRead }
            }
        }, stop)
    }

    /// A part of the picture from its own points, at most as wide as the reader takes it; above it the first bar of the page, and how high that is.
    private nonisolated static func part(_ cut: CGRect, below first: CGRect?, of picture: UIImage, shown: CGSize) -> (picture: UIImage, scale: CGFloat, head: CGFloat) {
        let sharp = picture.size.width * picture.scale / shown.width, scale = min(sharp, max(1, 2600 / cut.width)), head = ((first?.height ?? 0) * scale).rounded(), size = CGSize(width: (cut.width * scale).rounded(), height: (cut.height * scale).rounded() + head)
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (1, true)
        return (UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (part, top) in [(first, 0), (cut, head)] {
                guard let part else { continue }
                context.cgContext.saveGState()
                context.clip(to: CGRect(x: 0, y: top, width: part.width * scale, height: part.height * scale))
                // Its left edge stands over that of the lines below.
                picture.draw(in: CGRect(x: -part.minX * scale, y: top - part.minY * scale, width: shown.width * scale, height: shown.height * scale))
                context.cgContext.restoreGState()
            }
        }, scale, head)
    }

    /// Paper over the bars that were not chosen.
    private nonisolated static func covered(_ part: UIImage, _ cut: CGRect, _ bars: PictureBars, _ own: Range<Int>, _ scale: CGFloat, _ head: CGFloat) -> UIImage {
        let others = (0..<bars.count).filter { !own.contains($0) }.map(bars.box).filter { $0.midY > cut.minY && $0.midY < cut.maxY }
        guard !others.isEmpty || head > 0 else { return part }
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (1, true)
        return UIGraphicsImageRenderer(size: part.size, format: format).image { context in
            part.draw(at: .zero)
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: part.size.width, height: head))
            for box in others { context.fill(CGRect(x: (box.minX - cut.minX) * scale, y: head + (box.minY - cut.minY) * scale, width: box.width * scale, height: box.height * scale)) }
        }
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
                ForEach(search.isEmpty ? all : all.filter { ($0.title + " " + $0.sheet.composer).localizedStandardContains(search) }) { piece in
                    NavigationLink { Same(page(piece)) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(piece.title)
                            Text([piece.sheet.composer, counted(piece.sheet.bars.count, "bar")].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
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

/// What the page Technique has open of the exercises made from the user's own music.
@MainActor @Observable
final class OwnExercises {
    var source: FewBars.Source?
    var showsCamera = false
    /// Its notes are changed, it is deleted, it is looked at, and it is practised.
    var changed: Draft?
    var leaving: String?
    var opened: String?
    var plays = false
    /// It had its turn today.
    var anyway = false
    var problem: String?
    var isCovered: Bool { source != nil || showsCamera || changed != nil || plays || opened != nil }
}

/// A picture from the photo library.
private struct PictureWay: View {
    let take: (UIImage) -> Void, failed: (String) -> Void
    @State private var photo: PhotosPickerItem?

    var body: some View {
        PhotosPicker(selection: $photo, matching: .images) { PiecesView.Way(title: "Photo or screenshot", image: "photo") }.buttonStyle(.plain)
            .onChange(of: photo) {
                guard let photo else { return }
                Task {
                    do {
                        guard let data = try await photo.loadTransferable(type: Data.self), let picture = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
                        take(picture)
                    } catch { failed("The picture was not opened: \(error.localizedDescription)") }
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
                        PictureWay { own.source = .picture($0) } failed: { own.problem = $0 }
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
        let isOpen = course.hasWork(excerpt.id), clean = course.pace(of: excerpt.id)
        return HStack(spacing: 12) {
            Button { own.opened = work.id } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(work.name(excerpt)).foregroundStyle(Color.primary)
                    Text([counted(excerpt.bars.count, "bar"), work.sheet.key(at: excerpt.bars.lowerBound).name, isOpen ? clean == 0 ? "not clean yet" : "clean at \(Int((clean * 100).rounded()))% of the tempo" : "rests until tomorrow"].joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain)
            Menu {
                Button("Change notes", systemImage: "pencil") { own.changed = Draft(work, picture: UIImage(contentsOfFile: pieces.picture(work.id).path), isNew: false) }
                Button("Delete", systemImage: "trash", role: .destructive) { own.leaving = excerpt.id }
            } label: { Image(systemName: "ellipsis.circle").font(.title2).frame(width: 44, height: 44) }
                .accessibilityLabel("More for \(work.name(excerpt))")
            Button(isOpen ? "Start" : "Play it anyway") { begin(excerpt.id, anyway: !isOpen) }.buttonStyle(.main).disabled(midi.connected == nil).accessibilityLabel(isOpen ? "Start \(work.name(excerpt))" : "Play \(work.name(excerpt)) anyway")
        }
        .padding(.vertical, 4)
        .deletes(work.title, "Its progress goes with it.", id: excerpt.id, leaving: $own.leaving) {
            pieces.delete(work.id)
            course.forget(passages: [work.id + "/"])
            course.adopt(settings)
        }
    }

    private func begin(_ excerpt: String, anyway: Bool) {
        course.focus(on: excerpt)
        (own.anyway, own.plays) = (anyway, true)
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
            .fullScreenCover(item: $own.source) { source in FewBars(player: player, from: source) { keep($0, $1) } }
            .fullScreenCover(item: $own.changed, onDismiss: { course.adopt(settings) }) { SheetEditor(player: player, draft: $0) }
            .navigationDestination(isPresented: $own.plays) { Same(SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal, anyway: own.anyway)) }
            .navigationDestination(item: $own.opened) { Same(PieceView(player: player, statistics: statistics, course: course, id: $0)) }
            .alert("Not opened", isPresented: Binding { own.problem != nil } set: { if !$0 { own.problem = nil } }) {} message: { Text(own.problem ?? "") }
            .onAppear {
                course.adopt(settings)
                if own.source == nil, let left = Draft.kept, left.work.isExercise == true { own.source = .draft(left) }
            }
    }

    private func keep(_ work: Work, _ starts: Bool) {
        course.adopt(settings)
        guard starts, let excerpt = work.excerpts.first else { return }
        course.focus(on: excerpt.id)
        // The page above has to be gone first.
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            (own.anyway, own.plays) = (false, true)
        }
    }
}
