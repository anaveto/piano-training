import CoreGraphics
import Foundation

/// One file for each day, "2026-12-26.log", every line with its time. The oldest are deleted.
final class LogFile: @unchecked Sendable {
    private let days: Int, bytes: Int
    /// The same for the kept files, "kept/2026-12-28/kept-2026-12-28-032815.123-4F1C-name.xml".
    private let keptDays: Int, keptBytes: Int
    private let clock: @Sendable () -> Date
    private let queue = DispatchQueue(label: "log", qos: .utility)
    private let folder: URL
    private let time = DateFormatter(), day = DateFormatter(), stamp = DateFormatter()
    private var name = "", handle: FileHandle?, missed = (lines: 0, reason: "")

    /// A test has a folder and a clock of its own, and files that are full sooner.
    init(_ folder: URL = .libraryDirectory.appending(path: "Logs"), days: Int = 60, bytes: Int = 300_000_000, keptDays: Int = 30, keptBytes: Int = 100_000_000, clock: @escaping @Sendable () -> Date = { .now }) {
        (self.folder, self.days, self.bytes, self.keptDays, self.keptBytes, self.clock) = (folder, days, bytes, keptDays, keptBytes, clock)
        for form in [time, day, stamp] { form.locale = Locale(identifier: "en_US_POSIX") }
        (time.dateFormat, day.dateFormat, stamp.dateFormat) = ("HH:mm:ss.SSS", "yyyy-MM-dd", "yyyy-MM-dd-HHmmss.SSS")
    }

    func add(_ text: String) {
        let now = clock()
        queue.async { [self] in write(text, now) }
    }

    private func write(_ text: String, _ now: Date) {
        let name = day.string(from: now)
        if name != self.name || handle == nil { open(name, now) }
        func put(_ text: String) throws {
            guard let handle else { throw CocoaError(.fileNoSuchFile) }
            try handle.write(contentsOf: Data("\(time.string(from: now)) \(text.replacingOccurrences(of: "\n", with: " / "))\n".utf8))
        }
        do {
            if missed.lines > 0 { try put("ERROR the log did not take \(missed.lines) lines: \(missed.reason)") }
            missed = (0, "")
            try put(text)
        } catch { missed = (missed.lines + 1, "\(error)") }
    }

    private func open(_ name: String, _ now: Date) {
        try? handle?.close()
        let file = folder.appending(path: name + ".log")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: file.path) { FileManager.default.createFile(atPath: file.path, contents: nil) }
        handle = try? FileHandle(forWritingTo: file)
        _ = try? handle?.seekToEnd()
        self.name = name
        // Their names sort by day.
        let old = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []).filter { $0.pathExtension == "log" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        var sum = 0
        for (index, file) in old.enumerated() {
            sum += (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            if index >= days || index > 0 && sum > bytes { try? FileManager.default.removeItem(at: file) }
        }
        let faults = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent.hasPrefix("fault-") }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        for file in faults.dropFirst(days) { try? FileManager.default.removeItem(at: file) }
        clear(now)
    }

    /// The copy on the Mac holds all of them in one folder: the name is one of its own.
    func keep(_ data: Data, _ name: String) -> String {
        let now = clock(), own = "kept-\(stamp.string(from: now))-\(UUID().uuidString.prefix(4))-" + String(name.map { $0.isLetter || $0.isNumber || ".-_".contains($0) ? $0 : "_" }.suffix(60))
        queue.async { [self] in
            guard data.count <= keptBytes else { return write("ERROR not kept: \(own), \(data.count) bytes, more than \(keptBytes)", now) }
            let folder = kept.appending(path: day.string(from: now))
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try data.write(to: folder.appending(path: own), options: .atomic)
                write("kept \(own), \(data.count) bytes", now)
            } catch { write("ERROR not kept: \(own), \(data.count) bytes: \(error)", now) }
            clear(now)
        }
        return own
    }

    private var kept: URL { folder.appending(path: "kept") }

    /// The last one whose name ends so.
    func kept(_ end: String) -> Data? {
        queue.sync {
            let all = FileManager.default.enumerator(at: kept, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
            return all.filter { $0.lastPathComponent.hasSuffix(end) }.max { $0.lastPathComponent < $1.lastPathComponent }.flatMap { try? Data(contentsOf: $0) }
        }
    }

    /// Their names sort by time.
    private func clear(_ now: Date) {
        let files = FileManager.default, first = day.string(from: now.addingTimeInterval(-86400 * Double(keptDays)))
        var sum = 0
        for folder in ((try? files.contentsOfDirectory(at: kept, includingPropertiesForKeys: nil)) ?? []).sorted(by: { $0.lastPathComponent > $1.lastPathComponent }) {
            for file in ((try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []).sorted(by: { $0.lastPathComponent > $1.lastPathComponent }) {
                sum += (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                if sum > keptBytes { try? files.removeItem(at: file) }
            }
            if folder.lastPathComponent < first || (try? files.contentsOfDirectory(atPath: folder.path))?.isEmpty == true { try? files.removeItem(at: folder) }
        }
    }

    func flush() { queue.sync {} }
}

/// What the watch over the app says of its settings (Log.swift).
enum LoggedSettings {
    /// The speeds of the exercises are no settings, grow for months, and are in the log by themselves.
    private static let grown: Set = ["speeds", "lastSpeeds", "climbs", "numbers", "bars", "hands", "records", "spots", "shades", "turns", "stops", "fingers"]

    /// Everything that the app keeps in its settings, each value by its path.
    static func flat(_ kept: [String: Any]) -> [String: String] {
        var all: [String: String] = [:]
        func add(_ path: String, _ value: Any) {
            if let parts = value as? [String: Any] {
                for (key, part) in parts { add(path + "." + key, part) }
            } else if let data = value as? Data {
                if let parts = try? JSONSerialization.jsonObject(with: data) { add(path, parts) } else { all[path] = "\(data.count) bytes" }
            } else {
                let text = (value as? [Any]).map { "\($0.count): " + $0.map { "\($0)" }.joined(separator: " ") } ?? "\(value)"
                all[path] = text.count > 600 ? text.prefix(600) + "…" : text
            }
        }
        for (key, value) in kept where !grown.contains(key) { add(key, value) }
        return all
    }

    /// All of them once a day; at the other starts of the day those that are not as they were at the last one. `last`: what was kept then, with its day; `next`: what is kept now.
    static func start(_ values: [String: String], _ last: [String: String], _ day: String) -> (lines: [String], next: [String: String]) {
        let old = last["day"] == day ? last : [:]
        let lines = Set(values.keys).union(old.keys).subtracting(["day"]).sorted().filter { old[$0] != values[$0] }.map { "setting \($0) = \(values[$0] ?? "none")" }
        return ([old.isEmpty ? "settings, all \(values.count):" : "settings, those that changed since the last start:"] + lines, values.merging(["day": day]) { $1 })
    }

    /// While the app runs: what was, and what is.
    static func changes(_ old: [String: String], _ new: [String: String]) -> [String] {
        Set(new.keys).union(old.keys).sorted().filter { new[$0] != old[$0] }.map { "setting \($0): \(old[$0] ?? "none") -> \(new[$0] ?? "none")" }
    }
}

/// Asks the main thread again and again to answer, while the app is in front, and says for how long it did not.
struct Pulse {
    private var sent: Double?
    private(set) var isActive = false

    /// In front, what was asked before says nothing any more.
    mutating func turn(active: Bool) { (sent, isActive) = (active ? nil : sent, active) }

    /// `true`: it is asked now. One question at a time.
    mutating func ask(_ now: Double) -> Bool {
        guard isActive, sent == nil else { return false }
        sent = now
        return true
    }

    /// The answer, and the milliseconds for which the app stood still; nothing where it was quick, or is no longer in front.
    mutating func answer(_ asked: Double, _ now: Double) -> Int? {
        sent = nil
        return isActive && now - asked > 0.4 ? Int(1000 * (now - asked)) : nil
    }
}

/// What a screen reader would say at a place: the smallest thing there that has words.
enum TouchedWords {
    static func label<Thing>(at point: CGPoint, in first: Thing, frame: (Thing) -> CGRect, words: (Thing) -> String?, inside: (Thing) -> [Thing]) -> String? {
        var best: (size: CGFloat, text: String)?
        func look(_ object: Thing, _ depth: Int) {
            guard depth < 40 else { return }
            let frame = frame(object)
            if frame.contains(point), let text = words(object), !text.isEmpty, frame.width * frame.height < best?.size ?? .infinity { best = (frame.width * frame.height, text) }
            inside(object).forEach { look($0, depth + 1) }
        }
        look(first, 0)
        return best.map { String($0.text.prefix(80)) }
    }
}
