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

/// Writes down what no training sees: how the app begins and ends, the pages, touches, every setting that changes, faults and standstills.
@MainActor
final class Watch: NSObject, MXMetricManagerSubscriber {
    static let shared = Watch()
    private var values: [String: String] = [:]
    private var isWaiting = false
    private let pulse = OSAllocatedUnfairLock(initialState: Pulse())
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
            pulse.withLock { $0.turn(active: true) }
            touches()
        }
        on(UIApplication.willResignActiveNotification) { [self] _ in
            log.notice("app no longer in front")
            pulse.withLock { $0.turn(active: false) }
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

    private static func defaults() -> [String: String] { LoggedSettings.flat(UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]) }

    private static func list(_ values: [String: String]) {
        Task.detached(priority: .utility) {
            let file = URL.cachesDirectory.appending(path: "settings-in-the-log.json"), day = Date.now.formatted(.iso8601.year().month().day())
            let last = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))) ?? [:], (lines, next) = LoggedSettings.start(values, last, day)
            for line in lines { log.detail("\(line)") }
            do { try JSONEncoder().encode(next).write(to: file, options: .atomic) } catch { log.error("settings of this start not written: \(error)") }
        }
    }

    private func changes() {
        let new = Self.defaults()
        for line in LoggedSettings.changes(values, new) { log.detail("\(line)") }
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
            return TouchedWords.label(at: point, in: window as NSObject, frame: \.accessibilityFrame, words: \.accessibilityLabel) { $0.accessibilityElements as? [NSObject] ?? ($0 as? UIView)?.subviews ?? [] }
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
            guard pulse.withLock({ $0.ask(now) }) else { return }
            DispatchQueue.main.async {
                if let late = pulse.withLock({ $0.answer(now, ProcessInfo.processInfo.systemUptime) }) { log.error("stood still for \(late) ms") }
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
