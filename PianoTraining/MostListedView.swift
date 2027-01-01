import SwiftUI

/// The pieces by how many of the exam boards, teaching lists and collections name them: what is played and taught most, level by level.
struct MostListedView: OpenPage {
    let player: Player
    let statistics: Statistics
    let courses: Courses
    /// The user's own level; nothing where it is not known yet.
    let centre: Double?
    nonisolated var page: String { "\(centre ?? 0)" }
    @State private var mine = Repertoire.shared
    @State private var filter = Kept.defaults(PieceList.Most.self, "mostListed", "what you chose for the most listed pieces") ?? PieceList.Most()

    var body: some View {
        let list = mine.list, found = list.most(filter, centre: centre, without: filter.hidesOwn ? Set(mine.all.map(\.id)) : [])
        PaperList {
            Section {
                Menued("Level", "How hard the pieces are to play. “To learn soon”: about two thirds as hard as the hardest that you play, from a level below that to a level above.", [PieceList.Most.own] + list.levels, $filter.level) { $0 == PieceList.Most.own ? centre == nil ? "All" : "To learn soon" : "\($0) to \($0 + 1)" }
                Chosen("Period", nil, ListedPiece.Era.allCases.map(\.rawValue), $filter.eras, none: "All") { ListedPiece.Era(rawValue: $0)!.name }
                Chosen("Kinds of pieces", nil, list.kinds, $filter.kinds, none: "All") { $0.prefix(1).uppercased() + $0.dropFirst() }
                Toggle("Without the pieces on your list", "What you want to play, learn or can play already is left out.", isOn: $filter.hidesOwn)
            }
            Section {
                ForEach(found) { work in
                    NavigationLink { Same(RepertoirePiece(player: player, statistics: statistics, course: courses.passages, id: work.id, isSight: false)) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(work.title)
                                Text([list.composer(work), work.levels, "in \(work.lists ?? 1) list\(work.lists ?? 1 == 1 ? "" : "s")"].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let own = mine[work.id] { Text(own.state.rawValue).font(.body).foregroundStyle(.goodText) } else {
                                Button("Add", systemImage: "plus.circle") { mine.add(work) }.labelStyle(.iconOnly).buttonStyle(.borderless)
                            }
                        }
                    }
                }
                if found.isEmpty { Text("Nothing fits what is chosen here.").foregroundStyle(.secondary) }
            } footer: { Text("Counted in 31 sources: exam boards, teaching lists and graded collections. The most often named come first.") }
        }
        .font(.title3)
        .onPaper()
        .navigationTitle("Most listed pieces")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { log.notice("most listed: level \(filter.level), \(found.count) pieces, first \(found.prefix(3).map(\.id).joined(separator: ", "), privacy: .public)") }
        .onChange(of: filter) { Kept.set(filter, "mostListed") }
    }
}
