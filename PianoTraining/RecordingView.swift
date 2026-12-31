import AVFoundation
import SwiftUI

/// Hears music in the room through the iPad's microphone.
@MainActor @Observable
final class Listener {
    private(set) var seconds = 0.0
    /// 0 to 1, for the bar that shows that something is heard.
    private(set) var level = 0.0
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var watch: Task<Void, Never>?

    /// Without the microphone's treatment of voices, which makes loud and soft alike.
    func begin() async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw Problem.noMicrophone }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement)
        try session.setActive(true)
        let url = URL.temporaryDirectory.appending(path: "room.wav")
        let own = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16])
        own.isMeteringEnabled = true
        guard own.record(forDuration: Double(NoteWriter.most)) else { throw Problem.noMicrophone }
        recorder = own
        watch = Task { [weak self] in
            while !Task.isCancelled, let self, let own = self.recorder {
                own.updateMeters()
                (self.seconds, self.level) = (own.isRecording ? own.currentTime : self.seconds, max(0, min(1, 1 + Double(own.averagePower(forChannel: 0)) / 60)))
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// The file, or nothing when nothing was heard.
    @discardableResult func end() -> URL? {
        watch?.cancel()
        guard let own = recorder else { return nil }
        recorder = nil
        own.stop()
        // The mode for measuring would stay, and make what the app plays softer.
        let session = AVAudioSession.sharedInstance()
        do { try session.setActive(false, options: .notifyOthersOnDeactivation); try session.setCategory(.playback, mode: .default) } catch { log.error("microphone not given back: \(error, privacy: .public)") }
        return own.url
    }

    enum Problem: LocalizedError {
        case noMicrophone
        var errorDescription: String? { "The app may not use the microphone. Allow it in the iPad's settings, under Apps, Piano Training." }
    }
}

/// Takes in a recording from a file or from the room, writes down its notes and gives it a name.
struct RecordingView: View {
    /// The piece whose page asks, and its beats; nothing for a recording of its own.
    let piece: String?, title: String, ground: Ground?, player: Player
    let done: (Recordings.Own) -> Void

    private enum Step: Equatable { case choice, listening, writing(Double), naming, problem(String) }
    @State private var step = Step.choice
    @State private var listener = Listener()
    @State private var showsFiles = false
    @State private var strokes: [Stroke] = []
    @State private var pianist = ""
    @State private var name = ""
    @State private var leaves = false
    @State private var work: Task<Void, Never>?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                switch step {
                case .choice: choice
                case .listening: listening
                case .writing(let part):
                    ProgressView(value: part) { Text("Writing down the notes").font(.title3) }.frame(maxWidth: 420)
                case .naming: naming
                case .problem(let text):
                    Text(text).font(.title3).multilineTextAlignment(.center)
                    Button("Try again") { step = .choice }.buttonStyle(.main)
                }
            }
            .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.paper)
            .navigationTitle("Add a recording").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if holds { leaves = true } else { dismiss() } }
                        .confirmationDialog("Leave without the recording?", isPresented: $leaves, titleVisibility: .visible) { Button("Leave", role: .destructive) { dismiss() } }
                }
            }
        }
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.audio, .mpeg4Movie, .quickTimeMovie]) { result in
            if case .success(let url) = result { write(url, name: url.deletingPathExtension().lastPathComponent) } else if case .failure(let error) = result { step = .problem("The file was not opened: \(error.localizedDescription)") }
        }
        .onDisappear { work?.cancel(); if listener.end() != nil { player.rest(false) } }
        .interactiveDismissDisabled(holds)
        .onChange(of: isBusy) { UIApplication.shared.isIdleTimerDisabled = isBusy }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    /// The iPad stays awake then.
    private var isBusy: Bool { switch step { case .listening, .writing: true; default: false } }

    /// What was heard or written down would be lost.
    private var holds: Bool { isBusy || step == .naming }

    private var choice: some View {
        VStack(spacing: 16) {
            Text(ground == nil ? "Piano alone, one player. You learn a passage from it note for note." : "Piano alone, one player, this piece or a part of it.").font(.title3).multilineTextAlignment(.center)
            HStack(spacing: 16) {
                Button("Sound file", systemImage: "folder") { showsFiles = true }
                Button("Music in the room", systemImage: "mic") { listen() }
            }
            .buttonStyle(.main)
            Text("Of a long file the first hour counts. The app keeps the notes, not the sound.").foregroundStyle(Color.reading).multilineTextAlignment(.center)
        }
    }

    private var listening: some View {
        VStack(spacing: 16) {
            Text(Duration.seconds(listener.seconds).formatted(.time(pattern: .minuteSecond))).font(.largeTitle).monospacedDigit()
            ProgressView(value: listener.level).tint(Color.button).frame(maxWidth: 420).accessibilityLabel("Loudness")
            Text("Put the iPad near the loudspeaker or the piano. Nobody speaks.").font(.title3).multilineTextAlignment(.center)
            Button("Stop", systemImage: "stop.fill") { if let url = listener.end() { player.rest(false); write(url, name: "") } }.buttonStyle(.main)
        }
    }

    private var naming: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("\(strokes.count) notes, \(Duration.seconds(strokes.last?.off ?? 0).formatted(.time(pattern: .minuteSecond)))").font(.title3)
            if ground == nil { TextField("Title", text: $name).textFieldStyle(.roundedBorder) }
            TextField("Who plays", text: $pianist).textFieldStyle(.roundedBorder)
            Button("Add") { add() }.buttonStyle(.main).disabled(pianist.isEmpty || ground == nil && name.isEmpty)
        }
        .font(.title3).frame(maxWidth: 480)
    }

    private func listen() {
        work = Task {
            player.rest(true)
            do { try await listener.begin(); step = .listening } catch { player.rest(false); log.error("microphone: \(error, privacy: .public)"); step = .problem(error.localizedDescription) }
        }
    }

    private func write(_ url: URL, name: String) {
        step = .writing(0)
        self.name = name
        let ground = ground, isOurs = url.path.hasPrefix(URL.temporaryDirectory.path)
        work = Task {
            let begun = Date.now
            let (parts, tell) = AsyncStream<Double>.makeStream()
            let writing = Task.detached(priority: .userInitiated) { () async throws -> [Stroke] in
                let isOpen = url.startAccessingSecurityScopedResource()
                defer { if isOpen { url.stopAccessingSecurityScopedResource() }; if isOurs { try? FileManager.default.removeItem(at: url) }; tell.finish() }
                guard let writer = NoteWriter() else { throw CocoaError(.fileNoSuchFile) }
                return try await writer.strokes(NoteWriter.sound(url)) { tell.yield($0) }
            }
            await withTaskCancellationHandler {
                for await part in parts { step = .writing(part) }
                do {
                    let new = try await writing.value
                    log.notice("notes written down: \(new.count), \(-begun.timeIntervalSinceNow) s")
                    guard !Task.isCancelled else { return }
                    guard new.count > 7 else { return step = .problem("No piano was heard.") }
                    if let ground {
                        let take = await Task.detached { Take(new, on: ground) }.value
                        guard let take, take.laid.share > 0.5, take.laid.pairs.count > 7 else { return step = .problem("The notes of this recording are not found in “\(title)”.") }
                    }
                    (strokes, step) = (new, .naming)
                } catch { if !Task.isCancelled { log.error("notes not written down: \(error, privacy: .public)"); step = .problem("The recording was not read: \(error.localizedDescription)") } }
            } onCancel: { writing.cancel() }
        }
    }

    private func add() {
        do { done(try Recordings.shared.add(strokes, player: pianist, piece: piece, title: piece == nil ? name : title)); dismiss() } catch { step = .problem("The recording was not kept: \(error.localizedDescription)") }
    }
}
