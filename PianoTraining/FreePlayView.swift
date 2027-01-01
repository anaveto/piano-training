import SwiftUI

/// Free play: every key sounds, from the iPad or from the keyboard as is set for it, and the page shows the notes and the chord.
struct FreePlayView: View {
    @Environment(Midi.self) private var midi
    @Environment(Player.self) private var player
    @Environment(\.scenePhase) private var scenePhase
    @Stored var settings
    @State private var play = FreePlay()
    @State private var showsSettings = false

    var body: some View {
        VStack(spacing: 8) {
            // Each has its place, also while it says nothing: the staves do not move.
            Text(play.chord?.symbol ?? " ").font(.system(size: 96, weight: .medium)).lineLimit(1).minimumScaleFactor(0.4)
            Text(play.also.isEmpty ? " " : play.also).font(.title2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.5)
            Text(play.shown.isEmpty ? "Play anything" : play.names).font(.title).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.5)
            NotationView(moments: play.shown.isEmpty ? [] : [play.notes], room: .all, size: Double(settings.staffSize) / 100)
            if let keyboard = midi.connected, player.output != .iPad {
                Text("\(keyboard.name) plays your keys by its own sound. If it has none: tap the gear and choose “\(Output.iPad.rawValue)”.")
                    .font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay { if midi.connected == nil { Text("Keyboard disconnected").font(.title).padding(24).background(.regularMaterial, in: .capsule) } }
        .toolbar { SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsMenu(page: "Sound and keyboard") }
        .task(id: play) {
            try? await Task.sleep(for: .seconds(FreePlay.lift))
            if !Task.isCancelled { play.rest() }
        }
        .onChange(of: [midi.connected?.id, scenePhase == .active ? "here" : nil]) { play.leave() }
        .onAppear {
            play = FreePlay(held: midi.keysDown, hasPedal: midi.pedalsDown.contains(64))
            midi.onKey = { key, isDown, time, _ in play.key(key, isDown, at: time) }
            midi.onSustain = { play.pedal($0, at: $1) }
            // Nobody touches the screen while playing.
            UIApplication.shared.isIdleTimerDisabled = true
            log.notice("playing freely: \(midi.connected?.name ?? "no keyboard", privacy: .public), \(player.output.rawValue, privacy: .public)")
        }
        .onDisappear {
            (midi.onKey, midi.onSustain) = (nil, nil)
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}
