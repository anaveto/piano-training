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

    /// The second of the recording that is heard now; nothing when it stopped by itself.
    var now: Double? { recorder.flatMap { $0.isRecording ? $0.currentTime : nil } }

    /// Without the microphone's treatment of voices, which makes loud and soft alike. `video`: beside one that sounds from the iPad itself.
    func begin(beside video: Bool = false) async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw Problem.noMicrophone }
        let session = AVAudioSession.sharedInstance()
        if video { try session.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker]) } else { try session.setCategory(.record, mode: .measurement) }
        try session.setActive(true)
        let url = URL.temporaryDirectory.appending(path: "room.wav")
        let own = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16])
        own.isMeteringEnabled = true
        guard own.record() else { throw Problem.noMicrophone }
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
    /// A video that was chosen already: its notes are written down.
    var entry: Recordings.Own?
    let done: (Recordings.Own) -> Void

    private enum Step: Equatable { case choice, video, listening, writing(Double), naming, problem(String) }
    @State private var step = Step.choice
    @State private var listener = Listener()
    @State private var showsFiles = false
    /// The video, and the second at which the music begins.
    @State private var chosen: (id: String, start: Double)?
    @State private var video: Video?
    @State private var reel = Reel()
    @State private var showsWeb = false
    @State private var strokes: [Stroke] = []
    /// The pieces of a recording without a score, between two rests; the one that is kept, or nothing for all.
    @State private var parts: [Range<Int>] = []
    @State private var part: Range<Int>?
    /// Where in a longer recording the piece was found.
    @State private var place: String?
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
                case .video: film
                case .listening: listening
                case .writing(let part):
                    ProgressView(value: part) { Text("Writing down the notes").font(.title3) }.frame(maxWidth: 420)
                case .naming: naming
                case .problem(let text):
                    Text(text).font(.title3).multilineTextAlignment(.center)
                    Button("Try again") { step = entry == nil ? .choice : .video }.buttonStyle(.main)
                }
            }
            .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.paper)
            .navigationTitle(entry == nil ? "Add a recording" : "Write down the notes").navigationBarTitleDisplayMode(.inline)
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
        .sheet(isPresented: $showsWeb) {
            YouTubePage(title: "Video on YouTube", words: title.isEmpty ? "piano solo" : title + " piano", keeps: false) { youtube, id in
                Button("Use this video", systemImage: "checkmark") { take(id, youtube.second ?? 0); showsWeb = false }.buttonStyle(.main)
                Text("The app hears it from \(YouTube.clock(youtube.second ?? 0)) on.").monospacedDigit()
                Spacer()
            }
        }
        .onAppear { if let entry, let id = entry.video, chosen == nil { take(id, entry.start ?? 0) } }
        .onDisappear { work?.cancel(); video?.pause(); if listener.end() != nil { player.rest(false) } }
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
                Button("Sound file", systemImage: "folder") { (video, chosen) = (nil, nil); showsFiles = true }
                // At a piece, videos are chosen on its page.
                if piece == nil { Button("Video on YouTube", systemImage: "play.rectangle") { showsWeb = true } }
                Button("Music in the room", systemImage: "mic") { (video, chosen) = (nil, nil); listen() }
            }
            .buttonStyle(.main)
            Text(ground == nil ? "The app keeps the notes, not the sound." : "It may be a whole concert: the app finds the piece in it. It keeps the notes, not the sound.").foregroundStyle(Color.reading).multilineTextAlignment(.center)
        }
    }

    /// YouTube's rules leave a video's sound with its player: the app hears it as the user does, while it plays.
    private var film: some View {
        VStack(spacing: 16) {
            if let video, let film = chosen {
                if let problem = video.problem { Text(problem).font(.title3) } else {
                    screen(video)
                    Text("Move the video to where the music begins, turn the sound up and take off the headphones. The app hears it through the microphone until the video ends or you tap Stop. Nobody speaks.").font(.title3).multilineTextAlignment(.center)
                    Button("Write it down while it plays", systemImage: "mic") { follow(video, film.start) }.buttonStyle(.main).disabled(!video.isReady)
                }
                if entry == nil { Button("Another video", systemImage: "magnifyingglass") { showsWeb = true }.buttonStyle(.bordered) }
            }
        }
    }
    private func screen(_ video: Video) -> some View { VideoView(video: video).aspectRatio(16 / 9, contentMode: .fit).frame(maxHeight: 360).clipShape(.rect(cornerRadius: 10)) }
    private func take(_ id: String, _ start: Double) {
        let own = video ?? Video()
        (video, chosen, step) = (own, (id, start), .video)
        own.show(id, at: start)
    }

    private var listening: some View {
        VStack(spacing: 16) {
            if let video { screen(video) }
            Text(Duration.seconds(listener.seconds).formatted(.time(pattern: .minuteSecond))).font(.largeTitle).monospacedDigit()
            ProgressView(value: listener.level).tint(Color.button).frame(maxWidth: 420).accessibilityLabel("Loudness")
            if video == nil { Text("Put the iPad near the loudspeaker or the piano. Nobody speaks.").font(.title3).multilineTextAlignment(.center) }
            Button("Stop", systemImage: "stop.fill") { stop() }.buttonStyle(.main)
        }
    }

    private var naming: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("\(kept.count) notes, \(Self.clock((kept.last?.off ?? 0) - (kept.first?.on ?? 0)))").font(.title3)
            if let place { Text("“\(title)” was found at \(place) of the recording. Only this part is kept.") }
            if parts.count > 1 {
                Picker("Which part", nil, selection: $part) {
                    Text("All of it").tag(Range<Int>?.none)
                    ForEach(parts, id: \.lowerBound) { Text(Self.span(strokes[$0])).tag(Optional($0)) }
                }
            }
            if ground == nil, entry == nil { TextField("Title", text: $name).textFieldStyle(.roundedBorder) }
            TextField("Who plays", text: $pianist).textFieldStyle(.roundedBorder)
            Button(entry == nil ? "Add" : "Keep the notes") { add() }.buttonStyle(.main).disabled(pianist.isEmpty || ground == nil && entry == nil && name.isEmpty)
        }
        .font(.title3).frame(maxWidth: 480)
    }

    private var kept: ArraySlice<Stroke> { strokes[part ?? strokes.indices] }
    private static func clock(_ seconds: Double) -> String { Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond)) }
    private static func span(_ strokes: ArraySlice<Stroke>) -> String { "\(clock(strokes.first?.on ?? 0)) to \(clock(strokes.last?.off ?? 0))" }

    private func listen() {
        work = Task {
            player.rest(true)
            do { try await listener.begin(); step = .listening } catch { player.rest(false); log.error("microphone: \(error, privacy: .public)"); step = .problem(error.localizedDescription) }
        }
    }

    private func stop() {
        video?.pause()
        if let url = listener.end() { player.rest(false); write(url, name: name) }
    }

    private func follow(_ video: Video, _ start: Double) {
        work = Task {
            player.rest(true)
            reel = Reel()
            if let entry { (pianist, name) = (entry.player, entry.title) } else if let own = await video.names() { (pianist, name) = (own.channel, own.title) }
            // Before it has played it tells second 0, wherever it was set to begin.
            let now = await video.now() ?? 0, from = now > 0 ? now : start
            // The video first: a sound that begins would take the microphone away from a recording that runs already.
            video.play(from: from)
            for _ in 0..<150 where !video.isPlaying && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
            guard !Task.isCancelled else { return }
            guard video.isPlaying else { player.rest(false); return step = .problem(video.problem ?? "The video did not begin.") }
            do { try await listener.begin(beside: true) } catch { video.pause(); player.rest(false); log.error("microphone: \(error, privacy: .public)"); return step = .problem(error.localizedDescription) }
            video.play(from: from)
            video.onEnd = { stop() }
            step = .listening
            while step == .listening, !Task.isCancelled {
                if let shown = await video.now(), let heard = listener.now { reel.mark(heard, shown) } else if listener.now == nil, step == .listening {
                    log.error("the recording beside the video stopped by itself at \(listener.seconds) s")
                    return stop()
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    private func write(_ url: URL, name: String) {
        step = .writing(0)
        self.name = name
        let reel = video == nil ? nil : reel, ground = ground, isOurs = url.path.hasPrefix(URL.temporaryDirectory.path)
        work = Task {
            let begun = Date.now
            let (shares, tell) = AsyncStream<Double>.makeStream()
            let writing = Task.detached(priority: .userInitiated) { () async throws -> [Stroke] in
                let isOpen = url.startAccessingSecurityScopedResource()
                defer { if isOpen { url.stopAccessingSecurityScopedResource() }; if isOurs { try? FileManager.default.removeItem(at: url) }; tell.finish() }
                guard let writer = NoteWriter() else { throw CocoaError(.fileNoSuchFile) }
                return try await writer.strokes(NoteWriter.sound(url)) { tell.yield($0) }
            }
            await withTaskCancellationHandler {
                for await share in shares { step = .writing(share) }
                do {
                    let all = try await writing.value, new = reel?.laid(all) ?? all
                    if let reel { log.notice("beside the video: \(reel.stretches.map { String(format: "%.1f to %.1f s, video %+.2f", $0.from, $0.to, $0.ahead) }.joined(separator: "; "), privacy: .public), \(new.count) of \(all.count) notes") }
                    log.notice("notes written down: \(new.count), \(-begun.timeIntervalSinceNow) s")
                    guard !Task.isCancelled else { return }
                    guard new.count > 7 else { return step = .problem("No piano was heard.") }
                    (strokes, parts, part, place) = (new, [], nil, nil)
                    if let ground {
                        let laid = await Task.detached { Laid(new, on: ground.notes) }.value
                        guard let laid, laid.share > 0.5, laid.pairs.count > 7 else { return step = .problem("The notes of this recording are not found in “\(title)”.") }
                        strokes = laid.cut(new)
                        if strokes.count < new.count { place = Self.span(strokes[...]) }
                    } else { parts = new.pieces }
                    step = .naming
                } catch { if !Task.isCancelled { log.error("notes not written down: \(error, privacy: .public)"); step = .problem("The recording was not read: \(error.localizedDescription)") } }
            } onCancel: { writing.cancel() }
        }
    }

    private func add() {
        do {
            if let entry {
                try Recordings.shared.write(Array(kept), into: entry.id)
                Recordings.shared.change(entry.id, player: pianist)
                done(Recordings.shared.all.first { $0.id == entry.id } ?? entry)
            } else { done(try Recordings.shared.add(Array(kept), player: pianist, piece: piece, title: piece == nil ? name : title, video: chosen?.id)) }
            dismiss()
        } catch { step = .problem("The recording was not kept: \(error.localizedDescription)") }
    }
}
