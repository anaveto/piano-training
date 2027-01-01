import Foundation

/// Keyboards that a test switches on and plays, in the place of Core MIDI and Bluetooth. What the app asks of them and sends them is written down.
@MainActor final class Cables: MidiLines {
    /// A keyboard as Core MIDI lists it: with a number for the device and one for each of its ports.
    struct Keys {
        let name: String
        /// By Bluetooth it has one.
        var uuid: String?
        var ports: [(ref: UInt32, name: String?)]
        /// 0: a virtual one, which has only a name.
        var device: UInt32 = 0
        var driver = "", isOffline = false, takesNotes = true
    }
    nonisolated static let pianoID = "CA701000-0000-4000-8000-000000000001", smallID = "5A250000-0000-4000-8000-000000000002", otherID = "07000000-0000-4000-8000-000000000003"
    nonisolated static let piano = Keys(name: "CA701 MIDI", uuid: pianoID, ports: [(11, "CA701 MIDI Bluetooth")], device: 10)
    nonisolated static let small = Keys(name: "SMK25Mini", uuid: smallID, ports: [(21, "SMK25Mini Bluetooth")], device: 20)
    /// The small one on its cable: two ports, and another name.
    nonisolated static let smallOnCable = Keys(name: "SINCO SMK25Mini", ports: [(32, "SINCO SMK25Mini-Privat"), (31, "SINCO SMK25Mini-Master")], device: 30)

    /// A keyboard that is seen by Bluetooth.
    final class Seen: Nearby {
        let identifier: UUID, name: String?
        var link = BluetoothLink.disconnected
        init(_ keys: Keys) { (identifier, name) = (UUID(uuidString: keys.uuid!)!, keys.name) }
        init(_ id: String, _ name: String?) { (identifier, self.name) = (UUID(uuidString: id)!, name) }
    }

    let book = Keyboards(scratch.appending(path: "keyboards-\(UUID().uuidString).json"))
    /// The settings of the app, as its pages have them; how often the first page was told to look anew, and few keys were looked at.
    var settings = Settings(), looks = 0, measured = 0
    private(set) weak var midi: Midi!

    /// The app starts. What was paired before stands in `book` already.
    func start() -> Midi {
        book.serve({ [unowned self] in settings }, { [unowned self] in settings = $0 }, next: { [unowned self] in looks += 1 }, measure: { [unowned self] in measured += 1 })
        return Midi(book, self) { [unowned self] in settings.room }
    }

    // MARK: What the player does

    private var there: [Keys] = []
    /// They are switched on, or their cable is put in. Core MIDI lists what came last first here.
    func on(_ keys: Keys...) {
        there = keys + there
        midi.refresh()
    }
    func off(_ keys: Keys...) {
        there.removeAll { one in keys.contains { $0.ports[0].ref == one.ports[0].ref } }
        midi.refresh()
    }
    /// Switched on while the app is not in front: nothing tells it.
    func quietly(_ keys: Keys) { there = [keys] + there }
    /// So many seconds go by.
    func wait(_ seconds: Double) async { await go(seconds) }

    /// These keys and pedals come in one packet, through the first port that the app listens to or through this one. `stamp`: the time that the keyboard gives them.
    func play(_ messages: [UInt8]..., port: UInt32? = nil, stamp: Double? = nil) async {
        guard let port = port ?? heard.first, heard.contains(port) else { return }
        await come([messages.map { 0x2000_0000 | UInt32($0[0]) << 16 | UInt32($0[1]) << 8 | UInt32($0[2]) }], port, stamp)
    }
    func come(_ packets: [[UInt32]], _ port: UInt32 = 11, _ stamp: Double? = nil) async {
        midi.hear(packets.map { ($0, stamp) }, from: UInt(port))
        await Waiting.shared.others()
    }
    /// A busy iPad hands over at once what came one after the other, each packet with its own stamp.
    func together(_ packets: (stamp: Double?, messages: [[UInt8]])..., port: UInt32 = 11) async {
        midi.hear(packets.map { packet in (packet.messages.map { 0x2000_0000 | UInt32($0[0]) << 16 | UInt32($0[1]) << 8 | UInt32($0[2]) }, packet.stamp) }, from: UInt(port))
        await Waiting.shared.others()
    }

    // MARK: Core MIDI

    /// How often it was asked what is there.
    private(set) var asked = 0
    /// The ports that the app listens to.
    private(set) var heard: [UInt32] = []
    /// What the app sent: when it sounds, the message with its channel, and where it goes to. A message of the maker's own is in `own`.
    private(set) var sent: [(at: Double, message: [UInt8], to: UInt32)] = [], own: [[UInt8]] = [], dropped: [UInt32] = []
    /// A piano of Kawai's that answers.
    var kawai: KawaiTests.Piano?
    var host: String?

    func begin(_ midi: Midi) { self.midi = midi }
    var sources: [MIDIEnd] {
        asked += 1
        return there.flatMap { keys in keys.ports.map { MIDIEnd(ref: $0.ref, number: $0.name == nil ? 0 : Int32($0.ref), name: $0.name, driver: keys.driver, isOffline: keys.isOffline, device: keys.device, deviceName: keys.device == 0 ? nil : keys.name, uuid: keys.uuid) } }
    }
    /// A port for what it is to play has the number of the other one and 100 more.
    var destinations: [MIDIEnd] {
        there.filter(\.takesNotes).flatMap { keys in keys.ports.map { MIDIEnd(ref: $0.ref + 100, number: Int32($0.ref + 100), name: $0.name, device: keys.device, deviceName: keys.name) } }
    }
    func listen(to source: UInt32) -> Int32 {
        heard.append(source)
        return 0
    }
    func leave(_ source: UInt32) { heard.removeAll { $0 == source } }
    private var rest: [UInt8] = []
    func send(_ words: [UInt32], to destination: UInt32, after seconds: Double) {
        for bytes in exclusiveMessages(words, &rest) {
            own.append(bytes)
            kawai?.take(bytes)
        }
        if words[0] >> 28 == 2 { sent.append((Clock.now + seconds, [16, 8, 0].map { UInt8(words[0] >> $0 & 0xFF) }, destination)) }
    }
    func drop(_ destination: UInt32) { dropped.append(destination) }
    /// Only what comes from here on is looked at.
    func clear() { (sent, own, dropped, linked, unlinked, released) = ([], [], [], [], [], []) }
    /// What the piano has said comes to the app.
    func answer() async {
        while let all = kawai?.says, !all.isEmpty {
            kawai?.says = []
            await come(all.map(exclusiveWords))
        }
    }

    // MARK: Bluetooth

    /// The keyboards that the iPad knows from before.
    var known: [Seen] = []
    /// The names of those that the app asked for a link and took it from, and what it let go of.
    private(set) var linked: [String] = [], unlinked: [String] = [], released: [String] = []
    private(set) var searches = false

    func search(_ on: Bool) { searches = on }
    func known(_ id: UUID) -> (any Nearby)? { known.first { $0.identifier == id } }
    func link(_ near: any Nearby) {
        linked.append(near.name ?? "")
        (near as! Seen).link = .connecting
    }
    func unlink(_ near: any Nearby) {
        unlinked.append(near.name ?? "")
        (near as! Seen).link = .disconnected
    }
    func release(_ id: String) { released.append(id) }
}
