import SwiftUI

/// Names that the user gave to tunes: a program took them from the titles of the videos, now and then wrongly.
@MainActor @Observable
final class TuneNames {
    static let shared = TuneNames()
    private var own = UserDefaults.standard.dictionary(forKey: "tuneNames") as? [String: String] ?? [:]

    func title(_ one: Performance) -> String { own[Performances.tune(one.style ?? "", one.piece)] ?? one.piece }
    /// Without a name it has its first one again.
    func rename(_ one: Performance, _ name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        own[Performances.tune(one.style ?? "", one.piece)] = name.isEmpty || name == one.piece ? nil : name
        UserDefaults.standard.set(own, forKey: "tuneNames")
    }
}

/// All that can be laid beside one's own playing, from easy to hard, and the recordings without a score by their tunes.
struct PerformancesView: View {
    let player: Player
    @State private var search = ""
    /// Nothing for the pieces with a score.
    @State private var style: String?
    @State private var piece: String?
    @State private var solo: Performance?
    private let store = Performances.shared

    var body: some View {
        PaperList {
            SwiftUI.Picker("", selection: $style) {
                Text("With a score").tag(String?.none)
                ForEach(store.tunes.keys.sorted(), id: \.self) { Text($0.capitalizedFirst).tag(Optional($0)) }
            }
            .pickerStyle(.segmented)
            if let style { Text("\(style == "classical" ? "The app has no score of these pieces. A" : "The") recording takes the place of the score: learn a passage from it note for note and play it.").foregroundStyle(Color.reading) }
            ForEach(levels, id: \.0) { level, own in
                Section("Level \(level)") { ForEach(own) { one in row(one.title, one.more) { open(one.id) } } }
            }
        }
        .font(.title3)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Title, composer or pianist")
        .navigationTitle("Great performances")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $piece) { id in if let piece = Pieces.shared[id] { SideBySideView(piece, player: player) } }
        .navigationDestination(item: $solo) { solo in if let page = SideBySide(solo) { SideBySideView(page, player: player) } }
    }

    private struct Row: Identifiable { let id: String, title: String, more: String }
    /// The pieces, or the tunes of a style, by level in the order of the file.
    private var levels: [(Int, [Row])] {
        var rows: [Row] = []
        if let style {
            rows = (store.tunes[style] ?? []).compactMap { tune in
                let id = Performances.tune(style, tune), all = store.solos[id] ?? [], title = all.first.map(TuneNames.shared.title) ?? tune
                return fits(title, title == tune ? "" : tune, all) ? Row(id: id, title: title, more: all.map(\.player).joined(separator: ", ")) : nil
            }
        } else {
            var titles: [String: Row] = [:]
            for entry in Pieces.shared.scores?.entries ?? [] { titles[entry.id] = Row(id: entry.id, title: entry.title, more: entry.composer) }
            for shelf in Pieces.shared.shelves { for entry in shelf.entries { let id = shelf.id.lowercased() + "-" + entry.id; titles[id] = Row(id: id, title: entry.title, more: entry.composer) } }
            rows = store.order.compactMap { titles[$0] }.filter { fits($0.title, $0.more, store.all[$0.id] ?? []) }
        }
        return Dictionary(grouping: rows) { Int(store.levels[$0.id] ?? 0) }.sorted { $0.key < $1.key }
    }

    private func fits(_ title: String, _ composer: String, _ all: [Performance]) -> Bool {
        search.isEmpty || (title + " " + composer).localizedStandardContains(search) || all.contains { $0.player.localizedStandardContains(search) }
    }

    private func row(_ title: String, _ more: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { HStack { Text(title).foregroundStyle(.primary); Spacer(); Text(more).foregroundStyle(.secondary).lineLimit(1) }.contentShape(.rect) }.buttonStyle(.plain)
    }

    private func open(_ name: String) {
        if style != nil { return solo = store.solos[name]?.first }
        guard let (entry, shelf) = Performances.score(name) else { return }
        do { piece = try Pieces.shared.open(entry, of: shelf).id } catch { log.error("piece not opened: \(error, privacy: .public)") }
    }
}
