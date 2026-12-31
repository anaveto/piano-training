import SwiftUI

/// The keyboards on the first page: all paired ones alike, the one in use with a tick, a tap takes another one; and each new one in reach, which is paired here. One that is not to be offered stands beside the paired ones, and a tap pairs it.
struct KeyboardCard: View {
    @Environment(Midi.self) private var midi
    @ScaledMetric(relativeTo: .title3) private var height = 44.0

    var body: some View {
        let all = Keyboards.shared.book.all, offered = midi.offered, others = midi.new.filter { !offered.contains($0) }.map { Paired(id: $0.id, name: $0.name) }
        VStack(alignment: .leading, spacing: 10) {
            if !all.isEmpty || !others.isEmpty { Flow(gap: 10) { ForEach(all + others) { chip($0) } } }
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
                let name = Text(paired.name).foregroundStyle(Color.primary).bold(isUsed), told = Text(state).foregroundStyle(Color.secondary)
                // In a small window with large text one below the other: no word is broken.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { name; told }
                    VStack(alignment: .leading, spacing: 0) { name; told }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 6).frame(minHeight: height)
            .background(isConnected ? Color.paper : .clear, in: .rect(cornerRadius: height / 2))
            .contentShape(.rect(cornerRadius: height / 2))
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
        Menu { ForEach(Paired.sizes, id: \.self) { size in Button("\(size) keys") { chosen = size } } } label: { Text("\(keys) keys").frame(minHeight: 44).contentShape(.rect) }.fixedSize()
        Button("Pair") { midi.select(keyboard, keys: keys) }.buttonStyle(.main).fixedSize()
        Button { Keyboards.shared.refuse(keyboard.id) } label: { Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44).contentShape(.rect) }.foregroundStyle(.secondary).accessibilityLabel("Do not offer \(keyboard.name)")
    }
}

extension Midi {
    /// The new ones that the first page asks about.
    var offered: [Keyboard] { new.filter { !Keyboards.shared.book.refused.contains($0.id) } }

    func state(of id: String) -> String {
        if Keyboards.shared.book[id] == nil { return "Not paired" }
        if keyboards.contains(where: { $0.id == id && $0.online }) { return id == selectedID ? "Connected" : "On" }
        return linked == id ? "Connecting…" : "Disconnected"
    }
}
