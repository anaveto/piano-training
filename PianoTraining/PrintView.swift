import SwiftUI
import UniformTypeIdentifiers

/// The pages of a score before they are printed: paper, size, own fingerings, and the system's print dialogue.
struct PrintSheet: View, Identifiable {
    /// The piece whose fingerings are kept.
    let id: String
    let title: String, composer: String
    /// Not read before the pages are made.
    let file: @Sendable () throws -> Data

    @Environment(\.dismiss) private var dismiss
    @AppStorage("printPaper") private var paper = PrintedScore.Paper.a4
    @AppStorage("printSize") private var size = PrintedScore.size
    @State private var score: PrintedScore?
    @State private var problem: String?
    @State private var isMaking = false
    @State private var writes = false
    @State private var fingers: [String: String]
    /// The note that gets a finger.
    @State private var chosen: String?
    @State private var printer = Printer()
    @State private var zoom = Zoom()

    init(_ piece: Work) {
        let kept = Pieces.shared.source(of: piece.id), sheet = piece.sheet
        self.init(piece.id, piece.sheet.title, piece.sheet.composer) { try sheet.written(over: kept) }
    }
    init(_ entry: Pieces.Shelf.Entry, of shelf: Pieces.Shelf) {
        let kept = Result { try Pieces.shared.file(entry, of: shelf) }
        self.init(shelf.id.lowercased() + "-" + entry.id, entry.title, entry.composer) { try kept.get() }
    }
    private init(_ id: String, _ title: String, _ composer: String, _ file: @escaping @Sendable () throws -> Data) {
        (self.id, self.title, self.composer, self.file) = (id, title, composer, file)
        _fingers = State(initialValue: Pieces.shared.kept(id, "fingers").flatMap {
            do { return try JSONDecoder().decode([String: String].self, from: $0) } catch {
                log.error("fingerings of \(id) not read, \($0.count) bytes: \(error)")
                return nil
            }
        } ?? [:])
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                controls
                Divider()
                if let score { pages(score) } else if let problem { Text(problem).font(.title3).frame(maxHeight: .infinity) } else { ProgressView().frame(maxHeight: .infinity) }
                if writes { Divider(); hand }
            }
            .frame(maxWidth: .infinity)
            .background(alignment: .topTrailing) { Printer.Place(printer: printer).frame(width: 90, height: 1) }
            .onPaper()
            .navigationTitle("Print")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItemGroup(placement: .primaryAction) {
                    if let score { ShareLink("Save as a PDF", item: Sheets(score: score), preview: SharePreview(score.title)).labelStyle(.iconOnly) }
                    Button("Print", systemImage: "printer") { if let score, let wrong = printer.print(score) { problem = wrong } }
                        .labelStyle(.titleAndIcon).buttonStyle(.main).fixedSize().disabled(score == nil || isMaking)
                }
            }
            .alert("Not done", isPresented: Binding { problem != nil && score != nil } set: { if !$0 { problem = nil } }) {} message: { Text(problem ?? "") }
        }
        .presentationSizing(.page)
        .task(id: Wish(paper: paper, size: size, fingers: fingers)) { await make() }
    }

    private struct Wish: Equatable { let paper: PrintedScore.Paper, size: Double, fingers: [String: String] }

    private func make() async {
        // Not at each step of the size.
        if score != nil { try? await Task.sleep(for: .milliseconds(250)) }
        guard !Task.isCancelled else { return }
        isMaking = true
        let (file, title, composer, paper, size, fingers, numbers) = (file, title, composer, paper, size, fingers, Store.shared.settings.playing.numbers)
        let made = await Task.detached(priority: .userInitiated) { Result { try PrintedScore(file(), title: title, composer: composer, paper: paper, size: size, fingers: fingers, numbers: numbers) } }.value
        guard !Task.isCancelled else { return }
        isMaking = false
        switch made {
        case .success(let new):
            log.notice("print of \(id): \(new.pages.count) pages, \(paper.rawValue), staff \(size) mm, \(fingers.count) fingerings\(new.missing.isEmpty ? "" : ", not all notes drawn in bars \(new.missing.map { $0 + 1 })")")
            (score, problem) = (new, nil)
        case .failure(let error):
            (score, problem) = (nil, "This score cannot be printed.")
            Task.detached { [id] in log.error("not printed: \(id), \((try? file()).map { "\($0.count) bytes, kept as " + log.keep($0, id + ".musicxml") } ?? "no file"): \(error, privacy: .public)") }
        }
    }

    private let staff = Words("Staff", "How high the five lines are together. Larger is easier to read and takes more pages.")
    private let fingerings = Words("Write fingerings", "Tap a note and choose its finger. The numbers stay with the piece and are printed.")

    private var controls: some View {
        VStack(spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 28) { choices }
                VStack(spacing: 10) { choices }
            }
            HStack(spacing: 10) {
                Text(note).foregroundStyle(.secondary)
                if isMaking, score != nil { ProgressView() }
            }
            .font(.body)
            if let bars = score?.missing, !bars.isEmpty {
                Text("Not all notes could be drawn in bar\(bars.count == 1 ? "" : "s") \(bars.map { "\($0 + 1)" }.joined(separator: ", ")).").font(.body).foregroundStyle(.badText)
            }
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    @ViewBuilder private var choices: some View {
        Picker("Paper", nil, selection: $paper) { ForEach(PrintedScore.Paper.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).fixedSize()
        BareNumber(staff.name, nil, $size, PrintedScore.sizes, step: 0.5) { "Staff \($0.formatted(.number.precision(.fractionLength(1)))) mm" }
        Toggle(fingerings.name, nil, isOn: $writes).fixedSize().onChange(of: writes) { chosen = nil }
    }

    private var note: String {
        guard let score else { return " " }
        let pages = counted(score.pages.count, "page")
        guard score.paper == .booklet else { return score.paper == .henle ? "\(pages), 235 × 310 mm" : pages }
        let sheets = (score.sides.count + 1) / 2
        return score.sides.count == 1 ? "\(pages) on one side of A3" : "\(pages) on \(counted(sheets, "sheet")) of A3: print on both sides, turn on the short edge, fold in the middle"
    }

    // MARK: Pages

    private func pages(_ score: PrintedScore) -> some View {
        // A staff is four heads of notes high.
        ZoomPage(zoom: zoom, heads: score.paper.page.width / (size / 4)) {
            LazyVStack(alignment: .leading, spacing: 0) {
                // They go up with the first page: across there is little height for the pages.
                VStack(alignment: .leading, spacing: 4) { ForEach([staff, fingerings], id: \.name) { Explanation(about: "\($0.name): \($0.about!)") } }.padding(.bottom, 20)
                ForEach(score.pages.indices, id: \.self) { page in
                    ForEach(0..<PageStrip.count, id: \.self) { strip in
                        PageStrip(score: score, page: page, number: strip, chosen: chosen, tap: writes ? { chosen = $0 } : nil)
                            .held(by: zoom, [page, strip])
                            .padding(.bottom, strip == PageStrip.count - 1 ? 20 : 0)
                    }
                }
            }
            .padding([.horizontal, .top], 20)
        }
        .clipped()
    }

    /// A page in strips: larger, only those on the screen are drawn. A whole page would need 700 MB at its largest.
    private struct PageStrip: View {
        static let count = 12
        let score: PrintedScore, page: Int, number: Int, chosen: String?, tap: ((String?) -> Void)?

        var body: some View {
            let paper = score.paper.page, height = paper.height / Double(Self.count), top = Double(number) * height
            GeometryReader { area in
                let scale = area.size.width / paper.width
                Canvas { context, _ in
                    context.withCGContext { context in
                        context.scaleBy(x: scale, y: scale)
                        context.translateBy(x: 0, y: -top)
                        if let box = chosen.flatMap({ score.box(of: $0, on: page) }) {
                            context.setFillColor(UIColor(Color.button).cgColor)
                            context.fillEllipse(in: box.insetBy(dx: -1.2, dy: -1.4))
                        }
                        score.draw(page, in: context)
                    }
                }
                .contentShape(.rect)
                .gesture(SpatialTapGesture().onEnded { tap?(score.note(at: CGPoint(x: $0.location.x / scale, y: top + $0.location.y / scale), on: page)?.place) }, isEnabled: tap != nil)
            }
            .aspectRatio(paper.width / height, contentMode: .fit)
            .background(Color.paper)
            .overlay { Edge(isFirst: number == 0, isLast: number == Self.count - 1).stroke(Color.track).allowsHitTesting(false) }
            .accessibilityElement()
            .accessibilityLabel("Page \(page + 1)")
            .accessibilityHidden(number > 0)
        }

        /// The edge of the paper beside this strip.
        private struct Edge: Shape {
            let isFirst: Bool, isLast: Bool
            func path(in rect: CGRect) -> Path {
                let own = rect.insetBy(dx: 0.5, dy: 0)
                return Path { path in
                    for x in [own.minX, own.maxX] { path.move(to: CGPoint(x: x, y: own.minY)); path.addLine(to: CGPoint(x: x, y: own.maxY)) }
                    for (isHere, y) in [(isFirst, own.minY + 0.5), (isLast, own.maxY - 0.5)] where isHere { path.move(to: CGPoint(x: own.minX, y: y)); path.addLine(to: CGPoint(x: own.maxX, y: y)) }
                }
            }
        }
    }

    // MARK: Fingerings

    private var hand: some View {
        HStack(spacing: 14) {
            if let chosen {
                Text("Finger")
                ForEach(1...5, id: \.self) { finger in Button("\(finger)") { write("\(finger)", chosen) }.buttonStyle(.main) }
                Button("None") { write("", chosen) }.buttonStyle(.tall)
            } else { Text("Tap a note.").foregroundStyle(.secondary) }
        }
        .font(.title3)
        .frame(maxWidth: .infinity, minHeight: 60)
    }

    /// Nothing written takes away the one that the file has.
    private func write(_ finger: String, _ note: String) {
        fingers[note] = finger
        chosen = nil
        do { Pieces.shared.keep(try JSONEncoder().encode(fingers), "fingers", of: id) } catch { log.error("fingerings of \(id) not written: \(error)") }
    }
}

/// The PDF, made when it goes somewhere.
private struct Sheets: Transferable {
    let score: PrintedScore
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { try $0.score.pdf() }.suggestedFileName { $0.score.title + ".pdf" }
    }
}

/// The system's print dialogue, on the paper that was chosen.
final class Printer: NSObject, UIPrintInteractionControllerDelegate {
    weak var place: UIView?
    private var paper = CGSize.zero
    /// The dialogue is there.
    private(set) var isOpen = false

    /// Nil, or what went wrong.
    func print(_ score: PrintedScore) -> String? {
        do { return print(try score.pdf(), score.title, score.paper, sides: score.sides.count, in: .grayscale) } catch {
            log.error("no PDF of \(score.title): \(error)")
            return "This score cannot be printed."
        }
    }

    func print(_ data: Data, _ title: String, _ own: PrintedScore.Paper, sides: Int, in colour: UIPrintInfo.OutputType) -> String? {
        guard let place, UIPrintInteractionController.canPrint(data) else {
            log.error("no print dialogue for \(title): \(data.count) bytes of PDF, \(self.place == nil ? "no place" : "not printable")")
            return "This score cannot be printed."
        }
        // 5: the best quality. iPadOS starts at normal without it and does not keep what was chosen (measured 28 December 2026; Apple does not document the key).
        let info = UIPrintInfo(dictionary: ["UIPrintInfoQualityKey": 5]), controller = UIPrintInteractionController.shared
        info.jobName = title
        info.outputType = colour
        info.orientation = own == .booklet ? .landscape : .portrait
        info.duplex = sides == 1 ? .none : own == .booklet ? .shortEdge : .longEdge
        paper = CGSize(width: own.sheet.width * PrintedScore.point, height: own.sheet.height * PrintedScore.point)
        (controller.printInfo, controller.printingItem, controller.delegate) = (info, data, self)
        isOpen = controller.present(from: place.bounds, in: place, animated: true) { [weak self] _, isPrinted, error in
            self?.isOpen = false
            if let error { log.error("not printed: \(error, privacy: .public)") } else { log.notice("print of \(title), \(sides) sides on \(own.rawValue): \(isPrinted ? "sent" : "left")") }
        }
        return nil
    }

    func printInteractionController(_ controller: UIPrintInteractionController, choosePaper papers: [UIPrintPaper]) -> UIPrintPaper {
        .bestPaper(forPageSize: CGSize(width: min(paper.width, paper.height), height: max(paper.width, paper.height)), withPapersFrom: papers)
    }

    /// Where the dialogue points to. It stands on the page, below the button: a bar of iPadOS 27 makes what is in it anew, and the place is gone.
    struct Place: UIViewRepresentable {
        let printer: Printer
        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            printer.place = view
            return view
        }
        func updateUIView(_ view: UIView, context: Context) { printer.place = view }
    }
}

/// The paper and the size of the staff, as the page of printing keeps them.
struct PrintRows: Rowed {
    var rows: some Part {
        PaperRow()
        StaffRow()
    }
}

private struct PaperRow: Row {
    @AppStorage("printPaper") private var paper = PrintedScore.Paper.a4
    let words = Words("Paper", "What a piece is printed on.")
    var said: [String] { PrintedScore.Paper.allCases.map(\.rawValue) }

    var body: some View { Choice(words, PrintedScore.Paper.allCases, $paper, \.rawValue) }
}

private struct StaffRow: Row {
    @AppStorage("printSize") private var size = PrintedScore.size
    let words = Words("Size of the printed staff", "The height of a staff on paper. Smaller: more music on a page.")

    var body: some View { Labeled(words) { BareNumber(words.name, nil, $size, PrintedScore.sizes, step: 0.5) { "\($0.formatted(.number.precision(.fractionLength(1)))) mm" } } }
}
