import SwiftUI

/// All that can be laid beside one's own playing, from easy to hard, and the jazz recordings by their tunes.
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
            if let style {
                Section { ForEach(tunes(style), id: \.self) { tune in let all = own(style, tune); row(tune, all.map(\.player).joined(separator: ", ")) { solo = all.first } } } footer: { Text("From easy to hard. The recording takes the place of the score: learn a passage from it note for note and play it.") }
            } else {
                ForEach(levels, id: \.0) { level, own in
                    Section("Level \(level)") { ForEach(own) { one in row(one.title, one.composer) { open(one.id) } } }
                }
            }
        }
        .font(.title3)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Title, composer or pianist")
        .navigationTitle("Great performances")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $piece) { id in if let piece = Pieces.shared[id] { SideBySideView(piece, player: player) } }
        .navigationDestination(item: $solo) { solo in if let page = SideBySide(solo) { SideBySideView(page, player: player) } }
    }

    private func own(_ style: String, _ tune: String) -> [Performance] { store.solos[Performances.tune(style, tune)] ?? [] }
    private func tunes(_ style: String) -> [String] { (store.tunes[style] ?? []).filter { fits($0, "", own(style, $0)) } }

    private struct Row: Identifiable { let id: String, title: String, composer: String }
    /// The pieces by level, in the order of the file.
    private var levels: [(Int, [Row])] {
        var titles: [String: Row] = [:]
        for entry in Pieces.shared.scores?.entries ?? [] { titles[entry.id] = Row(id: entry.id, title: entry.title, composer: entry.composer) }
        for shelf in Pieces.shared.shelves { for entry in shelf.entries { let id = shelf.id.lowercased() + "-" + entry.id; titles[id] = Row(id: id, title: entry.title, composer: entry.composer) } }
        let own = store.order.compactMap { titles[$0] }.filter { fits($0.title, $0.composer, store.all[$0.id] ?? []) }
        return Dictionary(grouping: own) { Int(store.levels[$0.id] ?? 0) }.sorted { $0.key < $1.key }
    }

    private func fits(_ title: String, _ composer: String, _ all: [Performance]) -> Bool {
        search.isEmpty || (title + " " + composer).localizedStandardContains(search) || all.contains { $0.player.localizedStandardContains(search) }
    }

    private func row(_ title: String, _ more: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { HStack { Text(title).foregroundStyle(.primary); Spacer(); Text(more).foregroundStyle(.secondary).lineLimit(1) }.contentShape(.rect) }.buttonStyle(.plain)
    }

    private func open(_ name: String) {
        guard let (entry, shelf) = Performances.score(name) else { return }
        do { piece = try Pieces.shared.open(entry, of: shelf).id } catch { log.error("piece not opened: \(error, privacy: .public)") }
    }
}
