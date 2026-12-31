import SwiftUI

/// The keyboards on the first page: all paired ones alike, the one in use with a tick, a tap takes another one; and each new one in reach, which is paired here.
struct KeyboardCard: View {
    @Environment(Midi.self) private var midi
    @ScaledMetric(relativeTo: .title3) private var height = 44.0

    /// One alone that is connected needs no more than its name in the bar.
    static func isNeeded(_ midi: Midi) -> Bool { midi.connected == nil || Keyboards.shared.book.all.count > 1 || !midi.offered.isEmpty }

    var body: some View {
        let all = Keyboards.shared.book.all, offered = midi.offered
        VStack(alignment: .leading, spacing: 10) {
            if !all.isEmpty { Flow(gap: 10) { ForEach(all) { chip($0) } } }
            ForEach(offered) { KeyboardOffer(keyboard: $0) }
            if midi.connected == nil, let problem = midi.problem { Text(problem).foregroundStyle(.secondary) } else if all.isEmpty, offered.isEmpty {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Looking for keyboards…").foregroundStyle(.secondary)
                }
            }
        }
        .font(.title3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Color.card, in: .rect(cornerRadius: 16))
    }

    private func chip(_ paired: Paired) -> some View {
        let isUsed = paired.id == midi.selectedID, isConnected = midi.connected?.id == paired.id, state = midi.state(of: paired.id)
        return Button { if !isConnected { midi.select(Keyboard(id: paired.id, name: paired.name, online: false)) } } label: {
            HStack(spacing: 8) {
                if isConnected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.good) }
                Text(paired.name).foregroundStyle(Color.primary).bold(isUsed)
                Text(state).foregroundStyle(Color.secondary)
            }
            .padding(.horizontal, 14).frame(minHeight: height)
            .background(isConnected ? Color.paper : .clear, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(paired.name), \(state)")
        .accessibilityAddTraits(isConnected ? [.isButton, .isSelected] : .isButton)
    }
}

/// A keyboard that is seen for the first time.
struct KeyboardOffer: View {
    @Environment(Midi.self) private var midi
    let keyboard: Keyboard
    @State private var chosen: Int?

    var body: some View {
        let keys = chosen ?? Paired.keys(of: keyboard.name)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                name
                Spacer(minLength: 12)
                choices(keys)
            }
            VStack(alignment: .leading, spacing: 8) {
                name
                HStack(spacing: 14) { choices(keys) }
            }
        }
        .padding(.leading, 14)
    }

    private var name: some View { Text("New keyboard: \(Text(keyboard.name).bold())").fixedSize(horizontal: false, vertical: true) }

    @ViewBuilder private func choices(_ keys: Int) -> some View {
        Menu("\(keys) keys") { ForEach(Paired.sizes, id: \.self) { size in Button("\(size) keys") { chosen = size } } }.fixedSize().frame(minHeight: 44)
        Button("Pair") { midi.select(keyboard, keys: keys) }.buttonStyle(.main).fixedSize()
        Button("Do not offer \(keyboard.name)", systemImage: "xmark") { Keyboards.shared.refuse(keyboard.id) }.labelStyle(.iconOnly).foregroundStyle(.secondary).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
    }
}

extension Midi {
    /// The new ones that the first page asks about.
    var offered: [Keyboard] { new.filter { !Keyboards.shared.book.refused.contains($0.id) } }

    func state(of id: String) -> String {
        if keyboards.contains(where: { $0.id == id && $0.online }) { return id == selectedID ? "Connected" : "On" }
        return linked == id ? "Connecting…" : "Disconnected"
    }
}
