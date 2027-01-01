import SwiftUI

/// "What to read": styles, composers and collections, each on, partly on or off, and filters across all of them. Leaving notes out has a choice of its own.
struct ReadingView: OpenPage {
    /// The styles with their composers and collections, the kinds, the metres and what is hard.
    static var nodes: [Leaf] {
        let works = Library.shared.works + (Library.hasWholes ? Library.wholes.works : []), styles = Set(works.map(\.style))
        return ([everything, evenly].map { Leaf($0) } + styles.sorted().map { Leaf(Reading.title($0), also: ["Styles"]) } + Set(works.flatMap { [$0.composer, $0.collection] }).subtracting(styles).sorted().map { Leaf($0) }
            + (Set(works.map(\.kind)).sorted() + metres + Library.difficulties).map { Leaf($0) } + [Leaf(reach, also: reaches.sorted { $0.key < $1.key }.map(\.value))]).once
    }
    private static let everything = Words("Everything", "All styles, also those of later versions. The pieces of composers whom no list knows, “Other pieces”, have a tick of their own. Off: only the styles ticked below."), evenly = Words("Each style as often as the others", "Off: a style with more music comes more often.")
    private static let reach = Words("Reach of one hand", "The widest chord that you have to strike with one hand. Music with a wider one does not come, unless it is rolled. The same in every training with real music.")
    private static let reaches = [12: "Octave", 14: "Ninth", 16: "Tenth", 17: "Eleventh", 19: "Twelfth"]
    private static let metres = ["2/4", "3/4", "4/4", "2/2", "3/8", "6/8", "9/8", "12/8", Reading.changing]

    @Environment(\.sought) private var sought
    @Binding var settings: Settings
    let course: Course
    @State private var name = ""
    @State private var asksName = false
    @State private var leaving: String?

    private let library = Library.shared
    @State private var rows = ReadingRows()

    private var isSpare: Bool { course.subject == .spare }
    private var isWhole: Bool { settings.readsWhole && !isSpare }
    private var own: Binding<Reading> { isSpare ? $settings.spare.reading : $settings.reading }
    private var reading: Reading { own.wrappedValue }

    #if !RULES
    var body: some View {
        PaperList {
            Section {
                Toggle(Self.everything, isOn: Binding { reading.chosen == nil } set: { own.wrappedValue.chosen = $0 ? nil : [] }).spot(Self.everything.name)
                Toggle(Self.evenly, isOn: Binding { !reading.byAmount } set: { own.wrappedValue.byAmount = !$0 }).spot(Self.evenly.name)
            } footer: {
                Text("Each \(isWhole ? "piece" : "extract") comes in every key, or in the keys that you chose. The numbers are the \(isWhole ? "whole pieces" : "extracts") that you have not read yet, and how many of them are near your level.")
            }
            Section("Styles") {
                ForEach(rows.shown) { row in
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
            rows.unfold(sought)
        }
        .onChange(of: reading) { count() }
        .onChange(of: settings.handReach) { count() }
        .alert("Name of the selection", isPresented: $asksName) {
            TextField("Name", text: $name)
            Button("Save") {
                settings.keep(reading, as: name)
                name = ""
            }
            Button("Cancel", role: .cancel) { name = "" }
        }
    }

    private func line(_ row: ReadingRows.Row) -> some View {
        let state = rows.state(row, reading)
        return HStack(spacing: 16) {
            Button { own.wrappedValue = rows.turned(row, reading) } label: {
                Image(systemName: state == .off ? "circle" : state == .partly ? "minus.circle.fill" : "checkmark.circle.fill").font(.title2)
                    .foregroundStyle(state == .off ? Color.reading : Color.accentColor)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.title)
            .accessibilityValue(state.rawValue)
            Button {
                if row.opens { withAnimation(Store.shared.settings.moving) { rows.open.formSymmetricDifference([row.id]) } } else { own.wrappedValue = rows.turned(row, reading) }
            } label: {
                HStack {
                    Text(row.title)
                    if row.opens { UnfoldSign(isOpen: rows.open.contains(row.id)) }
                    Spacer()
                    if let left = row.left {
                        Text(left).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.title)
            .accessibilityValue(row.opens ? rows.open.contains(row.id) ? "expanded" : "collapsed" : "")
            Button("Only this") { own.wrappedValue.chosen = row.places }.buttonStyle(.tall).accessibilityLabel("Only \(row.title)")
        }
        .padding(.leading, CGFloat(row.depth) * 36)
        .padding(.vertical, 4)
    }

    private func chips(_ title: String, _ about: String?, _ all: [String], _ chosen: Binding<Set<String>>) -> some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: 8) {
                ForEach(all, id: \.self) { name in
                    Chip(title: name, on: chosen.wrappedValue.contains(name)) { chosen.wrappedValue.formSymmetricDifference([name]) }.spot(name)
                }
            }
            .padding(.vertical, 6)
        } header: { Text(title) } footer: { Text(Reading.foot(about, chosen.wrappedValue)) }
    }
    #endif

    private func count() { rows.count(settings, course, library, Library.hasWholes ? .wholes : nil, hasBook: Bank.isThere) }
}
