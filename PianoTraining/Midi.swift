import Foundation
import Observation
import os

struct Keyboard: Identifiable, Equatable {
    let id: String
    let name: String
    let online: Bool
}

/// What only an iPad has: the ports of Core MIDI and the links by Bluetooth (SystemMidi.swift). It lists what is there and does what it is told; what comes it hands to `Midi`, which decides.
@MainActor protocol MidiLines: AnyObject {
    /// From now on all that comes goes to this one.
    func begin(_ midi: Midi)

    var sources: [MIDIEnd] { get }
    var destinations: [MIDIEnd] { get }
    /// The computer at the other end of the network session; nothing where none is connected.
    var host: String? { get }
    /// What Core MIDI says to that, 0 for well.
    func listen(to source: UInt32) -> Int32
    func leave(_ source: UInt32)
    func send(_ words: [UInt32], to destination: UInt32, after seconds: Double)
    /// Drops what was sent ahead and has not sounded yet.
    func drop(_ destination: UInt32)

    /// Looks for new keyboards by Bluetooth, or no longer.
    func search(_ on: Bool)
    /// One that was linked before, as far as the iPad knows it.
    func known(_ id: UUID) -> (any Nearby)?
    /// It has no end of its own: the link comes when the keyboard is switched on.
    func link(_ near: any Nearby)
    func unlink(_ near: any Nearby)
    /// Core MIDI lets go of it, too.
    func release(_ id: String)
}

/// An end of Core MIDI as it is listed: out of a source comes what a keyboard sends, into a destination goes what it is to play.
struct MIDIEnd {
    let ref: UInt32
    /// 0: it has none.
    var number: Int32 = 0
    var name: String?, driver = "", isOffline = false
    /// What it belongs to. A virtual one has none.
    var device: UInt32 = 0, deviceName: String?
    /// Its Bluetooth device.
    var uuid: String?
}

/// A keyboard that the iPad has seen by Bluetooth.
protocol Nearby: AnyObject {
    var identifier: UUID { get }
    var name: String? { get }
    var link: BluetoothLink { get }
}

/// The states of CBManagerState and of CBPeripheralState, with their numbers.
enum Bluetooth: Int { case unknown, resetting, unsupported, unauthorized, poweredOff, poweredOn }
enum BluetoothLink: Int { case disconnected, connecting, connected, disconnecting }

/// Lists the MIDI keyboards (Core MIDI sources plus Bluetooth MIDI devices in range), connects one of those that are paired: the one that was used last,
/// or another one that is there while that one is not. Reports each key press and release, and sends notes to it.
@MainActor @Observable
final class Midi {
    private(set) var keyboards: [Keyboard] = []
    let paired: Keyboards
    private let lines: any MidiLines
    /// How many keys the settings count with.
    private let room: () -> Room
    var selectedID: String? { paired.book.used }
    private(set) var bluetooth = Bluetooth.unknown
    /// The keyboard whose Bluetooth link is up; Core MIDI lists it a moment later. The wait for one that is off is none.
    private(set) var linked: String?
    /// `time`: when the key moved, in seconds of the clock that Core MIDI uses.
    @ObservationIgnored var onKey: ((_ note: Int, _ down: Bool, _ time: Double, _ velocity: Int) -> Void)?
    /// A key went down on whatever page, after `onKey`; not one that did an act.
    @ObservationIgnored var onStruck: (() -> Void)?
    /// What the pedals and keys with an act do on the pages that stand open; the one on top has them. It gets all acts of the one that was pressed. `false`: it has no use for any.
    @ObservationIgnored var pedalActions: [(id: ObjectIdentifier, action: ([Act]) -> Bool)] = []
    /// The same for the record of the sound.
    @ObservationIgnored var onMoved: (() -> Void)?
    @ObservationIgnored var acts = Settings().acts
    /// The one that was pressed last for an act.
    @ObservationIgnored private(set) var pressed = 66
    /// Takes the next pedal or key that goes down, which then does nothing else: the settings ask for one.
    @ObservationIgnored var learn: ((Int) -> Void)?
    /// What that is chosen for.
    var learning: Act?
    /// The right pedal went down or up, at a time of that clock.
    @ObservationIgnored var onSustain: ((_ down: Bool, _ time: Double) -> Void)?
    @ObservationIgnored private(set) var pedalsDown: Set<Int> = []
    @ObservationIgnored private(set) var keysDown: Set<Int> = []
    /// Those of them that did an act: they are no notes.
    @ObservationIgnored private var keysTaken: Set<Int> = []
    /// Gets the keys and pedals on Core MIDI's own thread, before `onKey`.
    @ObservationIgnored let listener = OSAllocatedUnfairLock<(@Sendable (UInt8, UInt8, UInt8) -> Void)?>(initialState: nil)
    /// The connected keyboard takes notes.
    private(set) var receives = false
    /// Its own metronome and voice.
    @ObservationIgnored private(set) lazy var kawai = Kawai { [weak self] in self?.sendExclusive($0) }
    /// Turns the keyboard's own sound off (MIDI: Local Control). The keyboard may stay so after the app has ended:
    /// it is remembered, and gets its sound back at the next connection.
    @ObservationIgnored var silent = false { didSet { if silent != oldValue { setLocalControl() } } }

    var connected: Keyboard? { keyboards.first { $0.id == selectedID && $0.online } }
    /// Seen for the first time. One that is played on its cable is not offered by Bluetooth, too.
    var new: [Keyboard] {
        keyboards.filter { one in paired.book[one.id] == nil && !(UUID(uuidString: one.id) != nil && keyboards.contains { $0.online && $0.id.hasPrefix("midi:") && paired.book[$0.id] != nil && Paired.isSame($0.name, one.name) }) }
    }

    private var selectedName: String { paired.book.current?.name ?? "" }
    @ObservationIgnored private var takeover = Takeover(at: Midi.now)
    private static var now: Double { Clock.now }
    /// The one before keeps its link until the one that the user chose has come: seen to go and to come again, it would take over.
    @ObservationIgnored private var left: String?
    /// Its ports: most have one.
    @ObservationIgnored private var listening: [UInt32] = []
    @ObservationIgnored private let arrivals = OSAllocatedUnfairLock(initialState: Arrivals())
    /// What has come of a message of the maker's own that goes on in the next packets.
    @ObservationIgnored private let begun = OSAllocatedUnfairLock<[UInt8]>(initialState: [])
    @ObservationIgnored private var destination: UInt32 = 0
    /// The MIDI channel of the keyboard's last note.
    @ObservationIgnored private var channel: UInt8 = 0
    @ObservationIgnored private var nearby: [String: any Nearby] = [:]
    /// The log says once for each connection that nothing is sent.
    @ObservationIgnored private var isTold = false

    init(_ paired: Keyboards, _ lines: any MidiLines, room: @escaping () -> Room) {
        (self.paired, self.lines, self.room) = (paired, lines, room)
        lines.begin(self)
        refresh()
    }

    /// What came through a port of the keyboard, on Core MIDI's own thread: each packet with its words and its time stamp in seconds, nothing where it has none. A busy iPad hands over several at once.
    nonisolated func hear(_ packets: [(words: [UInt32], sent: Double?)], from: UInt) {
        let own = arrivals.withLock { arrivals in packets.map { packet in (sent: packet.sent, messages: voiceMessages(packet.words).filter { arrivals.takes($0, from: from) }) } }
        let exclusive = begun.withLock { rest in packets.flatMap { exclusiveMessages($0.words, &rest) } }
        for message in exclusive {
            log.notice("from the piano: \(message.map { String(format: "%02X", $0) }.joined(separator: " "), privacy: .public)")
            DispatchQueue.main.async { self.kawai.receive(message) }
        }
        listener.withLock { play in own.flatMap(\.messages).forEach { play?($0[0] & 0xF0, $0[1], $0[2]) } }
        let now = Clock.now
        let (moments, isFound) = arrivals.withLock { arrivals in
            let stood = arrivals.clockStands
            return (arrivals.moments(own, now: now), arrivals.clockStands && !stood)   // no fault: the second one is for the log
        }
        if isFound { log.notice("the keyboard's clock stands: its keys count when they come") }   // no fault: for the log
        // A note-on with velocity 0 is a release.
        func isDown(_ key: [UInt8]) -> Bool { key[0] >= 0x90 && key[2] > 0 }
        for (time, late, messages) in moments {
            let keys = messages.filter { $0[0] < 0xA0 }
            if !keys.isEmpty { log.notice("keys \(keys.map { isDown($0) ? "+\($0[1]) at \($0[2])" : "-\($0[1])" }.joined(separator: " "), privacy: .public) after \(late * 1000) ms") }   // no fault: for the log
            // In the order in which they came: by Bluetooth one packet brings a key and a pedal, and a pedal under a held key is another thing.
            DispatchQueue.main.async {
                if let last = keys.last { self.channel = last[0] & 0x0F }
                for message in messages {
                    if message[0] < 0xA0 { self.moveKey(Int(message[1]), isDown(message), time, Int(message[2])) }
                    else if (64...67).contains(message[1]) { self.movePedal(Int(message[1]), message[2] >= 64, time) }
                }
            }
        }
    }

    private func movePedal(_ number: Int, _ down: Bool, _ time: Double) {
        // The right pedal of a digital piano sends each of its positions.
        guard down != pedalsDown.contains(number) else { return }
        if down { pedalsDown.insert(number) } else { pedalsDown.remove(number) }
        log.notice("\(pedalNames[number] ?? "\(number)", privacy: .public) pedal \(down ? "down" : "up", privacy: .public)")
        if number == 64 { onSustain?(down, time) }
        guard down, !learns(number), let own = acts[number] else { return }
        pressed = number
        // Under what still sounds from the last keys the right pedal is a pedal.
        act(number != 64 || keysDown.isEmpty ? own : own.filter { !$0.isButton })
        if own.contains(.start) || own.contains(.pause) { onMoved?() }
    }

    private func moveKey(_ note: Int, _ down: Bool, _ time: Double, _ velocity: Int) {
        if down { keysDown.insert(note) } else { keysDown.remove(note) }
        if down {
            // The end of the stroke before may have got lost.
            keysTaken.remove(note)
            room().hear(note)
            let number = Act.number(ofKey: note)
            pressed = number
            if learns(number) || acts[number].map(act) == true {
                keysTaken.insert(note)
                return
            }
        }
        if !down, keysTaken.remove(note) != nil { return }
        onKey?(note, down, time, velocity)
        if down {
            Notices.shared.played()
            onStruck?()
        }
    }

    private func learns(_ number: Int) -> Bool {
        guard let learn, number >= 1000 || Act.pedals.contains(number) else { return false }
        self.learn = nil
        learn(number)
        return true
    }

    /// What the app says by itself stands above every page.
    @discardableResult private func act(_ acts: [Act]) -> Bool {
        let message = Notices.shared.act(acts), isUsed = !message.rest.isEmpty && pedalActions.last?.action(message.rest) == true || message.isUsed
        if isUsed { log.notice("used for one of \(acts.map(\.rawValue).joined(separator: " "), privacy: .public)") }   // no fault: for the log
        return isUsed
    }

    /// The user chose it; a new one is paired. `keys`: how many it has, where its name does not say so.
    func select(_ keyboard: Keyboard, keys: Int? = nil) {
        log.notice("keyboard chosen: \(keyboard.name)")
        leave(for: keyboard.id)
        if paired.book[keyboard.id] == nil { paired.pair(keyboard.id, keyboard.name, keys: keys) } else { paired.use(keyboard.id) }
        takeover.choose()
        refresh()
    }

    /// The one in use gives way to another one: it gets its sound back, and its link ends when that one is connected.
    private func leave(for id: String) {
        guard let old = selectedID, old != id else { return }
        if silent { send([0xB0, 122, 127]) }
        left = old
    }

    private func unlink(_ old: String) {
        guard UUID(uuidString: old) != nil else { return }
        if let peripheral = nearby[old] { lines.unlink(peripheral) }
        lines.release(old)
    }

    /// It is new again.
    func forget(_ id: String) {
        if id == selectedID { leave(for: "") }
        unlink(id)
        log.notice("keyboard forgotten: \(self.paired.book[id]?.name ?? id)")
        paired.forget(id)
        waitAnew()
    }

    /// Neither on the first page nor connected from now on, until it is shown or chosen. What is set for it stays.
    func hide(_ keyboard: Keyboard) {
        let isUsed = keyboard.id == selectedID
        if isUsed { leave(for: "") }
        unlink(keyboard.id)
        log.notice("keyboard hidden: \(keyboard.name)")
        paired.hide(keyboard.id, keyboard.name)
        isUsed ? waitAnew() : refresh()
    }

    func show(_ keyboard: Keyboard) {
        log.notice("keyboard shown again: \(keyboard.name)")
        paired.show(keyboard.id)
        refresh()
    }

    /// The one in use has its time to come before another one takes over.
    private func waitAnew() {
        takeover.begin(at: Self.now)
        refresh()
    }

    /// The first page opens or closes: only there new ones are looked for.
    func open(_ isOpen: Bool) {
        // A new one that was switched off meanwhile is not found again.
        if isOpen { nearby = nearby.filter { paired.book[$0.key] != nil || $0.value.link != .disconnected } }
        scan(isOpen)
        refresh()
    }

    /// The app is in front again: what was switched on meanwhile is there. A question of the iPad, as before a first link, was only in front of it: what was chosen is still waited for.
    func comeBack() {
        if connected == nil,   // no fault: while one is there its time begins anew with each look
           takeover.since != nil { waitAnew() } else { refresh() }
    }
    /// The app is left: what was chosen and has not come until now is waited for no longer than any other.
    func goAway() { takeover.leaveApp(at: Self.now) }

    private func scan(_ on: Bool) {
        guard bluetooth == .poweredOn else { return log.notice("no search for keyboards: Bluetooth is \(self.bluetooth.rawValue), 5 is on") }
        lines.search(on)
    }

    func refresh() {
        var sources: [MIDISource] = []
        let ends = lines.sources
        for end in ends {
            // One that is going is listed for a moment longer, without its number and its name: it is no new one, and the first page would jump for it.
            guard end.number != 0 else {
                log.notice("source without a number: it is going")
                continue
            }
            let name = (end.uuid == nil ? nil : end.deviceName) ?? end.name ?? "MIDI keyboard"
            log.notice("source \(name, privacy: .public) driver=\(end.driver, privacy: .public) ble=\(end.uuid ?? "-", privacy: .public) offline=\(end.isOffline ? 1 : 0)")
            // The network session and the USB link to a Mac are no keyboards, and the iPad lists them all the same: the first is one once a computer is connected to it. Its driver is called AppleMIDINetworkDriver on an iPad and AppleMIDIRTPDriver on a Mac.
            let isNetwork = ["Network", "RTP"].contains(where: end.driver.contains), host = isNetwork ? lines.host : nil
            if end.isOffline || isNetwork && host == nil || end.driver.contains("IDAM") { continue }
            sources.append(MIDISource(ref: end.ref, number: end.number, name: name, device: end.device, deviceName: end.deviceName, uuid: end.uuid, host: host))
        }
        let online = paired.book.there(sources)

        online.forEach { paired.name($0.id, $0.name) }
        if let next = takeover.next(paired.book, there: Set(online.map(\.id)), at: Self.now) {
            leave(for: next)
            paired.use(next)
        }

        // By Bluetooth and on the cable at once, it is heard the way it is heard already: what comes both ways comes twice, some milliseconds apart.
        let ways = online.filter { $0.id == selectedID }.map(\.ports), ports = ways.first { !Set($0).isDisjoint(with: listening) } ?? ways.first ?? []
        if ports != listening {
            listening.forEach(lines.leave)
            arrivals.withLock { $0 = Arrivals() }
            // Of a pedal that was down when the link broke no end comes.
            if pedalsDown.contains(64) { onSustain?(false, Self.now) }
            (pedalsDown, keysDown, keysTaken) = ([], [], [])
            Room.moved = 0
            if !ports.isEmpty {
                let status = ports.map(lines.listen).first { $0 != 0 } ?? 0
                log.notice("connected \(self.selectedName, privacy: .public) status=\(status)\(ports.count > 1 ? " ports=\(ports.count)" : "", privacy: .public)")
                if let left, left != selectedID { unlink(left) }
                left = nil
            } else {
                log.notice("disconnected \(self.selectedName, privacy: .public)")
            }
            listening = ports
            destination = ends.first { $0.ref == ports.first }.map { destination(of: $0) } ?? 0
            receives = destination != 0
            if !ports.isEmpty, !receives { log.notice("\(self.selectedName) takes no notes: nothing can be sent to it, \(self.lines.destinations.count) outputs are there") }   // no fault: for the log
            isTold = false   // no fault: for the log
            setLocalControl()
            kawai.relink(receives)
        }

        var list: [Keyboard] = []
        for own in online where !list.contains(where: { $0.id == own.id }) { list.append(Keyboard(id: own.id, name: own.name, online: true)) }
        for (id, peripheral) in nearby where !list.contains(where: { $0.id == id }) {
            list.append(Keyboard(id: id, name: paired.book[id]?.name ?? peripheral.name ?? "Bluetooth MIDI", online: false))
        }
        for own in paired.book.all where !list.contains(where: { $0.id == own.id }) { list.append(Keyboard(id: own.id, name: own.name, online: false)) }
        list.sort { ($0.name, $0.id) < ($1.name, $1.id) }
        if list != keyboards {
            keyboards = list
            log.notice("keyboards: \(list.map { "\($0.name) \($0.online ? "there" : "away")" })")
        }

        // Another one is there, and its time comes.
        if ports.isEmpty, let since = takeover.since,
           takeover.waits(at: Self.now),   // no fault: after that time the one that is there is in use
           online.contains(where: { paired.book[$0.id] != nil }) {   // no fault: without one there is nothing to be found then
            refresh(after: max(0, since + Takeover.wait - Self.now) + 0.1)
        }
        updateBluetoothLink(there: Set(online.map(\.id)))
    }

    private func refresh(after seconds: Double) {
        Task {
            guard (try? await Clock.wait(seconds)) != nil else { return }
            refresh()
        }
    }

    /// Sends one message (status without channel, two data bytes), now or later: on the channel that the keyboard itself plays on, or on another one, counted from 0.
    func send(_ message: [UInt8], after seconds: Double = 0, channel other: UInt8? = nil) {
        guard destination != 0 else {
            if !isTold { log.notice("nothing is sent: \(self.listening.isEmpty ? "no keyboard is connected" : "\(self.selectedName) takes no notes")") }   // no fault: for the log
            return isTold = true
        }
        lines.send([message.reduce(UInt32(0x20)) { $0 << 8 | UInt32($1) } | UInt32(other ?? channel) << 16], to: destination, after: seconds)
        log.detail("to the piano \(message)\(other.map { " on channel \($0 + 1)" } ?? "") in \(Int(seconds * 1000)) ms")
    }

    /// A message of the maker's own, without the bytes F0 and F7 around it.
    private func sendExclusive(_ bytes: [UInt8]) {
        guard destination != 0 else { return }
        lines.send(exclusiveWords(bytes), to: destination, after: 0)
        log.notice("to the piano: \(bytes.map { String(format: "%02X", $0) }.joined(separator: " "), privacy: .public)")
    }

    /// Drops the messages whose time has not come yet.
    func cancel() { lines.drop(destination) }

    private func setLocalControl() {
        guard destination != 0, let id = selectedID else { return }
        guard silent || UserDefaults.standard.string(forKey: "silenced") == id else { return }
        send([0xB0, 122, silent ? 0 : 127])
        log.notice("own sound of \(self.selectedName, privacy: .public) \(self.silent ? "off" : "on", privacy: .public)")
        UserDefaults.standard.set(silent ? id : nil, forKey: "silenced")
    }

    /// The input of the device that `source` belongs to; a virtual keyboard has no device, only a name.
    private func destination(of source: MIDIEnd) -> UInt32 {
        lines.destinations.first { source.device != 0 ? $0.device == source.device : $0.device == 0 && $0.name == source.name }?.ref ?? 0
    }

    /// Core MIDI owns the Bluetooth link once its source is online; until then this app asks for the link.
    /// A connect request has no timeout: it completes when the keyboard is switched on.
    private func updateBluetoothLink(there: Set<String>) {
        guard bluetooth == .poweredOn else { return }
        for own in paired.book.all {
            guard let uuid = UUID(uuidString: own.id) else { continue }
            // All of them, while none is connected: each is taken when it comes on.
            let isWanted = listening.isEmpty && !there.contains(own.id) && paired.book.hidden[own.id] == nil
            if nearby[own.id] == nil,
               isWanted { nearby[own.id] = lines.known(uuid) }   // no fault: a link that this app has not asked for it cannot end either
            guard let peripheral = nearby[own.id] else {
                if isWanted { log.notice("no link asked: the iPad does not know \(own.name) \(own.id) any more, it has to be found") }   // no fault: for the log
                continue
            }
            if !isWanted {
                if peripheral.link == .connected || peripheral.link == .connecting { lines.unlink(peripheral) }
            } else if peripheral.link == .disconnected {
                log.notice("connecting \(own.name, privacy: .public)")
                lines.link(peripheral)
            }
        }
    }

    /// Bluetooth went on or off. `near`: the keyboards that the iPad is linked to already.
    func turned(_ state: Bluetooth, near: () -> [any Nearby]) {
        bluetooth = state
        log.notice("bluetooth state=\(state.rawValue)")
        guard state == .poweredOn else {
            linked = nil
            return
        }
        for peripheral in near() {
            nearby[peripheral.identifier.uuidString] = peripheral
        }
        scan(true)
        refresh()
    }

    func found(_ peripheral: any Nearby) {
        log.notice("found \(peripheral.name ?? "?", privacy: .public) \(peripheral.identifier, privacy: .public)")
        nearby[peripheral.identifier.uuidString] = peripheral
        refresh()
    }

    func linkCame(_ peripheral: any Nearby) {
        log.notice("link up \(peripheral.name ?? "?", privacy: .public)")
        linked = peripheral.identifier.uuidString
    }

    func linkFailed(_ error: Error?) {
        log.notice("link failed \(String(describing: error), privacy: .public)")
        refresh(after: 1)
    }

    func linkWent(_ peripheral: any Nearby, _ error: Error?) {
        log.notice("link down \(String(describing: error), privacy: .public)")
        if linked == peripheral.identifier.uuidString { linked = nil }
        refresh(after: 1)
    }
}

/// The keyboards as the first page shows them.
extension Midi {
    /// All paired ones that are not hidden, the one in use among them: a tap takes one.
    var shown: [Paired] { paired.book.shown }

    /// The new ones that the first page asks about.
    var offered: [Keyboard] { new.filter { paired.book.hidden[$0.id] == nil } }

    /// For the settings: those that can be taken, and the hidden ones, also where they are not there.
    var listed: [Keyboard] { keyboards.filter { paired.book.hidden[$0.id] == nil } }
    var hidden: [Keyboard] {
        paired.book.hidden.compactMap { id, name in keyboards.first { $0.id == id } ?? (name.isEmpty ? nil : Keyboard(id: id, name: name, online: false)) }.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    /// How a paired one stands among the others: the one that is waited for, or that is connected; and its name with what it does, as it is read out.
    func look(_ one: Paired) -> (isUsed: Bool, isConnected: Bool, state: String, spoken: String) {
        let state = state(of: one.id)
        return (one.id == selectedID, connected?.id == one.id, state, "\(one.name), \(state)")
    }

    func state(of id: String) -> String {
        if keyboards.contains(where: { $0.id == id && $0.online }) { return id == selectedID ? "Connected" : "On" }
        return linked == id ? "Connecting…" : "Disconnected"
    }

    /// The one that is connected stays.
    func tap(_ one: Paired) {
        if connected?.id != one.id { select(Keyboard(id: one.id, name: one.name, online: false)) }
    }

    var problem: String? {
        switch bluetooth {
        case .poweredOff: "Bluetooth is off."
        case .unauthorized: "Bluetooth is not allowed: Settings › Apps › Piano Training › Bluetooth."
        default: nil
        }
    }
    /// Why none is connected, below the keyboards.
    var told: String? { connected == nil ? problem ?? (shown.isEmpty && !paired.book.all.isEmpty ? "Your keyboards are hidden: Settings › Sound and keyboard › Hidden keyboards." : nil) : nil }
    /// Nothing else stands there.
    var isLooking: Bool { told == nil && shown.isEmpty && offered.isEmpty }
}

/// How many words a Universal MIDI Packet has, by its first four bits.
private let packetSizes = [1, 1, 1, 2, 2, 4, 1, 1, 2, 2, 2, 3, 3, 4, 4, 4]

/// A message of the maker's own, without F0 and F7, in packets of six bytes.
func exclusiveWords(_ bytes: [UInt8]) -> [UInt32] {
    let starts = Array(stride(from: 0, to: bytes.count, by: 6))
    return starts.flatMap { start -> [UInt32] in
        let part = bytes[start..<min(start + 6, bytes.count)], own = Array(part) + Array(repeating: 0, count: 6 - part.count)
        let place: UInt32 = starts.count == 1 ? 0 : start == 0 ? 1 : start == starts.last ? 3 : 2
        return [0x3000_0000 | place << 20 | UInt32(part.count) << 16 | UInt32(own[0]) << 8 | UInt32(own[1]), own[2...].reduce(0) { $0 << 8 | UInt32($1) }]
    }
}

/// The same back. `rest`: what has come of one that goes on in the next packets.
func exclusiveMessages(_ words: [UInt32], _ rest: inout [UInt8]) -> [[UInt8]] {
    var messages: [[UInt8]] = [], index = 0
    while index < words.count {
        let word = words[index], size = packetSizes[Int(word >> 28)]
        if word >> 28 == 3, index + 1 < words.count {
            let place = word >> 20 & 0xF, all = [word >> 8, word, words[index + 1] >> 24, words[index + 1] >> 16, words[index + 1] >> 8, words[index + 1]].map { UInt8($0 & 0x7F) }
            if place < 2 { rest = [] }
            rest += all.prefix(Int(word >> 16 & 0xF))
            if place == 0 || place == 3 { messages.append(rest); rest = [] }
        }
        index += size
    }
    return messages
}

/// The notes and controllers (status, two data bytes) in a run of Universal MIDI Packet words.
func voiceMessages(_ words: [UInt32]) -> [[UInt8]] {
    var messages: [[UInt8]] = []
    var index = 0
    while index < words.count {
        let word = words[index], status = (word >> 20) & 0xF
        if word >> 28 == 2, status == 8 || status == 9 || status == 0xB {
            messages.append([UInt8(word >> 16 & 0xFF), UInt8(word >> 8 & 0x7F), UInt8(word & 0x7F)])
        }
        index += packetSizes[Int(word >> 28)]
    }
    return messages
}
