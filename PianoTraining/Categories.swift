import SwiftUI

extension Category {
    var icon: String {
        switch self {
        case .reading: "book"
        case .listening: "ear"
        case .theory: "circle.hexagongrid"
        case .technique: "hand.raised"
        case .music: "scribble.variable"
        case .pieces: "music.note.list"
        }
    }
}

#if !RULES
/// A card for each category, a list of its trainings; as high as it needs to be, in as many columns as the width has room for.
struct CategoryCards: View {
    let courses: Courses, settings: Settings, width: CGFloat
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let count = Category.columns(width, isLarge: type.isAccessibilitySize), all = Category.cards(settings, columns: count)
        HStack(alignment: .top, spacing: 14) {
            ForEach(0..<count, id: \.self) { column in
                VStack(spacing: 14) { ForEach(Category.column(column, of: count, all), id: \.self) { card($0) } }.frame(maxWidth: .infinity)
            }
        }
    }

    private func card(_ category: Category) -> some View {
        let places = category.places(settings)
        return VStack(alignment: .leading, spacing: 0) {
            Label(category.rawValue, systemImage: category.icon).font(.title3.bold()).padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 40).accessibilityAddTraits(.isHeader)
            ForEach(places) { place in
                Divider().padding(.leading, 16)
                NavigationLink { Same(CategoryPage(places: places, courses: courses, place: place)) } label: {
                    HStack {
                        Text(place.title).font(.title3).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        // With the largest text "performances" needs the whole width of a card, or breaks.
                        if !type.isAccessibilitySize { Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary) }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 4).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(place.title)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Else the highest card of a column gives way to the others, with large text.
        .fixedSize(horizontal: false, vertical: true)
        .background(Color.card, in: .rect(cornerRadius: 16))
    }
}
#endif

/// A page that opens from another one. iPadOS hands every open page over again when one of them changes what it offers: its next page, its title, its buttons. Drawn anew for that, the page
/// would offer its own anew too: a circle, in which the app stood still for minutes. So a page that is handed over as the same one stays as it is; what changes on it draws it anew as before.
protocol OpenPage: View, Equatable {
    /// What makes it another page than the one before.
    nonisolated var page: String { get }
}

extension OpenPage {
    nonisolated var page: String { "" }
    nonisolated static func == (one: Self, other: Self) -> Bool { one.page == other.page }
}

/// A page as another one offers it: one reference, the same one as long as the page is the same. How two pages are compared is worked out by iPadOS in the background, when a processor is free;
/// until then it compares their bytes, and a page has other bytes each time it is made. In the circle of that the background got no turn.
struct Same<Page: OpenPage>: View {
    private let given: Given<Page>
    init(_ make: @autoclosure @escaping () -> Page) { given = .one(make) }
    var body: some View { given.make() }
}

@MainActor private final class Given<Page: OpenPage> {
    private let page: Page
    /// Opened again, the page begins anew.
    let make: () -> Page
    private init(_ page: Page, _ make: @escaping () -> Page) { (self.page, self.make) = (page, make) }

    static func one(_ make: @escaping () -> Page) -> Given {
        let page = make(), type = ObjectIdentifier(Page.self), there = Offered.all[type, default: []].filter { $0.one != nil }
        if let same = there.lazy.compactMap({ $0.one as? Given }).first(where: { $0.page == page }) { return same }
        let new = Given(page, make)
        Offered.all[type] = there + [Offered.Weak(one: new)]
        return new
    }
}

/// The pages that are open, or could be opened from one that is; no other page is kept.
@MainActor private enum Offered {
    struct Weak { weak var one: AnyObject? }
    static var all: [ObjectIdentifier: [Weak]] = [:]
}

#if !RULES
/// The page of a training, and at its top the others of its category to move to.
struct CategoryPage: OpenPage {
    @Environment(Player.self) private var player
    @Environment(Statistics.self) private var statistics
    @Environment(\.horizontalSizeClass) private var size
    /// Those of the category.
    let places: [Place]
    let courses: Courses
    @State private var pages: Opened
    private var place: Place { pages.place }
    /// The one it opens with.
    private let first: Place
    nonisolated var page: String { "\(places) \(first)" }
    private var before: Double { pages.before }
    /// Of the page, and of the switch with all its names.
    @State private var width = 0.0
    @State private var wanted = 0.0

    init(places: [Place], courses: Courses, place: Place) {
        (self.places, self.courses, first) = (places, courses, place)
        _pages = State(initialValue: Opened(place))
    }

    private var kind: Switch { .init(places.count, wanted: wanted, width: width, isCompact: size == .compact) }

    var body: some View {
        ZStack {
            // Each place is a page of its own: two sites are one kind of page, and without this the one that is left stayed on the screen and heard the piano (the user, 1 January 2027).
            if let open = pages.open { page(open).id(open) } else {
                Color.paper.onAppear {
                    // A file from another app opens the pieces again.
                    Inbox.shared.isOpen = false
                    pages.turn(statistics)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .top, spacing: 0) {
            Group {
                switch kind {
                case .bar: if let subject = place.subject { WorkMinutes(subject: subject, practice: nil, before: before) }
                case .row: choice.padding(.bottom, 4)
                case .menu: menu.padding(.horizontal, 16).padding(.bottom, 4)
                case .none: EmptyView()
                }
            }
            .frame(maxWidth: .infinity).background(Color.paper)
        }
        .background(alignment: .top) { choice.hidden().onGeometryChange(for: Double.self) { $0.size.width } action: { wanted = $0 } }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        .onPaper()
        .toolbar {
            ToolbarItem(placement: .principal) {
                if kind == .bar { choice } else {
                    VStack(spacing: 0) {
                        if kind != .menu { Text(place.title).font(.headline) }
                        if let subject = place.subject { WorkMinutes(subject: subject, practice: nil, before: before) }
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
    }

    private var choice: some View { Names(names: places.map(\.title), chosen: $pages[among: places]).fixedSize() }

    private var menu: some View {
        Menu {
            Picker("Training", nil, selection: $pages.place) { ForEach(places) { Text($0.title).tag($0) } }.pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 4) {
                Text(place.title).font(.headline).multilineTextAlignment(.center)
                Image(systemName: "chevron.down").font(.footnote.bold())
            }
            .foregroundStyle(Color.primary)
        }
    }

    @ViewBuilder private func page(_ place: Place) -> some View {
        switch place {
        case .training(.notes): EarTrainingView(player, statistics, courses.notes)
        case .training(.byEar): ByEarView(player, statistics, courses.byEar)
        case .training(.shift): QuizView(player, statistics, courses.shift)
        case .training(.theory): QuizView(player, statistics, courses.theory)
        case .training(.mistakes): FindView(player, statistics, courses.mistakes)
        case .training(.rapid): RapidView(player, statistics, courses.rapid)
        case .training(.chords): ChordTrainingView(player, statistics, courses.chords)
        case .training(.harmony): HarmonyView(player, statistics, courses.harmony, leads: courses.leads)
        case .training(.leads): LeadView(player, statistics, courses.leads)
        case .training(.keys): SightSetupView(player, statistics, courses.keys)
        case .training(.spare): SpareView(player, statistics, courses.spare)
        case .training(.transposing): TransposingView(player, statistics, courses.transposing)
        case .training(.others): OthersView(player, statistics, courses.others)
        case .training(.rhythm): RhythmView(player, statistics, courses.rhythm)
        case .training(.technique): TechniqueView(player, statistics, courses.technique, courses.passages)
        case .training(.fingers): FingeringView(player, statistics, courses.fingers)
        case .training(.passages): PiecesView(player, statistics, courses.passages)
        case .training(.solo):
            SoloView(player, statistics, courses.solo).onAppear {
                Songs.arrange([.solo: courses.solo, .chords: courses.chords, .harmony: courses.harmony, .leads: courses.leads, .byEar: courses.byEar], isStrict: false)
            }
        case .training(.performing): PerformView(player, statistics, courses)
        case .site(let site): SiteView(site)
        case .freePlay: FreePlayView()
        case .repertoire: RepertoireView(player: player, statistics: statistics, courses: courses)
        case .performances: PerformancesView(player: player)
        }
    }
}

/// The system's switch, each name as wide as it needs to be: five fit beside each other upright. SwiftUI's own makes all as wide as the longest.
struct Names: UIViewRepresentable {
    let names: [String]
    @Binding var chosen: Int

    /// The view is made once; what a tap changes may be another value by then.
    final class Keeper { var take: (Int) -> Void = { _ in } }
    func makeCoordinator() -> Keeper { Keeper() }

    func makeUIView(context: Context) -> UISegmentedControl {
        let view = UISegmentedControl(items: names)
        view.apportionsSegmentWidthsByContent = true
        view.addAction(UIAction { [weak view, keeper = context.coordinator] _ in if let view { keeper.take(view.selectedSegmentIndex) } }, for: .valueChanged)
        return view
    }

    func updateUIView(_ view: UISegmentedControl, context: Context) {
        context.coordinator.take = { chosen = $0 }
        if view.numberOfSegments != names.count {
            view.removeAllSegments()
            for (index, name) in names.enumerated() { view.insertSegment(withTitle: name, at: index, animated: false) }
        }
        for (index, name) in names.enumerated() where index < view.numberOfSegments && view.titleForSegment(at: index) != name { view.setTitle(name, forSegmentAt: index) }
        view.selectedSegmentIndex = chosen
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISegmentedControl, context: Context) -> CGSize? { uiView.intrinsicContentSize }
}

/// One of a few values beside each other: all of one width, or each as wide as its name where the window has no room for that; a menu where there is none for the names either. None is cut.
struct Segments<Value: Hashable>: View {
    let name: String, values: [Value]
    @Binding var chosen: Value
    let title: (Value) -> String

    init(_ name: String, _ values: [Value], _ chosen: Binding<Value>, _ title: @escaping (Value) -> String) { (self.name, self.values, _chosen, self.title) = (name, values, chosen, title) }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            picker.pickerStyle(.segmented)
            Names(names: values.map(title), chosen: Binding { values.firstIndex(of: chosen) ?? 0 } set: { chosen = values[$0] }).accessibilityLabel(name)
            picker.pickerStyle(.menu)
        }
    }

    private var picker: some View { Picker(name, nil, selection: $chosen) { ForEach(values, id: \.self) { Text(title($0)) } }.labelsHidden() }
}
#endif
