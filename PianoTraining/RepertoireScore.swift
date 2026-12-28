import PDFKit
import SwiftUI
import WebKit

/// The way to a score that is not in the app: the page that has it opens, the user taps Download there, and the app takes the file.
struct ScoreFinder: View {
    enum Place: Identifiable {
        /// `file`: pages that are there already.
        case imslp(String), museScore(String?), file(PDFDocument)
        var id: String { switch self { case .imslp(let page): page; case .museScore(let page): page ?? "MuseScore"; case .file: "file" } }
        var name: String { switch self { case .imslp: "IMSLP"; case .museScore: "MuseScore"; case .file: "Files" } }
        fileprivate var isFile: Bool { if case .file = self { true } else { false } }
    }

    @Environment(\.dismiss) private var dismiss
    /// Pages are read only together with the note editor that shows them beside the reading and has a button for each sign.
    static let readsScans = true
    static func address(_ page: String) -> URL { URL(string: "https://imslp.org/wiki/" + (page.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "")) ?? URL(string: "https://imslp.org")! }

    let title: String, composer: String, place: Place
    /// No other piece of the list stands on the same page.
    var isAlone = false
    /// The pages belong to a piece whose name is known; it stands over what they say.
    var isKnown = false
    let player: Player
    /// The piece that came in, ready in Pieces.
    let done: (Work) -> Void
    /// What was read from the pages, beside them, before it is confirmed.
    @State private var draft: Draft?
    @State private var pages: PDFDocument?
    @State private var chosen: ClosedRange<Int> = 0...0
    @State private var progress: (page: Int, of: Int, share: Double)?
    @State private var problem: String?
    @State private var reading: Task<Void, Never>?
    @State private var read = ""
    @State private var web = Web()

    private var address: URL {
        switch place {
        case .imslp(let page): return Self.address(page)
        case .file: return URL(string: "about:blank")!
        case .museScore(let page):
            if let page, let url = URL(string: page) { return url }
            // Piano alone, what is rated most first.
            var parts = URLComponents(string: "https://musescore.com/sheetmusic")!
            parts.queryItems = [URLQueryItem(name: "instrument", value: "2"), URLQueryItem(name: "instrumentation", value: "114"), URLQueryItem(name: "sort", value: "rating"), URLQueryItem(name: "text", value: "\(composer) \(title)")]
            return parts.url!
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let progress { wait(progress) } else if let pages { choice(pages) } else if place.isFile { Color.clear } else {
                    VStack(spacing: 0) {
                        Text(hint).font(.body).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 10).background(Color.card)
                        Browser(web: web, address: address) { take($0) } failed: { problem = $0 }
                    }
                }
            }
            .background(Color.paper)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if progress == nil, pages != nil, !place.isFile { Button("Back", systemImage: "chevron.backward") { pages = nil } } else {
                        Button("Cancel") {
                            reading?.cancel()
                            if progress != nil, pages != nil { progress = nil } else { dismiss() }
                        }
                    }
                }
                if progress == nil, pages == nil, !place.isFile {
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("Page before", systemImage: "chevron.backward") { web.view.goBack() }.disabled(!web.goesBack)
                        Button("Page after", systemImage: "chevron.forward") { web.view.goForward() }.disabled(!web.goesOn)
                        Spacer()
                        Button("Load again", systemImage: "arrow.clockwise") { web.view.reload() }
                    }
                }
            }
            .alert("Not imported", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {} message: { Text(problem ?? "") }
        }
        .interactiveDismissDisabled(progress != nil)
        .task {
            guard case .file(let own) = place, pages == nil, progress == nil, read.isEmpty else { return }
            open(own)
        }
        .fullScreenCover(item: $draft, onDismiss: { if let work = Pieces.shared[read] { done(work); dismiss() } }) { SheetEditor(player: player, draft: $0) }
    }

    private var hint: String {
        switch place {
        case .imslp: "Tap the arrow beside an edition, best an urtext edition. Some files take 15 seconds to come. The app then reads the notes from the pages."
        case .file: ""
        case .museScore: "Choose a version for piano, tap Download, then MusicXML. That needs a MuseScore subscription that includes downloads. If MuseScore refuses, try another version, or play the piece from your book."
        }
    }

    // MARK: The file

    private func take(_ file: URL) {
        var data = Data()
        do {
            data = try Data(contentsOf: file)
            try? FileManager.default.removeItem(at: file)
            if data.prefix(5) == Data("%PDF-".utf8) {
                guard Self.readsScans else { throw Sheet.Unfit("this is a PDF; choose MusicXML at Download") }
                guard PhotoReader.isThere else { throw Sheet.Unfit("this copy of the app has no reader of pages") }
                guard let own = PDFDocument(data: data), own.pageCount > 0 else { throw Sheet.Unfit("the pages cannot be opened") }
                return open(own)
            }
            var sheet = try Sheet(file: data)
            (sheet.title, sheet.composer) = (title, composer)
            log.notice("score of \(title) taken in: \(file.lastPathComponent), \(data.count) bytes, \(sheet.bars.count) bars")
            finish(Work(id: Pieces.newID(), sheet: sheet, source: .file))
        } catch {
            log.error("score of \(title) not taken in: \(file.lastPathComponent), \(data.count) bytes\(data.isEmpty ? "" : ", kept as " + log.keep(data, file.lastPathComponent)): \(error)")
            problem = ["mscz", "mid", "mp3"].contains(file.pathExtension) ? "This is a file for \(file.pathExtension == "mscz" ? "the program MuseScore" : "listening"). Choose MusicXML at Download." : (error as? Sheet.Unfit)?.description ?? error.localizedDescription
        }
    }

    private func open(_ own: PDFDocument) {
        chosen = 0...(own.pageCount <= 16 ? own.pageCount - 1 : 0)
        // Only a volume, or a page with several pieces, needs a choice.
        if isAlone, own.pageCount <= 16 { return read(own) }
        pages = own
    }

    /// Which pages are the piece: a file may hold a whole volume.
    private func choice(_ own: PDFDocument) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 16) {
                    ForEach(0..<own.pageCount, id: \.self) { number in
                        let isIn = chosen.contains(number)
                        Button {
                            // The first tap begins, a later page ends.
                            chosen = chosen.count == 1 && number > chosen.lowerBound ? chosen.lowerBound...number : number...number
                        } label: {
                            VStack(spacing: 4) {
                                Thumb(page: own.page(at: number)).overlay { RoundedRectangle(cornerRadius: 6).stroke(isIn ? Color.good : Color.track, lineWidth: isIn ? 4 : 1) }
                                Text("\(number + 1)").foregroundStyle(isIn ? .goodText : Color.reading)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Page \(number + 1)")
                        .accessibilityAddTraits(isIn ? .isSelected : [])
                    }
                }
                .padding(20)
            }
            VStack(spacing: 8) {
                Text("Tap the first and the last page of the piece.").foregroundStyle(.secondary)
                Button { read(own) } label: { Text("Read \(chosen.count) page\(chosen.count == 1 ? "" : "s")").font(.title2).frame(maxWidth: 420, minHeight: 36) }.buttonStyle(.main)
            }
            .padding(16)
        }
        .font(.title3)
    }

    private func wait(_ now: (page: Int, of: Int, share: Double)) -> some View {
        VStack(spacing: 16) {
            Text("Reading the notes").font(.title2)
            ProgressView(value: (Double(now.page) + now.share) / Double(now.of)).frame(maxWidth: 420)
            Text("Page \(now.page + 1) of \(now.of)").foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Page after page, each as large as the reader takes it.
    private func read(_ own: PDFDocument) {
        let numbers = Array(chosen)
        progress = (0, numbers.count, 0)
        reading = Task {
            let found = try? await PhotoReader.read(numbers.count, from: "pages \(numbers[0] + 1) to \(numbers[numbers.count - 1] + 1) of a file") { place, share in
                Task { @MainActor in if let page = progress?.page, page <= place { progress = (place, numbers.count, share) } }
                return !Task.isCancelled
            } page: { place in
                guard let page = own.page(at: numbers[place]) else { return nil }
                let box = page.bounds(for: .cropBox), scale = 2600 / max(box.width, box.height), size = CGSize(width: box.width * scale, height: box.height * scale)
                return await Drawer.shared.picture(page, size).map { PhotoReader.upright($0, most: 2600) }
            }
            guard !Task.isCancelled else { return }
            progress = nil
            guard let found else { return problem = "No notes were found on these pages." }
            var sheet = found.sheet
            // The name of a file counts only where the pages say none.
            if isKnown || !place.isFile || sheet.title.isEmpty { (sheet.title, sheet.composer) = (title, composer) }
            let work = Work(id: Pieces.newID(), sheet: sheet, source: .picture)
            read = work.id
            draft = Draft(work, picture: PhotoReader.joined(found.pages), fixes: found.fixes, names: found.names, photo: found.number, isNew: true)
        }
    }

    private func finish(_ work: Work) {
        Pieces.shared.save(work)
        done(work)
        dismiss()
    }
}

extension Sheet {
    /// The places in the picture so much further down.
    func moved(down: CGFloat) -> Sheet {
        var own = self
        for bar in own.bars.indices { for voice in own.bars[bar].voices.indices { for event in own.bars[bar].voices[voice].events.indices { own.bars[bar].voices[voice].events[event].spot?.y += down } } }
        return own
    }
}

private struct Thumb: View {
    let page: PDFPage?
    @State private var picture: UIImage?
    var body: some View {
        Group { if let picture { Image(uiImage: picture).resizable().scaledToFit() } else { Color.paper } }
            .aspectRatio(0.72, contentMode: .fit).background(Color.paper).clipShape(.rect(cornerRadius: 6))
            .task { if let page { picture = await Drawer.shared.picture(page, CGSize(width: 360, height: 500)) } }
    }
}

/// Draws the pages of a file, one after the other, beside the main thread: a page of a scan takes up to a second. Those that nobody waits for any more are left out.
private actor Drawer {
    static let shared = Drawer()
    func picture(_ page: PDFPage, _ size: CGSize) -> UIImage? { Task.isCancelled ? nil : page.thumbnail(of: size, for: .cropBox) }
}

/// A web page whose downloads come to the app.
/// The page of the browser, and whether there is one before and after it.
@MainActor @Observable private final class Web {
    private(set) var goesBack = false
    private(set) var goesOn = false
    @ObservationIgnored private var watched: [NSKeyValueObservation] = []
    /// Made once it is seen.
    @ObservationIgnored private(set) lazy var view: WKWebView = {
        let view = WKWebView()
        watched = [view.observe(\.canGoBack) { [weak self] view, _ in MainActor.assumeIsolated { self?.goesBack = view.canGoBack } }, view.observe(\.canGoForward) { [weak self] view, _ in MainActor.assumeIsolated { self?.goesOn = view.canGoForward } }]
        return view
    }()
}

private struct Browser: UIViewRepresentable {
    let web: Web
    let address: URL
    let take: (URL) -> Void
    let failed: (String) -> Void

    func makeUIView(context: Context) -> WKWebView {
        let view = web.view
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        view.load(URLRequest(url: address))
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
        let owner: Browser
        private var files: [ObjectIdentifier: URL] = [:]
        init(_ owner: Browser) { self.owner = owner }

        // A link that would open another window opens here.
        func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if action.targetFrame == nil { view.load(action.request) }
            return nil
        }
        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy { action.shouldPerformDownload ? .download : .allow }
        /// A score is taken, not shown.
        func webView(_ view: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
            let type = response.response.mimeType ?? "", name = response.response.suggestedFilename ?? ""
            let isScore = type == "application/pdf" || type.contains("musicxml") || ["pdf", "mxl", "musicxml", "mscz", "mid"].contains((name as NSString).pathExtension.lowercased())
            return response.isForMainFrame && (isScore || !response.canShowMIMEType) ? .download : .allow
        }
        func webView(_ view: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
        func webView(_ view: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }

        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename name: String) async -> URL? {
            let folder = URL.temporaryDirectory.appending(path: UUID().uuidString), file = folder.appending(path: name)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            files[ObjectIdentifier(download)] = file
            return file
        }
        func downloadDidFinish(_ download: WKDownload) { if let file = files.removeValue(forKey: ObjectIdentifier(download)) { owner.take(file) } }
        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            log.error("download failed: \(error)")
            owner.failed(error.localizedDescription)
        }
    }
}
