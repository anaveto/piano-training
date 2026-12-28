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
    static var goodText: Color { Color(hex: 0x3F7A51) }
    static var fairText: Color { Color(hex: 0x8F5F22) }
    static var badText: Color { Color(hex: 0xA04E45) }
    static var on: Color { Color(hex: 0x8DBB98) }
    /// Long text that is to be read, beside its heading: the system's grey is too light for that on paper.
    static var reading: Color { Color(hex: 0x6B665D) }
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
        case .chords: 0xB69ED4
        case .harmony: 0xAA8C6F
        case .leads: 0xBFC888
        case .theory: 0xC5C8E5
        case .keys: 0xE6B27F
        case .rhythm: 0xE49690
        case .technique: 0x8FC8BF
        case .passages: 0x778CB7
        case .solo: 0x7EA87F
        case .spare: 0xE8CE8F
        }
        return Color(hex: hex)
    }
}

/// The buttons that begin something.
struct MainButton: ButtonStyle {
    var side: CGFloat = 16
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.primary.opacity(isEnabled ? 1 : 0.35))
            .padding(.horizontal, side).padding(.vertical, 8)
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
            .toggleStyle(SwitchToggleStyle(tint: .on))
    }
}

struct PaperList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        List { Group { content }.listRowBackground(Color.card) }.scrollContentBackground(.hidden).background { Color.paper.ignoresSafeArea() }
            .toolbarBackground(Color.paper, for: .navigationBar)
            .toggleStyle(SwitchToggleStyle(tint: .on))
    }
}
