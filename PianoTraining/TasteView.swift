import SwiftUI

/// Words one after the other, on as many lines as they need.
struct Flow: Layout {
    /// `lines`: between two lines, where that is another one.
    var gap: CGFloat = 8, lines: CGFloat?
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(proposal.width ?? .infinity, subviews).size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, place(bounds.width, subviews).points) { view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: proposed(view, bounds.width)) }
    }
    /// One that is wider than a whole row gets the width of the row, and its words go on in the next line.
    private func proposed(_ view: LayoutSubview, _ width: CGFloat) -> ProposedViewSize { view.sizeThatFits(.unspecified).width > width ? .init(width: width, height: nil) : .unspecified }
    private func place(_ width: CGFloat, _ views: Subviews) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in views {
            let size = view.sizeThatFits(proposed(view, width))
            if x > 0, x + size.width > width { (x, y, row) = (0, y + row + (lines ?? gap), 0) }
            points.append(CGPoint(x: x, y: y))
            (x, row, widest) = (x + size.width + gap, max(row, size.height), max(widest, x + size.width))
        }
        return (points, CGSize(width: widest, height: y + row))
    }
}

/// A tag, lightly green when it is liked and lightly red when it is not; a sign says the same without the colour.
struct TagMark: View {
    let name: String, likes: Bool?
    var body: some View {
        HStack(spacing: 4) {
            if let likes { Image(systemName: likes ? "hand.thumbsup" : "hand.thumbsdown").imageScale(.small) }
            Text(name)
        }
        .font(.callout)
        .foregroundStyle(likes == nil ? Color.primary : likes! ? .goodText : .badText)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background((likes == nil ? Color.track : likes! ? .good : .bad).opacity(likes == nil ? 0.5 : 0.2), in: .capsule)
        .accessibilityElement()
        .accessibilityLabel(name + (likes.map { $0 ? ", liked" : ", not liked" } ?? ""))
    }
}

/// How a piece was liked, and why.
struct RatingSection: View {
    let work: ListedPiece
    @State private var mine = Repertoire.shared

    var body: some View {
        let rating = mine.ratings[work.id]
        Section {
            HStack(spacing: 4) {
                Text("Your rating")
                Spacer()
                ForEach(1...5, id: \.self) { star in
                    Button { rate(star) } label: { Image(systemName: star <= rating?.stars ?? 0 ? "star.fill" : "star").font(.title2).foregroundStyle(star <= rating?.stars ?? 0 ? Color.fair : .secondary).frame(width: 40, height: 40).contentShape(.rect) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(star) star\(star == 1 ? "" : "s")").accessibilityAddTraits(star == rating?.stars ? .isSelected : [])
                }
            }
            if let rating {
                Flow {
                    ForEach(mine.list.tags(of: work)) { tag in
                        let sign = rating.reasons[tag.id]
                        Button { turn(tag, rating) } label: { TagMark(name: tag.name, likes: sign.map { $0 > 0 }) }.buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
            }
        } footer: {
            if rating != nil { Text("Tap what it was about: once for the one, twice for the other, a third time takes it away. Next pieces follows it.") }
        }
    }

    /// The same star again takes the rating away.
    private func rate(_ stars: Int) {
        guard var rating = mine.ratings[work.id] else { return mine.rate(work.id, Rating(stars: stars)) }
        guard rating.stars != stars else { return mine.rate(work.id, nil) }
        (rating.stars, rating.day) = (stars, .now)
        mine.rate(work.id, rating)
    }

    /// The first tap goes with the stars: below three it is what was not liked.
    private func turn(_ tag: PieceTag, _ rating: Rating) {
        var rating = rating
        let first = rating.stars < 3 ? -1 : 1
        rating.reasons[tag.id] = rating.reasons[tag.id] == nil ? first : rating.reasons[tag.id] == first ? -first : nil
        rating.day = .now
        mine.rate(work.id, rating)
    }
}

/// What the suggestions make of the ratings: on or off, how much, and each tag by hand.
struct TasteView: View {
    @State private var mine = Repertoire.shared
    @State private var learned: [PieceTag: Double] = [:]
    @State private var adds = false

    var body: some View {
        let known = Set(learned.filter { abs($0.value) >= Taste.clear }.keys).union(mine.taste.choices.keys.compactMap(PieceTag.init(id:)))
        PaperList {
            Section {
                TasteRows()
            } footer: { Text("Next pieces stays with what needs work. What you rate badly still comes when it is needed, with its reason in red.") }
            Section {
                ForEach(known.sorted { ($0.group.rawValue, $0.name) < ($1.group.rawValue, $1.name) }) { tag in row(tag) }
                if known.isEmpty { Text("No ratings yet. Rate a piece on its page, or set a word by hand.").foregroundStyle(.secondary) }
                Button("Set another word", systemImage: "plus.circle") { adds = true }
            } header: { Text("Likes and dislikes") } footer: { Text("“By your ratings” follows what you rated. “Never” and “Not for now” leave such pieces out of Next pieces, also when the ratings are switched off.") }
            if !mine.ratings.isEmpty {
                Section("Rated pieces") {
                    ForEach(mine.ratings.sorted { $0.value.day > $1.value.day }, id: \.key) { id, rating in
                        LabeledContent(mine.list[id]?.title ?? mine[id]?.title ?? id) { Text(String(repeating: "★", count: rating.stars)).foregroundStyle(Color.fair).accessibilityLabel("\(rating.stars) stars") }
                            .swipeActions { Button("Take the rating away", role: .destructive) { mine.rate(id, nil); learn() } }
                    }
                }
            }
        }
        .font(.title3)
        .onPaper()
        .navigationTitle("Your taste")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { learn() }
        .sheet(isPresented: $adds) { AllTags() }
    }

    private func learn() { learned = Taste.learned(mine.ratings, mine.list) }

    private func row(_ tag: PieceTag) -> some View {
        TagMenu(tag: tag) {
            let choice = mine.taste.choices[tag.id], likes: Bool? = choice == .like ? true : choice == .dislike ? false : choice?.hides ?? false ? nil : learned[tag].flatMap { abs($0) >= Taste.clear ? $0 > 0 : nil }
            TagMark(name: tag.name, likes: likes)
        }
    }
}

struct TasteRows: Rowed {
    var rows: some Part {
        @Bindable var mine = Repertoire.shared
        Toggle("Follow your ratings", "Among the pieces that train what needs work, those come first that are like the ones you rated well. Off: your ratings are kept and change nothing.", isOn: $mine.taste.isOn)
        Menued("How much they count", "A little: your ratings decide between pieces that train nearly the same. Much: a piece that you would like can come before one that trains somewhat more.", Taste.Weight.allCases, $mine.taste.weight, \.rawValue).disabled(!mine.taste.isOn)
    }
}

/// What a tag counts for: a tap anywhere in the row.
private struct TagMenu<Name: View>: View {
    let tag: PieceTag
    @ViewBuilder let name: Name
    @State private var mine = Repertoire.shared

    var body: some View {
        Menu {
            Button("By your ratings") { mine.taste.choices[tag.id] = nil }
            ForEach([Taste.Choice.like, .dislike, .paused], id: \.self) { choice in Button(choice.rawValue) { mine.taste.choices[tag.id] = choice } }
            Button(Taste.Choice.never.rawValue, role: .destructive) { mine.taste.choices[tag.id] = .never }
        } label: {
            HStack { name.foregroundStyle(Color.primary); Spacer(); Text(said) }.contentShape(.rect)
        }
        .accessibilityLabel("\(tag.name): \(said)")
    }

    private var said: String { mine.taste.choices[tag.id]?.rawValue ?? "By your ratings" }
}

/// Every tag, and the composers of the user's pieces.
private struct AllTags: View {
    @Environment(\.dismiss) private var dismiss
    @State private var mine = Repertoire.shared

    var body: some View {
        let all = Dictionary(grouping: mine.list.allTags, by: \.group), composers = Set(mine.all.map(\.composer) + mine.ratings.keys.compactMap { mine.list[$0].map(mine.list.composer) }).filter { !$0.isEmpty }.sorted().map { PieceTag(.composer, $0) }
        NavigationStack {
            PaperList {
                ForEach(PieceTag.Group.allCases, id: \.self) { group in
                    let tags = group == .composer ? composers : all[group] ?? []
                    if !tags.isEmpty { Section(group.rawValue) { ForEach(tags) { tag in TagMenu(tag: tag) { Text(tag.name) } } } }
                }
            }
            .font(.title3)
            .onPaper()
            .navigationTitle("Words")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationSizing(.page)
    }
}
