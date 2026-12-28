import SwiftUI

/// What the app did or leaves out, and the button that changes it.
struct Said: View {
    let text: String, button: String, act: () -> Void

    init(_ text: String, _ button: String, act: @escaping () -> Void) { (self.text, self.button, self.act) = (text, button, act) }

    var body: some View {
        HStack {
            Text(text).foregroundStyle(.secondary)
            Spacer()
            Button(button, action: act).buttonStyle(.borderless)
        }
    }
}

/// The pieces that Next pieces leaves out: swiped away, or read at sight.
struct SwipedView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var mine = Repertoire.shared

    var body: some View {
        PaperList {
            part("Swiped away", mine.unwanted)
            part("Read at sight", mine.seen)
            if mine.unwanted.isEmpty, mine.seen.isEmpty { Text("Nothing is swiped away.").foregroundStyle(.secondary) }
        }
        .font(.title3)
        .background(Color.paper)
        .navigationTitle("Swiped away")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func part(_ name: String, _ ids: Set<String>) -> some View {
        let all = ids.map { id in (id: id, title: mine.work(id)?.title ?? mine[id]?.title ?? id, by: mine.list[id].map(mine.composer) ?? "") }.sorted { ($0.by, $0.title) < ($1.by, $1.title) }
        if !all.isEmpty {
            Section(name) {
                ForEach(all, id: \.id) { one in
                    NavigationLink { RepertoirePiece(player: player, statistics: statistics, course: course, id: one.id) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(one.title)
                                Text([one.by, mine.work(one.id)?.levels ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Bring back") { withAnimation { mine.bringBack(one.id) } }.buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
    }
}

/// The days on which a piece was played, and when it was begun and learned: all of it can be entered and changed, for any year.
struct DaysView: View {
    let id: String
    @State private var mine = Repertoire.shared
    @State private var day = Date.practice
    @State private var leaving: Date?

    var body: some View {
        PaperList {
            if let own = mine[id] {
                Section {
                    // Each range holds the date that is there, also one from a file that lies beyond the other.
                    date("Begun", \.begun, own, Date.distantPast...max(own.learned ?? .practice, own.begun ?? .distantPast))
                    date("Learned", \.learned, own, min(own.begun.map(Calendar.current.startOfDay) ?? .distantPast, own.learned ?? .practice)...max(.practice, own.learned ?? .practice))
                } footer: { Text("From these two dates, Next pieces sees how long a piece took you. The five pieces learned last count, whatever the year.") }
                Section("Another day") {
                    DatePicker("Day", selection: $day, in: ...Date.practice, displayedComponents: .date)
                    Button("Add this day", systemImage: "plus.circle") { mine.played(id, on: Calendar.current.isDate(day, inSameDayAs: .practice) ? .practice : Calendar.current.startOfDay(for: day)) }.disabled(own.isPlayed(on: day))
                }
                if !own.played.isEmpty {
                    Section("Played on \(counted(own.played.count, "day"))") {
                        ForEach(own.played.sorted(by: >), id: \.self) { day in
                            Text(day.formatted(date: .long, time: .omitted)).deletes(day.formatted(date: .long, time: .omitted), "The piece no longer counts as played on that day.", id: day, leaving: $leaving) { mine.takeBack(id, day) }
                        }
                    }
                }
            }
        }
        .font(.title3)
        .background(Color.paper)
        .navigationTitle("Days and dates")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func date(_ name: String, _ part: WritableKeyPath<OwnPiece, Date?>, _ own: OwnPiece, _ range: ClosedRange<Date>) -> some View {
        let change = { (new: Date?) in
            var own = own
            own[keyPath: part] = new
            mine.put(own)
        }
        if let date = own[keyPath: part] {
            HStack {
                DatePicker(name, selection: Binding { date } set: { change($0) }, in: range, displayedComponents: .date)
                Button("Take the date away", systemImage: "xmark.circle") { change(nil) }.labelStyle(.iconOnly).buttonStyle(.borderless)
            }
        } else { LabeledContent(name) { Button("Set a date") { change(range.upperBound) }.buttonStyle(.borderless) } }
    }
}

/// What the list says of a piece, to be put right. The user's words stand over the list's until they are put back.
struct CorrectionView: View {
    let id: String
    @State private var mine = Repertoire.shared
    @State private var title = ""
    @State private var composer = ""

    var body: some View {
        PaperList {
            if let listed = mine.list[id], let work = mine.work(id) {
                Section {
                    words("Title", $title, \.title, listed.title)
                    words("Composer", $composer, \.composer, mine.list.composer(listed))
                }
                Section {
                    level("Level to play", "How hard the piece is to play, on the scale of the whole app: 12 is the hardest.", \.play, work.play, listed.play)
                    level("Level to read", "How hard it is to read at sight, on the same scale.", \.read, work.read, listed.read)
                    let trained = Trained.allCases.filter(listed.trained.contains).map(\.name).joined(separator: ", ")
                    Chosen("Trains", "Several at once.", Trained.allCases, Binding { work.trained } set: { new in mine.correct(id) { $0.trains = new == listed.trained ? nil : Set(new.map(\.rawValue)) } }, none: "Not known") { $0.name }
                    if mine.corrections[id]?.trains != nil { Said("In the list: \(trained.isEmpty ? "not known" : trained)", "As in the list") { mine.correct(id) { $0.trains = nil } } }
                } footer: { Text("Next pieces goes by the levels and by what the piece trains, as you set them here.") }
            }
        }
        .font(.title3)
        .background(Color.paper)
        .navigationTitle("Correct the piece")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if let work = mine.work(id) { (title, composer) = (work.title, mine.composer(work)) } }
    }

    /// An empty field is as in the list, whose words stand in it in grey.
    @ViewBuilder private func words(_ name: String, _ text: Binding<String>, _ part: WritableKeyPath<Correction, String?>, _ listed: String) -> some View {
        Labeled(name, nil) { TextField(name, text: text, prompt: Text(listed).foregroundStyle(.secondary)).multilineTextAlignment(.trailing) }
            .onChange(of: text.wrappedValue) { _, new in mine.correct(id) { $0[keyPath: part] = new.isEmpty || new == listed ? nil : new } }
        if mine.corrections[id]?[keyPath: part] != nil { Said("In the list: \(listed)", "As in the list") { text.wrappedValue = listed } }
    }

    private func said(_ level: Double?) -> String { level?.formatted(.number.precision(.fractionLength(1))) ?? "not known" }
    @ViewBuilder private func level(_ name: String, _ about: String, _ part: WritableKeyPath<Correction, Double?>, _ now: Double?, _ listed: Double?) -> some View {
        Labeled(name, about) {
            Stepper(said(now), value: Binding { now ?? 0 } set: { new in mine.correct(id) { $0[keyPath: part] = (2 * new).rounded() / 2 } }, in: 0...12, step: 0.5).fixedSize().accessibilityLabel(name)
        }
        if mine.corrections[id]?[keyPath: part] != nil { Said("In the list: \(said(listed))", "As in the list") { mine.correct(id) { $0[keyPath: part] = nil } } }
    }
}

/// When a piece comes back to be played again, whatever its status.
struct KeepReady: View {
    let own: OwnPiece, change: ((inout OwnPiece) -> Void) -> Void

    var body: some View {
        Toggle("Keep it ready", "The piece comes back to be played again.", isOn: Binding { own.pause != nil } set: { on in change { $0.pause = on ? 7 : nil } })
        if let pause = own.pause {
            Number("Comes back after", nil, usual: nil, Binding { pause } set: { new in change { $0.pause = new } }, 1...max(3650, pause)) { counted($0, "day") }
            Toggle("Later each time", "Twice as many days each time you have played it. Off: always the same number of days.", isOn: Binding { own.isSteady != true } set: { on in change { $0.isSteady = on ? nil : true } })
            if let due = own.due { LabeledContent("Comes back on", value: due.formatted(date: .long, time: .omitted)) }
        }
    }
}

/// How hard the next pieces are, as a number: by the user's pieces, or set.
struct AimLevel: View {
    @Binding var wish: NextPieces.Wish
    let centre: Double

    var body: some View {
        Labeled("Level", "About how hard the next pieces are to play, on the scale of the whole app: 12 is the hardest.") {
            Stepper(said(wish.aim(centre)), value: Binding { wish.aim(centre) } set: { set((2 * $0).rounded() / 2) }, in: 0.5...11.5, step: 0.5).fixedSize().accessibilityLabel("Level")
        }
        if wish.level != nil {
            let own = NextPieces.Wish(stay: wish.stay).aim(centre)
            Said("Set by you. By your pieces: \(said(own))", "By your pieces") { set(nil) }
        }
    }

    private func said(_ level: Double) -> String { level.formatted(.number.precision(.fractionLength(1))) }

    /// The number is what counts: the steps to easier or harder begin at it again.
    private func set(_ level: Double?) {
        var new = wish
        (new.level, new.shift) = (level, 0)
        wish = new
    }
}

/// The menu that sorts and filters a list of pieces, and says what it is set to.
struct OrderRow: View {
    @Binding var order: PieceOrder
    /// How the list is sorted without it.
    let usual: String, shown: Int, all: Int

    var body: some View {
        Menu {
            SwiftUI.Picker("Sort", selection: $order.sort) { ForEach(PieceOrder.Sort.allCases, id: \.self) { Text($0 == .usual ? usual : $0.rawValue) } }.pickerStyle(.inline)
            several("Level", Array(0...11), $order.levels) { "\($0) to \($0 + 1)" }
            several("Period", ListedPiece.Era.allCases.map(\.rawValue), $order.eras) { ListedPiece.Era(rawValue: $0)!.name }
            several("Length", Array(PieceOrder.lengths.indices), $order.sizes) { PieceOrder.lengths[$0] }
        } label: {
            // As the system draws the menu of a picker.
            HStack { Text("Sort and filter").foregroundStyle(Color.primary); Spacer(); HStack(spacing: 4) { Text(order.said ?? usual).multilineTextAlignment(.trailing); Image(systemName: "chevron.up.chevron.down").imageScale(.small) }.font(.body) }.contentShape(.rect)
        }
        // The app's own switch would stand there as grey rows that cannot be chosen.
        .toggleStyle(.automatic)
        .menuActionDismissBehavior(.disabled)
        .accessibilityLabel("Sort and filter: \(order.said ?? usual)")
        if order.isFiltered { Said("\(shown) of \(counted(all, "piece"))", "Show all") { (order.levels, order.eras, order.sizes) = ([], [], []) } }
    }

    private func several(_ name: String, _ all: [Int], _ chosen: Binding<Set<Int>>, _ said: @escaping (Int) -> String) -> some View {
        Menu(name) {
            ForEach(all + [PieceOrder.unknown], id: \.self) { one in
                Toggle(one == PieceOrder.unknown ? "Not known" : said(one), nil, isOn: Binding { chosen.wrappedValue.contains(one) } set: { if $0 { chosen.wrappedValue.insert(one) } else { chosen.wrappedValue.remove(one) } })
            }
        }
    }
}

/// What a book is called. The user's words stand over the printed ones until they are put back.
struct BookNames: View {
    let id: String
    @State private var books = Books.shared
    @State private var names = Book.Names()

    var body: some View {
        PaperList {
            Section {
                field("Title", $names.title)
                field("Composer", $names.composer)
                field("Publisher", $names.publisher)
                field("Edition", $names.edition)
            } footer: { Text("Its pieces stay as they are, unless your title finds others.") }
            if let listed = books[id]?.listed {
                Section { Said("In the list: \([listed.title, listed.composer, listed.publisher, listed.edition].filter { !$0.isEmpty }.joined(separator: " · "))", "As in the list") { names = listed; keep() } }
            }
        }
        .font(.title3)
        .background(Color.paper)
        .navigationTitle("Title and edition")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { names = books[id]?.names ?? names }
        .onSubmit { keep() }
        .onDisappear { keep() }
    }

    private func field(_ name: String, _ text: Binding<String>) -> some View { Labeled(name, nil) { TextField(name, text: text, prompt: Text(name).foregroundStyle(.secondary)).multilineTextAlignment(.trailing) } }

    /// The pieces of the user's list that name the book go along, unless another one has the same title.
    private func keep() {
        guard let old = books[id]?.name else { return }
        books.name(id, names)
        guard let new = books[id]?.name, new != old, !books.all.contains(where: { $0.name == old }) else { return }
        for var own in Repertoire.shared.all where own.book == old {
            own.book = new
            Repertoire.shared.put(own)
        }
    }
}

/// Another book for the same number: one of the publisher's, or any by the search.
struct AnotherBook: View {
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var books = Books.shared
    @State private var text = ""
    @State private var others: [Book] = []
    @State private var found: [Book] = []
    @State private var isAsking = false

    var body: some View {
        let all = text.isEmpty ? others : found
        PaperList {
            Section {
                ForEach(all) { other in
                    Button { books.fill(id, other); dismiss() } label: { HStack { BookRow(book: other, state: BooksView.state(other)); Spacer() }.contentShape(.rect) }.foregroundStyle(.primary)
                }
                if isAsking { HStack { Text("Looking it up…"); Spacer(); ProgressView() }.foregroundStyle(.secondary) } else if all.isEmpty { Text(text.isEmpty ? "Search for its title above." : "Nothing found.").foregroundStyle(.secondary) }
            } header: { if text.isEmpty, !others.isEmpty { Text("Of the same publisher") } } footer: { Text("Title, composer and contents become those of the book you tap. The number and the pieces you added by hand stay.") }
        }
        .font(.title3)
        .searchable(text: $text, prompt: "Title or number")
        .autocorrectionDisabled()
        .background(Color.paper)
        .navigationTitle("Another book")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if let book = books[id] { others = books.others(than: book) } }
        .task(id: text) {
            (found, isAsking) = (books.table.search(text), false)
            guard found.isEmpty, text.count > 3 else { return }
            isAsking = true
            // The catalogues are asked once the typing has ended.
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            let new = await books.search(text)
            if !Task.isCancelled { (found, isAsking) = (new, false) }
        }
    }
}
