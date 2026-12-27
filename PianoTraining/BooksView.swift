import AVFoundation
import SwiftUI

/// The user's printed books: a barcode or a typed title gives the book and the pieces in it.
struct BooksView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var books = Books.shared
    @State private var text = ""
    @State private var found: [Book] = []
    @State private var isAsking = false
    @State private var scans = false

    var body: some View {
        PaperList {
            if !text.isEmpty { results } else {
                Section {
                    if BarcodeCamera.isThere { Button("Scan a barcode", systemImage: "barcode.viewfinder") { scans = true } }
                    if books.all.isEmpty { Text(BarcodeCamera.isThere ? "Scan the barcode on the back of a book, one book after the other. Without a barcode, type the title or the number above." : "Type the title of a book above, or the number under its barcode.").foregroundStyle(.secondary) }
                }
                if !books.all.isEmpty {
                    Section("\(books.all.count) book\(books.all.count == 1 ? "" : "s")") {
                        ForEach(books.all) { book in
                            NavigationLink { BookPage(player: player, statistics: statistics, course: course, id: book.id) } label: { BookRow(book: book, state: Self.state(book)) }
                                .swipeActions { Button("Remove", role: .destructive) { books.remove(book.id) } }
                        }
                    }
                }
            }
        }
        .font(.title3)
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Title or number of a book")
        .autocorrectionDisabled()
        .onSubmit(of: .search) { if let number = BookNumber.read(text) { books.add(number: number); text = "" } else if found.count == 1 { put(found[0]) } }
        .background(Color.paper)
        .navigationTitle("My books")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $scans) { ScanView() }
        .task(id: text) {
            found = books.table.search(text)
            guard found.isEmpty, text.count > 3 else { return isAsking = false }
            isAsking = true
            // The catalogues are asked once the typing has ended.
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            let found = await books.search(text)
            if !Task.isCancelled { (self.found, isAsking) = (found, false) }
        }
        .task { await books.lookUp() }
    }

    /// How many pieces are in it, or that they are still to come.
    static func state(_ book: Book) -> String {
        let books = Books.shared
        if books.asked.contains(book.id) { return "Looking it up …" }
        if books.isOpen(book) { return "Contents to follow" }
        let lines = books.contents(book), count = BookReader.shown(lines.flatMap(\.works)).count, others = lines.filter { $0.works.isEmpty }.count
        return "\(count + others) piece\(count + others == 1 ? "" : "s")"
    }

    @ViewBuilder private var results: some View {
        Section {
            ForEach(found) { book in
                Button { put(book) } label: {
                    HStack {
                        BookRow(book: book, state: "")
                        Spacer()
                        if books[book.id] != nil { Text("In your books").font(.body).foregroundStyle(.goodText) } else { Image(systemName: "plus.circle") }
                    }
                    .contentShape(.rect)
                }
                .foregroundStyle(.primary)
            }
            if isAsking { HStack { Text("Looking it up …"); Spacer(); ProgressView() }.foregroundStyle(.secondary) }
            else if found.isEmpty {
                if let number = BookNumber.read(text) { Button("Add \(BookNumber.written(number))") { books.add(number: number); text = "" } }
                else { Button("Add “\(text)”") { put(Book(id: "own-" + Pieces.newID(), title: text)) } }
            }
        }
    }

    private func put(_ book: Book) {
        if books[book.id] == nil { books.put(book) }
        text = ""
        Task { await books.lookUp() }
    }
}

private struct BookRow: View {
    let book: Book, state: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(book.name).lineLimit(2)
            Text([book.detail, state].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
        }
    }
}

/// One book and the pieces in it.
struct BookPage: View {
    @Environment(\.dismiss) private var dismiss
    let player: Player
    let statistics: Statistics
    let course: Course
    let id: String
    @State private var books = Books.shared
    @State private var mine = Repertoire.shared

    var body: some View {
        PaperList {
            if let book = books[id] {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(book.name).font(.title2.bold())
                        Text([book.detail, book.title.isEmpty || !id.hasPrefix("97") ? "" : BookNumber.written(id)].filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(.secondary)
                    }
                }
                let lines = books.contents(book), works = BookReader.shown(lines.flatMap(\.works)), others = lines.filter { $0.works.isEmpty && !$0.text.isEmpty }
                Section {
                    ForEach(works) { work in
                        NavigationLink { RepertoirePiece(player: player, statistics: statistics, course: course, id: work.id) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(work.title)
                                    Text([mine.list.composer(work), work.levels].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let own = mine[work.id] { Text(own.state.rawValue).font(.body).foregroundStyle(.goodText) }
                            }
                        }
                    }
                    if books.isOpen(book) { Text(books.asked.contains(id) ? "Looking it up …" : "Contents to follow. The book is looked up again by itself.").foregroundStyle(.secondary) }
                } header: { if !works.isEmpty { Text("Pieces") } }
                if !others.isEmpty { Section("Without a level") { ForEach(Array(others.enumerated()), id: \.offset) { Text($0.element.text) } } }
                Section { Button("Remove this book", role: .destructive) { dismiss(); books.remove(id) } }
            }
        }
        .font(.title3)
        .background(Color.paper)
        .navigationTitle(books[id]?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The camera, open for one book after the other.
private struct ScanView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var books = Books.shared
    /// The last one first.
    @State private var scanned: [String] = []
    @State private var isOther = false
    @State private var isRefused = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if isRefused {
                    ContentUnavailableView { Label("The camera is off", systemImage: "camera") } description: { Text("Allow the camera for Piano Training in the settings of the iPad.") } actions: {
                        Button("Open the settings") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }.buttonStyle(.main)
                    }
                } else { BarcodeCamera(isRefused: $isRefused) { take($0) }.overlay(alignment: .bottom) { if isOther { Text("Not the number of a book. The right barcode begins with 978 or 979.").padding(12).background(Color.card, in: .rect(cornerRadius: 12)).padding() } } }
                PaperList {
                    if scanned.isEmpty { Text("Hold the barcode on the back of the book in front of the camera.").foregroundStyle(.secondary) }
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

    private func take(_ code: String) {
        guard let book = books.add(number: code) else { return isOther = true }
        isOther = false
        guard scanned.first != book.id else { return }
        scanned.removeAll { $0 == book.id }
        scanned.insert(book.id, at: 0)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AudioServicesPlaySystemSound(1057)
    }
}

/// Reads EAN-13, the barcode that carries ISBN and ISMN; it needs no particular chip, unlike the scanner of VisionKit.
private struct BarcodeCamera: UIViewRepresentable {
    static var isThere: Bool { AVCaptureDevice.default(for: .video) != nil }
    @Binding var isRefused: Bool
    let took: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Preview {
        let view = Preview()
        (view.layer as? AVCaptureVideoPreviewLayer)?.videoGravity = .resizeAspectFill
        (view.layer as? AVCaptureVideoPreviewLayer)?.session = context.coordinator.session
        context.coordinator.start()
        return view
    }
    func updateUIView(_ view: Preview, context: Context) { context.coordinator.owner = self }
    static func dismantleUIView(_ view: Preview, coordinator: Coordinator) { coordinator.stop() }

    final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        /// The picture stands upright however the iPad is held.
        override func layoutSubviews() {
            super.layoutSubviews()
            let angle: CGFloat = switch window?.windowScene?.interfaceOrientation { case .landscapeRight: 0; case .landscapeLeft: 180; case .portraitUpsideDown: 270; default: 90 }
            if let link = (layer as? AVCaptureVideoPreviewLayer)?.connection, link.isVideoRotationAngleSupported(angle) { link.videoRotationAngle = angle }
        }
    }

    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        var owner: BarcodeCamera
        let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "barcodes")
        init(_ owner: BarcodeCamera) { self.owner = owner }

        func start() {
            AVCaptureDevice.requestAccess(for: .video) { [weak self] isAllowed in
                guard let self else { return }
                guard isAllowed else { return DispatchQueue.main.async { self.owner.isRefused = true } }
                queue.async {
                    guard self.session.inputs.isEmpty, let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera), self.session.canAddInput(input) else { return }
                    let codes = AVCaptureMetadataOutput()
                    self.session.beginConfiguration()
                    self.session.addInput(input)
                    if self.session.canAddOutput(codes) {
                        self.session.addOutput(codes)
                        codes.setMetadataObjectsDelegate(self, queue: .main)
                        codes.metadataObjectTypes = codes.availableMetadataObjectTypes.filter { $0 == .ean13 }
                    }
                    self.session.commitConfiguration()
                    self.session.startRunning()
                }
            }
        }
        func stop() { queue.async { [session] in session.stopRunning() } }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            let codes = objects.compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }
            // Beside the number of the book often stands one of the shop.
            guard let code = codes.first(where: { BookNumber.read($0) != nil }) ?? codes.first else { return }
            owner.took(code)
        }
    }
}
