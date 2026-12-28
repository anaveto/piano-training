import AVFoundation
import CoreML

/// Writes down the notes of piano sound on the iPad itself: the network of Qiuqiang Kong and others (CC BY 4.0) in the CoreML form of Harmonia by Simon Chen (MIT),
/// https://github.com/SimonChen026/Harmonia; the steps before and after it as there.
struct NoteWriter {
    static let isThere = Bundle.main.url(forResource: "Transcriber", withExtension: "mlmodelc") != nil
    static let rate = 16000, window = 160_000, hop = 80_000, perSecond = 100.0, most = 3600
    private static let curves = ["reg_onset_output", "reg_offset_output", "frame_output", "velocity_output"]
    private let model: MLModel

    init?(_ url: URL? = Bundle.main.url(forResource: "Transcriber", withExtension: "mlmodelc")) {
        guard let url, let model = try? MLModel(contentsOf: url) else { return nil }
        self.model = model
    }

    /// The strokes of a sound at 16,000 samples a second, one channel. `progress`: 0 to 1.
    func strokes(_ sound: [Float], progress: (Double) -> Void = { _ in }) throws -> [Stroke] {
        // Ten minutes at a time: the curves of an hour take 500 MB.
        let long = 120 * Self.hop
        return try stride(from: 0, to: max(1, sound.count), by: long).flatMap { begin in
            let end = min(sound.count, begin + long), shift = Double(begin) / Double(Self.rate)
            return try part(Array(sound[begin..<end])) { progress((Double(begin) + $0 * Double(end - begin)) / Double(max(1, sound.count))) }.map { Stroke(key: $0.key, on: $0.on + shift, off: $0.off + shift, velocity: $0.velocity) }
        }
    }

    private func part(_ sound: [Float], progress: (Double) -> Void) throws -> [Stroke] {
        let parts = max(1, (sound.count + Self.window - 1) / Self.window), padded = sound + [Float](repeating: 0, count: parts * Self.window - sound.count), starts = Array(stride(from: 0, through: padded.count - Self.window, by: Self.hop))
        var rows = [[Float]](repeating: [], count: 4)
        for (index, start) in starts.enumerated() {
            try Task.checkCancellation()
            let input = try MLMultiArray(shape: [1, NSNumber(value: Self.window)], dataType: .float32)
            padded.withUnsafeBufferPointer { input.dataPointer.assumingMemoryBound(to: Float.self).update(from: $0.baseAddress! + start, count: Self.window) }
            let out = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["audio": MLFeatureValue(multiArray: input)]))
            for (place, name) in Self.curves.enumerated() {
                guard let own = out.featureValue(for: name)?.multiArrayValue else { throw CocoaError(.coderInvalidValue) }
                let values = MLShapedArray<Float>(converting: own).scalars
                // Of windows that overlap by half, the middle of each counts.
                let quarter = 250 * 88, first = index == 0 ? 0 : quarter, last = index == starts.count - 1 ? (starts.count == 1 ? values.count : 4 * quarter) : 3 * quarter
                rows[place] += values[first..<last]
            }
            progress(Double(index + 1) / Double(starts.count))
        }
        return (0..<88).flatMap { key in Self.notes(key, rows.map { row in stride(from: key, to: row.count, by: 88).map { row[$0] } }) }.sorted { ($0.on, $0.key) < ($1.on, $1.key) }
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

    /// The sound of a file, also of a film, as the network needs it: its first hour.
    static func sound(_ url: URL) async throws -> [Float] {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw CocoaError(.fileReadCorruptFile) }
        let reader = try AVAssetReader(asset: asset)
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false])
        reader.add(out)
        reader.startReading()
        var sound: [Float] = []
        while sound.count < most * rate, let part = out.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let block = CMSampleBufferGetDataBuffer(part) else { continue }
            let old = sound.count, count = CMBlockBufferGetDataLength(block) / 4
            sound += [Float](repeating: 0, count: count)
            sound.withUnsafeMutableBytes { _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: count * 4, destination: $0.baseAddress! + old * 4) }
        }
        if let problem = reader.error { throw problem }
        return sound
    }
}
