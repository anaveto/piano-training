import Foundation

/// Which second of a video sounded at which second of the recording. The video may wait for the internet, be stopped or moved, and an advertisement may come first: what sounds then is not its music.
struct Reel {
    /// A stretch in which the two went on side by side: from when to when in the recording, and how far the video is ahead of it.
    struct Stretch: Equatable { var from: Double, to: Double, ahead: Double }
    private var marks: [(heard: Double, shown: Double)] = []

    mutating func mark(_ heard: Double, _ shown: Double) { marks.append((heard, shown)) }

    /// The player tells its second to about a tenth, so that one mark alone moves nothing.
    var stretches: [Stretch] {
        var out: [Stretch] = [], own: [(heard: Double, ahead: Double)] = []
        func middle() -> Double { own.map(\.ahead).sorted()[own.count / 2] }
        func close() { if let first = own.first, let last = own.last, last.heard - first.heard > 2 { out.append(Stretch(from: first.heard, to: last.heard, ahead: middle())) }; own = [] }
        for mark in marks {
            let ahead = mark.shown - mark.heard
            if !own.isEmpty, abs(ahead - middle()) > 0.35 { close() }
            own.append((mark.heard, ahead))
        }
        close()
        return out
    }

    /// The strokes in the seconds of the video, without what sounded while it stood.
    func laid(_ strokes: [Stroke]) -> [Stroke] {
        let all = stretches
        return strokes.compactMap { stroke in
            // A mark comes four times a second: the notes just before the first and after the last one belong to it.
            guard let own = all.first(where: { stroke.on > $0.from - 0.2 && stroke.on < $0.to + 0.2 }) else { return nil }
            var new = stroke
            (new.on, new.off) = (stroke.on + own.ahead, stroke.off + own.ahead)
            return new
        }.sorted { ($0.on, $0.key) < ($1.on, $1.key) }
    }
}
