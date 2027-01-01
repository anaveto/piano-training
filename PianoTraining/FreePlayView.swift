import SwiftUI

/// Free play: every key sounds, from the iPad or from the keyboard as is set for it, and the page shows the notes and the chord. Charts to look at stand beside them, each once its button was pressed.
struct FreePlayView: View {
    @Environment(Midi.self) private var midi
    @Environment(Player.self) private var player
    @Environment(\.scenePhase) private var scenePhase
    @Stored var settings
    @State private var play = FreePlay()
    @State private var showsSettings = false
    @State private var charts = FreeCharts.kept

    var body: some View {
        VStack(spacing: 12) {
            ChartButtons(charts: $charts)
            GeometryReader { area in
                let isBeside = AskedPage.isAcross(area.size), isOpen = !charts.open.isEmpty, high = max(300, 0.45 * area.size.height)
                (isBeside ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 12))) {
                    notes(isTight: isOpen && !isBeside, hasWords: !isOpen || isBeside || high > 400).frame(maxWidth: isOpen && isBeside ? 0.42 * area.size.width : .infinity, maxHeight: isOpen && !isBeside ? high : .infinity)
                    if isOpen { ChartsView(charts: $charts, shown: play.shown, chord: play.chord) }
                }
                .frame(width: area.size.width, height: area.size.height)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar { SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsMenu(page: "Sound and keyboard") }
        .onChange(of: charts) { charts.keep() }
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

    /// What is played. Each has its place, also while it says nothing: the staves do not move. `isTight`: the names beside the chord, so that the staves keep their height above a chart. `hasWords`: in a low window the staves need the room of what is said about the sound.
    private func notes(isTight: Bool, hasWords: Bool) -> some View {
        let symbol = Text(play.chord?.symbol ?? " ").font(.system(size: isTight ? 60 : 96, weight: .medium)).lineLimit(1).minimumScaleFactor(0.4)
        let also = Text(play.also.isEmpty ? " " : play.also).font(.title2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.5)
        let names = Text(play.shown.isEmpty ? "Play anything" : play.names).font(.title).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.5)
        return VStack(spacing: 8) {
            if isTight {
                HStack(spacing: 20) {
                    if play.chord != nil { symbol }
                    VStack(spacing: 2) { names; also }
                }
                .frame(height: 76)
            } else {
                symbol
                also
                names
            }
            NotationView(moments: play.shown.isEmpty ? [] : [play.notes], room: .all, size: Double(settings.staffSize) / 100)
            if hasWords, let keyboard = midi.connected, player.output != .iPad {
                Text("\(keyboard.name) plays your keys by its own sound. If it has none: tap the gear and choose “\(Output.iPad.rawValue)”.")
                    .font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        // Over the notes alone: the charts can be read without a keyboard.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay { if midi.connected == nil { Text("Keyboard disconnected").font(.title).padding(24).background(.regularMaterial, in: .capsule) } }
    }
}
