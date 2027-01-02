import Foundation

/// The time that the app had. A limit by the clock of the Mac fails on a full one for what the app does right: on 2 January 2027 a third of a second of work took 11 seconds there, and 74 waits and eight whole tests ended by that.
/// While the app, the test piano, the service for keyboards or a web page is ready to run and gets no processor, this time goes by only as far as it gets one; while all of them wait for something else, it goes by as on any clock.
struct Patience {
    @MainActor private static var shared = Patience()
    /// Seconds since the first look.
    @MainActor static var now: Double { shared.look() }

    /// What may count of a turn in which the app did nothing: a Mac that stands still, or that lets the app stand still, is not waited for.
    static let turn = 0.5
    private static var work: Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e9 }

    /// Waits until it is so, at most for so many seconds of this time. Only the turns count, not the look at the page, which took 8 s on a full Mac. Back: whether it is so.
    @MainActor @discardableResult static func wait(_ seconds: Double, every step: Double = 0.02, until isSo: () throws -> Bool) async throws -> Bool {
        var left = seconds
        while try !isSo() {
            guard left > 0 else { return false }
            let before = now, worked = work
            try await Task.sleep(for: .seconds(min(step, left)))   // fixed wait: between two looks
            left -= min(now - before, step + turn + work - worked)
        }
        return true
    }
    /// Lets so much of this time go by: nothing may happen in it.
    @MainActor static func wait(_ seconds: Double) async throws { try await wait(seconds, every: seconds) { false } }

    /// How much of `went` seconds counts for a program that was ready for `wanted` of them and had a processor for `got`. Several threads can be ready at once, for more than all of the time.
    static func share(of went: Double, got: Double, wanted: Double) -> Double {
        guard wanted > 0, went > 0 else { return 1 }
        return 1 - min(1, wanted / went) * (1 - min(1, got / wanted))
    }

    // MARK: What the Mac says of a program

    /// Seconds that a program had a processor, and that it was ready for one.
    private typealias Time = (got: Double, wanted: Double)
    private typealias Ask = @convention(c) (Int32, Int32, UnsafeMutableRawPointer) -> Int32
    private typealias Children = @convention(c) (Int32, UnsafeMutableRawPointer?, Int32) -> Int32
    private typealias Name = @convention(c) (Int32, UnsafeMutableRawPointer, UInt32) -> Int32
    /// Calls of the Mac's own system, which the headers of the simulator leave out.
    private static func call<F>(_ name: String, _ type: F.Type) -> F {
        guard let place = dlsym(dlopen(nil, RTLD_NOW), name) else { fatalError("no \(name) here") }
        return unsafeBitCast(place, to: type)
    }
    private static let ask = call("proc_pid_rusage", Ask.self), children = call("proc_listchildpids", Children.self), name = call("proc_name", Name.self)
    private static let tick: Double = { var base = mach_timebase_info(); mach_timebase_info(&base); return Double(base.numer) / Double(base.denom) / 1e9 }()

    private static func time(_ program: Int32) -> Time? {
        var all = [UInt64](repeating: 0, count: 64)   // rusage_info_v4: a name of 16 bytes, the processor time of the program and of the system for it, 32 other numbers, the time it was ready
        return ask(program, 4, &all) == 0 ? (Double(all[2] + all[3]) * tick, Double(all[36]) * tick) : nil
    }
    /// The programs of this iPad that the app waits for; of a test by taps the app itself, too.
    var names: Set<String> = ["fakepiano", "log", "MIDIServer"]
    /// This program and those.
    private func find() -> [Int32] {
        var all = [Int32](repeating: 0, count: 2000)
        let count = Int(Self.children(getppid(), &all, Int32(all.count * MemoryLayout<Int32>.size)))
        return [getpid()] + all.prefix(max(0, min(count, all.count))).filter { one in
            var text = [CChar](repeating: 0, count: 128)
            guard one != getpid(), Self.name(one, &text, 128) > 0 else { return false }
            let name = String(cString: text)
            return names.contains(name) || name.hasPrefix("com.apple.WebKit")
        }
    }

    init() {}
    private var programs: [Int32] = [], found = -Double.infinity, at = ProcessInfo.processInfo.systemUptime, times: [Int32: Time] = [:], sum = 0.0

    mutating func look() -> Double {
        let clock = ProcessInfo.processInfo.systemUptime, went = clock - at
        if clock - found > 1 { (programs, found) = (find(), clock) }
        var new: [Int32: Time] = [:], least = 1.0
        for one in programs {
            guard let time = Self.time(one) else { continue }
            new[one] = time
            if let old = times[one] { least = min(least, Self.share(of: went, got: time.got - old.got, wanted: time.wanted - old.wanted)) }
        }
        sum += went * least
        (at, times) = (clock, new)
        return sum
    }
}

/// An app that no longer answers ends by itself after two minutes of its own time, and the next test begins with a new one: the limit for a whole test counts the seconds of the Mac, so it stands at an hour, only so that a run ends at last.
final class Answers: @unchecked Sendable {
    private let lock = NSLock()
    private var asked = false, count = 0

    /// `most`: seconds of the app's time (`Patience`) without an answer of the main thread, after which `end` is called.
    init(most: Double = 120, every step: Double = 2, end: @escaping @Sendable () -> Void = { print("error: the app did not answer for two minutes of its own time, and was ended"); fflush(stdout); exit(1) }) {
        Thread.detachNewThread { [self] in
            var clock = Patience(), since = clock.look(), last = -1
            while true {
                let (count, asks) = lock.withLock { let own = asked; asked = true; return (self.count, !own) }
                if count != last { (last, since) = (count, clock.look()) }
                if asks { DispatchQueue.main.async { [self] in lock.withLock { asked = false; self.count += 1 } } }
                if clock.look() - since > most { return end() }
                Thread.sleep(forTimeInterval: step)   // fixed wait: between two questions
            }
        }
    }
}
