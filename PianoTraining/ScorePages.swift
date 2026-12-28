import PDFKit
import SwiftUI

/// The pages of a score as they were published: looked at, printed as they are, and read if the user asks for it.
struct ScorePages: View {
    let taken: Taken
    let player: Player
    /// Closes the page.
    let close: () -> Void
    /// The notes that were read from it, ready in Pieces.
    let done: (Work) -> Void

    @AppStorage("printPaper") private var paper = PrintedScore.Paper.a4
    @AppStorage("printCleans") private var cleans = true
    /// A scan with a dark edge or yellow paper, and its pages without them as they are printed.
    @State private var isStained = false
    @State private var clean: PDFDocument?
    @State private var document: PDFDocument?
    @State private var chosen: [Int] = []
    @State private var written = ""
    @State private var isChoosing = false
    @State private var isMaking = false
    @State private var printer = Printer()
    @State private var problem: String?
    @State private var isLeaving = false
    @State private var progress: (page: Int, of: Int, share: Double)?
    @State private var reading: Task<Void, Never>?
    /// What was read from the pages, beside them, before it is confirmed.
    @State private var draft: Draft?
    @State private var read = ""

    private var isWhole: Bool { chosen.count == document?.pageCount }

    var body: some View {
        VStack(spacing: 0) {
            controls
            Divider()
            if let document { if isChoosing { grid(document) } else { look(document) } } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            if PhotoReader.isThere { Divider(); reader }
        }
        .background(Color.paper)
        .navigationTitle(taken.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if Originals.shared.all.contains(where: { $0.id == taken.id }) { Button("Delete", systemImage: "trash") { isLeaving = true } }
                if let url = Originals.shared.url(of: taken) { ShareLink("Save or open in another app", item: url).labelStyle(.iconOnly) }
                Button("Print", systemImage: "printer") { printOut() }.labelStyle(.titleAndIcon).buttonStyle(.main).disabled(chosen.isEmpty || isMaking).background(Printer.Place(printer: printer))
                Button("Done") { reading?.cancel(); close() }
            }
        }
        .confirmationDialog("Delete these pages?", isPresented: $isLeaving, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { reading?.cancel(); Originals.shared.delete(taken); close() }
        } message: { Text("Notes that were read from them stay.") }
        .alert("Not done", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {} message: { Text(problem ?? "") }
        .fullScreenCover(item: $draft, onDismiss: {
            guard let work = Pieces.shared[read] else { return }
            Originals.shared.read(work, from: taken)
            done(work)
        }) { SheetEditor(player: player, draft: $0) }
        .onAppear { open() }
        .task(id: Wish(chosen: chosen, cleans: cleans)) { await prepare() }
        .onDisappear { if draft == nil { reading?.cancel() } }
    }

    private func open() {
        guard document == nil else { return }
        guard let own = Originals.shared.url(of: taken).flatMap(PDFDocument.init) else {
            log.error("pages of \(taken.id) not opened")
            return problem = "The pages cannot be opened."
        }
        // A volume holds more than the piece: there the choice comes first.
        isChoosing = taken.chosen == nil && own.pageCount > 16
        chosen = (taken.chosen ?? (isChoosing ? [] : Array(0..<own.pageCount))).filter { $0 < own.pageCount }
        (document, written) = (own, Self.name(chosen))
    }

    private struct Wish: Equatable { let chosen: [Int], cleans: Bool }

    /// The pages as they are printed, where that is not as they came.
    private func prepare() async {
        clean = nil
        guard let url = Originals.shared.url(of: taken), !chosen.isEmpty else { return }
        // Not at each tap while pages are chosen.
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        let (chosen, cleans, title) = (chosen, cleans, taken.title)
        let made = await Task.detached(priority: .userInitiated) { () -> (isStained: Bool, pages: Data?) in
            guard let own = PDFDocument(url: url) else { return (false, nil) }
            // A cover and a last page look otherwise than the music.
            let some = Set([0, chosen.count / 2, chosen.count - 1]).compactMap { own.page(at: chosen[$0]) }
            let isStained = some.contains { PagesOnPaper.look(at: $0, PagesOnPaper.size(of: $0)).isStained }
            return (isStained, isStained && cleans ? try? PagesOnPaper.pdf(own, chosen, .a4, title: title, cleans: true) : nil)
        }.value
        guard !Task.isCancelled else { return }
        (isStained, clean) = (made.isStained, made.pages.flatMap(PDFDocument.init))
    }

    @ViewBuilder private func look(_ own: PDFDocument) -> some View {
        if isStained, cleans, clean == nil { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) } else {
            let shown = isStained && cleans ? clean : nil
            Pages(document: shown ?? own, chosen: shown.map { Array(0..<$0.pageCount) } ?? chosen).id("\(chosen) \(shown != nil)").accessibilityIdentifier("Pages")
        }
    }

    // MARK: Paper and pages

    private var controls: some View {
        VStack(spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 28) { choices }
                VStack(spacing: 10) { choices }
            }
            if isStained { Toggle("White paper, no dark edge", "The scan shows old paper or what lay around it. Off: printed as it is.", isOn: $cleans) }
            Text(isChoosing ? "Tap the first and the last page of the piece, or write the numbers, such as 3-7, 9." : note).font(.body).foregroundStyle(.secondary)
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    @ViewBuilder private var choices: some View {
        Picker("Paper", nil, selection: $paper) { ForEach(PrintedScore.Paper.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).fixedSize()
        HStack(spacing: 10) {
            Text("Pages")
            TextField("Pages", text: $written).textFieldStyle(.roundedBorder).keyboardType(.numbersAndPunctuation).autocorrectionDisabled().frame(width: 130)
                .onSubmit { take(Self.pages(written, of: document?.pageCount ?? 0)) }
            if !isWhole { Button("All") { take(Array(0..<(document?.pageCount ?? 0))) }.buttonStyle(.borderless) }
            if document?.pageCount ?? 0 > 1 { Button(isChoosing ? "Look at them" : "Choose") { isChoosing.toggle() }.buttonStyle(.borderless).disabled(isChoosing && chosen.isEmpty) }
        }
    }

    private var note: String {
        guard document != nil, !chosen.isEmpty else { return " " }
        let pages = "The pages as they were published: " + counted(chosen.count, "page"), sides = paper.sides(chosen.count).count
        guard paper == .booklet else { return pages }
        return sides == 1 ? "\(pages) on one side of A3" : "\(pages) on \(counted((sides + 1) / 2, "sheet")) of A3: print on both sides, turn on the short edge, fold in the middle"
    }

    private func take(_ pages: [Int]) {
        if !pages.isEmpty || isChoosing { chosen = pages }
        written = Self.name(chosen)
        if !chosen.isEmpty { Originals.shared.choose(chosen, of: taken) }
    }

    /// "3-7, 9" from pages that are counted from 0, and back.
    static func name(_ pages: [Int]) -> String {
        pages.reduce(into: [ClosedRange<Int>]()) { all, page in
            if let last = all.last, last.upperBound + 1 == page { all[all.count - 1] = last.lowerBound...page } else { all.append(page...page) }
        }.map { $0.count == 1 ? "\($0.lowerBound + 1)" : "\($0.lowerBound + 1)-\($0.upperBound + 1)" }.joined(separator: ", ")
    }
    static func pages(_ text: String, of count: Int) -> [Int] {
        text.components(separatedBy: CharacterSet(charactersIn: ",; ")).flatMap { part -> [Int] in
            let ends = part.components(separatedBy: CharacterSet(charactersIn: "-–")).compactMap { Int($0) }
            guard let first = ends.first, let last = ends.last else { return [] }
            return first <= last ? Array(first...last) : Array((last...first).reversed())
        }.map { $0 - 1 }.filter { (0..<count).contains($0) }
    }

    private func grid(_ own: PDFDocument) -> some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 16) {
                ForEach(0..<own.pageCount, id: \.self) { number in
                    let isIn = chosen.contains(number)
                    Button {
                        // The first tap begins, a later page ends.
                        take(chosen.count == 1 && number > chosen[0] ? Array(chosen[0]...number) : [number])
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
        .font(.title3)
    }

    // MARK: Print

    private func printOut() {
        guard let url = Originals.shared.url(of: taken) else { return }
        isMaking = true
        let (chosen, paper, cleans, title) = (chosen, paper, cleans && isStained, taken.title)
        Task {
            let made = await Task.detached(priority: .userInitiated) { Result { () throws -> Data in
                guard let own = PDFDocument(url: url) else { throw PrintedScore.Unprintable(description: "not opened") }
                return try PagesOnPaper.pdf(own, chosen, paper, title: title, cleans: cleans)
            } }.value
            isMaking = false
            switch made {
            case .success(let data):
                log.notice("print of the pages \(Self.name(chosen)) of \(taken.id), \(taken.place): \(paper.rawValue)\(cleans ? ", cleaned" : ""), \(data.count) bytes")
                if let wrong = printer.print(data, title, paper, sides: paper.sides(chosen.count).count, in: .general) { problem = wrong }
            case .failure(let error):
                log.error("pages of \(taken.id) not printed: \(error)")
                problem = "These pages cannot be printed."
            }
        }
    }

    // MARK: The notes

    private var reader: some View {
        Group {
            if let progress {
                HStack(spacing: 16) {
                    ProgressView(value: (Double(progress.page) + progress.share) / Double(progress.of)) { Text("Reading the notes, page \(progress.page + 1) of \(progress.of)") }
                    Button("Stop") { reading?.cancel(); self.progress = nil }.buttonStyle(.tall)
                }
            } else {
                HStack(spacing: 16) {
                    Button("Read the notes", systemImage: "music.note") { start() }.buttonStyle(.tall).disabled(chosen.isEmpty)
                    Text("To play and practise it in the app. It takes about half a minute for each page, and what was read wrongly can be corrected. Printing does not need it.").font(.body).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    /// Page after page, each as large as the reader takes it.
    private func start() {
        guard let own = document else { return }
        let numbers = chosen
        progress = (0, numbers.count, 0)
        reading = Task {
            let found = try? await PhotoReader.read(numbers.count, from: "pages \(Self.name(numbers)) of a file") { place, share in
                Task { @MainActor in if let page = progress?.page, page <= place { progress = (place, numbers.count, share) } }
                return !Task.isCancelled
            } page: { place in
                own.page(at: numbers[place]).map { page in
                    let box = page.bounds(for: .cropBox), scale = 2600 / max(box.width, box.height), size = CGSize(width: box.width * scale, height: box.height * scale)
                    return PhotoReader.upright(page.thumbnail(of: size, for: .cropBox), most: 2600)
                }
            }
            guard !Task.isCancelled else { return }
            progress = nil
            guard let found else { return problem = "No notes were found on these pages." }
            var sheet = found.sheet
            // The name of a file counts only where the pages say none.
            if taken.piece != nil || !taken.composer.isEmpty || sheet.title.isEmpty { (sheet.title, sheet.composer) = (taken.title, taken.composer) }
            let work = Work(id: Pieces.newID(), sheet: sheet, source: .picture)
            read = work.id
            // Not over the print dialogue.
            while printer.isOpen { try? await Task.sleep(for: .milliseconds(300)) }
            draft = Draft(work, picture: PhotoReader.joined(found.pages), fixes: found.fixes, names: found.names, photo: found.number, isNew: true)
        }
    }
}

private struct Thumb: View {
    let page: PDFPage?
    @State private var picture: UIImage?
    var body: some View {
        Group { if let picture { Image(uiImage: picture).resizable().scaledToFit() } else { Color.paper } }
            .aspectRatio(0.72, contentMode: .fit).background(Color.paper).clipShape(.rect(cornerRadius: 6))
            .task { picture = page?.thumbnail(of: CGSize(width: 360, height: 500), for: .cropBox) }
    }
}

/// The chosen pages, one under the other, as large as the width allows.
private struct Pages: UIViewRepresentable {
    let document: PDFDocument, chosen: [Int]

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        (view.displayMode, view.autoScales, view.backgroundColor) = (.singlePageContinuous, true, UIColor(Color.paper))
        if chosen.count == document.pageCount { view.document = document } else {
            let own = PDFDocument()
            for number in chosen { if let page = document.page(at: number)?.copy() as? PDFPage { own.insert(page, at: own.pageCount) } }
            view.document = own
        }
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {}
}
