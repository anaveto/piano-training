import SwiftUI

/// The app's colours: natural and pastel, on the off-white of Henle's pages.
extension ShapeStyle where Self == Color {
    /// Measured on Henle's photos of its open editions: no red or green, b* 4 to 7 (CIELAB), here at the lightness of 96.5.
    static var paper: Color { Color(hex: 0xFBF4E8) }
    /// What stands on it as a group.
    static var card: Color { Color(hex: 0xF1E9DA) }
    /// Empty bars, notes not played yet.
    static var track: Color { Color(hex: 0xDDD4C5) }
    /// Notes that may be left out: to be read, but behind the others.
    static var aside: Color { Color(hex: 0xBBB2A3) }
    /// What can be tapped, filled; its text is black.
    static var button: Color { Color(hex: 0xAECBD9) }
    static var good: Color { Color(hex: 0x5F9C70) }
    static var fair: Color { Color(hex: 0xC78B45) }
    static var bad: Color { Color(hex: 0xC4736A) }
    /// The same three as words: dark enough to be read on the page.
    static var goodText: Color { Color(hex: 0x38704A) }
    static var fairText: Color { Color(hex: 0x8F5F22) }
    static var badText: Color { Color(hex: 0xA04E45) }
    /// Whose turn it is: the app's, soon the user's, the user's.
    static var listen: Color { Color(hex: 0xC9BEE2) }
    static var soon: Color { Color(hex: 0xF0D29C) }
    static var play: Color { Color(hex: 0xA8D3AE) }
    static var on: Color { Color(hex: 0x8DBB98) }
    /// The bars to which the music goes back or over: neither the bar that moves with the beat nor a colour of the notes.
    static var way: Color { Color(hex: 0xF3DDB3) }
    /// Text beside its heading or below it: the system's grey is too light on paper, 3.3 to 1.
    static var reading: Color { Color(hex: 0x605B53) }
}

/// `.foregroundStyle(.secondary)` in the whole app: `reading` in place of the system's grey.
enum Grey { case secondary }

extension View {
    func foregroundStyle(_ grey: Grey) -> some View { foregroundStyle(Color.reading) }
}

extension Text {
    func foregroundStyle(_ grey: Grey) -> Text { foregroundStyle(Color.reading) }
}

extension LabeledContent where Label == Text, Content == Text {
    init(_ name: String, value: String) { self.init { Text(value).foregroundStyle(.secondary) } label: { Text(name) } }
}

/// Rows with a heading above them and words below, both in `reading`. It has the name of SwiftUI's own one, as `Toggle` in Rows.swift has.
struct Section<Rows: View>: View {
    let body: Rows

    init<Content: View>(@ViewBuilder content: () -> Content) where Rows == SwiftUI.Section<EmptyView, Content, EmptyView> { body = SwiftUI.Section(content: content) }
    init<Content: View>(_ title: String, @ViewBuilder content: () -> Content) where Rows == SwiftUI.Section<Read<Text>, Content, EmptyView> { self.init(content: content) { Text(title) } }
    init<Header: View, Content: View>(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) where Rows == SwiftUI.Section<Read<Header>, Content, EmptyView> {
        body = SwiftUI.Section(content: content) { Read(content: header()) }
    }
    init<Content: View, Footer: View>(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) where Rows == SwiftUI.Section<EmptyView, Content, Read<Footer>> {
        body = SwiftUI.Section(content: content, footer: { Read(content: footer()) })
    }
    init<Header: View, Content: View, Footer: View>(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) where Rows == SwiftUI.Section<Read<Header>, Content, Read<Footer>> {
        body = SwiftUI.Section(content: content) { Read(content: header()) } footer: { Read(content: footer()) }
    }
}

struct Read<Content: View>: View {
    let content: Content
    var body: some View { content.foregroundStyle(.secondary) }
}

extension Color {
    init(hex: Int) { self.init(.sRGB, red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}

extension Subject {
    /// Each apart from its neighbours in the bars of a week.
    var color: Color {
        let hex = switch self {
        case .notes: 0x88B8DA
        case .byEar: 0xB981A1
        case .shift: 0xDDB4C6
        case .chords: 0xB69ED4
        case .harmony: 0xAA8C6F
        case .leads: 0xBFC888
        case .theory: 0xC5C8E5
        case .keys: 0xE6B27F
        case .transposing: 0xD9C77E
        case .rhythm: 0xE49690
        case .technique: 0x8FC8BF
        case .fingers: 0xC9B8A8
        case .passages: 0x778CB7
        case .solo: 0x7EA87F
        case .performing: 0xD8A79B
        case .spare: 0xE8CE8F
        case .mistakes: 0xE3D491
        case .rapid: 0x5FA8A8
        case .others: 0xA9CBB4
        }
        return Color(hex: hex)
    }
}

/// The buttons that begin something.
/// In a bar with `.fixedSize()`: iPadOS 27 gives the room to a long title and leaves the button without its word.
struct MainButton: ButtonStyle {
    var side: CGFloat = 16
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.primary.opacity(isEnabled ? 1 : 0.35))
            .padding(.horizontal, side).padding(.vertical, 8).frame(minHeight: 44)
            .background(isEnabled ? Color.button : Color.track.opacity(0.6), in: .rect(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension ButtonStyle where Self == MainButton {
    static var main: MainButton { MainButton() }
}

/// The system's button with a grey ground, 44 points high as a finger needs it: by itself it is lower.
struct TallButton: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) { configuration.label.frame(minHeight: 30) }.buttonStyle(.bordered)
    }
}

extension PrimitiveButtonStyle where Self == TallButton {
    static var tall: TallButton { TallButton() }
}

/// `Form` and `List` on paper.
struct PaperForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { Group { content }.listRowBackground(Color.card) }.scrollContentBackground(.hidden).background { Color.paper.ignoresSafeArea() }
            .toolbarBackground(Color.paper, for: .navigationBar)
            // What the app sets for all its pages does not reach a sheet.
            .toggleStyle(SwitchToggleStyle(tint: .on)).modifier(WordsFit())
    }
}

struct PaperList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        List { Group { content }.listRowBackground(Color.card) }.scrollContentBackground(.hidden).background { Color.paper.ignoresSafeArea() }
            .toolbarBackground(Color.paper, for: .navigationBar)
            .toggleStyle(SwitchToggleStyle(tint: .on)).modifier(WordsFit())
    }
}

extension View {
    /// The ground of a whole page. Held across, iPadOS goes on leaving room for a keyboard of the screen that has gone, and the page ends above it: room is left only while one is there.
    func onPaper() -> some View { modifier(OnPaper()) }
}

private struct OnPaper: ViewModifier {
    func body(content: Content) -> some View {
        content.background(Color.paper).ignoresSafeArea(.keyboard, edges: ScreenKeyboard.shared.isThere ? [] : .bottom)
            // The first one does not reach the lower edge after a keyboard in a sheet.
            .background { Color.paper.ignoresSafeArea() }
            .modifier(WordsFit())
    }
}

/// In a narrow window text grows up to the third of the five large sizes: beyond it one word as "Improvisation" is wider than the window's lines, and breaks.
private struct WordsFit: ViewModifier {
    @State private var isNarrow = false

    func body(content: Content) -> some View {
        content.dynamicTypeSize(...(isNarrow ? .accessibility3 : .accessibility5)).onGeometryChange(for: Bool.self) { $0.size.width < 600 } action: { isNarrow = $0 }
    }
}

extension EnvironmentValues {
    /// Large text in a narrow window: what stands beside words elsewhere stands below them, or they would break.
    var isTight: Bool { horizontalSizeClass == .compact && dynamicTypeSize.isAccessibilitySize }
}

extension View {
    /// The title in the bar, in smaller letters where the bar has no room for it: the system cuts it there.
    func wholeTitle(_ title: String) -> some View {
        navigationTitle(title).navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .principal) { Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader) } }
    }
}

extension DynamicTypeSize {
    /// The words over a line of music grow with the text size as far as this; larger, they would take the room of the music.
    static let mostMarks = DynamicTypeSize.accessibility1
    /// How much larger than usual they are.
    var marks: Double { min(self, Self.mostMarks).share }
    private var share: Double { max(1, UIFontMetrics(forTextStyle: .headline).scaledValue(for: 100, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(self))) / 100) }
}

/// Tiles of one width and one height: as many beside each other as have room for their words, `most` of them at most.
struct Tiles: Layout {
    var most = 3
    private let spacing: CGFloat = 12

    private func grid(_ room: CGFloat?, _ all: Subviews) -> (columns: Int, width: CGFloat, height: CGFloat) {
        let widest = all.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        var room = room ?? .infinity
        if !room.isFinite { room = CGFloat(most) * (widest + spacing) - spacing }
        let columns = max(1, min(most, Int((room + spacing) / (widest + spacing))))
        let width = max(0, (room + spacing) / CGFloat(columns) - spacing)
        return (columns, width, all.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.max() ?? 0)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let own = grid(proposal.width, subviews), rows = (subviews.count + own.columns - 1) / own.columns
        return CGSize(width: CGFloat(own.columns) * (own.width + spacing) - spacing, height: max(0, CGFloat(rows) * (own.height + spacing) - spacing))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let own = grid(bounds.width, subviews)
        for (index, one) in subviews.enumerated() {
            let x = bounds.minX + CGFloat(index % own.columns) * (own.width + spacing), y = bounds.minY + CGFloat(index / own.columns) * (own.height + spacing)
            one.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: own.width, height: own.height))
        }
    }
}

/// Whether a keyboard is on the screen, from the start of the app on.
@MainActor @Observable
final class ScreenKeyboard {
    static let shared = ScreenKeyboard()
    private(set) var isThere = false

    private init() {
        for (name, isThere) in [(UIResponder.keyboardWillShowNotification, true), (UIResponder.keyboardWillHideNotification, false)] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { ScreenKeyboard.shared.isThere = isThere } }
        }
    }
}
