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
struct PerformancesView: OpenPage {
    let player: Player
    @State private var search = ""
    /// Nothing for the pieces with a score.
    @State private var style: String?
    @State private var piece: String?
    @State private var solo: Performance?
    @State private var adds = false
    @State private var recordings = Recordings.shared
    @State private var leaving: String?
    @State private var showsSettings = false
    private let store = Performances.shared

    var body: some View {
        PaperList {
            Picker("Kind of music", nil, selection: $style) {
                Text("With a score").tag(String?.none)
                ForEach(store.tunes.keys.sorted(), id: \.self) { Text($0.capitalizedFirst).tag(Optional($0)) }
                if NoteWriter.isThere { Text("My recordings").tag(Optional(Recordings.style)) }
            }
            .pickerStyle(.segmented).labelsHidden()
            if let style, style != Recordings.style { Text("\(style == "classical" ? "The app has no score of these pieces. A" : "The") recording takes the place of the score: learn a passage from it note for note and play it.").foregroundStyle(Color.reading) }
            if style == Recordings.style {
                Section {
                    ForEach(recordings.all.reversed()) { one in
                        row(one.title, one.player) { open(one) }.deletes(one.title, one.hasNotes ? "The app keeps no other copy of its notes." : "It can be found on YouTube again.", id: one.id, leaving: $leaving) { recordings.delete(one.id) }
                    }
                    Button("Add a recording", systemImage: "plus") { adds = true }
                }
            }
            ForEach(levels, id: \.0) { level, own in
                Section("Level \(level)") { ForEach(own) { one in row(one.title, one.more) { open(one.id) } } }
            }
        }
        .font(.title3)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Title, composer or pianist")
        .sheet(isPresented: $adds) { RecordingView(piece: nil, title: "", ground: nil, player: player) { solo = $0.performance } }
        .navigationTitle("Great performances")
        .navigationBarTitleDisplayMode(.inline)
        // It has nothing of its own to set: the whole menu opens, as from the first page.
        .toolbar { SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsMenu() }
        .navigationDestination(item: $piece) { Same(BesidePage(piece: $0, player: player)) }
        .navigationDestination(item: $solo) { Same(BesidePage(solo: $0, player: player)) }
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
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                Text(more).foregroundStyle(.secondary).lineLimit(1)
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func open(_ name: String) {
        if style != nil { solo = store.solos[name]?.first } else { openPiece(name) }
    }

    private func open(_ own: Recordings.Own) {
        guard let name = own.piece else { return solo = own.performance }
        if Pieces.shared[name] != nil { piece = name } else { openPiece(name) }
    }

    private func openPiece(_ name: String) {
        guard let (entry, shelf) = Performances.score(name) else { return }
        do { piece = try Pieces.shared.open(entry, of: shelf).id } catch { log.error("piece not opened: \(error, privacy: .public)") }
    }
}
