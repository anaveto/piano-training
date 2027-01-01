import PDFKit
import SwiftUI

/// The pages of a score as they were published: looked at, printed as they are, and read if the user asks for it. Pages that have just come in for a piece without notes give theirs at once.
struct ScorePages: OpenPage {
    let taken: Taken
    nonisolated var page: String { taken.id }
    let player: Player
    /// Closes the page.
    let close: () -> Void
    /// The notes that were read from it, ready in Pieces.
    let done: (Work) -> Void

    @AppStorage("printPaper") private var paper = PrintedScore.Paper.a4
    @AppStorage("printCleans") private var cleans = false
    @State private var desk: PagesDesk
    @State private var printer = Printer()
    @State private var isLeaving = false

    init(taken: Taken, player: Player, close: @escaping () -> Void, done: @escaping (Work) -> Void) {
        (self.taken, self.player, self.close, self.done) = (taken, player, close, done)
        _desk = State(initialValue: PagesDesk(taken))
    }

    var body: some View {
        VStack(spacing: 0) {
            controls
            Divider()
            if let document = desk.document { if desk.isChoosing { grid(document) } else { look(document) } } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            if desk.hasNotes { Divider(); reader }
        }
        .background(alignment: .topTrailing) { Printer.Place(printer: printer).frame(width: 90, height: 1) }
        .onPaper()
        .navigationTitle(taken.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if desk.canDelete { Button("Delete", systemImage: "trash") { isLeaving = true } }
                if let url = Originals.shared.url(of: taken) { ShareLink("Save or open in another app", item: url).labelStyle(.iconOnly) }
                Button("Print", systemImage: "printer") { desk.printOut(paper, cleans: cleans) { printer.print($0, $1, paper, sides: $2, in: .general) } }.labelStyle(.titleAndIcon).buttonStyle(.main).fixedSize().disabled(desk.chosen.isEmpty || desk.isMaking)
                Button("Done") { desk.reading?.cancel(); close() }
            }
        }
        .confirmationDialog("Delete these pages?", isPresented: $isLeaving, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { desk.reading?.cancel(); Originals.shared.delete(taken); close() }
        } message: { Text("Notes that were read from them stay.") }
        .alert("Not done", isPresented: Binding { desk.problem != nil } set: { if !$0 { desk.problem = nil } }) {} message: { Text(desk.problem ?? "") }
        .fullScreenCover(item: $desk.draft, onDismiss: { if let work = desk.confirm() { done(work) } }) { SheetEditor(player: player, draft: $0) }
        .onAppear { desk.open() }
        .task(id: Wish(chosen: desk.chosen, cleans: cleans)) {
            await desk.prepare(cleans: cleans)
            begin()
        }
        .onDisappear { desk.leave() }
    }

    private func begin() { desk.begin({ printer.isOpen }, done: done) }

    private struct Wish: Equatable { let chosen: [Int], cleans: Bool }

    /// As they came, until the clean ones are there.
    private func look(_ own: PDFDocument) -> some View {
        let shown = desk.shown(cleans: cleans), chosen = desk.chosen
        return Pages(document: shown ?? own, chosen: shown.map { Array(0..<$0.pageCount) } ?? chosen).id("\(chosen) \(shown != nil)").accessibilityIdentifier(shown == nil ? "Pages as they came" : "Clean pages")
            .overlay(alignment: .top) { if desk.isCleaning(cleans) { ProgressView().padding(12).background(Color.card, in: .rect(cornerRadius: 10)).padding(12) } }
    }

    // MARK: Paper and pages

    private var controls: some View {
        VStack(spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 28) { choices }
                VStack(spacing: 10) { choices }
            }
            if desk.isStained { Toggle("White paper, no dark edge", "The scan shows the color of old paper or what lay around the page. On: the background is printed white. Off: printed as it is.", isOn: $cleans) }
            Text(desk.note(paper)).font(.body).foregroundStyle(.secondary)
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    @ViewBuilder private var choices: some View {
        Picker("Paper", nil, selection: $paper) { ForEach(PrintedScore.Paper.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).fixedSize()
        HStack(spacing: 10) {
            Text("Pages")
            TextField("Pages", text: $desk.written).textFieldStyle(.roundedBorder).keyboardType(.numbersAndPunctuation).autocorrectionDisabled().frame(width: 130)
                .onSubmit { desk.submit() }
            if !desk.isWhole { Button("All") { desk.takeAll() }.buttonStyle(.borderless) }
            if desk.canChoose { Button(desk.isChoosing ? "Look at them" : "Choose") { desk.isChoosing.toggle(); begin() }.buttonStyle(.borderless).disabled(desk.mustChoose) }
        }
    }

    private func grid(_ own: PDFDocument) -> some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 16) {
                ForEach(0..<own.pageCount, id: \.self) { number in
                    let isIn = desk.chosen.contains(number)
                    Button { desk.tap(number) } label: {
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
        // Held across, a row that is half in sight else goes on over the bar below.
        .clipped()
    }

    // MARK: The notes

    private var reader: some View {
        Group {
            if let progress = desk.progress {
                HStack(spacing: 16) {
                    ProgressView(value: (Double(progress.page) + progress.share) / Double(progress.of)) { Text("Reading the notes, page \(progress.page + 1) of \(progress.of)") }
                    Button("Stop") { desk.stop() }.buttonStyle(.tall)
                }
            } else if !desk.engraved.isEmpty {
                let engraved = desk.engraved
                HStack(spacing: 16) {
                    if engraved.count == 1 { Button("Play and practise", systemImage: "music.note") { desk.use(engraved[0], done: done) }.buttonStyle(.tall) } else {
                        Menu { ForEach(engraved) { one in Button(one.parts > 1 ? "All \(one.parts) as one piece, each begun with the pedal" : "\(one.name): \(one.about)") { desk.use(one, done: done) } } } label: { Label("Play and practise", systemImage: "music.note") }.menuOrder(.fixed).buttonStyle(.tall)
                    }
                    Text(desk.engravedNote).font(.body).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                HStack(spacing: 16) {
                    Button("Read the notes", systemImage: "music.note") { desk.start { printer.isOpen } }.buttonStyle(.tall).disabled(desk.chosen.isEmpty)
                    Text("To play and practise it in the app. It takes about half a minute for each page, and what was read wrongly can be corrected. Printing does not need it.").font(.body).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 12)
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
