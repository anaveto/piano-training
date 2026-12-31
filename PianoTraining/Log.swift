import AVFoundation
import MetricKit
import UIKit
import os

let log = Log()

/// What happens in the app, line by line: in the system's log, which is read over a cable, and in a file for each day in the app's own folder
/// (Library/Logs), which stays.
struct Log: Sendable {
    /// The text of a line, written as for the system's log.
    struct Line: ExpressibleByStringInterpolation {
        enum Privacy { case `public` }
        struct StringInterpolation: StringInterpolationProtocol {
            var text = ""
            init(literalCapacity: Int, interpolationCount: Int) { text.reserveCapacity(literalCapacity + 12 * interpolationCount) }
            mutating func appendLiteral(_ literal: String) { text += literal }
            mutating func appendInterpolation(_ value: some Any, privacy: Privacy = .public) { text += "\(value)" }
        }
        let text: String
        init(stringLiteral value: String) { text = value }
        init(stringInterpolation: StringInterpolation) { text = stringInterpolation.text }
    }

    private let system = Logger(subsystem: "PianoTraining", category: "app")
    private let file = LogFile()

    func notice(_ line: Line) {
        system.notice("\(line.text, privacy: .public)")
        file.add(line.text)
    }
    func debug(_ line: Line) {
        system.debug("\(line.text, privacy: .public)")
        file.add(line.text)
    }
    func error(_ line: Line) {
        system.error("\(line.text, privacy: .public)")
        file.add("ERROR " + line.text)
    }
    /// Only for the file: too much for the system's log, or known there.
    func detail(_ line: Line) { file.add(line.text) }

    /// Keeps what a line cannot hold, a picture or a file, beside the log for a while. What comes back is its name there, for the line that tells why.
    func keep(_ data: Data, _ name: String) -> String { file.keep(data, name) }

    /// The last one whose name ends so.
    func kept(_ end: String) -> Data? { file.kept(end) }

    /// Waits until all is on the disk.
    func flush() { file.flush() }
}

/// One file for each day, "2026-12-26.log", every line with its time. The oldest are deleted.
private final class LogFile: @unchecked Sendable {
    private static let days = 60, bytes = 300_000_000
    /// The same for the kept files, "kept/2026-12-28/kept-2026-12-28-032815.123-4F1C-name.xml".
    private static let keptDays = 30, keptBytes = 100_000_000
    private let queue = DispatchQueue(label: "log", qos: .utility)
    private let folder = URL.libraryDirectory.appending(path: "Logs")
    private let time = DateFormatter(), day = DateFormatter(), stamp = DateFormatter()
    private var name = "", handle: FileHandle?, missed = (lines: 0, reason: "")

    init() {
        for form in [time, day, stamp] { form.locale = Locale(identifier: "en_US_POSIX") }
        (time.dateFormat, day.dateFormat, stamp.dateFormat) = ("HH:mm:ss.SSS", "yyyy-MM-dd", "yyyy-MM-dd-HHmmss.SSS")
    }

    func add(_ text: String) {
        let now = Date.now
        queue.async { [self] in write(text, now) }
    }

    private func write(_ text: String, _ now: Date) {
        let name = day.string(from: now)
        if name != self.name || handle == nil { open(name) }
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

    private func open(_ name: String) {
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
            if index >= Self.days || index > 0 && sum > Self.bytes { try? FileManager.default.removeItem(at: file) }
        }
        let faults = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent.hasPrefix("fault-") }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        for file in faults.dropFirst(Self.days) { try? FileManager.default.removeItem(at: file) }
        clear(.now)
    }

    /// The copy on the Mac holds all of them in one folder: the name is one of its own.
    func keep(_ data: Data, _ name: String) -> String {
        let now = Date.now, own = "kept-\(stamp.string(from: now))-\(UUID().uuidString.prefix(4))-" + String(name.map { $0.isLetter || $0.isNumber || ".-_".contains($0) ? $0 : "_" }.suffix(60))
        queue.async { [self] in
            guard data.count <= Self.keptBytes else { return write("ERROR not kept: \(own), \(data.count) bytes, more than \(Self.keptBytes)", now) }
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

    func kept(_ end: String) -> Data? {
        queue.sync {
            let all = FileManager.default.enumerator(at: kept, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
            return all.filter { $0.lastPathComponent.hasSuffix(end) }.max { $0.lastPathComponent < $1.lastPathComponent }.flatMap { try? Data(contentsOf: $0) }
        }
    }

    /// Their names sort by time.
    private func clear(_ now: Date) {
        let files = FileManager.default, first = day.string(from: now.addingTimeInterval(-86400 * Double(Self.keptDays)))
        var sum = 0
        for folder in ((try? files.contentsOfDirectory(at: kept, includingPropertiesForKeys: nil)) ?? []).sorted(by: { $0.lastPathComponent > $1.lastPathComponent }) {
            for file in ((try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []).sorted(by: { $0.lastPathComponent > $1.lastPathComponent }) {
                sum += (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                if sum > Self.keptBytes { try? files.removeItem(at: file) }
            }
            if folder.lastPathComponent < first || (try? files.contentsOfDirectory(atPath: folder.path))?.isEmpty == true { try? files.removeItem(at: folder) }
        }
    }

    func flush() { queue.sync {} }
}

/// Writes down what no training sees: how the app begins and ends, the pages, touches, every setting that changes, faults and standstills.
@MainActor
final class Watch: NSObject, MXMetricManagerSubscriber {
    static let shared = Watch()
    private var values: [String: String] = [:]
    private var isWaiting = false
    private let pulse = OSAllocatedUnfairLock(initialState: (sent: 0.0, answered: 0.0, isActive: false))
    private var timer: DispatchSourceTimer?
    private let state = URL.libraryDirectory.appending(path: "Logs/state.txt")

    func begin() {
        let device = UIDevice.current, info = Bundle.main.infoDictionary ?? [:], built = Bundle.main.executableURL.flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]) }?.contentModificationDate
        device.isBatteryMonitoringEnabled = true
        var system = utsname()
        uname(&system)
        let model = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let free = (try? URL.homeDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? 0
        log.notice("app begins: version \(info["CFBundleShortVersionString"] ?? "?") built \(built.map { $0.formatted(.iso8601) } ?? "?"), \(model) \(device.systemVersion), \(TimeZone.current.identifier) \(TimeZone.current.secondsFromGMT() / 60) min, \(free / 1_000_000_000) GB free, battery \(Int(100 * device.batteryLevel)) %")
        let before = (try? String(contentsOf: state, encoding: .utf8)) ?? "nothing known"
        log.notice("the last time it ended: \(before)")
        NSSetUncaughtExceptionHandler { exception in
            log.error("exception \(exception.name.rawValue): \(exception.reason ?? "") \(exception.callStackSymbols.joined(separator: " | "))")
            log.flush()
        }
        MXMetricManager.shared.add(self)
        observe()
        UIViewController.watch()
        values = Self.defaults()
        Self.list(values)
        keep("active")
        beat()
    }

    private func keep(_ text: String) { try? "\(text) at \(Date.now.formatted(.iso8601))".write(to: state, atomically: true, encoding: .utf8) }

    private func observe() {
        func on(_ name: Notification.Name, _ act: @escaping @MainActor (Notification) -> Void) {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { note in MainActor.assumeIsolated { act(note) } }
        }
        on(UIApplication.didBecomeActiveNotification) { [self] _ in
            log.notice("app in front")
            keep("active")
            pulse.withLock { $0 = (0, 0, true) }
            touches()
        }
        on(UIApplication.willResignActiveNotification) { [self] _ in
            log.notice("app no longer in front")
            pulse.withLock { $0.isActive = false }
        }
        on(UIApplication.didEnterBackgroundNotification) { [self] _ in
            log.notice("app in the background, battery \(Int(100 * UIDevice.current.batteryLevel)) %")
            keep("in the background")
            log.flush()
        }
        on(UIApplication.willTerminateNotification) { [self] _ in
            log.notice("app ends")
            keep("ended")
            log.flush()
        }
        on(UIApplication.didReceiveMemoryWarningNotification) { _ in log.error("memory is short") }
        on(ProcessInfo.thermalStateDidChangeNotification) { _ in log.notice("heat \(ProcessInfo.processInfo.thermalState.rawValue) of 3") }
        on(UIDevice.orientationDidChangeNotification) { _ in log.notice("held \(["?", "upright", "upside down", "left", "right", "face up", "face down"][min(6, UIDevice.current.orientation.rawValue)])") }
        on(AVAudioSession.routeChangeNotification) { note in
            let outputs = AVAudioSession.sharedInstance().currentRoute.outputs.map { "\($0.portType.rawValue) \($0.portName)" }
            log.notice("sound goes to \(outputs), reason \(note.userInfo?[AVAudioSessionRouteChangeReasonKey] ?? "?")")
        }
        on(AVAudioSession.interruptionNotification) { note in log.notice("sound interrupted: \(note.userInfo?[AVAudioSessionInterruptionTypeKey] ?? "?") (1 begins, 0 ends)") }
        on(.AVAudioEngineConfigurationChange) { _ in log.notice("sound engine set up anew by the system") }
        on(UserDefaults.didChangeNotification) { [self] _ in
            guard !isWaiting else { return }
            isWaiting = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
                isWaiting = false
                changes()
            }
        }
    }

    // MARK: Settings

    /// Everything that the app keeps in its settings, each value by its path.
    private static func defaults() -> [String: String] {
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
        // The speeds of the exercises are no settings, grow for months, and are in the log by themselves.
        let grown: Set = ["speeds", "lastSpeeds", "climbs", "numbers", "bars", "hands", "records", "spots", "shades"]
        for (key, value) in UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:] where !grown.contains(key) { add(key, value) }
        return all
    }

    /// All of them once a day; at the other starts of the day those that are not as they were at the last one.
    private static func list(_ values: [String: String]) {
        Task.detached(priority: .utility) {
            let file = URL.cachesDirectory.appending(path: "settings-in-the-log.json"), day = Date.now.formatted(.iso8601.year().month().day())
            let last = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))) ?? [:], old = last["day"] == day ? last : [:]
            log.detail(old.isEmpty ? "settings, all \(values.count):" : "settings, those that changed since the last start:")
            for key in Set(values.keys).union(old.keys).subtracting(["day"]).sorted() where old[key] != values[key] { log.detail("setting \(key) = \(values[key] ?? "none")") }
            do { try JSONEncoder().encode(values.merging(["day": day]) { $1 }).write(to: file, options: .atomic) } catch { log.error("settings of this start not written: \(error)") }
        }
    }

    private func changes() {
        let new = Self.defaults()
        for key in Set(new.keys).union(values.keys).sorted() where new[key] != values[key] { log.detail("setting \(key): \(values[key] ?? "none") -> \(new[key] ?? "none")") }
        values = new
    }

    // MARK: Touches

    private final class Finger: UIGestureRecognizer, UIGestureRecognizerDelegate {
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches { log.notice("touch at \(spot(touch))\(label(touch).map { ", " + $0 } ?? "")") }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches { log.detail("finger up at \(spot(touch))") }
            state = .failed
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
        func gestureRecognizer(_ own: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
        private func spot(_ touch: UITouch) -> String {
            let point = touch.location(in: nil)
            return "\(Int(point.x)) \(Int(point.y))"
        }
        /// What a screen reader would say there.
        private func label(_ touch: UITouch) -> String? {
            guard let window = view as? UIWindow else { return nil }
            let point = window.convert(touch.location(in: window), to: window.screen.coordinateSpace)
            var best: (size: CGFloat, text: String)?
            func look(_ object: NSObject, _ depth: Int) {
                guard depth < 40 else { return }
                let frame = object.accessibilityFrame
                if frame.contains(point), let text = object.accessibilityLabel, !text.isEmpty, frame.width * frame.height < best?.size ?? .infinity { best = (frame.width * frame.height, text) }
                let inside = object.accessibilityElements as? [NSObject] ?? (object as? UIView)?.subviews ?? []
                inside.forEach { look($0, depth + 1) }
            }
            look(window, 0)
            return best.map { String($0.text.prefix(80)) }
        }
    }

    private func touches() {
        for window in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows) where !(window.gestureRecognizers ?? []).contains(where: { $0 is Finger }) {
            let finger = Finger()
            (finger.cancelsTouchesInView, finger.delaysTouchesEnded, finger.delegate) = (false, false, finger)
            window.addGestureRecognizer(finger)
            log.notice("window \(Int(window.bounds.width)) x \(Int(window.bounds.height))")
        }
    }

    // MARK: Standstills and faults

    /// Asks the main thread twice a second to answer.
    private func beat() {
        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility)), pulse = pulse
        timer.schedule(deadline: .now() + 1, repeating: 0.5)
        timer.setEventHandler {
            let now = ProcessInfo.processInfo.systemUptime
            let asks = pulse.withLock { beat -> Bool in
                guard beat.isActive, beat.sent == 0 else { return false }
                beat.sent = now
                return true
            }
            guard asks else { return }
            DispatchQueue.main.async {
                let late = ProcessInfo.processInfo.systemUptime - now
                if pulse.withLock({ beat in defer { beat.sent = 0 }; return beat.isActive }), late > 0.4 { log.error("stood still for \(Int(1000 * late)) ms") }
            }
        }
        timer.resume()
        self.timer = timer
    }

    /// What the system says of faults and standstills of the days before.
    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for (index, payload) in payloads.enumerated() {
            let name = "fault-\(Int(Date.now.timeIntervalSince1970))-\(index).json"
            log.error("the system reports \(payload.crashDiagnostics?.count ?? 0) crashes, \(payload.hangDiagnostics?.count ?? 0) standstills, \(payload.cpuExceptionDiagnostics?.count ?? 0) of too much work: \(name)")
            do { try payload.jsonRepresentation().write(to: URL.libraryDirectory.appending(path: "Logs/" + name)) } catch { log.error("\(name) not written: \(error)") }
        }
    }
    nonisolated func didReceive(_ payloads: [MXMetricPayload]) {}
}

private extension UIViewController {
    /// Every page, sheet and question, as it comes and goes.
    static func watch() {
        for (old, new) in [(#selector(viewDidAppear(_:)), #selector(watchedAppear(_:))), (#selector(viewDidDisappear(_:)), #selector(watchedDisappear(_:)))] {
            guard let old = class_getInstanceMethod(self, old), let new = class_getInstanceMethod(self, new) else { continue }
            method_exchangeImplementations(old, new)
        }
    }

    /// Containers and the system's own ones say nothing.
    private var page: String? {
        if let alert = self as? UIAlertController { return "question " + [alert.title, alert.message].compactMap { $0 }.joined(separator: ": ") }
        guard !(self is UINavigationController), let title = navigationItem.title ?? title, !title.isEmpty else { return nil }
        return "page " + title
    }

    @objc func watchedAppear(_ animated: Bool) {
        watchedAppear(animated)
        // Its title is there a moment later.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in if let page = self?.page { log.notice("\(page) opens") } }
    }

    @objc func watchedDisappear(_ animated: Bool) {
        watchedDisappear(animated)
        if let page { log.notice("\(page) closes") }
    }
}
