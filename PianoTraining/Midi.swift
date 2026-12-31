import AVFoundation
import CoreBluetooth
import CoreMIDI
import Observation
import os

struct Keyboard: Identifiable, Equatable {
    let id: String
    let name: String
    let online: Bool
}

/// Lists the MIDI keyboards (Core MIDI sources plus Bluetooth MIDI devices in range), connects one of those that are paired: the one that was used last,
/// or on the first page another one that is there while that one is not. Reports each key press and release, and sends notes to it.
@MainActor @Observable
final class Midi: NSObject {
    /// One for the whole app: two would hear each key twice.
    static let shared = Midi()
    private(set) var keyboards: [Keyboard] = []
    private let paired = Keyboards.shared
    var selectedID: String? { paired.book.used }
    private(set) var bluetooth = CBManagerState.unknown
    /// The keyboard whose Bluetooth link is up; Core MIDI lists it a moment later. The wait for one that is off is none.
    private(set) var linked: String?
    /// `time`: when the key moved, in seconds of the clock that Core MIDI uses.
    @ObservationIgnored var onKey: ((_ note: Int, _ down: Bool, _ time: Double, _ velocity: Int) -> Void)?
    /// What the pedals and keys with an act do on the pages that stand open; the one on top has them. `false`: it has no use for this one.
    @ObservationIgnored var pedalActions: [(id: ObjectIdentifier, action: (Act) -> Bool)] = []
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
    @ObservationIgnored private var pedalsDown: Set<Int> = []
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
    /// The first page is open: there another paired keyboard takes over when the one in use is not there. A training that is open waits for its own.
    @ObservationIgnored private var isOpen = false
    /// Since when the one in use is waited for before another one takes over. Nothing: as long as it takes, because the user chose it.
    @ObservationIgnored private var waitsSince: ContinuousClock.Instant? = .now
    /// One that is on was there within 1.7 s of the start in 21 connections of 26 to 31 December 2026.
    @ObservationIgnored private static let wait = Duration.seconds(3)
    private var waits: Bool { waitsSince.map { .now - $0 < Self.wait } ?? true }
    @ObservationIgnored private var client = MIDIClientRef()
    @ObservationIgnored private var port = MIDIPortRef()
    /// Its ports: most have one.
    @ObservationIgnored private var listening: [MIDIEndpointRef] = []
    @ObservationIgnored private let arrivals = OSAllocatedUnfairLock(initialState: Arrivals())
    @ObservationIgnored private var output = MIDIPortRef()
    @ObservationIgnored private var destination: MIDIEndpointRef = 0
    /// The MIDI channel of the keyboard's last note.
    @ObservationIgnored private var channel: UInt8 = 0
    @ObservationIgnored private var central: CBCentralManager!
    @ObservationIgnored private var nearby: [String: CBPeripheral] = [:]
    /// The log says once for each connection that nothing is sent.
    @ObservationIgnored private var isTold = false
    @ObservationIgnored private let service = CBUUID(string: "03B80E5A-EDE8-4B33-A751-6CE34EC4C700")
    @ObservationIgnored private let characteristic = CBUUID(string: "7772E5DB-3868-4112-A1A9-F2669D106BF3")

    override init() {
        super.init()
        paired.adopt = { used, most in
            let before = Store.shared.settings
            Store.shared.settings.adopt(used, most: most)
            let now = Store.shared.settings
            // The first page tells what comes next. What is still being set up at the start is waited for.
            if (now.keyCount, now.mostKeys, now.practiceWithout, now.practiceWithoutAreas) != (before.keyCount, before.mostKeys, before.practiceWithout, before.practiceWithoutAreas) {
                Task { @MainActor in Courses.shared.adopt(Store.shared.settings) }
            }
            if !now.room.isWhole { Task { @MainActor in Library.shared.measure() } }
        }
        paired.begin(Store.shared.settings)
        let made = MIDIClientCreateWithBlock("Piano Training" as CFString, &client) { [weak self] message in
            guard message.pointee.messageID == .msgSetupChanged else { return }
            DispatchQueue.main.async { self?.refresh() }
        }
        NotificationCenter.default.addObserver(forName: Notification.Name(rawValue: MIDINetworkNotificationSessionDidChange), object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        let begun = OSAllocatedUnfairLock<[UInt8]>(initialState: [])
        let input = MIDIInputPortCreateWithProtocol(client, "Input" as CFString, ._1_0, &port) { [weak self, listener, arrivals] list, port in
            let all = list.unsafeSequence().flatMap { voiceMessages(Array($0.words())) }, from = UInt(bitPattern: port)
            let messages = arrivals.withLock { arrivals in all.filter { arrivals.takes($0, from: from) } }
            let exclusive = begun.withLock { rest in list.unsafeSequence().flatMap { exclusiveMessages(Array($0.words()), &rest) } }
            for message in exclusive {
                log.notice("from the piano: \(message.map { String(format: "%02X", $0) }.joined(separator: " "), privacy: .public)")
                DispatchQueue.main.async { self?.kawai.receive(message) }
            }
            listener.withLock { play in messages.forEach { play?($0[0] & 0xF0, $0[1], $0[2]) } }
            guard !messages.isEmpty else { return }
            let stamp = list.pointee.packet.timeStamp, now = AVAudioTime.seconds(forHostTime: mach_absolute_time()), sent = stamp == 0 ? nil : AVAudioTime.seconds(forHostTime: stamp)
            let (time, isFound) = arrivals.withLock { arrivals in
                let stood = arrivals.clockStands
                return (arrivals.time(sent, now: now), arrivals.clockStands && !stood)
            }
            if isFound { log.notice("the keyboard's clock stands: its keys count when they come") }
            for message in messages where message[0] & 0xF0 == 0xB0 && (64...67).contains(message[1]) {
                DispatchQueue.main.async { self?.movePedal(Int(message[1]), message[2] >= 64, time) }
            }
            // A note-on with velocity 0 is a release.
            let keys = messages.filter { $0[0] < 0xA0 }.map { (note: Int($0[1]), down: $0[0] >= 0x90 && $0[2] > 0, velocity: $0[2]) }
            guard !keys.isEmpty else { return }
            let late = max(0, now - (sent ?? now)) * 1000
            log.notice("keys \(keys.map { $0.down ? "+\($0.note) at \($0.velocity)" : "-\($0.note)" }.joined(separator: " "), privacy: .public) after \(late) ms")
            let channel = messages.last { $0[0] < 0xA0 }![0] & 0x0F
            DispatchQueue.main.async {
                self?.channel = channel
                keys.forEach { self?.moveKey($0.note, $0.down, time, Int($0.velocity)) }
            }
        }
        let given = MIDIOutputPortCreate(client, "Output" as CFString, &output)
        if [made, input, given] != [noErr, noErr, noErr] { log.error("no MIDI: client \(made), input \(input), output \(given)") }
        central = CBCentralManager(delegate: self, queue: nil)
        refresh()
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
        if own == .confirm || number != 64 || keysDown.isEmpty { act(own) }
        if own == .confirm { onMoved?() }
    }

    private func moveKey(_ note: Int, _ down: Bool, _ time: Double, _ velocity: Int) {
        if down { keysDown.insert(note) } else { keysDown.remove(note) }
        if down {
            Store.shared.settings.room.hear(note)
            let number = Act.number(ofKey: note)
            pressed = number
            if learns(number) || acts[number].map(act) == true {
                keysTaken.insert(note)
                return
            }
        }
        if !down, keysTaken.remove(note) != nil { return }
        onKey?(note, down, time, velocity)
        if down { Notices.shared.played() }
    }

    private func learns(_ number: Int) -> Bool {
        guard let learn, number >= 1000 || Act.pedals.contains(number) else { return false }
        self.learn = nil
        learn(number)
        return true
    }

    /// What the app says by itself stands above every page.
    @discardableResult private func act(_ act: Act) -> Bool {
        let isUsed = Notices.shared.act(act) || pedalActions.last?.action(act) == true
        if isUsed { log.notice("act \("\(act)", privacy: .public)") }
        return isUsed
    }

    /// The user chose it; a new one is paired. `keys`: how many it has, where its name does not say so.
    func select(_ keyboard: Keyboard, keys: Int? = nil) {
        log.notice("keyboard chosen: \(keyboard.name)")
        leave(for: keyboard.id)
        if paired.book[keyboard.id] == nil { paired.pair(keyboard.id, keyboard.name, keys: keys) } else { paired.use(keyboard.id) }
        waitsSince = nil
        refresh()
    }

    /// The one in use gives way to another one: it gets its sound back, and its link ends.
    private func leave(for id: String) {
        guard let old = selectedID, old != id else { return }
        if silent { send([0xB0, 122, 127]) }
        guard UUID(uuidString: old) != nil else { return }
        if let peripheral = nearby[old] { central.cancelPeripheralConnection(peripheral) }
        MIDIBluetoothDriverDisconnect(old as CFString)
    }

    /// It is new again.
    func forget(_ id: String) {
        if id == selectedID { leave(for: "") }
        log.notice("keyboard forgotten: \(self.paired.book[id]?.name ?? id)")
        paired.forget(id)
        waitAnew()
    }

    /// The one in use has its time to come before another one takes over.
    private func waitAnew() {
        waitsSince = .now
        refresh()
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(3100)) { self.refresh() }
    }

    /// The first page opens or closes.
    func open(_ isOpen: Bool) {
        self.isOpen = isOpen
        // A new one that was switched off meanwhile is not found again.
        if isOpen { nearby = nearby.filter { paired.book[$0.key] != nil || $0.value.state != .disconnected } }
        scan(isOpen)
        if isOpen, connected == nil, waitsSince != nil { waitAnew() } else { refresh() }
    }

    /// The app is in front again: what was switched on meanwhile is there. A question of the iPad, as before a first link, was only in front of it: what was chosen is still waited for.
    func comeBack() { if connected == nil, waitsSince != nil { waitAnew() } else { refresh() } }
    /// The app is left: what was chosen and has not come until now is waited for no longer than any other.
    func goAway() { if connected == nil, waitsSince == nil { waitsSince = .now } }

    private func scan(_ on: Bool) {
        guard central.state == .poweredOn else { return log.notice("no search for keyboards: Bluetooth is \(self.central.state.rawValue), 5 is on") }
        if on { central.scanForPeripherals(withServices: [service]) } else { central.stopScan() }
    }

    func refresh() {
        var sources: [MIDISource] = []
        for index in 0..<MIDIGetNumberOfSources() {
            let source = MIDIGetSource(index)
            let driver = string(source, kMIDIPropertyDriverOwner) ?? ""
            var offline: Int32 = 0
            MIDIObjectGetIntegerProperty(source, kMIDIPropertyOffline, &offline)
            var number: Int32 = 0
            // One that is going is listed for a moment longer, without its number and its name: it is no new one, and the first page would jump for it.
            guard MIDIObjectGetIntegerProperty(source, kMIDIPropertyUniqueID, &number) == noErr, number != 0 else {
                log.notice("source without a number: it is going")
                continue
            }
            var entity = MIDIEntityRef(), device = MIDIDeviceRef()
            MIDIEndpointGetEntity(source, &entity)
            MIDIEntityGetDevice(entity, &device)
            let uuid = string(device, "BLE MIDI Device UUID" as CFString)
            let name = (uuid == nil ? nil : string(device, kMIDIPropertyName))
                ?? string(source, kMIDIPropertyDisplayName) ?? "MIDI keyboard"
            log.notice("source \(name, privacy: .public) driver=\(driver, privacy: .public) ble=\(uuid ?? "-", privacy: .public) offline=\(offline)")
            // The network session and the USB link to a Mac are always listed: the first is a keyboard once one is connected to it.
            let host = driver.contains("RTP") ? MIDINetworkSession.default().connections().first?.host.name : nil
            if offline != 0 || driver.contains("RTP") && host == nil || driver.contains("IDAM") { continue }
            sources.append(MIDISource(ref: source, number: number, name: name, device: device, deviceName: string(device, kMIDIPropertyName), uuid: uuid, host: host))
        }
        let online = paired.book.there(sources)

        online.forEach { paired.name($0.id, $0.name) }
        if isOpen, let next = paired.book.next(there: online.map(\.id), waits: waits) {
            leave(for: next)
            paired.use(next)
        }

        // By Bluetooth and on the cable at once, it is heard the way it is heard already: what comes both ways comes twice, some milliseconds apart.
        let ways = online.filter { $0.id == selectedID }.map(\.ports), ports = ways.first { !Set($0).isDisjoint(with: listening) } ?? ways.first ?? []
        if ports != listening {
            listening.forEach { MIDIPortDisconnectSource(port, $0) }
            arrivals.withLock { $0 = Arrivals() }
            // Of a pedal that was down when the link broke no end comes.
            if pedalsDown.contains(64) { onSustain?(false, AVAudioTime.seconds(forHostTime: mach_absolute_time())) }
            (pedalsDown, keysDown, keysTaken) = ([], [], [])
            Room.moved = 0
            if !ports.isEmpty {
                let status = ports.map { MIDIPortConnectSource(port, $0, UnsafeMutableRawPointer(bitPattern: UInt($0))) }.first { $0 != noErr } ?? noErr
                log.notice("connected \(self.selectedName, privacy: .public) status=\(status)\(ports.count > 1 ? " ports=\(ports.count)" : "", privacy: .public)")
                waitsSince = .now
            } else {
                log.notice("disconnected \(self.selectedName, privacy: .public)")
                // It went by itself. Where the user chose another one, that one is waited for and not left for this one again.
                if waitsSince != nil {
                    waitsSince = .now
                    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(3100)) { self.refresh() }
                }
            }
            listening = ports
            destination = ports.first.map { destination(of: $0) } ?? 0
            receives = destination != 0
            if !ports.isEmpty, !receives { log.notice("\(self.selectedName) takes no notes: nothing can be sent to it, \(MIDIGetNumberOfDestinations()) outputs are there") }
            isTold = false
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

        updateBluetoothLink()
    }

    /// Sends one message (status without channel, two data bytes), now or later: on the channel that the keyboard itself plays on, or on another one, counted from 0.
    func send(_ message: [UInt8], after seconds: Double = 0, channel other: UInt8? = nil) {
        guard destination != 0 else {
            if !isTold { log.notice("nothing is sent: \(self.listening.isEmpty ? "no keyboard is connected" : "\(self.selectedName) takes no notes")") }
            return isTold = true
        }
        send([message.reduce(UInt32(0x20)) { $0 << 8 | UInt32($1) } | UInt32(other ?? channel) << 16], after: seconds)
        log.detail("to the piano \(message)\(other.map { " on channel \($0 + 1)" } ?? "") in \(Int(seconds * 1000)) ms")
    }

    /// A message of the maker's own, without the bytes F0 and F7 around it.
    private func sendExclusive(_ bytes: [UInt8]) {
        guard destination != 0 else { return }
        send(exclusiveWords(bytes))
        log.notice("to the piano: \(bytes.map { String(format: "%02X", $0) }.joined(separator: " "), privacy: .public)")
    }

    private func send(_ words: [UInt32], after seconds: Double = 0) {
        var list = MIDIEventList()
        let packet = MIDIEventListInit(&list, ._1_0)
        _ = MIDIEventListAdd(&list, 256, packet, mach_absolute_time() + AVAudioTime.hostTime(forSeconds: seconds), words.count, words)
        let status = MIDISendEventList(output, destination, &list)
        if status != noErr { log.error("send failed: \(status)") }
    }

    /// Drops the messages whose time has not come yet.
    func cancel() { MIDIFlushOutput(destination) }

    private func setLocalControl() {
        guard destination != 0, let id = selectedID else { return }
        guard silent || UserDefaults.standard.string(forKey: "silenced") == id else { return }
        send([0xB0, 122, silent ? 0 : 127])
        log.notice("own sound of \(self.selectedName, privacy: .public) \(self.silent ? "off" : "on", privacy: .public)")
        UserDefaults.standard.set(silent ? id : nil, forKey: "silenced")
    }

    /// The input of the device that `source` belongs to; a virtual keyboard has no device, only a name.
    private func destination(of source: MIDIEndpointRef) -> MIDIEndpointRef {
        func device(_ endpoint: MIDIEndpointRef) -> MIDIDeviceRef {
            var entity = MIDIEntityRef(), device = MIDIDeviceRef()
            MIDIEndpointGetEntity(endpoint, &entity)
            MIDIEntityGetDevice(entity, &device)
            return device
        }
        let own = device(source)
        return (0..<MIDIGetNumberOfDestinations()).map(MIDIGetDestination).first {
            own != 0 ? device($0) == own
                : device($0) == 0 && string($0, kMIDIPropertyDisplayName) == string(source, kMIDIPropertyDisplayName)
        } ?? 0
    }

    /// Core MIDI owns the Bluetooth link once its source is online; until then this app asks for the link.
    /// A connect request has no timeout: it completes when the keyboard is switched on.
    private func updateBluetoothLink() {
        guard central?.state == .poweredOn else { return }
        for own in paired.book.all {
            guard let uuid = UUID(uuidString: own.id) else { continue }
            // All at once, so that the other one is there when its turn comes.
            let isWanted = listening.isEmpty && (own.id == selectedID || isOpen && waitsSince != nil)
            if nearby[own.id] == nil, isWanted { nearby[own.id] = central.retrievePeripherals(withIdentifiers: [uuid]).first }
            guard let peripheral = nearby[own.id] else {
                if isWanted { log.notice("no link asked: the iPad does not know \(own.name) \(own.id) any more, it has to be found") }
                continue
            }
            if !isWanted {
                if peripheral.state == .connected || peripheral.state == .connecting { central.cancelPeripheralConnection(peripheral) }
            } else if peripheral.state == .disconnected {
                log.notice("connecting \(own.name, privacy: .public)")
                central.connect(peripheral)
            }
        }
    }

    private func string(_ object: MIDIObjectRef, _ key: CFString) -> String? {
        var value: Unmanaged<CFString>?
        guard MIDIObjectGetStringProperty(object, key, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
}

extension Midi: @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetooth = central.state
        log.notice("bluetooth state=\(central.state.rawValue)")
        guard central.state == .poweredOn else {
            linked = nil
            return
        }
        for peripheral in central.retrieveConnectedPeripherals(withServices: [service]) {
            nearby[peripheral.identifier.uuidString] = peripheral
        }
        scan(true)
        refresh()
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi: NSNumber) {
        log.notice("found \(peripheral.name ?? "?", privacy: .public) \(peripheral.identifier, privacy: .public)")
        nearby[peripheral.identifier.uuidString] = peripheral
        refresh()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        log.notice("link up \(peripheral.name ?? "?", privacy: .public)")
        linked = peripheral.identifier.uuidString
        peripheral.delegate = self
        peripheral.discoverServices([service])
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if error != nil || peripheral.services?.isEmpty != false { log.notice("no MIDI service at \(peripheral.name ?? "?"): \(String(describing: error))") }
        for found in peripheral.services ?? [] {
            peripheral.discoverCharacteristics([characteristic], for: found)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard service.characteristics?.isEmpty == false else { return log.notice("no MIDI at \(peripheral.name ?? "?"): \(String(describing: error))") }
        let status = MIDIBluetoothDriverActivateAllConnections()
        log.notice("activate status=\(status)")
        refresh()
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        log.notice("link failed \(String(describing: error), privacy: .public)")
        retry()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        log.notice("link down \(String(describing: error), privacy: .public)")
        if linked == peripheral.identifier.uuidString { linked = nil }
        retry()
    }

    private func retry() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.refresh() }
    }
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
