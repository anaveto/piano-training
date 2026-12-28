import SwiftUI

/// Whose turn it is, large enough to be read from the piano, in one place for all trainings. Without a turn its place stays empty.
struct TurnSign: View {
    @Environment(\.accessibilityReduceMotion) private var isCalm
    let turn: Turn?
    /// Moves it, each time that it grows.
    var strays = 0

    var body: some View {
        HStack(spacing: 20) {
            Image(systemName: turn?.picture ?? "ear").font(.system(size: 42)).frame(width: 72)
            Text(turn?.words ?? " ").font(.system(size: 46, weight: .bold))
            if case .soon(let left) = turn { Text("\(left)").font(.system(size: 72, weight: .bold)).monospacedDigit() }
        }
        .lineLimit(1).minimumScaleFactor(0.5)
        .foregroundStyle(Color.black)
        .padding(.horizontal, 24)
        // As wide in each state, so that only what it says changes.
        .frame(maxWidth: 560).frame(height: 84)
        .background(turn?.color ?? .paper, in: .capsule)
        .phaseAnimator([false, true, false], trigger: strays) { sign, moves in
            sign.overlay { Capsule().strokeBorder(Color.reading, lineWidth: 5).opacity(moves ? 1 : 0) }.scaleEffect(moves && !isCalm ? 1.06 : 1)
        } animation: { _ in .easeOut(duration: 0.12) }
        .opacity(turn == nil ? 0 : 1)
        .padding(.horizontal, 20).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityAddTraits([.isStaticText, .updatesFrequently])
        .accessibilityLabel(turn?.spoken ?? "")
        .accessibilityHidden(turn == nil)
    }
}

extension Turn {
    var words: String {
        switch self {
        case .listen: "Listen"
        case .soon: "Your turn in"
        case .play: "Play"
        }
    }
    var spoken: String { if case .soon(let left) = self { "\(words) \(left)" } else { words } }
    var picture: String {
        switch self {
        case .listen: "ear"
        case .soon: "metronome"
        case .play: "pianokeys"
        }
    }
    var color: Color {
        switch self {
        case .listen: .listen
        case .soon: .soon
        case .play: .play
        }
    }
}
