import AVFoundation
import CoreBluetooth
import CoreMIDI

extension Midi {
    /// One for the whole app: two would hear each key twice.
    static let shared: Midi = {
        Keyboards.shared.serve({ Store.shared.settings }, { Store.shared.settings = $0 },
                               // What is still being set up at the start is waited for.
                               next: { Task { @MainActor in Courses.shared.adopt(Store.shared.settings) } }, measure: { Task { @MainActor in Library.shared.measure() } })
        return Midi(.shared, SystemMidi()) { Store.shared.settings.room }
    }()
}

/// Core MIDI and Bluetooth. What is done with a keyboard is decided in Midi.swift.
@MainActor final class SystemMidi: NSObject, MidiLines {
    private weak var midi: Midi?
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private var output = MIDIPortRef()
    private var central: CBCentralManager!
    private let service = CBUUID(string: "03B80E5A-EDE8-4B33-A751-6CE34EC4C700")
    private let characteristic = CBUUID(string: "7772E5DB-3868-4112-A1A9-F2669D106BF3")

    func begin(_ midi: Midi) {
        self.midi = midi
        let made = MIDIClientCreateWithBlock("Piano Training" as CFString, &client) { [weak midi] message in
            guard message.pointee.messageID == .msgSetupChanged else { return }
            DispatchQueue.main.async { midi?.refresh() }
        }
        NotificationCenter.default.addObserver(forName: Notification.Name(rawValue: MIDINetworkNotificationSessionDidChange), object: nil, queue: .main) { [weak midi] _ in MainActor.assumeIsolated { midi?.refresh() } }
        let input = MIDIInputPortCreateWithProtocol(client, "Input" as CFString, ._1_0, &port) { [weak midi] list, port in
            midi?.hear(list.unsafeSequence().map { packet in
                let stamp = packet.pointee.timeStamp
                return (Array(packet.words()), stamp == 0 ? nil : AVAudioTime.seconds(forHostTime: stamp))
            }, from: UInt(bitPattern: port))
        }
        let given = MIDIOutputPortCreate(client, "Output" as CFString, &output)
        if [made, input, given] != [noErr, noErr, noErr] { log.error("no MIDI: client \(made), input \(input), output \(given)") }
        central = CBCentralManager(delegate: self, queue: nil)
    }

    var sources: [MIDIEnd] { (0..<MIDIGetNumberOfSources()).map { end(MIDIGetSource($0)) } }
    var destinations: [MIDIEnd] { (0..<MIDIGetNumberOfDestinations()).map { end(MIDIGetDestination($0)) } }
    var host: String? { MIDINetworkSession.default().connections().first?.host.name }

    private func end(_ ref: MIDIEndpointRef) -> MIDIEnd {
        var number: Int32 = 0, offline: Int32 = 0, entity = MIDIEntityRef(), device = MIDIDeviceRef()
        MIDIObjectGetIntegerProperty(ref, kMIDIPropertyUniqueID, &number)
        MIDIObjectGetIntegerProperty(ref, kMIDIPropertyOffline, &offline)
        MIDIEndpointGetEntity(ref, &entity)
        MIDIEntityGetDevice(entity, &device)
        return MIDIEnd(ref: ref, number: number, name: string(ref, kMIDIPropertyDisplayName), driver: string(ref, kMIDIPropertyDriverOwner) ?? "", isOffline: offline != 0,
                       device: device, deviceName: string(device, kMIDIPropertyName), uuid: string(device, "BLE MIDI Device UUID" as CFString))
    }

    func listen(to source: UInt32) -> Int32 { MIDIPortConnectSource(port, source, UnsafeMutableRawPointer(bitPattern: UInt(source))) }
    func leave(_ source: UInt32) { MIDIPortDisconnectSource(port, source) }

    func send(_ words: [UInt32], to destination: UInt32, after seconds: Double) {
        var list = MIDIEventList()
        let packet = MIDIEventListInit(&list, ._1_0)
        _ = MIDIEventListAdd(&list, 256, packet, mach_absolute_time() + AVAudioTime.hostTime(forSeconds: seconds), words.count, words)
        let status = MIDISendEventList(output, destination, &list)
        if status != noErr { log.error("send failed: \(status)") }
    }
    func drop(_ destination: UInt32) { MIDIFlushOutput(destination) }

    func search(_ on: Bool) { if on { central.scanForPeripherals(withServices: [service]) } else { central.stopScan() } }
    func known(_ id: UUID) -> (any Nearby)? { central.retrievePeripherals(withIdentifiers: [id]).first }
    func link(_ near: any Nearby) { if let own = near as? CBPeripheral { central.connect(own) } }
    func unlink(_ near: any Nearby) { if let own = near as? CBPeripheral { central.cancelPeripheralConnection(own) } }
    func release(_ id: String) { MIDIBluetoothDriverDisconnect(id as CFString) }

    private func string(_ object: MIDIObjectRef, _ key: CFString) -> String? {
        var value: Unmanaged<CFString>?
        guard MIDIObjectGetStringProperty(object, key, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
}

extension CBPeripheral: Nearby {
    var link: BluetoothLink { BluetoothLink(rawValue: state.rawValue) ?? .disconnected }
}

extension SystemMidi: @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        midi?.turned(Bluetooth(rawValue: central.state.rawValue) ?? .unknown) { central.retrieveConnectedPeripherals(withServices: [service]) }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi: NSNumber) {
        midi?.found(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        midi?.linkCame(peripheral)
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
        midi?.refresh()
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        midi?.linkFailed(error)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        midi?.linkWent(peripheral, error)
    }
}
