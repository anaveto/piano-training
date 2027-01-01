import SwiftUI

/// What a line on a card of the home screen opens: a training, or what is none, free play and the list of pieces.
enum Place: Hashable, Identifiable {
    case training(Subject), freePlay, repertoire

    var id: String { switch self { case .training(let subject): subject.rawValue; case .freePlay: "freePlay"; case .repertoire: "repertoire" } }
    var title: String { switch self { case .training(let subject): subject.title; case .freePlay: "Free play"; case .repertoire: "Repertoire" } }
    var subject: Subject? { if case .training(let subject) = self { subject } else { nil } }
}

extension Category {
    var places: [Place] { among(Subject.there).map(Place.training) + (self == .music ? [.freePlay] : self == .pieces && PieceList.isThere ? [.repertoire] : []) }

    /// Without those that were switched off.
    func places(_ settings: Settings) -> [Place] { places.filter { !settings.hidden.contains($0.id) } }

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

/// A card for each category, a list of its trainings; as high as it needs to be, in as many columns as the width has room for.
struct CategoryCards: View {
    let courses: Courses, settings: Settings, width: CGFloat
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let count = type.isAccessibilitySize ? (width < 700 ? 1 : 2) : width < 360 ? 1 : width < 800 ? 2 : 3
        // Of three columns each is nearly as high as the others when Pieces stands under the shorter card.
        let all = (count == 3 ? [.reading, .listening, .theory, .technique, .pieces, .music] : Category.allCases).filter { !$0.places(settings).isEmpty }
        HStack(alignment: .top, spacing: 14) {
            ForEach(0..<count, id: \.self) { column in
                VStack(spacing: 14) { ForEach(Array(stride(from: column, to: all.count, by: count)), id: \.self) { card(all[$0]) } }.frame(maxWidth: .infinity)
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
                        Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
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

/// The page of a training, and at its top the others of its category to move to.
struct CategoryPage: OpenPage {
    @Environment(Player.self) private var player
    @Environment(Statistics.self) private var statistics
    @Environment(\.horizontalSizeClass) private var size
    /// Those of the category.
    let places: [Place]
    let courses: Courses
    @State private var place: Place
    /// The one it opens with.
    private let first: Place
    nonisolated var page: String { "\(places) \(first)" }
    /// The one whose page stands there. None on the way from one to another: the work of the one that is left has stopped before the next one begins.
    @State private var open: Place?
    /// Seconds of the training today, before its page opened.
    @State private var before = 0.0
    /// Of the page, and of the switch with all its names.
    @State private var width = 0.0
    @State private var wanted = 0.0

    /// Where the switch stands: in the bar between its buttons, in a row of its own below it, or there folded into a menu: between the buttons of a narrow window it has no room. One training alone has none.
    private enum Kind { case none, bar, row, menu }

    init(places: [Place], courses: Courses, place: Place) {
        (self.places, self.courses, first) = (places, courses, place)
        _place = State(initialValue: place)
    }

    private var kind: Kind {
        places.count < 2 ? .none : size == .compact || wanted > width - 32 ? .menu : wanted > width - 420 ? .row : .bar
    }

    var body: some View {
        ZStack {
            if let open { page(open) } else {
                Color.paper.onAppear {
                    if let subject = place.subject { before = statistics.today(subject) }
                    // A file from another app opens the pieces again.
                    Inbox.shared.isOpen = false
                    open = place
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
        .onChange(of: place) { open = nil }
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

    private var choice: some View { Names(names: places.map(\.title), chosen: Binding { places.firstIndex(of: place) ?? 0 } set: { place = places[$0] }).fixedSize() }

    private var menu: some View {
        Menu {
            Picker("Training", nil, selection: $place) { ForEach(places) { Text($0.title).tag($0) } }.pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 4) {
                Text(place.title).font(.headline)
                Image(systemName: "chevron.down").font(.footnote.bold())
            }
            .foregroundStyle(Color.primary)
        }
    }

    @ViewBuilder private func page(_ place: Place) -> some View {
        switch place {
        case .training(.notes): EarTrainingView(player, statistics, courses.notes)
        case .training(.byEar): ByEarView(player, statistics, courses.byEar)
        case .training(.theory): QuizView(player, statistics, courses.theory)
        case .training(.chords): ChordTrainingView(player, statistics, courses.chords)
        case .training(.harmony): HarmonyView(player, statistics, courses.harmony)
        case .training(.leads): LeadView(player, statistics, courses.leads)
        case .training(.keys): SightSetupView(player, statistics, courses.keys)
        case .training(.transposing): TransposingView(player, statistics, courses.transposing)
        case .training(.rhythm): RhythmView(player, statistics, courses.rhythm)
        case .training(.technique): TechniqueView(player, statistics, courses.technique, courses.passages)
        case .training(.passages): PiecesView(player, statistics, courses.passages)
        case .training(.solo): SoloView(player, statistics, courses.solo)
        case .freePlay: FreePlayView()
        case .repertoire: RepertoireView(player: player, statistics: statistics, courses: courses)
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
