import SwiftUI

/// "What to read": styles, composers and collections, each on, partly on or off, and filters across all of them.
struct ReadingView: OpenPage {
    /// The styles with their composers and collections, the kinds, the metres and what is hard.
    static var nodes: [Leaf] {
        let works = Library.shared.works, styles = Set(works.map(\.style))
        return ([everything, evenly].map { Leaf($0) } + styles.sorted().map { Leaf($0, also: ["Styles"]) } + Set(works.flatMap { [$0.composer, $0.collection] }).subtracting(styles).sorted().map { Leaf($0) }
            + (Set(works.map(\.kind)).sorted() + metres + Library.difficulties).map { Leaf($0) }).once
    }
    private static let everything = Words("Everything", "All styles, also those of later versions. Off: only the styles ticked below."), evenly = Words("Each style as often as the others", "Off: a style with more music comes more often.")
    private static let metres = ["2/4", "3/4", "4/4", "2/2", "3/8", "6/8", "9/8", "12/8"]

    @Environment(\.sought) private var sought
    @Binding var settings: Settings
    let course: Course
    @State private var open: Set<String> = []
    @State private var name = ""
    @State private var asksName = false
    @State private var leaving: String?

    private struct Row: Identifiable {
        let id: String, title: String, depth: Int
        /// The collections under it, and its extracts not read yet: all, and near the level now.
        var places: Set<String> = [], unread = 0, near = 0, all = 0
        var opens: Bool { depth < 2 && id != "Exercises" }
    }

    private let library = Library.shared
    @State private var rows: [Row] = []

    private var reading: Reading { settings.reading }

    #if !RULES
    var body: some View {
        PaperList {
            Section {
                Toggle(Self.everything, isOn: Binding { reading.chosen == nil } set: { settings.reading.chosen = $0 ? nil : [] }).spot(Self.everything.name)
                Toggle(Self.evenly, isOn: Binding { !reading.byAmount } set: { settings.reading.byAmount = !$0 }).spot(Self.evenly.name)
            } footer: {
                Text("Every exercise comes in all keys. The numbers are the extracts that you have not read yet, and how many of them are near your level.")
            }
            Section("Styles") {
                ForEach(rows.filter { row in row.depth == 0 || open.contains(row.id.split(separator: "/").dropLast().joined(separator: "/")) && (row.depth == 1 || open.contains(String(row.id.split(separator: "/")[0]))) }) { row in
                    line(row).spot(row.title)
                }
            }
            chips("Kinds", nil, Set(library.works.map(\.kind)).sorted(), $settings.reading.kinds)
            chips("Metres", nil, Self.metres, $settings.reading.metres)
            chips("Only music with", "Only music that has at least one of the ticked things comes, such as leaps.", Library.difficulties, $settings.reading.marks)
            Section("Saved selections") {
                ForEach(settings.readings.keys.sorted(), id: \.self) { name in
                    Button { settings.reading = settings.readings[name]! } label: {
                        HStack {
                            Text(name)
                            Spacer()
                            if settings.readings[name] == reading { Image(systemName: "checkmark") }
                        }
                    }
                    .deletes(name, "What is chosen now stays.", id: name, leaving: $leaving) { settings.readings[name] = nil }
                }
                Button("Save this selection") { asksName = true }
            }
        }
        .font(.title3)
        .navigationTitle("What to read")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            count()
            // What a search leads to is not folded away.
            for row in rows where row.title == sought { for depth in 0..<row.depth { open.insert(row.id.split(separator: "/").prefix(depth + 1).joined(separator: "/")) } }
        }
        .onChange(of: settings.reading) { count() }
        .alert("Name of the selection", isPresented: $asksName) {
            TextField("Name", text: $name)
            Button("Save") {
                if !name.isEmpty { settings.readings[name] = reading }
                name = ""
            }
            Button("Cancel", role: .cancel) { name = "" }
        }
    }

    private func line(_ row: Row) -> some View {
        let on = reading.chosen.map { row.places.intersection($0).count } ?? row.places.count
        return HStack(spacing: 16) {
            Button {
                toggle(row, on: on < row.places.count)
            } label: {
                Image(systemName: on == 0 ? "circle" : on < row.places.count ? "minus.circle.fill" : "checkmark.circle.fill").font(.title2)
                    .foregroundStyle(on == 0 ? Color.reading : Color.accentColor)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.title)
            .accessibilityValue(on == 0 ? "off" : on < row.places.count ? "partly on" : "on")
            Button {
                if row.opens { withAnimation(Store.shared.settings.moving) { open.formSymmetricDifference([row.id]) } } else { toggle(row, on: on < row.places.count) }
            } label: {
                HStack {
                    Text(row.title)
                    if row.opens { UnfoldSign(isOpen: open.contains(row.id)) }
                    Spacer()
                    if row.all > 0 {
                        Text("\(row.unread) unread, \(row.near) near your level").font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.title)
            .accessibilityValue(row.opens ? open.contains(row.id) ? "expanded" : "collapsed" : "")
            Button("Only this") { settings.reading.chosen = row.places }.buttonStyle(.tall).accessibilityLabel("Only \(row.title)")
        }
        .padding(.leading, CGFloat(row.depth) * 36)
        .padding(.vertical, 4)
    }
    #endif

    private func toggle(_ row: Row, on: Bool) {
        let every = rows.filter { $0.depth == 0 }.reduce(into: Set<String>()) { $0.formUnion($1.places) }
        let now = reading.chosen ?? every, next = on ? now.union(row.places) : now.subtracting(row.places)
        settings.reading.chosen = next.isSuperset(of: every) ? nil : next
    }

    #if !RULES
    private func chips(_ title: String, _ about: String?, _ all: [String], _ chosen: Binding<Set<String>>) -> some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: 8) {
                ForEach(all, id: \.self) { name in
                    Chip(title: name, on: chosen.wrappedValue.contains(name)) { chosen.wrappedValue.formSymmetricDifference([name]) }.spot(name)
                }
            }
            .padding(.vertical, 6)
        } header: { Text(title) } footer: { Text([about, chosen.wrappedValue.isEmpty ? "None chosen: all of them." : nil].compactMap { $0 }.joined(separator: " ")) }
    }
    #endif

    /// The rows with what is left to read under the filters, whatever is chosen.
    private func count() {
        var filters = reading
        filters.chosen = nil
        let fitting = filters.extracts(of: library), seen = course.seen
        var found: [String: Row] = [:]
        for work in library.works {
            let parts = [work.style, work.composer, work.collection]
            for depth in 0..<3 {
                let id = parts[0...depth].joined(separator: "/")
                found[id, default: Row(id: id, title: parts[depth], depth: depth)].places.insert(work.place)
            }
        }
        for (style, extracts) in fitting {
            let level = settings.autoKeys ? course.range(style) : Double(settings.levelLow) / 10...max(Double(settings.levelLow), Double(settings.levelHigh)) / 10
            for index in extracts {
                let work = library.work(index), unread = !seen.contains(library.id(index)), near = unread && level.contains(library.level(index, sharps: 0))
                for id in [style, "\(style)/\(work.composer)", work.place] {
                    found[id]!.all += 1
                    if unread { found[id]!.unread += 1 }
                    if near { found[id]!.near += 1 }
                }
            }
        }
        if Bank.isThere { found["Exercises"] = Row(id: "Exercises", title: "Bach: BachScholar’s “Sight-Reading & Harmony”", depth: 0, places: [Reading.book]) }
        let order = ["Exercises", "Renaissance", "Baroque", "Classical", "Romantic", "Early modern", "Minimalist and new music", "Ragtime", "Jazz and blues", "Latin", "Gospel", "Soul and funk",
                     "Country", "Pop and rock", "Musicals", "Film and TV", "Games", "Electronic", "New age", "Hymns", "Four parts", "Folk"]
        func place(_ row: Row) -> (Int, String) { (order.firstIndex(of: String(row.id.prefix { $0 != "/" })) ?? order.count, row.id) }
        rows = found.values.sorted { place($0) < place($1) }
    }
}
