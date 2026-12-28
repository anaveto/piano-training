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
        let all = ids.map { id in (id: id, title: mine.list[id]?.title ?? mine[id]?.title ?? id, by: mine.list[id].map(mine.list.composer) ?? "") }.sorted { ($0.by, $0.title) < ($1.by, $1.title) }
        if !all.isEmpty {
            Section(name) {
                ForEach(all, id: \.id) { one in
                    NavigationLink { RepertoirePiece(player: player, statistics: statistics, course: course, id: one.id) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(one.title)
                                Text([one.by, mine.list[one.id]?.levels ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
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
