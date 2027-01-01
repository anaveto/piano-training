import SwiftUI

/// Two or more chords, played once, become an exercise in every key.
struct ChordsView: View {
    let player: Player

    @Environment(\.dismiss) private var dismiss
    @Environment(Midi.self) private var midi
    @State private var own = OwnChords()
    @State private var isEvery = true
    @State private var plate: Plate?
    @State private var problem: String?
    @State private var leaves = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                if midi.connected == nil { Label("Keyboard disconnected", systemImage: "pianokeys").foregroundStyle(.secondary) }
                Text(own.told)
                    .font(own.isEmpty ? .title3 : .title.bold()).foregroundStyle(own.isEmpty ? Color.reading : .primary)
                ScrollView {
                    if let plate { ForEach(plate.drawings.indices, id: \.self) { SheetLine(plate: plate, number: $0) } }
                }
                .clipped()
                if let problem { Text(problem).foregroundStyle(.secondary) }
                Toggle("In every position", "Each other note of the upper hand on top, as passages of their own.", isOn: $isEvery)
                HStack(spacing: 16) {
                    Button("Take back the last one", systemImage: "arrow.uturn.backward") { own.removeLast() }.buttonStyle(.tall).disabled(own.isEmpty)
                    Button("Listen", systemImage: "speaker.wave.2.fill") { listen() }.buttonStyle(.tall).disabled(!own.isExercise)
                    Spacer()
                    Text("\(own.tempo) quarter notes a minute").foregroundStyle(.secondary)
                }
            }
            .font(.title3)
            .padding(24)
            .onPaper()
            .navigationTitle("Own chords")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if own.isEmpty { close() } else { leaves = true } }
                        .confirmationDialog("Leave without saving?", isPresented: $leaves, titleVisibility: .visible) { Button("Leave", role: .destructive) { close() } }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Practise in every key") { save() }.buttonStyle(.main).fixedSize().disabled(!own.isExercise) }
            }
        }
        .interactiveDismissDisabled(!own.isEmpty)
        .task(id: Shown(chords: own.chords.map(\.keys), isEvery: isEvery)) { await engrave() }
        .onPedal(.start) { if own.isExercise { save() } }
        .onAppear { midi.onKey = { key, down, time, _ in own.key(key, down, time) } }
    }

    private struct Shown: Equatable { let chords: [[Int]], isEvery: Bool }

    private func engrave() async {
        guard !own.isEmpty else { return plate = nil }
        let sheet = own.sheet(every: isEvery).fitted
        let made = await Task.detached(priority: .userInitiated) { () -> Plate? in
                do { return try Plate(sheet) } catch {
                    log.error("not drawn: \(sheet.title), \(sheet.bars.count) bars: \(error)")
                    return nil
                }
            }.value
        if !Task.isCancelled, let made { plate = made }
    }

    private func listen() {
        let sheet = own.sheet(every: false)
        do { _ = try player.perform(sheet.sounding(tempo: own.tempo)) } catch {
            log.error("not played: \(error, privacy: .public)")
            problem = "The iPad cannot play it just now."
        }
    }

    private func save() {
        let piece = own.work(every: isEvery)
        Pieces.shared.save(piece)
        log.notice("own chords: \(piece.title, privacy: .public), \(piece.excerpts.count) positions, \(piece.id, privacy: .public)")
        close()
    }

    private func close() {
        player.stop()
        midi.onKey = nil
        dismiss()
    }
}
