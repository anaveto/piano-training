import Foundation
import Testing

/// Goes with the copies of plant.swift into the unit tests: every fault stands in them, and the one whose number FAULT names is awake. With REACHED=FILE none is, and FILE gets which test came by which fault.
enum Planted {
    private static let awake = ProcessInfo.processInfo.environment["FAULT"].flatMap(Int.init) ?? -1
    private static let file = ProcessInfo.processInfo.environment["REACHED"]
    private static let lock = NSLock()
    nonisolated(unsafe) private static var reached: [Int: Set<String>] = [:], last: String?

    @inline(__always) private static func isAwake(_ number: Int) -> Bool {
        if file != nil { came(by: number) }
        guard number == awake else { return false }
        keepStack()
        return true
    }

    /// A call without end fills the stack of its thread: what ends the program then needs another one, each thread its own.
    private static func keepStack() {
        guard Thread.current.threadDictionary["planted"] == nil else { return }
        Thread.current.threadDictionary["planted"] = true
        var own = stack_t(ss_sp: .allocate(byteCount: 1 << 16, alignment: 16), ss_size: 1 << 16, ss_flags: 0)
        sigaltstack(&own, nil)
    }
    static func endsQuietly() {
        var end = sigaction(__sigaction_u: __sigaction_u(__sa_handler: { _ in _exit(99) }), sa_mask: 0, sa_flags: SA_ONSTACK)
        for signal in [SIGTRAP, SIGILL, SIGABRT, SIGSEGV, SIGBUS, SIGFPE] { sigaction(signal, &end, nil) }
    }

    private static func came(by number: Int) {
        lock.lock()
        defer { lock.unlock() }
        // A block of the main queue or a timer is in no test. They run one after the other, so it belongs to the one that came by last.
        guard let test = Test.current?.id.description ?? last else { return }
        last = test
        reached[number, default: []].insert(test)
    }

    static func keep() {
        guard let file else { return }
        let lines = reached.sorted { $0.key < $1.key }.map { "\($0.key)\t" + $0.value.sorted().joined(separator: "\t") }
        try? (lines.joined(separator: "\n") + "\n").write(toFile: file, atomically: true, encoding: .utf8)
    }

    /// Ends with the program that started it. When that one was killed, a test that never ends went on for an hour with a core of its own (1 January 2027).
    private static let starter = DispatchSource.makeProcessSource(identifier: getppid(), eventMask: .exit, queue: .global())
    static func endsWithItsStarter() {
        starter.setEventHandler { _exit(98) }
        starter.resume()
        if getppid() == 1 { _exit(98) }
    }

    /// One of several conditions that is not looked at.
    static func leftOut(_ number: Int, _ is: Bool) -> Bool { isAwake(number) || `is` }
    static func never(_ number: Int, _ is: Bool) -> Bool { !isAwake(number) && `is` }
    static func turned(_ number: Int, _ is: Bool) -> Bool { isAwake(number) != `is` }
    /// Whether what stands there is done.
    static func done(_ number: Int) -> Bool { !isAwake(number) }
}

/// The unit tests as a program that Swift's own test runner starts (`swiftpm-testing-helper`), in half a second and without Xcode; it goes by the runner's words: --filter, --no-parallel.
/// The linker gives it the name `main`: under that name in the source it would stay hidden in a bundle.
@_cdecl("rules_main") func main(_ count: Int32, _ words: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int32 {
    // With a fault awake the program may well end in a test: it goes by itself then, and macOS keeps no report of a crash that was wanted.
    if ProcessInfo.processInfo.environment["FAULT"] != nil { Planted.endsQuietly() }
    Planted.endsWithItsStarter()
    Task { @MainActor in
        let code: CInt = await Testing.__swiftPMEntryPoint()
        Planted.keep()
        exit(code)
    }
    while true { RunLoop.main.run() }
}
