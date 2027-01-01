import Foundation
import Observation

/// Which device plays the questions and which the user's keys.
enum Output: String, CaseIterable, Codable {
    case separate = "Questions on the iPad, your keys on the keyboard"
    case keyboard = "Everything on the keyboard"
    case iPad = "Everything on the iPad"
}

/// A keyboard that was paired, with what is set for it alone: a small one on the desk and the piano serve different things.
struct Paired: Codable, Equatable, Identifiable {
    let id: String
    var name: String
    /// MIDI does not tell how many keys it has: its name mostly does, else the user.
    var keys = 88
    /// Of them only these, if so set.
    var only: ClosedRange<Int>?
    var output = Output.separate
    /// What Automatic practice leaves out with it.
    var without: Set<String> = [], withoutAreas: Set<String> = []
    /// Counts up over all of them: the one with the highest number was used last.
    var turn = 0

    init(id: String, name: String, keys: Int? = nil) {
        (self.id, self.name) = (id, name)
        self.keys = keys ?? Self.keys(of: name)
        // Small ones have no sound of their own.
        output = self.keys < 61 ? .iPad : .separate
    }

    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        id = try saved.decode(String.self, forKey: .id)
        name = try saved.decode(String.self, forKey: .name)
        keys = try saved.decodeIfPresent(Int.self, forKey: .keys) ?? keys
        only = try saved.decodeIfPresent(ClosedRange<Int>.self, forKey: .only)
        output = try saved.decodeIfPresent(Output.self, forKey: .output) ?? output
        without = try saved.decodeIfPresent(Set<String>.self, forKey: .without) ?? without
        withoutAreas = try saved.decodeIfPresent(Set<String>.self, forKey: .withoutAreas) ?? withoutAreas
        turn = try saved.decodeIfPresent(Int.self, forKey: .turn) ?? turn
    }

    var room: Room { Room(keys: keys, only: only) }
    /// Never more keys in a row than there are: the highest one gives way.
    mutating func set(_ keys: Int, _ only: ClosedRange<Int>?) { (self.keys, self.only) = (keys, only.map { $0.lowerBound...min($0.upperBound, $0.lowerBound + keys - 1) }) }

    /// As many as keyboards are built with.
    static let sizes = [25, 29, 32, 37, 44, 49, 54, 61, 64, 73, 76, 85, 88]

    /// What a name says of it: "SMK25Mini", "Keystation 49", "microKEY2-37". In the names of Kawai's pianos the number is that of the model: CN25, CN37 and CA49 have 88 keys.
    static func keys(of name: String) -> Int {
        if name.contains(#/^(CA|CN)\d/#) { return 88 }
        if let own = name.matches(of: #/\d+/#).compactMap({ Int($0.output) }).last(where: sizes.contains) { return own }
        return name.localizedCaseInsensitiveContains("mini") ? 25 : 88
    }

    /// Names of the same model, as "SMK25Mini" by Bluetooth and "SINCO SMK25Mini-Master" on the cable: all words of one are in the other, and they tell the model, with letters and a number.
    static func isSame(_ one: String, _ other: String) -> Bool {
        func words(_ name: String) -> Set<Substring> { Set(name.lowercased().split { !$0.isLetter && !$0.isNumber }).subtracting(["midi", "bluetooth", "ble", "usb"]) }
        let own = words(one), others = words(other), both = own.intersection(others), all = both.joined()
        return (both == own || both == others) && all.contains(where: \.isLetter) && all.contains(where: \.isNumber)
    }
}

/// A source that Core MIDI lists: a keyboard, or one of several ports of it.
struct MIDISource {
    let ref: UInt32, number: Int32, name: String
    /// What it belongs to. A virtual one has none.
    var device: UInt32 = 0, deviceName: String?
    /// Its Bluetooth device, or the computer at the other end of the network.
    var uuid: String?, host: String?
}

/// What comes from the keyboard in use: each key once, at the time when it moved.
struct Arrivals {
    private struct Key: Hashable { let port: UInt, note: UInt8 }
    /// Through which port each key went down, and what came through another one while it was down.
    private var down: [UInt8: UInt] = [:], again: Set<Key> = []
    /// The stamp of the last keys, when the first ones with it came, in seconds, and how many stamps came on time.
    private var stamp = 0.0, first = 0.0, onTime = 0
    private(set) var clockStands = false

    /// `false`: the same key came through another port of the keyboard.
    mutating func takes(_ message: [UInt8], from port: UInt) -> Bool {
        guard message[0] < 0xA0 else { return true }
        let note = message[1]
        if message[0] >= 0x90, message[2] > 0 {
            if let own = down[note], own != port {
                again.insert(Key(port: port, note: note))
                return false
            }
            down[note] = port
            return true
        }
        if again.remove(Key(port: port, note: note)) != nil { return false }
        down[note] = nil
        return true
    }

    /// When keys moved that came `now`: by the stamp of the keyboard's own clock, `nil` without one. The clock of some stands: the SMK25Mini sent one stamp for up to 47 seconds by Bluetooth (31 December 2026).
    /// Then the moment counts in which they come. The CA701 never sent one stamp for more than 23 ms, and nothing later than 72 ms, in 43,002 messages.
    mutating func time(_ sent: Double?, now: Double) -> Double {
        guard let sent, sent <= now else { return now }
        if abs(sent - stamp) >= 0.001 {
            (stamp, first) = (sent, now)
            if now - sent < 0.05 { onTime += 1 }
        } else if now - first > 0.05, onTime < 3 {
            // One that goes has shown it by then, each key with its own time: there it is the iPad that was late with the second of two keys (1 January 2027: 240 ms on a busy one).
            clockStands = true
        }
        // Where the iPad stood still, a clock that goes still tells when each key moved, however long ago: 967 ms on 1 January 2027, and right keys became wrong ones. A stamp that came before tells nothing new.
        let isOwn = onTime >= 3 && now - first < 0.05
        return clockStands || now - sent > 0.25 && !isOwn ? now : sent
    }

    /// What came together, each packet with its own time: a busy iPad hands over several at once, and a release without a stamp stood before two notes that were 149 ms old (1 January 2027). Keys of one moment stay together. `late`: how old their stamp is, whether it counts or not.
    mutating func moments(_ packets: [(sent: Double?, messages: [[UInt8]])], now: Double) -> [(time: Double, late: Double, messages: [[UInt8]])] {
        var moments: [(time: Double, late: Double, messages: [[UInt8]])] = []
        for packet in packets where !packet.messages.isEmpty {
            let time = time(packet.sent, now: now)
            if moments.last?.time == time { moments[moments.count - 1].messages += packet.messages } else { moments.append((time, max(0, now - (packet.sent ?? now)), packet.messages)) }
        }
        return moments
    }
}

/// All paired keyboards, and the one in use: what the first page shows, and whose settings hold.
struct KeyboardBook: Codable, Equatable {
    private(set) var all: [Paired] = []
    /// The one in use, or the one that was used last.
    private(set) var used: String?
    /// The hidden ones, paired or new, with their names: none of them is offered, connected by itself or the one in use. What is set for a paired one stays.
    private(set) var hidden: [String: String] = [:]

    init() {}
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        all = try saved.decode([Paired].self, forKey: .all)
        used = try saved.decodeIfPresent(String.self, forKey: .used)
        hidden = try saved.decodeIfPresent([String: String].self, forKey: .hidden) ?? [:]
        // Until version 36.8 only a new one could be kept from being offered; its name comes when it is seen again.
        for id in try decoder.container(keyedBy: Before.self).decodeIfPresent(Set<String>.self, forKey: .refused) ?? [] { hidden[id] = "" }
    }
    private enum Before: String, CodingKey { case refused }

    var current: Paired? { self[used] }
    /// The paired ones that are not hidden.
    var shown: [Paired] { all.filter { hidden[$0.id] == nil } }
    subscript(_ id: String?) -> Paired? { all.first { $0.id == id } }

    mutating func pair(_ new: Paired) {
        if self[new.id] == nil { all = (all + [new]).sorted { ($0.name, $0.id) < ($1.name, $1.id) } }
        use(new.id)
    }

    mutating func use(_ id: String) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        used = id
        hidden[id] = nil
        all[index].turn = 1 + (all.map(\.turn).max() ?? 0)
    }

    mutating func change(_ change: (inout Paired) -> Void) {
        guard let index = all.firstIndex(where: { $0.id == used }) else { return }
        change(&all[index])
    }

    /// The name that it tells now: at first it may have told none.
    mutating func name(_ id: String, _ name: String) {
        if let index = all.firstIndex(where: { $0.id == id }), all[index].name != name { all[index].name = name }
        if let own = hidden[id], own != name { hidden[id] = name }
    }

    mutating func forget(_ id: String) {
        all.removeAll { $0.id == id }
        hidden[id] = nil
        giveWay(id)
    }

    mutating func hide(_ id: String, _ name: String) {
        hidden[id] = name
        giveWay(id)
    }
    mutating func show(_ id: String) { hidden[id] = nil }

    /// Of the others the one that was used last is the one in use.
    private mutating func giveWay(_ id: String) { if used == id { used = shown.max { $0.turn < $1.turn }?.id } }

    /// The keyboards that these sources are. All ports of one device are one keyboard. A paired one that comes another way, by Bluetooth before and on a cable now, is that one and not a new one; it may be there both ways.
    func there(_ sources: [MIDISource]) -> [(id: String, name: String, ports: [UInt32])] {
        var all: [(id: String, name: String, ports: [UInt32])] = [], devices: Set<UInt32> = [], air: [String: Int] = [:]
        let wired = Set(sources.map { "midi:\($0.number)" })
        for source in sources {
            if let uuid = source.uuid ?? source.host.map({ "net:\($0)" }) {
                // On its cable it is another way to the same keyboard, whichever is listed first.
                if let index = air[uuid] { all[index].ports.append(source.ref) } else {
                    air[uuid] = all.count
                    all.append((uuid, source.host ?? source.deviceName ?? source.name, [source.ref]))
                }
                continue
            }
            guard source.device == 0 || devices.insert(source.device).inserted else { continue }
            let ports = source.device == 0 ? [source] : sources.filter { $0.device == source.device }, ids = ports.map(\.number).sorted().map { "midi:\($0)" }
            let id = ids.first { self[$0] != nil } ?? ids[0], name = ports.count > 1 ? source.deviceName ?? source.name : source.name
            // One that is there on its own cable is another one of that model.
            let same = self[id] == nil ? self.all.first { !wired.contains($0.id) && Paired.isSame($0.name, name) } : nil
            all.append((same?.id ?? id, same?.name ?? name, ports.map(\.ref)))
        }
        return all
    }

    /// The one that takes over: another paired one that is there while the one in use is not. That one goes first, as long as `waits`.
    func next(there: [String], waits: Bool) -> String? {
        guard !waits, !(used.map(there.contains) ?? false) else { return nil }
        return shown.filter { there.contains($0.id) }.max { $0.turn < $1.turn }?.id
    }
}

/// When another paired keyboard is taken by itself: when it comes on, or is on, while none is connected. The one that was used last goes first: it has a moment to come at the same time. One that is connected is never left.
struct Takeover {
    /// Since when the one in use is waited for, in seconds. Nothing: the user chose it, and what is on beside it is not taken. One that comes on after that is.
    private(set) var since: Double?
    private var there: Set<String> = []
    /// One that is on was there within 1.7 s of the start in 21 connections of 26 to 31 December 2026.
    static let wait = 3.0

    init(at now: Double) { since = now }

    func waits(at now: Double) -> Bool { since.map { now - $0 < Self.wait } ?? true }
    mutating func choose() { since = nil }
    mutating func begin(at now: Double) { since = now }
    /// The app is left: what was chosen and has not come until now is waited for no longer than any other.
    mutating func leaveApp(at now: Double) { if since == nil { since = now } }

    /// These are on now. The one that takes over, or none.
    mutating func next(_ book: KeyboardBook, there now: Set<String>, at time: Double) -> String? {
        let comes = now.subtracting(there).contains { book[$0] != nil }, goes = book.used.map(there.contains) ?? false
        there = now
        if let used = book.used, now.contains(used) {
            since = time
            return nil
        }
        if goes || comes && !(since != nil && waits(at: time)) { since = time }
        return book.next(there: Array(now), waits: waits(at: time))
    }
}

/// The book, kept, and the settings that go with the keyboard in use. They stand where every page reads them: with another keyboard its own take their place.
@MainActor @Observable final class Keyboards {
    static let shared = Keyboards()

    private(set) var book: KeyboardBook { didSet { if book != oldValue { save() } } }
    /// Without any keyboard; nothing: never chosen.
    private var plain: Output? { didSet { UserDefaults.standard.set(plain?.rawValue, forKey: "output") } }
    /// What the settings leave out of Automatic practice now.
    @ObservationIgnored private var left: (trainings: Set<String>, areas: Set<String>) = ([], [])
    @ObservationIgnored private let file: URL
    /// Nothing was kept yet. Where all were forgotten, an empty book was.
    @ObservationIgnored private let isFirst: Bool
    /// Puts what is set for the keyboard into the settings of the app.
    @ObservationIgnored var adopt: ((_ used: Paired?, _ most: Int) -> Void)?

    init(_ file: URL = .applicationSupportDirectory.appending(path: "keyboards.json")) {
        self.file = file
        plain = UserDefaults.standard.string(forKey: "output").flatMap(Output.init)
        let saved = Kept.read(KeyboardBook.self, file, "the paired keyboards")
        book = saved ?? KeyboardBook()
        isFirst = saved == nil
    }

    func begin(_ settings: Settings) {
        left = (settings.practiceWithout, settings.practiceWithoutAreas)
        // Until version 36 one was chosen, and all was set for that one.
        if isFirst, let id = UserDefaults.standard.string(forKey: "keyboardID") { pair(id, UserDefaults.standard.string(forKey: "keyboardName") ?? "MIDI keyboard") } else { take() }
    }

    /// From now on the settings, wherever they stand, are those of the keyboard in use. `next`: the first page tells anew what comes next. `measure`: it is looked at what lies on few keys.
    func serve(_ read: @escaping () -> Settings, _ write: @escaping (Settings) -> Void, next: @escaping () -> Void, measure: @escaping () -> Void) {
        adopt = { used, most in
            let before = read()
            var now = before
            now.adopt(used, most: most)
            write(now)
            if (now.room, now.mostKeys, now.practiceWithout, now.practiceWithoutAreas) != (before.room, before.mostKeys, before.practiceWithout, before.practiceWithoutAreas) { next() }
            if !now.room.isWhole { measure() }
        }
        begin(read())
    }

    /// Without any the app goes by all 88 keys.
    private func take() { adopt?(book.current, book.shown.map(\.room.keys).max() ?? 88) }

    var output: Output {
        get { book.current?.output ?? plain ?? .separate }
        set { if book.current == nil { plain = newValue } else { book.change { $0.output = newValue } } }
    }

    /// All is set at first as for one of the same model, else its trainings as for the one that is nearest to it in size. The first one of all takes over what was set before.
    func pair(_ id: String, _ name: String, keys: Int? = nil) {
        var new = Paired(id: id, name: name, keys: keys)
        if let same = book.all.first(where: { Paired.isSame($0.name, name) }) {
            (new.keys, new.only, new.output, new.without, new.withoutAreas) = (keys ?? same.keys, same.only, same.output, same.without, same.withoutAreas)
        } else if let near = book.all.min(by: { abs($0.keys - new.keys) < abs($1.keys - new.keys) }) { (new.without, new.withoutAreas) = (near.without, near.withoutAreas) } else {
            (new.without, new.withoutAreas) = left
            if let plain { new.output = plain }
        }
        turn { $0.pair(new) }
    }
    func use(_ id: String) { turn { $0.use(id) } }
    func forget(_ id: String) { turn { $0.forget(id) } }
    func hide(_ id: String, _ name: String) { turn { $0.hide(id, name) } }
    func show(_ id: String) { turn { $0.show(id) } }
    func name(_ id: String, _ name: String) { book.name(id, name) }
    func set(keys: Int) {
        book.change { $0.set(keys, $0.only) }
        take()
    }
    /// Nothing for all keys.
    func set(only: ClosedRange<Int>?) {
        book.change { $0.set($0.keys, only) }
        take()
    }

    /// The part of the keys that is set by hand for the keyboard in use: at first all that it has. Neither end goes past the other, it takes it along.
    var part: ClosedRange<Int> { book.current?.only ?? Room(keys: book.current?.keys ?? 88).range }
    /// The highest key to which a part that begins there can go.
    var mostOfPart: Int { min(108, part.lowerBound + (book.current?.keys ?? 88) - 1) }
    func set(hasPart: Bool) { set(only: hasPart ? Room(keys: book.current?.keys ?? 88).range : nil) }
    func set(lowest: Int) { set(only: lowest...max(lowest, part.upperBound)) }
    func set(highest: Int) { set(only: min(highest, part.lowerBound)...highest) }

    /// What was changed in the settings holds for the keyboard in use.
    func keep(_ settings: Settings) {
        left = (settings.practiceWithout, settings.practiceWithoutAreas)
        guard let current = book.current, current.without != settings.practiceWithout || current.withoutAreas != settings.practiceWithoutAreas else { return }
        book.change { ($0.without, $0.withoutAreas) = (settings.practiceWithout, settings.practiceWithoutAreas) }
    }

    private func turn(_ change: (inout KeyboardBook) -> Void) {
        let before = book.used
        change(&book)
        defer { take() }
        guard let current = book.current, current.id != before else { return }
        log.notice("keyboard in use: \(current.name, privacy: .public), \(current.room.name, privacy: .public), \(current.output.rawValue, privacy: .public), Automatic practice without \(current.without.sorted(), privacy: .public) \(current.withoutAreas.sorted(), privacy: .public)")
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Kept.write(JSONEncoder().encode(book), to: file)
        } catch { log.error("the paired keyboards are not written: \(error, privacy: .public)") }
    }
}

extension Settings {
    /// What belongs to the keyboard in use.
    mutating func adopt(_ keyboard: Paired?, most: Int) {
        (keyCount, keyRange, mostKeys) = (keyboard?.keys ?? 88, keyboard?.only, most)
        if let keyboard { (practiceWithout, practiceWithoutAreas) = (keyboard.without, keyboard.withoutAreas) }
    }
}
