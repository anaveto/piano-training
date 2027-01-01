import SwiftUI

/// A book of the user's own as a PDF: its pieces by their titles, each opens on its pages, to be read, played and printed.
struct BookFilePage: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    let book: Book, pages: Taken
    let remove: () -> Void
    @State private var books = Books.shared
    @State private var desk = BookFileDesk()
    @State private var isLeaving = false

    var body: some View {
        let found = desk.found(book)
        PaperList {
            if desk.text.isEmpty {
                Section {
                    TextField("Title of the book", text: $desk.title).font(.title2.bold()).onSubmit { desk.rename(book) }
                    Button("Open the book, \(counted(pages.count ?? 0, "page"))", systemImage: "book") { desk.show("", 0, pages.count ?? 0, of: book, pages) }
                }
            }
            if desk.isLooking(book) { Section { HStack { Text("Looking for its pieces…"); Spacer(); ProgressView() }.foregroundStyle(.secondary) } }
            if !found.isEmpty {
                Section(counted(found.count, "piece")) {
                    ForEach(found, id: \.self) { part in row(part).swipeActions { Button("Take out") { desk.takeOut(part, of: book) }.tint(.badText) } }
                }
            } else if !desk.text.isEmpty { Text("Nothing found.").foregroundStyle(.secondary) }
            if desk.text.isEmpty {
                Section {
                    HStack(spacing: 12) {
                        TextField("Title", text: $desk.new)
                        // With the number pad the first tap on a button only closes the keyboard.
                        TextField("Page", text: $desk.page).keyboardType(.numbersAndPunctuation).frame(width: 80)
                        Button("Add") { desk.add(to: book, pages) }.disabled(!desk.canAdd(pages))
                    }
                } header: { Text("Another piece") } footer: { Text(desk.about(book)) }
                Section { Button("Remove this book", role: .destructive) { isLeaving = true }.foregroundStyle(.badText) }
            }
        }
        .font(.title3)
        .searchable(text: $desk.text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Title of a piece")
        .autocorrectionDisabled()
        .onPaper()
        .navigationTitle(book.name)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Remove “\(book.name)”?", isPresented: $isLeaving, titleVisibility: .visible) { Button("Remove", role: .destructive, action: remove) } message: { Text("Its file goes with it. Notes that were read from it stay.") }
        .fullScreenCover(item: $desk.open) { own in
            NavigationStack { ScorePages(taken: own, player: player, close: { desk.open = nil }) { desk.done($0) } }
        }
        .navigationDestination(item: $desk.work) { Same(PieceView(player: player, statistics: statistics, course: course, id: $0)) }
        .onChange(of: book.title, initial: true) { desk.title = book.title }
        // A book that came with a file of everything, or before its pieces were looked for.
        .task { if book.parts == nil { await Books.shared.find(in: book.id) } }
    }

    private func row(_ part: Book.Part) -> some View {
        Button { desk.show(part.title, part.page, part.count, of: book, pages) } label: {
            HStack {
                Text(part.title).foregroundStyle(.primary)
                Spacer()
                Text(BookFileDesk.numbers(part)).foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
