import SwiftUI

/// What a search can lead to: a setting, an entry of a list, or a page.
struct Leaf: Identifiable {
    /// The switch without which a row is not shown.
    struct Needs {
        var place: [String] = []
        let name: String, how: String
        /// Beside what was found.
        var told: String { "with “\(name)” \(how)" }
    }

    let words: Words
    /// Other ways to say it, and the values to choose from.
    let also: [String]
    /// The names of the pages above it.
    var place: [String] = []
    /// The section, where a page has the same name in several.
    var section: String?
    var needs: Needs?
    /// A page: what stands on it, given its own place.
    var open: (@MainActor ([String]) -> AnyView)?
    /// What stands in the list of this page. Some have thousands: only a search asks for them, no page that opens.
    var entries: (@MainActor () -> [Leaf])?

    init(_ words: Words, also: [String] = [], open: (@MainActor ([String]) -> AnyView)? = nil, entries: (@MainActor () -> [Leaf])? = nil) { (self.words, self.also, self.open, self.entries) = (words, also, open, entries) }
    init(_ name: String, also: [String] = []) { self.init(Words(name, nil), also: also) }

    var route: [String] { place + [words.name] }
    /// The place as it is told: the pages and the section.
    var told: [String] { place + [section].compactMap { $0 } }
    /// Where its row is marked with `spot`.
    var key: String { told.dropFirst(place.count).joined() + words.name }
    var id: String { (told + [words.name]).joined(separator: " › ") }
    var findable: Findable { Findable(id: id, name: words.name, about: words.about, place: told, also: also) }

    /// Shown only at another choice on the same page.
    func needing(_ name: String, _ how: String) -> Leaf {
        var node = self
        node.needs = Needs(name: name, how: how)
        return node
    }

    fileprivate func under(_ page: String) -> Leaf {
        var node = self
        node.place.insert(page, at: 0)
        node.needs?.place.insert(page, at: 0)
        return node
    }

    /// The page and its entries, each with its place.
    @MainActor fileprivate var whole: [Leaf] {
        [self] + (entries?() ?? []).map { one in
            var node = one
            node.place = route + one.place
            node.needs = needs ?? one.needs.map { Needs(place: route + $0.place, name: $0.name, how: $0.how) }
            return node
        }
    }
}

/// A part of the settings: what is shown, and what a search finds of it. Menu, pages and search are made from these alone.
@MainActor protocol Part: View {
    var nodes: [Leaf] { get }
    /// Whether anything of it is on the page by now: a section without rows has no title either.
    func isSeen(atStart: Bool) -> Bool
    /// The page at a place, without building the rows of the pages beside it.
    func page(at route: [String], under prefix: [String]) -> (@MainActor ([String]) -> AnyView)?
}

@MainActor extension Part {
    func isSeen(atStart: Bool) -> Bool { true }
    func page(at route: [String], under prefix: [String]) -> (@MainActor ([String]) -> AnyView)? { nil }
}

/// One row with its name and its explanation. `said`: the values to choose from, by their names.
@MainActor protocol Row: Part {
    var words: Words { get }
    var said: [String] { get }
}

@MainActor extension Row {
    var said: [String] { [] }
    var nodes: [Leaf] { [Leaf(words, also: said)] }
    func padding(_ edges: Edge.Set, _ length: CGFloat) -> Changed<some View> { Changed(self, Plain(content: Placed(row: self)).padding(edges, length)) }
    func disabled(_ isOff: Bool) -> Changed<some View> { Changed(self, Plain(content: Placed(row: self)).disabled(isOff), isOff: isOff) }
}

@MainActor extension Part {
    func padding(_ edges: Edge.Set, _ length: CGFloat) -> Changed<some View> { Changed(self, Plain(content: self).padding(edges, length)) }
}

/// Rows that belong together, on one page or on several.
@MainActor protocol Rowed: Part {
    associatedtype Rows: Part
    @Tree var rows: Rows { get }
}

@MainActor extension Rowed {
    typealias Section = Block
    var body: Rows { rows }
    var nodes: [Leaf] { rows.nodes }
    func isSeen(atStart: Bool) -> Bool { rows.isSeen(atStart: atStart) }
    func page(at route: [String], under prefix: [String]) -> (@MainActor ([String]) -> AnyView)? { rows.page(at: route, under: prefix) }
}

/// Only what a search finds compiles here. There is no plain `if`: the rows behind it would be lost to the search. `When` keeps them, `Only` is for what a training does not have at all.
@MainActor @resultBuilder enum Tree {
    static func buildExpression<R: Row>(_ row: R) -> Placed<R> { Placed(row: row) }
    @_disfavoredOverload static func buildExpression<P: Part>(_ part: P) -> P { part }
    static func buildBlock() -> Parts< > { Parts() }
    static func buildBlock<P: Part>(_ part: P) -> P { part }
    @_disfavoredOverload static func buildBlock<each P: Part>(_ part: repeat each P) -> Parts<repeat each P> { Parts(repeat each part) }
    static func buildEither<A: Part, B: Part>(first: A) -> Either<A, B> { .first(first) }
    static func buildEither<A: Part, B: Part>(second: B) -> Either<A, B> { .second(second) }
}

struct Parts<each P: Part>: Part {
    let parts: (repeat each P)

    init(_ part: repeat each P) { parts = (repeat each part) }

    var body: some View { TupleView((repeat each parts)) }
    var nodes: [Leaf] {
        var all: [Leaf] = []
        for part in repeat each parts { all += part.nodes }
        return all
    }
    func isSeen(atStart: Bool) -> Bool {
        for part in repeat each parts { if part.isSeen(atStart: atStart) { return true } }
        return false
    }
    func page(at route: [String], under prefix: [String]) -> (@MainActor ([String]) -> AnyView)? {
        for part in repeat each parts { if let page = part.page(at: route, under: prefix) { return page } }
        return nil
    }
}

enum Either<A: Part, B: Part>: Part {
    case first(A), second(B)

    var body: some View { switch self { case .first(let part): part; case .second(let part): part } }
    var nodes: [Leaf] { switch self { case .first(let part): part.nodes; case .second(let part): part.nodes } }
    func isSeen(atStart: Bool) -> Bool { switch self { case .first(let part): part.isSeen(atStart: atStart); case .second(let part): part.isSeen(atStart: atStart) } }
    func page(at route: [String], under prefix: [String]) -> (@MainActor ([String]) -> AnyView)? {
        switch self { case .first(let part): part.page(at: route, under: prefix); case .second(let part): part.page(at: route, under: prefix) }
    }
}

/// A row that a search can lead to and light up.
struct Placed<R: Row>: Part {
    let row: R

    var body: some View { row.spot(row.words.name) }
    var nodes: [Leaf] { row.nodes }
}

/// Without the ways of a part, so that those of SwiftUI are taken.
private struct Plain<Content: View>: View {
    let content: Content

    var body: some View { content }
}

struct Changed<Shown: View>: Part {
    let part: any Part, nodes: [Leaf], body: Shown
    /// Grey: it stands there, and nothing can be changed by it.
    let isOff: Bool

    fileprivate init(_ part: any Part, _ body: Shown, isOff: Bool = false) { (self.part, nodes, self.body, self.isOff) = (part, part.nodes, body, isOff) }
}

/// A section that says its name to the search, since the same names stand in another one.
struct Titled<Content: Part>: Part {
    let title: String, content: Content

    init(_ title: String, @Tree _ content: () -> Content) { (self.title, self.content) = (title, content()) }

    var body: some View { content.environment(\.section, title) }
    var nodes: [Leaf] {
        content.nodes.map { node in
            var node = node
            if node.place.isEmpty { node.section = title }
            return node
        }
    }
    func isSeen(atStart: Bool) -> Bool { content.isSeen(atStart: atStart) }
    func page(at route: [String], under prefix: [String]) -> (@MainActor ([String]) -> AnyView)? { content.page(at: route, under: prefix) }
}

/// The section of a page of settings; there it is called `Section`.
struct Block<Header: View, Content: Part, Footer: View>: Part {
    @Environment(\.place) private var place
    let header: Header, content: Content, footer: Footer

    init(@Tree _ content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) { (self.header, self.content, self.footer) = (header(), content(), footer()) }
    init(@Tree _ content: () -> Content, @ViewBuilder header: () -> Header) where Footer == EmptyView { self.init(content, header: header) { EmptyView() } }
    init(@Tree _ content: () -> Content, @ViewBuilder footer: () -> Footer) where Header == EmptyView { self.init(content, header: { EmptyView() }, footer: footer) }
    init(@Tree _ content: () -> Content) where Header == EmptyView, Footer == EmptyView { self.init(content, header: { EmptyView() }) { EmptyView() } }
    init(_ title: String, @Tree _ content: () -> Content) where Header == Text, Footer == EmptyView {
        self.init(content, header: { Text(title) }) { EmptyView() }
    }

    #if !RULES
    var body: some View { if isSeen(atStart: place.isEmpty) { SwiftUI.Section { content } header: { header } footer: { footer } } }
    #endif
    var nodes: [Leaf] { content.nodes }
    func isSeen(atStart: Bool) -> Bool { content.isSeen(atStart: atStart) }
    func page(at route: [String], under prefix: [String]) -> (@MainActor ([String]) -> AnyView)? { content.page(at: route, under: prefix) }
}

/// Rows that are shown only while a switch is on. A search finds them all the same and leads to the switch, which stands on the same page.
struct When<Content: Part>: Part {
    let isOn: Bool, name: String, how: String, content: Content

    init(_ isOn: Bool, _ name: String, _ how: String = "on", @Tree _ content: () -> Content) { (self.isOn, self.name, self.how, self.content) = (isOn, name, how, content()) }

    #if !RULES
    var body: some View { if isOn { content } }
    #endif
    var nodes: [Leaf] {
        isOn ? content.nodes : content.nodes.map { $0.needing(name, how) }
    }
    func isSeen(atStart: Bool) -> Bool { isOn && content.isSeen(atStart: atStart) }
    func page(at route: [String], under prefix: [String]) -> (@MainActor ([String]) -> AnyView)? { isOn ? content.page(at: route, under: prefix) : nil }
}

/// Rows that a training has or has not.
struct Only<Content: Part>: Part {
    let isThere: Bool, content: () -> Content

    init(_ isThere: Bool, @Tree _ content: @escaping () -> Content) { (self.isThere, self.content) = (isThere, content) }

    #if !RULES
    var body: some View { if isThere { content() } }
    #endif
    var nodes: [Leaf] { isThere ? content().nodes : [] }
    func isSeen(atStart: Bool) -> Bool { isThere && content().isSeen(atStart: atStart) }
    func page(at route: [String], under prefix: [String]) -> (@MainActor ([String]) -> AnyView)? { isThere ? content().page(at: route, under: prefix) : nil }
}

struct Each<Value, ID: Hashable, Content: Part>: Part {
    let values: [Value], id: KeyPath<Value, ID>, content: (Value) -> Content

    init(_ values: [Value], id: KeyPath<Value, ID>, @Tree _ content: @escaping (Value) -> Content) { (self.values, self.id, self.content) = (values, id, content) }
    init(_ values: [Value], @Tree _ content: @escaping (Value) -> Content) where Value: Identifiable, ID == Value.ID { self.init(values, id: \.id, content) }

    var body: some View { ForEach(values, id: id) { content($0) } }
    var nodes: [Leaf] { values.flatMap { content($0).nodes } }
    func isSeen(atStart: Bool) -> Bool { values.contains { content($0).isSeen(atStart: atStart) } }
    func page(at route: [String], under prefix: [String]) -> (@MainActor ([String]) -> AnyView)? {
        for value in values { if let page = content(value).page(at: route, under: prefix) { return page } }
        return nil
    }
}

/// A row of its own making; it shows its words itself.
struct Setting<Content: View>: Row {
    let words: Words, said: [String], content: Content

    init(_ words: Words, also: [String] = [], @ViewBuilder _ content: () -> Content) { (self.words, said, self.content) = (words, also, content()) }

    var body: some View { content }
}

/// What stands between the settings and is none.
struct Aside<Content: View>: Part {
    let content: Content

    init(@ViewBuilder _ content: () -> Content) { self.content = content() }

    var body: some View { content }
    var nodes: [Leaf] { [] }
}

#if !RULES
/// A page of the settings that opens from the start page of a training.
private struct AlonePage: OpenPage {
    let page: String
    let content: @MainActor () -> AnyView

    var body: some View { content().font(.title3).wholeTitle(page) }
}
#endif

/// The row that leads to a page, with the page: one of settings, or a list with the entries that a search finds in it.
struct Page<Content: Part>: Part {
    @Environment(\.place) private var place
    /// None on a start page: there it opens by itself.
    @Environment(Desk.self) private var desk: Desk?
    let words: Words, detail: String?
    /// What stands on it; none of a list.
    let content: (@MainActor () -> Content)?
    private let open: @MainActor ([String]) -> AnyView, alone: @MainActor () -> AnyView, inside: @MainActor () -> [Leaf], entries: (@MainActor () -> [Leaf])?
    private let innerPage: @MainActor ([String], [String]) -> (@MainActor ([String]) -> AnyView)?

    init(_ name: String, _ about: String?, detail: String? = nil, @Tree _ content: @escaping () -> Content) {
        (words, self.detail, self.content) = (Words(name, about), detail, content)
        open = { place in AnyView(PageView(place: place) { PaperForm { content() } }) }
        alone = { AnyView(PaperForm { content() }) }
        inside = { content().nodes }
        entries = nil
        innerPage = { route, prefix in content().page(at: route, under: prefix) }
    }
    init(_ words: Words, @Tree _ content: @escaping () -> Content) { self.init(words.name, words.about, content) }
    /// `entries` are lit where they have their `spot`. `searches`: the list has a field of its own.
    init<Shown: View>(_ name: String, _ about: String?, detail: String? = nil, searches: Bool = false, entries: @escaping @MainActor () -> [Leaf], @ViewBuilder list: @escaping () -> Shown) where Content == Parts< > {
        (words, self.detail, content) = (Words(name, about), detail, nil)
        open = { place in AnyView(PageView(place: place, searches: !searches, content: list)) }
        alone = { AnyView(list()) }
        inside = { [] }
        self.entries = entries
        innerPage = { _, _ in nil }
    }

    #if !RULES
    var body: some View {
        // The start page of a training offers it, too: only the menu knows its pages by their place.
        Group {
            if desk != nil { NavigationLink(value: place + [words.name]) { Named(Words(words.name, detail ?? words.about), stacked: true) } } else {
                NavigationLink { Same(AlonePage(page: words.name, content: alone)) } label: { LabeledContent { Text(detail ?? "") } label: { Named(words) } }.padding(.vertical, 6)
            }
        }
        .accessibilityLabel(words.name).accessibilityValue(detail ?? "")
    }
    #endif
    var nodes: [Leaf] { [Leaf(words, open: open, entries: entries)] + inside().map { $0.under(words.name) } }
    func page(at route: [String], under prefix: [String]) -> (@MainActor ([String]) -> AnyView)? {
        let own = prefix + [words.name]
        if own == route { return open }
        guard route.starts(with: own) else { return nil }
        return innerPage(route, own)
    }
}

/// Leads to a page that stands elsewhere, where a search finds it once.
struct Elsewhere: Part {
    let name: String, about: String?

    init(_ words: Words) { (name, about) = (words.name, words.about) }

    var body: some View {
        NavigationLink(value: [name]) { Named(Words(name, about), stacked: true) }
        .accessibilityLabel(name)
    }
    var nodes: [Leaf] { [] }
}

extension EnvironmentValues {
    /// The names of the pages down to the one that is shown.
    @Entry var place: [String] = []
    /// The name that `Titled` gives.
    @Entry var section: String?
    /// The row that a search has led to.
    @Entry var light: String?
    /// The same before the page is laid out, for a list that has it folded away.
    @Entry var sought: String?
}

#if !RULES
private struct Spot: ViewModifier {
    @Environment(\.light) private var light
    @Environment(\.section) private var section
    let name: String
    private var key: String { (section ?? "") + name }

    func body(content: Content) -> some View {
        content.background { if light == key { RoundedRectangle(cornerRadius: 8).fill(Color.on.opacity(0.3)).padding(-8) } }.id(key)
    }
}

extension View {
    /// Where a search leads to by this name.
    func spot(_ name: String) -> some View { modifier(Spot(name: name)) }
}
#endif

/// The settings as they are now, read and changed in place.
@MainActor @propertyWrapper struct Stored {
    var wrappedValue: Settings { get { Store.shared.settings } nonmutating set { Store.shared.settings = newValue } }
    var projectedValue: Binding<Settings> {
        @Bindable var store = Store.shared
        return $store.settings
    }
}

// MARK: The menu

/// Which page is open, and what a search leads to.
@MainActor @Observable final class Desk {
    /// The entries of the lists are asked for.
    fileprivate(set) static var isListing = false
    struct Sought: Equatable { let place: [String], name: String }

    var path: [[String]]
    var sought: Sought?
    @ObservationIgnored private let top: SettingsPages
    @ObservationIgnored private(set) var nodes: [Leaf] = []
    private(set) var byID: [String: Leaf] = [:]

    init(_ top: SettingsPages, at page: String?) { (self.top, path) = (top, page.map { [[$0]] } ?? []) }

    /// What a search asks; it is made beside the page.
    private(set) var finder: Finder?
    @ObservationIgnored private var made: [Findable] = []

    /// The names as they are by now, the entries of all lists with them: a search begins.
    func renew() async {
        var nodes: [Leaf] = [], all: [Findable] = [], byID: [String: Leaf] = [:]
        for page in top.pages {
            for leaf in page.whole {
                let own = leaf.findable
                nodes.append(leaf)
                all.append(own)
                if byID[own.id] == nil { byID[own.id] = leaf }
            }
            // One list after the other: between them the page takes what is typed.
            if page.entries != nil { await Task.yield() }
            guard !Task.isCancelled else { return }
        }
        (self.nodes, self.byID) = (nodes, byID)
        guard all != made else { return }
        made = all
        // Most of them are places in an order, and take the longest: what is searched for more comes first.
        for some in [all.filter { $0.place.last != "Order" }, all] {
            let finder = await Task.detached(priority: .userInitiated) { Finder(some) }.value
            guard all == made else { return }
            self.finder = finder
        }
    }

    /// What is found for what is typed. Nothing while the search is made ready.
    func found(_ typed: String) -> [Leaf]? {
        let nodes = byID
        return finder.map { $0.find(typed).compactMap { nodes[$0.id] } }
    }

    /// The row that a search has led to, on its own page alone.
    func sought(on place: [String]) -> String? { sought.flatMap { $0.place == place ? $0.name : nil } }

    /// What was changed holds in all trainings, or in those of the session that goes on below the menu.
    func adopt(_ practice: Practice?) { if let practice { practice.adopt(Store.shared.settings) } else { Courses.shared.adopt(Store.shared.settings) } }

    func view(_ place: [String]) -> AnyView {
        // As the settings are now, so that what stands behind a choice of just before is there too.
        if let open = top.rows.page(at: place, under: []) { return open(place) }
        return AnyView(EmptyView())
    }

    /// To the row itself, to the switch that it needs, or to the page.
    func go(to node: Leaf) {
        // The metronome has its switch on a page of its own.
        let needed = node.needs.map { needs in nodes.filter { $0.words.name == needs.name } } ?? [], turn = needed.first { $0.place == node.needs?.place } ?? needed.first
        let place = turn?.place ?? node.needs?.place ?? (node.open == nil ? node.place : node.route)
        path = place.indices.map { Array(place[...$0]) }
        sought = node.needs.map { Sought(place: place, name: turn?.key ?? $0.name) } ?? (node.open == nil ? Sought(place: place, name: node.key) : nil)
    }
}

#if !RULES
/// All settings of the app, the same wherever it opens; `subject` or `page`: where it opens.
struct SettingsMenu: View {
    @Environment(Midi.self) private var midi
    @Environment(Player.self) private var player
    @Environment(Statistics.self) private var statistics
    var subject: Subject?
    var page: String?
    /// The session that goes on below it: it steers its trainings by itself.
    var practice: Practice?

    var body: some View { Opened(Desk(SettingsPages(midi: midi, player: player, statistics: statistics), at: page ?? subject?.title), top: SettingsPages(midi: midi, player: player, statistics: statistics), practice: practice) }

    private struct Opened: View {
        @Environment(\.dismiss) private var dismiss
        @State private var desk: Desk
        let top: SettingsPages, practice: Practice?

        init(_ desk: Desk, top: SettingsPages, practice: Practice?) { (_desk, self.top, self.practice) = (State(initialValue: desk), top, practice) }

        var body: some View {
            NavigationStack(path: $desk.path) {
                PageView(place: []) { PaperForm { top } }
                    .navigationDestination(for: [String].self) { desk.view($0) }
            }
            .environment(desk)
            .environment(\.close) { dismiss() }
            .presentationSizing(.page)
            // A number that is held down changes many times a second; the trainings follow once it rests.
            .task(id: Store.shared.settings) {
                try? await Task.sleep(for: .milliseconds(200))
                if !Task.isCancelled { desk.adopt(practice) }
            }
            .onDisappear { desk.adopt(practice) }
        }
    }
}
#endif

extension EnvironmentValues { @Entry var close: @MainActor () -> Void = {} }

/// One page of the menu with the search over all settings.
struct PageView<Content: View>: View {
    @Environment(Desk.self) private var desk
    @Environment(\.close) private var close
    let place: [String]
    var searches = true
    @ViewBuilder let content: () -> Content
    @State private var typed = ""
    @State private var light: String?
    @State private var isSearching = false

    #if !RULES
    var body: some View {
        ScrollViewReader { scroll in
            if searches {
                Group { if typed.isEmpty { content() } else { results } }
                    .searchable(text: $typed, isPresented: $isSearching, placement: .navigationBarDrawer(displayMode: .always), prompt: "All settings")
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .background {
                        // Not while a line of the settings waits for a key, which leaves nobody listening when it has one: a `keyboardShortcut` is not heard then.
                        KeystrokeKeys(isOn: Listening.shared.typing == nil && !isSearching, all: Dictionary(Store.shared.settings[typing: .search].map { ($0, .search) }) { first, _ in first }) { _ in isSearching = true }
                            .frame(width: 0, height: 0).accessibilityHidden(true)
                    }
                    .modifier(Led(place: place, light: $light, scroll: scroll))
            } else { content().modifier(Led(place: place, light: $light, scroll: scroll)) }
        }
        .environment(\.light, light).environment(\.place, place).environment(\.sought, desk.sought(on: place))
        .font(.title3)
        .wholeTitle(place.last ?? "Settings")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { close() } } }
        .task(id: typed.isEmpty) { if !typed.isEmpty { await desk.renew() } }
    }

    @ViewBuilder private var results: some View {
        let ready = desk.found(typed), found = ready ?? []
        PaperList {
            if ready == nil { ProgressView() } else if found.isEmpty { Text("Nothing found for “\(typed)”.").foregroundStyle(.secondary) }
            ForEach(found) { node in
                Button {
                    // The search ends with it: one that only loses the keyboard takes the first tap on the page for its end.
                    (typed, isSearching) = ("", false)
                    desk.go(to: node)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(node.words.name)
                        if !node.told.isEmpty { Text(node.told.joined(separator: " › ")).font(.callout).foregroundStyle(.secondary) }
                        if let needs = node.needs { Text(needs.told).font(.callout).foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .foregroundStyle(.primary)
            }
        }
    }
    #endif
}

#if !RULES
/// Scrolls to what was sought and lights it up for a moment.
private struct Led: ViewModifier {
    @Environment(Desk.self) private var desk
    let place: [String]
    @Binding var light: String?
    let scroll: ScrollViewProxy

    func body(content: Content) -> some View {
        content.task(id: desk.sought) {
            guard let sought = desk.sought, desk.sought(on: place) != nil else { return }
            // The page comes in first; before that it has no rows to scroll to.
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            withAnimation(Store.shared.settings.moving) { scroll.scrollTo(sought.name, anchor: .center) }
            light = sought.name
            try? await Task.sleep(for: .seconds(2))
            withAnimation(Store.shared.settings.moving) { light = nil }
            if desk.sought == sought { desk.sought = nil }
        }
    }
}
#endif

/// On the start page of a training only: what the menu has elsewhere, among the shared settings or in the rows behind the gear, and what says how far it has come.
struct OnStart<Content: View>: Part {
    @Environment(\.place) private var place
    let content: Content

    init(@ViewBuilder _ content: () -> Content) { self.content = content() }

    #if !RULES
    var body: some View { if place.isEmpty { content } }
    #endif
    var nodes: [Leaf] { [] }
    func isSeen(atStart: Bool) -> Bool { atStart }
}

extension [Leaf] {
    /// Several may have one name; the search leads to the first.
    var once: [Leaf] {
        var seen: Set<String> = []
        return filter { seen.insert($0.words.name).inserted }
    }
}

// MARK: The list for the checks

extension SettingsPages {
    /// Without the entries of the lists.
    fileprivate var pages: [Leaf] {
        Desk.isListing = true
        defer { Desk.isListing = false }
        return nodes
    }
    /// With them.
    var all: [Leaf] { pages.flatMap(\.whole) }

    /// Every setting with its place, as JSON.
    func write(to file: URL) {
        struct Line: Encodable { let id: String, name: String, about: String?, place: [String], also: [String], condition: String? }
        func timed<Value>(_ name: String, _ make: () -> Value) -> Value {
            let start = Date.now, made = make()
            print("\(name): \(Int(Date.now.timeIntervalSince(start) * 1000)) ms")
            return made
        }
        _ = timed("the trainings read") { Courses.shared }
        _ = timed("the music read") { (Library.shared.works.count, LeadBook.shared.tunes.count, PieceList.isThere) }
        _ = timed("the pages alone") { self.nodes }
        _ = timed("the pages alone, again") { self.nodes }
        _ = timed("with all entries, the first time") { all }
        let nodes = timed("with all entries, again") { all }
        timed("a change taken over by all trainings") { Courses.shared.adopt(settings) }
        let lines = nodes.map { Line(id: $0.id, name: $0.words.name, about: $0.words.about, place: $0.told, also: $0.also, condition: $0.needs.map { "\($0.name) \($0.how)" }) }, coder = JSONEncoder()
        coder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        do { try coder.encode(lines).write(to: file) } catch { log.error("settings not listed: \(error, privacy: .public)") }
    }
}
