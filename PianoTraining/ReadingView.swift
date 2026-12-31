import SwiftUI

/// "What to read": styles, composers and collections, each on, partly on or off, and filters across all of them. Leaving notes out has a choice of its own.
struct ReadingView: OpenPage {
    /// The styles with their composers and collections, the kinds, the metres and what is hard.
    static var nodes: [Leaf] {
        let works = Library.shared.works, styles = Set(works.map(\.style))
        return ([everything, evenly].map { Leaf($0) } + styles.sorted().map { Leaf($0, also: ["Styles"]) } + Set(works.flatMap { [$0.composer, $0.collection] }).subtracting(styles).sorted().map { Leaf($0) }
            + (Set(works.map(\.kind)).sorted() + metres + Library.difficulties).map { Leaf($0) } + [Leaf(reach, also: reaches.sorted { $0.key < $1.key }.map(\.value))]).once
    }
    private static let everything = Words("Everything", "All styles, also those of later versions. The pieces of composers whom no list knows, “Other pieces”, have a tick of their own. Off: only the styles ticked below."), evenly = Words("Each style as often as the others", "Off: a style with more music comes more often.")
    private static let reach = Words("Reach of one hand", "The widest chord that you have to strike with one hand. Music with a wider one does not come, unless it is rolled. The same in every training with real music.")
    private static let reaches = [12: "Octave", 14: "Ninth", 16: "Tenth", 17: "Eleventh", 19: "Twelfth"]
    private static let metres = ["2/4", "3/4", "4/4", "2/2", "3/8", "6/8", "9/8", "12/8", Reading.changing]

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

    private var isSpare: Bool { course.subject == .spare }
    private var own: Binding<Reading> { isSpare ? $settings.spare.reading : $settings.reading }
    private var reading: Reading { own.wrappedValue }

    var body: some View {
        PaperList {
            Section {
                Toggle(Self.everything, isOn: Binding { reading.chosen == nil } set: { own.wrappedValue.chosen = $0 ? nil : [] }).spot(Self.everything.name)
                Toggle(Self.evenly, isOn: Binding { !reading.byAmount } set: { own.wrappedValue.byAmount = !$0 }).spot(Self.evenly.name)
            } footer: {
                Text("Every exercise comes in all keys. The numbers are the extracts that you have not read yet, and how many of them are near your level.")
            }
            Section("Styles") {
                ForEach(rows.filter { row in row.depth == 0 || open.contains(row.id.split(separator: "/").dropLast().joined(separator: "/")) && (row.depth == 1 || open.contains(String(row.id.split(separator: "/")[0]))) }) { row in
                    line(row).spot(row.title)
                }
            }
            chips("Kinds", nil, Set(library.works.map(\.kind)).sorted(), own.kinds)
            chips("Metres", nil, Self.metres.filter { !isSpare || $0 != Reading.changing }, own.metres)
            chips("Only music with", "Only music that has at least one of the ticked things comes, such as leaps.", Library.difficulties, own.marks)
            Section {
                Choice(Self.reach, Self.reaches.keys.sorted() + [127], $settings.handReach) { Self.reaches[$0] ?? "Any" }.spot(Self.reach.name)
            }
            Section("Saved selections") {
                ForEach(settings.readings.keys.sorted(), id: \.self) { name in
                    Button { own.wrappedValue = settings.readings[name]! } label: {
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
        .onChange(of: reading) { count() }
        .onChange(of: settings.handReach) { count() }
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
        let on = row.places.filter(reading.takes).count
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
            Button("Only this") { own.wrappedValue.chosen = row.places }.buttonStyle(.tall).accessibilityLabel("Only \(row.title)")
        }
        .padding(.leading, CGFloat(row.depth) * 36)
        .padding(.vertical, 4)
    }

    private func toggle(_ row: Row, on: Bool) {
        let every = rows.filter { $0.depth == 0 }.reduce(into: Set<String>()) { $0.formUnion($1.places) }
        let now = every.filter(reading.takes), next = on ? now.union(row.places) : now.subtracting(row.places)
        (own.wrappedValue.chosen, own.wrappedValue.others) = (nil, true)
        if next.isSuperset(of: every) { return }
        own.wrappedValue.others = nil
        if next != every.filter(own.wrappedValue.takes) { own.wrappedValue.chosen = next }
    }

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

    /// The levels that are read now.
    private func near(_ style: String) -> ClosedRange<Double> {
        if isSpare ? settings.autoSpare : settings.autoKeys {
            guard isSpare else { return course.range(style) }
            let level = course.pageLevel(SpareStep.allCases.first { !course.isFirm($0.rawValue) } ?? .stage)
            return level - 0.5...level + 0.5
        }
        let (low, high) = isSpare ? (settings.spare.levelLow, settings.spare.levelHigh) : (settings.levelLow, settings.levelHigh)
        return Double(low) / 10...Double(max(low, high)) / 10
    }

    /// The rows with what is left to read under the filters, whatever is chosen.
    private func count() {
        library.reach = settings.handReach
        var filters = reading
        (filters.chosen, filters.others) = (nil, true)
        let fitting = filters.extracts(of: library), seen = course.seen.union(isSpare ? course.reading?.seen ?? [] : [])
        var found: [String: Row] = [:]
        for work in library.works {
            let parts = [work.style, work.composer, work.collection]
            for depth in 0..<3 {
                let id = parts[0...depth].joined(separator: "/")
                found[id, default: Row(id: id, title: parts[depth], depth: depth)].places.insert(work.place)
            }
        }
        for (style, extracts) in fitting {
            let level = near(style)
            for index in extracts {
                let work = library.work(index), unread = !seen.contains(library.id(index)), near = unread && level.contains(library.level(index, sharps: 0))
                for id in [style, "\(style)/\(work.composer)", work.place] {
                    found[id]!.all += 1
                    if unread { found[id]!.unread += 1 }
                    if near { found[id]!.near += 1 }
                }
            }
        }
        if Bank.isThere, !isSpare { found["Exercises"] = Row(id: "Exercises", title: "Bach: BachScholar’s “Sight-Reading & Harmony”", depth: 0, places: [Reading.book]) }
        let order = ["Exercises", "Renaissance", "Baroque", "Classical", "Romantic", "Early modern", "Minimalist and new music", "Ragtime", "Jazz and blues", "Latin", "Gospel", "Soul and funk",
                     "Country", "Pop and rock", "Opera", "Musicals", "Film and TV", "Games", "Electronic", "New age", "Hymns", "Four parts", "Folk"]
        func place(_ row: Row) -> (Int, String) { (order.firstIndex(of: String(row.id.prefix { $0 != "/" })) ?? order.count, row.id) }
        rows = found.values.sorted { place($0) < place($1) }
    }
}
