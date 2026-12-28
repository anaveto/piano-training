import Accelerate
import AVFoundation
import CoreML

/// Writes down the notes of piano sound on the iPad itself: the network of Qiuqiang Kong and others (CC BY 4.0) in the CoreML form of Harmonia by Simon Chen (MIT),
/// https://github.com/SimonChen026/Harmonia; the steps before and after it as there.
struct NoteWriter {
    static let isThere = Bundle.main.url(forResource: "Transcriber", withExtension: "mlmodelc") != nil
    /// Windows of ten seconds, `margin` frames of which are left out at each end, where the network does not hear what comes before or after.
    static let rate = 16000, window = 160_000, frames = 1000, margin = 100, hop = (frames - 2 * margin) * 160, perSecond = 100.0
    private static let curves = ["reg_onset_output", "reg_offset_output", "frame_output", "velocity_output"]
    private let model: MLModel

    init?(_ url: URL? = Bundle.main.url(forResource: "Transcriber", withExtension: "mlmodelc")) {
        // On the Neural Engine this network calls nearly every moment a new note.
        let settings = MLModelConfiguration()
        settings.computeUnits = .cpuOnly
        guard let url, let model = try? MLModel(contentsOf: url, configuration: settings) else { return nil }
        self.model = model
    }

    /// Sound at 16,000 samples a second, one channel; it lies in a file, as an hour takes 230 MB.
    struct Sound { let samples: Data, loudest: Float; var count: Int { samples.count / 4 } }

    /// The strokes of a sound, however long. `progress`: 0 to 1.
    func strokes(_ sound: Sound, progress: (Double) -> Void = { _ in }) async throws -> [Stroke] {
        // A quarter of an hour at a time: the curves of an hour take 500 MB. Eight seconds before and after are heard as well, so that no note is cut.
        let lap = Self.hop, long = 120 * lap, count = sound.count
        var out: [Stroke] = []
        for begin in stride(from: 0, to: count, by: long) {
            let end = min(count, begin + long), from = max(0, begin - lap), shift = Double(from) / Double(Self.rate)
            var own = sound.samples.withUnsafeBytes { Array($0.bindMemory(to: Float.self)[from..<min(count, end + lap)]) }
            // Two channels as one can go above full scale, and the network cuts off what is there.
            if sound.loudest > 1 { own = vDSP.divide(own, sound.loudest) }
            out += try await part(own) { progress((Double(begin) + $0 * Double(end - begin)) / Double(count)) }
                .map { Stroke(key: $0.key, on: $0.on + shift, off: $0.off + shift, velocity: $0.velocity) }
                .filter { ($0.on >= Double(begin) / Double(Self.rate) || begin == 0) && ($0.on < Double(end) / Double(Self.rate) || end == count) }
        }
        return out
    }

    private func part(_ sound: [Float], progress: (Double) -> Void) async throws -> [Stroke] {
        let count = max(0, sound.count - Self.window + Self.hop - 1) / Self.hop + 1, together = max(1, min(4, ProcessInfo.processInfo.activeProcessorCount - 1))
        var rows = [[Float]](repeating: [], count: 4)
        for first in stride(from: 0, to: count, by: together) {
            try Task.checkCancellation()
            let windows = first..<min(count, first + together)
            let parts = try await withThrowingTaskGroup(of: (Int, [[Float]]).self) { group in
                for index in windows { group.addTask { (index, try await answer(sound, from: index * Self.hop)) } }
                return try await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
            }
            for index in windows {
                let from = index == 0 ? 0 : Self.margin, to = index == count - 1 ? Self.frames : Self.frames - Self.margin
                for place in rows.indices { rows[place] += parts[index]![place][from * 88..<to * 88] }
            }
            progress(Double(windows.upperBound) / Double(count))
        }
        return (0..<88).flatMap { key in Self.notes(key, rows.map { row in stride(from: key, to: row.count, by: 88).map { row[$0] } }) }.sorted { ($0.on, $0.key) < ($1.on, $1.key) }
    }

    /// The network's curves for the ten seconds from there on, 88 keys to a frame.
    private func answer(_ sound: [Float], from start: Int) async throws -> [[Float]] {
        let input = MLShapedArray<Float>(scalars: sound[min(start, sound.count)..<min(sound.count, start + Self.window)] + [Float](repeating: 0, count: max(0, start + Self.window - max(start, sound.count))), shape: [1, Self.window])
        let out = try await model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["audio": MLFeatureValue(multiArray: MLMultiArray(input))]))
        return try Self.curves.map { name in
            guard let own = out.featureValue(for: name)?.multiArrayValue else { throw CocoaError(.coderInvalidValue) }
            return MLShapedArray<Float>(converting: own).scalars
        }
    }

    /// Where a curve has a peak, and how far between two frames it lies.
    private static func peaks(_ x: [Float], _ limit: Float, _ near: Int) -> [Float?] {
        var out = [Float?](repeating: nil, count: x.count)
        guard x.count > 2 * near else { return out }
        for n in near..<x.count - near where x[n] > limit && (0..<near).allSatisfy({ x[n - $0] >= x[n - $0 - 1] && x[n + $0] >= x[n + $0 + 1] }) {
            out[n] = x[n - 1] > x[n + 1] ? (x[n + 1] - x[n - 1]) / (x[n] - x[n + 1]) / 2 : (x[n + 1] - x[n - 1]) / max(1e-9, x[n] - x[n - 1]) / 2
        }
        return out
    }

    /// The notes of one key: from a peak of the beginning to the peak of the end, or to where it dies away, 6 s at most.
    private static func notes(_ key: Int, _ curves: [[Float]]) -> [Stroke] {
        let on = peaks(curves[0], 0.3, 2), off = peaks(curves[1], 0.3, 4), sounds = curves[2], force = curves[3]
        var out: [Stroke] = [], begin: Int?, gone: Int?, ended: Int?
        func add(_ a: Int, _ b: Int, _ shift: Float) {
            out.append(Stroke(key: key + 21, on: (Double(a) + Double(on[a] ?? 0)) / perSecond, off: (Double(b) + Double(shift)) / perSecond, velocity: max(1, min(127, Int(force[a] * 128)))))
        }
        for i in on.indices {
            if on[i] != nil {
                if let a = begin { add(a, max(i - 1, 0), 0); (gone, ended) = (nil, nil) }
                begin = i
            }
            guard let a = begin, i > a else { continue }
            if sounds[i] <= 0.1, gone == nil { gone = i }
            if off[i] != nil, ended == nil { ended = i }
            if let g = gone { let b = ended.map { $0 - a > g - $0 ? $0 : g } ?? g; add(a, b, off[b] ?? 0) } else if i - a >= 600 || i == on.count - 1 { add(a, i, off[i] ?? 0) } else { continue }
            (begin, gone, ended) = (nil, nil, nil)
        }
        return out
    }

    /// The sound of a file, also of a film, as the network needs it.
    static func sound(_ url: URL) async throws -> Sound {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw CocoaError(.fileReadCorruptFile) }
        let reader = try AVAssetReader(asset: asset)
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false])
        reader.add(out)
        reader.startReading()
        let place = URL.temporaryDirectory.appending(path: UUID().uuidString)
        // What was read stays there for as long as somebody holds it.
        defer { try? FileManager.default.removeItem(at: place) }
        guard FileManager.default.createFile(atPath: place.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let file = try FileHandle(forWritingTo: place)
        var loudest: Float = 0
        while let part = out.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let block = CMSampleBufferGetDataBuffer(part) else { continue }
            var own = [Float](repeating: 0, count: CMBlockBufferGetDataLength(block) / 4)
            own.withUnsafeMutableBytes { _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!) }
            loudest = max(loudest, vDSP.maximumMagnitude(own))
            try own.withUnsafeBytes { try file.write(contentsOf: $0) }
        }
        try file.close()
        if let problem = reader.error { throw problem }
        return Sound(samples: try Data(contentsOf: place, options: .alwaysMapped), loudest: loudest)
    }
}
