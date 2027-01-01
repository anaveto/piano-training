import SwiftUI
import UniformTypeIdentifiers

#if !RULES
/// The pages of a score before they are printed: paper, size, own fingerings, and the system's print dialogue.
struct PrintSheet: View, Identifiable {
    var id: String { desk.job.id }

    @Environment(\.dismiss) private var dismiss
    @AppStorage("printPaper") private var paper = PrintedScore.Paper.a4
    @AppStorage("printSize") private var size = PrintedScore.size
    @State private var desk: PrintDesk
    @State private var printer = Printer()
    @State private var zoom = Zoom()

    init(_ piece: Work) { self.init(PrintJob(piece)) }
    init(_ job: PrintJob) { _desk = State(initialValue: PrintDesk(job)) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                controls
                Divider()
                if let score = desk.score { pages(score) } else if let problem = desk.problem { Text(problem).font(.title3).frame(maxHeight: .infinity) } else { ProgressView().frame(maxHeight: .infinity) }
                if desk.writes { Divider(); hand }
            }
            .frame(maxWidth: .infinity)
            .background(alignment: .topTrailing) { Printer.Place(printer: printer).frame(width: 90, height: 1) }
            .onPaper()
            .navigationTitle("Print")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
                ToolbarItemGroup(placement: .primaryAction) {
                    if let score = desk.score { ShareLink("Save as a PDF", item: Sheets(score: score), preview: SharePreview(score.title)).labelStyle(.iconOnly) }
                    Button("Print", systemImage: "printer") { desk.printOut(printer.print) }
                        .labelStyle(.titleAndIcon).buttonStyle(.main).fixedSize().disabled(desk.score == nil || desk.isMaking)
                }
            }
            .alert("Not done", isPresented: Binding { desk.problem != nil && desk.score != nil } set: { if !$0 { desk.problem = nil } }) {} message: { Text(desk.problem ?? "") }
        }
        .presentationSizing(.page)
        .task(id: Wish(paper: paper, size: size, fingers: desk.fingers)) { await desk.make(paper, size) }
    }

    private struct Wish: Equatable { let paper: PrintedScore.Paper, size: Double, fingers: [String: String] }

    private let staff = Words("Staff", "How high the five lines are together. Larger is easier to read and takes more pages.")
    private let fingerings = Words("Write fingerings", "Tap a note and choose its finger. The numbers stay with the piece and are printed.")

    private var controls: some View {
        VStack(spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 28) { choices }
                VStack(spacing: 10) { choices }
            }
            HStack(spacing: 10) {
                Text(desk.note).foregroundStyle(.secondary)
                if desk.isMaking, desk.score != nil { ProgressView() }
            }
            .font(.body)
            if let missing = desk.missing { Text(missing).font(.body).foregroundStyle(.badText) }
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    @ViewBuilder private var choices: some View {
        Picker("Paper", nil, selection: $paper) { ForEach(PrintedScore.Paper.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).fixedSize()
        BareNumber(staff.name, nil, $size, PrintedScore.sizes, step: 0.5) { "Staff \($0.formatted(.number.precision(.fractionLength(1)))) mm" }
        Toggle(fingerings.name, nil, isOn: $desk.writes).fixedSize()
    }

    // MARK: Pages

    private func pages(_ score: PrintedScore) -> some View {
        // A staff is four heads of notes high.
        ZoomPage(zoom: zoom, heads: score.paper.page.width / (size / 4)) {
            VStack(alignment: .leading, spacing: 20) {
                // They go up with the first page: across there is little height for the pages.
                VStack(alignment: .leading, spacing: 4) { ForEach([staff, fingerings], id: \.name) { Explanation(about: "\($0.name): \($0.about!)") } }
                ForEach(score.pages.indices, id: \.self) { page in
                    Near(ratio: score.paper.page.width / score.paper.page.height) {
                        PageView(score: score, page: page, chosen: desk.chosen, tap: desk.writes ? { desk.chosen = $0 } : nil)
                    }.held(by: zoom, page)
                }
            }
            .padding(20)
        }
        .clipped()
    }

    private struct PageView: View {
        let score: PrintedScore, page: Int, chosen: String?, tap: ((String?) -> Void)?

        var body: some View {
            let paper = score.paper.page
            GeometryReader { area in
                let scale = area.size.width / paper.width
                Canvas { context, _ in
                    context.withCGContext { context in
                        context.scaleBy(x: scale, y: scale)
                        if let box = chosen.flatMap({ score.box(of: $0, on: page) }) {
                            context.setFillColor(UIColor(Color.button).cgColor)
                            context.fillEllipse(in: box.insetBy(dx: -1.2, dy: -1.4))
                        }
                        score.draw(page, in: context)
                    }
                }
                .contentShape(.rect)
                .gesture(SpatialTapGesture().onEnded { tap?(score.note(at: CGPoint(x: $0.location.x / scale, y: $0.location.y / scale), on: page)?.place) }, isEnabled: tap != nil)
            }
            .aspectRatio(paper.width / paper.height, contentMode: .fit)
            .background(Color.paper)
            .border(Color.track)
            .accessibilityElement()
            .accessibilityLabel("Page \(page + 1)")
        }
    }

    // MARK: Fingerings

    private var hand: some View {
        HStack(spacing: 14) {
            if desk.chosen != nil {
                Text("Finger")
                ForEach(1...5, id: \.self) { finger in Button("\(finger)") { desk.write("\(finger)") }.buttonStyle(.main) }
                Button("None") { desk.write("") }.buttonStyle(.tall)
            } else { Text("Tap a note.").foregroundStyle(.secondary) }
        }
        .font(.title3)
        .frame(maxWidth: .infinity, minHeight: 60)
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
    private var setup = PrintSetup(.a4, sides: 1)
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
        setup = PrintSetup(own, sides: sides)
        info.orientation = setup.isAcross ? .landscape : .portrait
        info.duplex = switch setup.turn { case .none: .none; case .short: .shortEdge; case .long: .longEdge }
        (controller.printInfo, controller.printingItem, controller.delegate) = (info, data, self)
        isOpen = controller.present(from: place.bounds, in: place, animated: true) { [weak self] _, isPrinted, error in
            self?.isOpen = false
            if let error { log.error("not printed: \(error, privacy: .public)") } else { log.notice("print of \(title), \(sides) sides on \(own.rawValue): \(isPrinted ? "sent" : "left")") }
        }
        return nil
    }

    func printInteractionController(_ controller: UIPrintInteractionController, choosePaper papers: [UIPrintPaper]) -> UIPrintPaper {
        .bestPaper(forPageSize: setup.page, withPapersFrom: papers)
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
#endif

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
