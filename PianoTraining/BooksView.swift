import AVFoundation
import PhotosUI
import UniformTypeIdentifiers
import SwiftUI
import Vision

/// The user's printed books: a barcode or a typed title gives the book and the pieces in it.
struct BooksView: OpenPage {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var books = Books.shared
    @State private var text = ""
    @State private var isTyping = false
    @State private var found: [Book] = []
    @State private var isAsking = false
    /// The catalogues were asked for other editions too.
    @State private var hasAll = false
    @State private var scans = false
    @State private var showsFiles = false
    @State private var isTaking = false
    @State private var problem: String?
    @State private var leaving: String?

    var body: some View {
        PaperList {
            if !text.isEmpty { results } else {
                Section {
                    if BarcodeCamera.isThere { Button("Scan a barcode", systemImage: "barcode.viewfinder") { scans = true } }
                    Button("Add a book as a PDF", systemImage: "doc.badge.plus") { showsFiles = true }.disabled(isTaking)
                    if isTaking { HStack { Text("Taking the file in, and looking for its pieces…"); Spacer(); ProgressView() }.foregroundStyle(.secondary) }
                    if books.all.isEmpty { Text(BarcodeCamera.isThere ? "Scan the barcode on the back of a book, one book after the other. Without a barcode, type the title or the number above." : "Type the title of a book above, or the number under its barcode.").foregroundStyle(.secondary) }
                }
                if !books.all.isEmpty {
                    Section("\(books.all.count) book\(books.all.count == 1 ? "" : "s")") {
                        ForEach(books.all) { book in
                            NavigationLink { Same(BookPage(player: player, statistics: statistics, course: course, id: book.id)) } label: { BookRow(book: book, state: Self.state(book)) }
                                .modifier(Leaving(book: book, leaving: $leaving))
                        }
                    }
                }
            }
        }
        .font(.title3)
        .searchable(text: $text, isPresented: $isTyping, prompt: "Title or number")
        .autocorrectionDisabled()
        .onSubmit(of: .search) { if BookNumber.read(text) != nil { add(text) } else if found.count == 1 { put(found[0]) } }
        .onPaper()
        .navigationTitle("My books")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $scans) { ScanView() }
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { result in
            do { take(try result.get()) } catch { problem = "The file was not opened: \(error.localizedDescription)" }
        }
        .alert("Not opened", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {} message: { Text(problem ?? "") }
        .task(id: text) {
            found = text.isEmpty ? [] : books.table.search(text)
            hasAll = false
            guard found.isEmpty, text.count > 3 else { return isAsking = false }
            isAsking = true
            // The catalogues are asked once the typing has ended.
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            let found = await books.search(text)
            if !Task.isCancelled { (self.found, isAsking) = (found, false) }
        }
        .task {
            // The table is read before the first letter.
            await Task.detached { _ = BookTable.shared }.value
            await books.takeIncoming()
            await books.lookUp()
        }
    }

    /// One file after the other: a scan may have hundreds of megabytes.
    private func take(_ files: [URL]) {
        isTaking = true
        Task {
            for url in files {
                let isSecured = url.startAccessingSecurityScopedResource()
                defer { if isSecured { url.stopAccessingSecurityScopedResource() } }
                do { try await books.add(pdf: url) } catch {
                    log.error("book \(url.lastPathComponent, privacy: .public) not taken in: \(error, privacy: .public)")
                    problem = "\(url.lastPathComponent): \((error as? Sheet.Unfit)?.description ?? error.localizedDescription)"
                }
            }
            isTaking = false
        }
    }

    /// A book goes after a question, and one that is a file takes its file with it.
    private struct Leaving: ViewModifier {
        let book: Book
        @Binding var leaving: String?
        func body(content: Content) -> some View {
            if Books.shared.pages(of: book) != nil { content.deletes(book.name, "Its file goes with it. Notes that were read from it stay.", id: book.id, leaving: $leaving) { Books.shared.removeWithFile(book.id) } }
            else { content.deletes(book.name, book.loss, word: "Remove", id: book.id, leaving: $leaving) { Books.shared.remove(book.id) } }
        }
    }

    /// How many pieces are in it, or what was not found.
    static func state(_ book: Book) -> String {
        let books = Books.shared
        if let pages = books.pages(of: book) { return books.asked.contains(book.id) ? "Looking for its pieces…" : [book.parts?.isEmpty == false ? counted(book.parts!.count, "piece") : "", counted(pages.count ?? 0, "page")].filter { !$0.isEmpty }.joined(separator: " · ") }
        if books.asked.contains(book.id) { return "Looking it up…" }
        if books.isReading, books.contents(book).isEmpty { return "" }
        if books.isOpen(book), book.byHand.isEmpty { return book.title.isEmpty ? BookNumber.read(book.id) == nil ? "Not known: type its title" : book.asked == nil ? "Not looked up yet: no answer" : "Not found in any catalogue" : "Its pieces were not found" }
        let count = books.pieces(in: book).count
        return "\(count) piece\(count == 1 ? "" : "s")"
    }

    @ViewBuilder private var results: some View {
        Section {
            ForEach(found) { book in
                Button { put(book) } label: {
                    HStack {
                        BookRow(book: book, state: "")
                        Spacer()
                        if books[book.id] != nil { Text("In your books").font(.body).foregroundStyle(.goodText) } else { Image(systemName: "plus.circle").foregroundStyle(Color.accentColor) }
                    }
                    .contentShape(.rect)
                }
                .foregroundStyle(.primary)
            }
            if isAsking { HStack { Text("Looking it up…"); Spacer(); ProgressView() }.foregroundStyle(.secondary) }
            else if found.isEmpty {
                if let number = BookNumber.read(text) { Button("Add \(BookNumber.written(number))") { add(number) } }
                else { Button("Add “\(text)”") { put(Book(id: "own-" + Pieces.newID(), title: text)) } }
            } else if !hasAll, BookNumber.read(text) == nil { Button("Look for other editions") { more() } }
        }
    }

    private func more() {
        (hasAll, isAsking) = (true, true)
        Task {
            let asked = text, other = await books.search(asked, further: true)
            if asked == text { (found, isAsking) = (found + other.filter { one in !found.contains { $0.id == one.id } }, false) }
        }
    }

    private func add(_ number: String) {
        books.add(number: number)
        (text, isTyping) = ("", false)
    }

    private func put(_ book: Book) {
        if books[book.id] == nil { books.put(book) }
        (text, isTyping) = ("", false)
        Task { await books.lookUp() }
    }
}

private struct BookRow: View {
    let book: Book, state: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(book.name).lineLimit(2)
            Text([book.detail, state].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
            if let why = book.unsure { Text("Not certain: \(why)").font(.body).foregroundStyle(.secondary) }
        }
    }
}

/// One book and the pieces in it; more of them by the search of Repertoire, one tap each.
struct BookPage: OpenPage {
    @Environment(\.dismiss) private var dismiss
    let player: Player
    let statistics: Statistics
    let course: Course
    let id: String
    nonisolated var page: String { id }
    @State private var books = Books.shared
    @State private var mine = Repertoire.shared
    @State private var text = ""
    @State private var found: [ListedPiece] = []
    @State private var title = ""
    @State private var leaves = false
    /// Books by the typed title.
    @State private var others: [Book] = []
    @State private var showsCamera = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var isReading = false
    /// What was read just now is looked through: a tap takes away what is wrong.
    @State private var isNew = false
    @State private var problem: String?

    var body: some View {
        if let book = books[id], let pages = books.pages(of: book) { BookFilePage(player: player, statistics: statistics, course: course, book: book, pages: pages) { dismiss(); books.removeWithFile(id) } } else { printed }
    }

    private var printed: some View {
        PaperList {
            if let book = books[id] {
                if !text.isEmpty { results(book) } else {
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(book.name).font(.title2.bold())
                            if !book.title.isEmpty { Text([book.detail, id.hasPrefix("own-") ? "" : BookNumber.written(id)].filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(.secondary) }
                        }
                    }
                    if let why = book.unsure {
                        Section {
                            Text("Not certain: \(why)").foregroundStyle(.secondary)
                            Button("This is the book", systemImage: "checkmark") { books.settle(id) }
                            // A tap anywhere in the row, as on the button above it.
                            Menu { ForEach(books.others(than: book)) { other in Button(other.name) { books.fill(id, other) } } } label: { HStack { Label("Another book", systemImage: "books.vertical"); Spacer() }.contentShape(.rect) }
                        }
                    }
                    if books.asked.contains(id) || books.isOpen(book) { missing(book) }
                    if isNew {
                        Section {
                            HStack {
                                Text("These pieces were read from the page. Take away what is not in the book.").foregroundStyle(.secondary)
                                Spacer()
                                Button("Done") { isNew = false }.buttonStyle(.main)
                            }
                        }
                    }
                    let inside = books.pieces(in: book), works = inside.works, unknown = inside.others
                    if !works.isEmpty {
                        Section("Pieces") {
                            ForEach(works) { work in
                                NavigationLink { Same(RepertoirePiece(player: player, statistics: statistics, course: course, id: work.id)) } label: {
                                    HStack {
                                        if isNew { away("Take out \(work.title)") { books.takeOut(id, work) } }
                                        name(work)
                                        Spacer()
                                        if let own = mine[work.id] { Text(own.state.rawValue).font(.body).foregroundStyle(.goodText) }
                                    }
                                }
                                .swipeActions { Button("Take out", role: .destructive) { books.takeOut(id, work) }.tint(.badText) }
                            }
                        }
                    }
                    if !unknown.isEmpty { Section("Also in the book, not in the list of pieces") { ForEach(Array(unknown.enumerated()), id: \.offset) { unlisted($0.element, book) } } }
                    if !books.asked.contains(id), !books.isOpen(book) { Section { pictures } footer: { Text("Is something missing? Pictures of the contents pages add what they name.") } }
                    Section {
                        Button("Remove this book", role: .destructive) { leaves = true }.foregroundStyle(.badText)
                            .confirmationDialog("Remove “\(book.name)”?", isPresented: $leaves, titleVisibility: .visible) { Button("Remove", role: .destructive) { dismiss(); books.remove(id) } } message: { Text(book.loss) }
                    }
                }
            }
        }
        .font(.title3)
        .searchable(text: $text, prompt: "Add a piece")
        .autocorrectionDisabled()
        .onPaper()
        .fullScreenCover(isPresented: $showsCamera) { Scanner(take: { read([$0]) }, takeEach: { read($0) }).ignoresSafeArea() }
        .onChange(of: photos) {
            guard !photos.isEmpty else { return }
            let chosen = photos
            photos = []
            isReading = true
            Task {
                var pages: [UIImage] = []
                for one in chosen { if let data = try? await one.loadTransferable(type: Data.self), let page = UIImage(data: data) { pages.append(page) } }
                read(pages)
            }
        }
        .alert(problem ?? "", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {}
        .navigationTitle(books[id]?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: text) {
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            let list = mine.list, text = text, found = await Task.detached { list.search(text).works }.value
            if !Task.isCancelled { self.found = found }
        }
    }

    /// The camera for the contents pages, or pictures that are there; several in one go.
    @ViewBuilder private var pictures: some View {
        if isReading { HStack { Text("Reading the contents…"); Spacer(); ProgressView() }.foregroundStyle(.secondary) } else {
            if Scanner.isThere { Button("Photograph the contents pages", systemImage: "camera") { showsCamera = true } }
            PhotosPicker(selection: $photos, matching: .images) { Label("Choose pictures of them", systemImage: "photo.on.rectangle") }
        }
    }

    private func read(_ pages: [UIImage]) {
        showsCamera = false
        isReading = true
        Task {
            let new = await books.read(id, pages.compactMap { PhotoReader.upright($0).cgImage })
            isReading = false
            if new > 0 { isNew = true } else { problem = "No piece was read from the picture. Hold the iPad straight above the page, in good light." }
        }
    }

    private func away(_ label: String, _ act: @escaping () -> Void) -> some View { Button(label, systemImage: "minus.circle.fill", role: .destructive, action: act).labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.badText) }

    private func name(_ work: ListedPiece) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(work.title)
            Text([mine.list.composer(work), work.of ?? "", work.levels].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
        }
    }

    /// What the list does not have goes on the user's own by a tap, as it is written.
    private func unlisted(_ line: String, _ book: Book) -> some View {
        // "Couperin: Le petit rien", as a page or a catalogue has it.
        let parts = line.split(separator: ": ", maxSplits: 1).map(String.init), isNamed = parts.count == 2 && parts[0].count < 40, title = isNamed ? parts[1] : line
        return HStack {
            if isNew { away("Take out \(line)") { books.takeOut(id, line: line) } }
            Text(line)
            Spacer()
            if let own = mine.all.first(where: { $0.title == title && $0.book == book.name }) { Text(own.state.rawValue).font(.body).foregroundStyle(.goodText) } else {
                AddButton { mine.put(OwnPiece(id: "own-" + Pieces.newID(), title: title, composer: isNamed ? parts[0] : book.by, book: book.name)) }
            }
        }
    }

    /// The search of Repertoire: a tap puts a piece into the book.
    private func results(_ book: Book) -> some View {
        Section {
            let own = Set(books.contents(book).flatMap { $0.works.map(\.id) })
            ForEach(found) { work in
                Button { if !own.contains(work.id) || book.byHand.contains(work.id) { books.change(id, work) } } label: {
                    HStack {
                        name(work)
                        Spacer()
                        if own.contains(work.id) { Label("In the book", systemImage: "checkmark").font(.body).foregroundStyle(.goodText) } else { Image(systemName: "plus.circle").foregroundStyle(Color.accentColor) }
                    }
                    .contentShape(.rect)
                }
                .foregroundStyle(.primary)
            }
            if found.isEmpty { Text("Nothing found.").foregroundStyle(.secondary) }
        }
    }

    /// What was not found, and the two ways on: its title, or its pieces.
    private func missing(_ book: Book) -> some View {
        Section {
            if books.asked.contains(id) { HStack { Text("Looking it up…"); Spacer(); ProgressView() }.foregroundStyle(.secondary) } else {
                Text(book.title.isEmpty ? BookNumber.read(id) == nil ? "Only its publisher knows this number. A picture of the contents pages is enough, or type the title of the book, or add its pieces above." : book.asked == nil ? "Not every catalogue answered. Look again, or take a picture of the contents pages." : "No catalogue knows this number. A picture of the contents pages is enough, or type the title of the book, or add its pieces above."
                    : "What is in this book was not found. A picture of its contents pages is enough, or add its pieces above, one tap each.").foregroundStyle(.secondary)
                pictures
                if BookNumber.read(id) != nil { Button("Look again", systemImage: "arrow.clockwise") { Task { await books.lookUp(id) } } }
                if book.title.isEmpty || !others.isEmpty {
                    TextField("Title of the book", text: $title, prompt: Text("Title of the book").foregroundStyle(.secondary)).onSubmit {
                        guard !title.isEmpty else { return }
                        var named = book
                        named.title = title
                        books.put(named)
                        Task { others = Array(await books.search(title).prefix(8)) }
                    }
                }
                ForEach(others) { other in
                    Button { books.fill(id, other); others = [] } label: { BookRow(book: other, state: BooksView.state(other)).contentShape(.rect) }.foregroundStyle(.primary)
                }
            }
        }
    }
}

/// The camera, open for one book after the other.
private struct ScanView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var books = Books.shared
    /// The last one first.
    @State private var scanned: [String] = []
    /// Not watched: it changes with every picture.
    private final class Sight { var scan = BookScan { text in MainActor.assumeIsolated { Books.shared.table[text]?.id } } }
    @State private var sight = Sight()
    @State private var isReading = false
    @State private var isRefused = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if isRefused {
                    ContentUnavailableView { Label("The camera is off", systemImage: "camera") } description: { Text("Allow the camera for Piano Training in the settings of the iPad.") } actions: {
                        Button("Open the settings") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }.buttonStyle(.main)
                    }
                } else {
                    BarcodeCamera(isRefused: $isRefused) { codes in take(sight.scan.see(codes: codes.map(\.text)), "\(codes)") } printed: { lines in take(sight.scan.see(print: lines), "print \(lines)") }
                        .overlay(alignment: .bottom) { if isReading { Text("Reading the number beside the barcode…").padding(12).background(Color.card, in: .rect(cornerRadius: 12)).padding() } }
                }
                PaperList {
                    if scanned.isEmpty { Text("Hold the back of the book in front of the camera, with its barcode or its printed number.").foregroundStyle(.secondary) }
                    ForEach(scanned.compactMap { books[$0] }) { BookRow(book: $0, state: BooksView.state($0)) }
                }
                .frame(maxHeight: 300)
            }
            .font(.title3)
            .navigationTitle("Scan books")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationSizing(.page)
    }

    private func take(_ found: BookScan.Found?, _ seen: String) {
        if isReading != sight.scan.isReading { isReading.toggle() }
        guard let found else { return }
        let book: Book?
        switch found {
        case .book(let number, let instead):
            book = books.add(number: number)
            // The shop's barcode went in as a book of its own a moment ago.
            if let instead, let other = books[BookNumber.plain(instead)], other.id != book?.id, other.title.isEmpty, other.byHand.isEmpty {
                books.remove(other.id)
                scanned.removeAll { $0 == other.id }
            }
        case .unknown(let number): book = books.add(number: number, isAny: true)
        }
        guard let book else { return log.notice("scan \(seen, privacy: .public): \(String(describing: found), privacy: .public), no book") }
        guard scanned.first != book.id else { return }
        log.notice("scan \(seen, privacy: .public): \(String(describing: found), privacy: .public), \(book.id) “\(book.title, privacy: .public)”, \(BooksView.state(book), privacy: .public)")
        scanned.removeAll { $0 == book.id }
        scanned.insert(book.id, at: 0)
        AudioServicesPlaySystemSound(1057)
    }
}

/// Reads barcodes of every kind that stands on goods, and the print around them; it needs no particular chip, unlike the scanner of VisionKit.
private struct BarcodeCamera: UIViewRepresentable {
    static var isThere: Bool { AVCaptureDevice.default(for: .video) != nil }
    @Binding var isRefused: Bool
    let took: ([(kind: String, text: String)]) -> Void
    let printed: ([String]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Preview {
        let view = Preview()
        (view.layer as? AVCaptureVideoPreviewLayer)?.videoGravity = .resizeAspectFill
        (view.layer as? AVCaptureVideoPreviewLayer)?.session = context.coordinator.session
        context.coordinator.start { [weak view] in view?.camera = $0 }
        view.turned = { [weak coordinator = context.coordinator] in coordinator?.turn($0) }
        return view
    }
    func updateUIView(_ view: Preview, context: Context) { context.coordinator.owner = self }
    static func dismantleUIView(_ view: Preview, coordinator: Coordinator) { coordinator.stop() }

    final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        /// Set once the camera runs: before that nothing is there to turn.
        var camera: AVCaptureDevice? { didSet { follow() } }
        /// By how much the reading has to be turned.
        var turned: (CGFloat) -> Void = { _ in }
        private var turn: AVCaptureDevice.RotationCoordinator?, watches: [NSKeyValueObservation] = []

        override func didMoveToWindow() {
            super.didMoveToWindow()
            follow()
        }

        /// The picture and the reading stand upright however the iPad is held: the system tells the angles now and at each turn, for a layer in a window only.
        private func follow() {
            (turn, watches) = (nil, [])
            guard window != nil, let camera, let layer = layer as? AVCaptureVideoPreviewLayer else { return }
            let turn = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: layer)
            self.turn = turn
            watches = [turn.observe(\.videoRotationAngleForHorizonLevelPreview, options: .initial) { [weak layer] turn, _ in
                let angle = turn.videoRotationAngleForHorizonLevelPreview
                log.notice("the picture of the camera for barcodes is turned by \(Int(angle))°")
                if let link = layer?.connection, link.isVideoRotationAngleSupported(angle) { link.videoRotationAngle = angle }
            }, turn.observe(\.videoRotationAngleForHorizonLevelCapture, options: .initial) { [weak self] turn, _ in
                self?.turned(turn.videoRotationAngleForHorizonLevelCapture)
            }]
        }
    }

    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
        var owner: BarcodeCamera
        let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "barcodes"), reading = DispatchQueue(label: "print of books", qos: .userInitiated)
        /// On the queue of the reading: the turn of the iPad, when the print was read last, and which way up it is tried next.
        private var angle: CGFloat = 90, last = Date.distantPast, tries = 0
        init(_ owner: BarcodeCamera) { self.owner = owner }

        func start(_ runs: @escaping (AVCaptureDevice) -> Void) {
            AVCaptureDevice.requestAccess(for: .video) { [weak self] isAllowed in
                guard let self else { return }
                guard isAllowed else {
                    log.notice("the camera for barcodes is not allowed")
                    return DispatchQueue.main.async { self.owner.isRefused = true }
                }
                queue.async {
                    guard self.session.inputs.isEmpty, let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera), self.session.canAddInput(input) else {
                        return log.notice("the camera for barcodes does not begin: \(self.session.inputs.isEmpty ? "it is not there or taken" : "it runs already")")
                    }
                    let codes = AVCaptureMetadataOutput()
                    self.session.beginConfiguration()
                    self.session.addInput(input)
                    if self.session.canAddOutput(codes) {
                        self.session.addOutput(codes)
                        codes.setMetadataObjectsDelegate(self, queue: .main)
                        codes.metadataObjectTypes = codes.availableMetadataObjectTypes.filter(Self.kinds.contains)
                    }
                    let pictures = AVCaptureVideoDataOutput()
                    if self.session.canAddOutput(pictures) {
                        self.session.addOutput(pictures)
                        pictures.setSampleBufferDelegate(self, queue: self.reading)
                    }
                    self.session.commitConfiguration()
                    self.session.startRunning()
                    DispatchQueue.main.async { runs(camera) }
                }
            }
        }
        func stop() { queue.async { [session] in session.stopRunning() } }
        func turn(_ angle: CGFloat) { reading.async { self.angle = angle } }
        /// All kinds that carry a number; not the squares, which hold addresses of the web, nor UPC-E, which no book has and which is read out of a barcode that is cut off.
        private static let kinds: Set<AVMetadataObject.ObjectType> = [.ean13, .ean8, .code39, .code39Mod43, .code93, .code128, .interleaved2of5, .itf14, .codabar, .gs1DataBar, .gs1DataBarExpanded, .gs1DataBarLimited]

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            let codes = objects.compactMap { ($0 as? AVMetadataMachineReadableCodeObject).flatMap { one in one.stringValue.map { (kind: one.type.rawValue, text: $0) } } }
            if !codes.isEmpty { owner.took(codes) }
        }

        /// Twice a second the print, upright and now and then to either side: a book may be held on its side.
        func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
            guard Date.now.timeIntervalSince(last) > 0.5, let picture = CMSampleBufferGetImageBuffer(buffer) else { return }
            let ways: [CGImagePropertyOrientation] = [.up, .right, .down, .left], up = Int((angle / 90).rounded()) % 4, way = ways[(up + [0, 1, 0, 3][tries % 4]) % 4]
            tries += 1
            let words = VNRecognizeTextRequest()
            words.usesLanguageCorrection = false
            do { try VNImageRequestHandler(cvPixelBuffer: picture, orientation: way).perform([words]) } catch { log.notice("the print beside a barcode is not read: \(error, privacy: .public)") }
            last = .now
            let lines = (words.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            DispatchQueue.main.async { self.owner.printed(lines) }
        }
    }
}

private extension Book { var loss: String { byHand.isEmpty ? "Nothing else goes with it." : "The pieces that you added to it by hand go with it." } }
