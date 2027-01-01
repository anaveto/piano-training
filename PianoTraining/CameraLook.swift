import AVFoundation
import SwiftUI
import Vision

/// What the camera on the front of the iPad sees of the hands from where the iPad stands: looked at once, while keys are held. The pictures are never kept.
struct Look: Codable, Equatable {
    var at = Date.now
    /// The hands and the tips of their fingers, and whether somebody is there.
    var hands = 0, tips = 0, isSomeone = false
    /// How wide the camera sees, in degrees, as the iPad tells it.
    var angle = 0.0

    static var kept: Look? {
        get { Kept.defaults(Look.self, "look", "what the camera saw of your hands") }
        set { Kept.set(newValue, "look") }
    }

    static let guess = "By calculation the camera on the front of the iPad sees you, not the keys, when the iPad is on the music stand. One look settles it."
    /// "It saw both hands and 9 of 10 fingertips."
    var text: String { hands == 0 ? "It saw no hand while you held the keys\(isSomeone ? ", only you" : "")." : "It saw \(hands == 1 ? "one hand" : "both hands") and \(tips) of 10 fingertips." }
    var sense: String { tips > 7 ? "So from there it sees which finger plays. The app does nothing with that yet." : "So from there it does not see which finger plays, and you go on telling the app. A camera above the keys would see it." }

    /// One picture: the tips of the fingers in it, as parts of its width and of its height from below.
    struct Picture {
        var hands = 0, tips: [CGPoint] = [], isSomeone = false, image: CGImage?
    }
    /// What is less sure than this is not seen.
    private static let sure: Float = 0.3
    static func read(_ image: CGImage) -> Picture {
        let hands = VNDetectHumanHandPoseRequest(), people = VNDetectHumanRectanglesRequest()
        (hands.maximumHandCount, people.upperBodyOnly) = (2, true)
        do { try VNImageRequestHandler(cgImage: image).perform([hands, people]) } catch { log.error("camera: hands not looked for: \(error, privacy: .public)") }
        let tips = (hands.results ?? []).map { hand in
            [VNHumanHandPoseObservation.JointName.thumbTip, .indexTip, .middleTip, .ringTip, .littleTip].compactMap { try? hand.recognizedPoint($0) }.filter { $0.confidence >= sure }.map(\.location)
        }.filter { !$0.isEmpty }
        return Picture(hands: tips.count, tips: Array(tips.joined()), isSomeone: people.results?.isEmpty == false, image: image)
    }
    /// The middle one of some pictures: a single one may be blurred.
    static func middle(_ all: [Picture]) -> Picture? { all.isEmpty ? nil : all.sorted { ($0.tips.count, $0.hands) < ($1.tips.count, $1.hands) }[all.count / 2] }
}

/// Waits for a key of each hand, and looks.
@MainActor @Observable final class Looker {
    enum Phase { case ready, looking, seen(Look, Look.Picture), refused, missing(String) }
    private(set) var phase = Phase.ready
    @ObservationIgnored private let eye = Eye()
    @ObservationIgnored private var held: Set<Int> = []
    @ObservationIgnored private var task: Task<Void, Never>?

    func enter() {
        (phase, held) = (.ready, [])
        Task {
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                log.notice("the camera for a look is not allowed")
                return phase = .refused
            }
            if !eye.start() { phase = .missing("This iPad gives the app no camera on its front.") }
        }
    }
    func leave() {
        task?.cancel()
        eye.stop()
    }

    func key(_ note: Int, _ down: Bool) {
        if down { held.insert(note) } else { held.remove(note) }
        guard case .ready = phase else { return }
        task?.cancel()
        // A key of each hand.
        guard let low = held.min(), let high = held.max(), high - low >= 12 else { return }
        task = Task {
            guard (try? await Task.sleep(for: .seconds(0.5))) != nil else { return }
            phase = .looking
            let pictures = await eye.look()
            guard !Task.isCancelled else { return }
            eye.stop()
            guard let middle = Look.middle(pictures) else { return phase = .missing("The camera gives no picture now. If another app is open beside this one, close it and look again.") }
            let look = Look(hands: middle.hands, tips: middle.tips.count, isSomeone: middle.isSomeone, angle: eye.angle)
            log.notice("camera: \(look.hands) hands, \(look.tips) fingertips, somebody \(look.isSomeone), \(pictures.count) pictures \(pictures.map(\.tips.count), privacy: .public), \(self.held.count) keys held")
            Look.kept = look
            phase = .seen(look, middle)
        }
    }
}

/// The camera itself, on a queue of its own.
private final class Eye: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    /// So many pictures, so many seconds from one to the next.
    private static let count = 9, gap = 0.2
    private(set) var angle = 0.0
    private let session = AVCaptureSession(), queue = DispatchQueue(label: "look"), context = CIContext()
    private var level: AVCaptureDevice.RotationCoordinator?
    private var pictures: [Look.Picture] = [], last = 0.0, number = 0, done: (([Look.Picture]) -> Void)?

    /// With the widest view that the iPad has: Center Stage would follow the player, and a straightened picture leaves out its edges.
    @MainActor func start() -> Bool {
        guard session.inputs.isEmpty else {
            queue.async { self.session.startRunning() }
            return true
        }
        func wide(_ camera: AVCaptureDevice) -> AVCaptureDevice.Format? {
            camera.formats.filter { (1280...1920).contains(CMVideoFormatDescriptionGetDimensions($0.formatDescription).width) }.max { $0.videoFieldOfView < $1.videoFieldOfView }
        }
        let cameras = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera], mediaType: .video, position: .front).devices
        guard let camera = cameras.max(by: { wide($0)?.videoFieldOfView ?? 0 < wide($1)?.videoFieldOfView ?? 0 }), let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else {
            log.notice("camera: none on the front, or it is taken")
            return false
        }
        AVCaptureDevice.centerStageControlMode = .app
        AVCaptureDevice.isCenterStageEnabled = false
        level = .init(device: camera, previewLayer: nil)
        let format = wide(camera)
        queue.async { [self] in
            let output = AVCaptureVideoDataOutput()
            output.setSampleBufferDelegate(self, queue: queue)
            session.beginConfiguration()
            session.addInput(input)
            if session.canAddOutput(output) { session.addOutput(output) }
            do {
                try camera.lockForConfiguration()
                if let format { camera.activeFormat = format }
                if camera.isGeometricDistortionCorrectionSupported { camera.isGeometricDistortionCorrectionEnabled = false }
                camera.unlockForConfiguration()
            } catch { log.error("camera: its widest view is not set: \(error, privacy: .public)") }
            session.commitConfiguration()
            session.startRunning()
            angle = Double(camera.activeFormat.videoFieldOfView)
            log.notice("camera: \(camera.localizedName, privacy: .public), \(self.angle) degrees wide, straightened \(Double(camera.activeFormat.geometricDistortionCorrectedVideoFieldOfView)), \(CMVideoFormatDescriptionGetDimensions(camera.activeFormat.formatDescription).width) pixels, runs \(self.session.isRunning)")
        }
        return true
    }
    func stop() { queue.async { [session] in session.stopRunning() } }

    /// As many pictures as come until it has enough of them, or until no more come.
    func look() async -> [Look.Picture] {
        await withCheckedContinuation { given in
            queue.async { [self] in
                (pictures, last, number, done) = ([], 0, number + 1, { given.resume(returning: $0) })
                queue.asyncAfter(deadline: .now() + 3 * Double(Self.count) * Self.gap) { [self, number] in if number == self.number { finish() } }
            }
        }
    }
    private func finish() {
        done?(pictures)
        (done, pictures) = (nil, [])
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        // The picture stands upright however the iPad is held.
        if let angle = level?.videoRotationAngleForHorizonLevelCapture, connection.videoRotationAngle != angle, connection.isVideoRotationAngleSupported(angle) { return connection.videoRotationAngle = angle }
        let now = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
        guard done != nil, now - last >= Self.gap, let pixels = CMSampleBufferGetImageBuffer(buffer) else { return }
        let picture = CIImage(cvPixelBuffer: pixels)
        guard let image = context.createCGImage(picture, from: picture.extent) else { return }
        last = now
        pictures.append(Look.read(image))
        if pictures.count == Self.count { finish() }
    }
}

/// The page for the look.
struct LookPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Midi.self) private var midi
    @State private var looker = Looker()

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                switch looker.phase {
                case .ready:
                    Text("Leave the iPad where it stands when you play. Put both hands on the keys as usual, and hold one key with each hand, at least an octave apart.")
                    if midi.connected == nil { Text("The keyboard is not connected.").foregroundStyle(.secondary) }
                case .looking:
                    ProgressView()
                    Text("Stay like that for two seconds.")
                case .seen(let look, let picture):
                    if let image = picture.image { shown(image, picture.tips) }
                    Text("\(look.text) \(look.sense)")
                    Button("Look again") { looker.enter() }.buttonStyle(.tall)
                case .refused:
                    Text("Allow the camera for Piano Training in the settings of the iPad.")
                    Button("Open the settings") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }.buttonStyle(.main)
                case .missing(let text): Text(text)
                }
                Spacer(minLength: 0)
                Text("The pictures stay on the iPad and are gone when you close this page.").font(.callout).foregroundStyle(.secondary)
            }
            .font(.title3)
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.paper)
            .navigationTitle("What the camera sees")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationSizing(.page)
        .onAppear {
            midi.onKey = { key, down, _, _ in looker.key(key, down) }
            looker.enter()
        }
        .onDisappear {
            midi.onKey = nil
            looker.leave()
        }
    }

    /// The picture, with a point at each tip of a finger that was found.
    private func shown(_ image: CGImage, _ tips: [CGPoint]) -> some View {
        Image(decorative: image, scale: 1).resizable().scaledToFit().overlay {
            GeometryReader { space in
                ForEach(tips.indices, id: \.self) { Circle().fill(Color.accentColor).frame(width: 14, height: 14).position(x: tips[$0].x * space.size.width, y: (1 - tips[$0].y) * space.size.height) }
            }
        }
        .clipShape(.rect(cornerRadius: 12))
    }
}
