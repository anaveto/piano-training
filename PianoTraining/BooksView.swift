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
    @State private var desk = BooksDesk()
    @State private var scans = false
    @State private var showsFiles = false

    var body: some View {
        PaperList {
            if !desk.text.isEmpty { results } else {
                Section {
                    if BarcodeCamera.isThere { Button("Scan a barcode", systemImage: "barcode.viewfinder") { scans = true } }
                    Button("Add a book as a PDF", systemImage: "doc.badge.plus") { showsFiles = true }.disabled(desk.isTaking)
                    if desk.isTaking { HStack { Text("Taking the file in, and looking for its pieces…"); Spacer(); ProgressView() }.foregroundStyle(.secondary) }
                    if books.all.isEmpty { Text(BooksDesk.help(hasCamera: BarcodeCamera.isThere)).foregroundStyle(.secondary) }
                }
                if !books.all.isEmpty {
                    Section(counted(books.all.count, "book")) {
                        ForEach(books.all) { book in
                            NavigationLink { Same(BookPage(player: player, statistics: statistics, course: course, id: book.id)) } label: { BookRow(book: book, state: book.state) }
                                .modifier(Leaving(book: book, desk: desk))
                        }
                    }
                }
            }
        }
        .font(.title3)
        .searchable(text: $desk.text, isPresented: $desk.isTyping, prompt: "Title or number")
        .autocorrectionDisabled()
        .onSubmit(of: .search) { desk.submit() }
        .onPaper()
        .navigationTitle("My books")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $scans) { ScanView() }
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { desk.take($0) }
        .alert("Not opened", isPresented: Binding { desk.problem != nil } set: { if !$0 { desk.problem = nil } }) {} message: { Text(desk.problem ?? "") }
        .task(id: desk.text) { await desk.search() }
        .task { await desk.appear() }
    }

    /// A book goes after a question.
    private struct Leaving: ViewModifier {
        let book: Book
        @Bindable var desk: BooksDesk
        func body(content: Content) -> some View {
            let asks = desk.question(book)
            content.deletes(book.name, asks.about, word: asks.word, id: book.id, leaving: $desk.leaving) { desk.remove(book) }
        }
    }

    @ViewBuilder private var results: some View {
        Section {
            ForEach(desk.found) { book in
                Button { desk.put(book) } label: {
                    HStack {
                        BookRow(book: book, state: "")
                        Spacer()
                        if desk.isMine(book) { Text("In your books").font(.body).foregroundStyle(.goodText) } else { Image(systemName: "plus.circle").foregroundStyle(Color.accentColor) }
                    }
                    .contentShape(.rect)
                }
                .foregroundStyle(.primary)
            }
            switch desk.way {
            case .looks: HStack { Text("Looking it up…"); Spacer(); ProgressView() }.foregroundStyle(.secondary)
            case .number(let number): Button("Add \(BookNumber.written(number))") { desk.add(number) }
            case .title: Button("Add “\(desk.text)”") { desk.addTitle() }
            case .further: Button("Look for other editions") { desk.more() }
            case nil: EmptyView()
            }
        }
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
    @State private var desk: BookDesk
    @State private var leaves = false
    @State private var photos: [PhotosPickerItem] = []

    init(player: Player, statistics: Statistics, course: Course, id: String) {
        (self.player, self.statistics, self.course, self.id) = (player, statistics, course, id)
        _desk = State(initialValue: BookDesk(id))
    }

    var body: some View {
        if let book = books[id], let pages = books.pages(of: book) { BookFilePage(player: player, statistics: statistics, course: course, book: book, pages: pages) { dismiss(); books.removeWithFile(id) } } else { printed }
    }

    private var printed: some View {
        PaperList {
            if let book = books[id] {
                if !desk.text.isEmpty { results(book) } else {
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(book.name).font(.title2.bold())
                            if !book.title.isEmpty { Text(desk.about(book)).foregroundStyle(.secondary) }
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
                    if desk.isMissing(book) { missing(book) }
                    if desk.isNew {
                        Section {
                            HStack {
                                Text("These pieces were read from the page. Take away what is not in the book.").foregroundStyle(.secondary)
                                Spacer()
                                Button("Done") { desk.isNew = false }.buttonStyle(.main)
                            }
                        }
                    }
                    let inside = books.pieces(in: book), works = inside.works, unknown = inside.others
                    if !works.isEmpty {
                        Section("Pieces") {
                            ForEach(works) { work in
                                NavigationLink { Same(RepertoirePiece(player: player, statistics: statistics, course: course, id: work.id)) } label: {
                                    HStack {
                                        if desk.isNew { away("Take out \(work.title)") { books.takeOut(id, work) } }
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
                    if !desk.isMissing(book) { Section { pictures } footer: { Text("Is something missing? Pictures of the contents pages add what they name.") } }
                    Section {
                        Button("Remove this book", role: .destructive) { leaves = true }.foregroundStyle(.badText)
                            .confirmationDialog("Remove “\(book.name)”?", isPresented: $leaves, titleVisibility: .visible) { Button("Remove", role: .destructive) { dismiss(); books.remove(id) } } message: { Text(book.loss) }
                    }
                }
            }
        }
        .font(.title3)
        .searchable(text: $desk.text, prompt: "Add a piece")
        .autocorrectionDisabled()
        .onPaper()
        .fullScreenCover(isPresented: $desk.showsCamera) { Scanner(take: { desk.read([$0]) }, takeEach: { desk.read($0) }).ignoresSafeArea() }
        .onChange(of: photos) {
            desk.take(photos: photos.map { photo in { try? await photo.loadTransferable(type: Data.self) } })
            photos = []
        }
        .alert(desk.problem ?? "", isPresented: Binding { desk.problem != nil } set: { if !$0 { desk.problem = nil } }) {}
        .navigationTitle(books[id]?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: desk.text) { await desk.search() }
    }

    /// The camera for the contents pages, or pictures that are there; several in one go.
    @ViewBuilder private var pictures: some View {
        if desk.isReading { HStack { Text("Reading the contents…"); Spacer(); ProgressView() }.foregroundStyle(.secondary) } else {
            if Scanner.isThere { Button("Photograph the contents pages", systemImage: "camera") { desk.showsCamera = true } }
            PhotosPicker(selection: $photos, matching: .images) { Label("Choose pictures of them", systemImage: "photo.on.rectangle") }
        }
    }

    private func away(_ label: String, _ act: @escaping () -> Void) -> some View { Button(label, systemImage: "minus.circle.fill", role: .destructive, action: act).labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.badText) }

    private func name(_ work: ListedPiece) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(work.title)
            Text(desk.about(work)).font(.body).foregroundStyle(.secondary)
        }
    }

    /// What the list does not have goes on the user's own by a tap, as it is written.
    private func unlisted(_ line: String, _ book: Book) -> some View {
        HStack {
            if desk.isNew { away("Take out \(line)") { books.takeOut(id, line: line) } }
            Text(line)
            Spacer()
            if let own = desk.own(line, book) { Text(own.state.rawValue).font(.body).foregroundStyle(.goodText) } else {
                AddButton { desk.add(line, book) }
            }
        }
    }

    /// The search of Repertoire: a tap puts a piece into the book.
    private func results(_ book: Book) -> some View {
        Section {
            ForEach(desk.found) { work in
                Button { desk.turn(work, book) } label: {
                    HStack {
                        name(work)
                        Spacer()
                        if desk.isInside(work, book) { Label("In the book", systemImage: "checkmark").font(.body).foregroundStyle(.goodText) } else { Image(systemName: "plus.circle").foregroundStyle(Color.accentColor) }
                    }
                    .contentShape(.rect)
                }
                .foregroundStyle(.primary)
            }
            if desk.found.isEmpty { Text("Nothing found.").foregroundStyle(.secondary) }
        }
    }

    /// What was not found, and the two ways on: its title, or its pieces.
    private func missing(_ book: Book) -> some View {
        Section {
            if desk.isAsked { HStack { Text("Looking it up…"); Spacer(); ProgressView() }.foregroundStyle(.secondary) } else {
                Text(desk.lacks(book)).foregroundStyle(.secondary)
                pictures
                if desk.canLookAgain { Button("Look again", systemImage: "arrow.clockwise") { Task { await books.lookUp(id) } } }
                if desk.asksTitle(book) {
                    TextField("Title of the book", text: $desk.title, prompt: Text("Title of the book").foregroundStyle(.secondary)).onSubmit { desk.name(book) }
                }
                ForEach(desk.others) { other in
                    Button { desk.fill(other) } label: { BookRow(book: other, state: other.state).contentShape(.rect) }.foregroundStyle(.primary)
                }
            }
        }
    }
}

/// The camera, open for one book after the other.
private struct ScanView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var desk = ScanDesk { AudioServicesPlaySystemSound(1057) }
    @State private var isRefused = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if isRefused {
                    ContentUnavailableView { Label("The camera is off", systemImage: "camera") } description: { Text("Allow the camera for Piano Training in the settings of the iPad.") } actions: {
                        Button("Open the settings") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }.buttonStyle(.main)
                    }
                } else {
                    BarcodeCamera(isRefused: $isRefused) { desk.see(codes: $0) } printed: { desk.see(print: $0) }
                        .overlay(alignment: .bottom) { if desk.isReading { Text("Reading the number beside the barcode…").padding(12).background(Color.card, in: .rect(cornerRadius: 12)).padding() } }
                }
                PaperList {
                    if desk.scanned.isEmpty { Text("Hold the back of the book in front of the camera, with its barcode or its printed number.").foregroundStyle(.secondary) }
                    ForEach(desk.all) { BookRow(book: $0, state: $0.state) }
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
