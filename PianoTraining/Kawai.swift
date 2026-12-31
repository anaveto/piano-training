import Foundation

/// What a Kawai piano plays beside its keys: the clicks of its metronome and its drums on MIDI channel 10 and a second sound on channel 2. It keeps them apart
/// from the player's sound only for a program that has signed in as Kawai's own app does; before that both channels play what the player has chosen.
/// So nothing is sent there without the piano's answer. After the last note the app signs out, and the piano's screen has the piano again.
/// The messages: github.com/int11/opengrand, REMOTE_PROTOCOL.md, and github.com/owulveryck/kawai-ca99.
@MainActor
final class Kawai {
    /// `refused`: no answer came, or the piano has taken its sounds back.
    enum State { case out, asked, signedIn, refused }
    private(set) var state = State.out { didSet { if state != oldValue { log.notice("the piano's own metronome and voice: \(String(describing: self.state), privacy: .public)") } } }
    /// The second sound stands on its channel, and the player's sound is the same as before.
    private(set) var sings = false
    func sings(_ sound: [UInt8]?) -> Bool { sings && wanted.voice == sound }

    private let send: ([UInt8]) -> Void
    /// Whether they are wanted, and with which second sound.
    private var wanted: (on: Bool, voice: [UInt8]?) = (false, nil)
    /// What waits for the answer; it gets to know whether the piano plays it.
    private var waiting: [(Bool) -> Void] = []
    private var deadline: Task<Void, Never>?
    /// It has answered on this link, so it is asked again the next time.
    private var answers = false
    /// When the app signed out last, until the piano has said something of it.
    private var left: ContinuousClock.Instant?
    /// The player's sound as the piano gave it before the voice was set.
    private var sound: [UInt8]?
    private var asks = false
    /// Bank and program of its sounds (MIDI Settings Manual of the CA901 and CA701, "Program change number list"): "Pop Aah", "Wood Bass", "Violin", "Cello" and "Flute".
    static let voice: [UInt8] = [0x5F, 0x28, 0x35], bass: [UInt8] = [0x5F, 0x01, 0x20], violin: [UInt8] = [0x79, 0x00, 0x28], cello: [UInt8] = [0x79, 0x00, 0x2A], flute: [UInt8] = [0x79, 0x00, 0x49]
    private static let players: [UInt8] = [0x55, 0x00, 0x00], singers: [UInt8] = [0x55, 0x00, 0x31]

    init(send: @escaping ([UInt8]) -> Void) { self.send = send }

    func begin(voice: [UInt8]? = nil) {
        if let voice, voice != wanted.voice { sings = false }
        wanted = (true, voice)
        if state == .out || state == .refused && answers { ask() } else if state == .signedIn, voice != nil, !sings { compare() }
    }

    func end() {
        wanted = (false, nil)
        if state == .signedIn || state == .asked {
            tell(0x7E, [0x01, 0x00])
            left = .now
        }
        leave(to: state == .refused ? .refused : .out)
    }

    /// The link to the piano is a new one, or there is none.
    func relink(_ isThere: Bool) {
        leave(to: .out)
        (answers, left) = (false, nil)
        if isThere, wanted.on { ask() }
    }

    /// At once when it is known whether the piano plays, else with its answer.
    func whenKnown(_ work: @escaping (_ byPiano: Bool) -> Void) {
        if state == .asked { waiting.append(work) } else { work(state == .signedIn) }
    }

    func receive(_ message: [UInt8]) {
        guard message.count >= 7, message[0] == 0x40 else { return }
        let what = Array(message[5...].prefix(3)), values = Array(message.dropFirst(8))
        switch message[2] {
        // Also one that comes after the time to wait for it.
        case 0x7E where what.starts(with: [0x02, 0x00]) && (state == .asked || state == .refused && wanted.on):
            deadline?.cancel()
            answers = true
            state = .signedIn
            settle()
            if wanted.voice != nil { compare() }
        case 0x7E where what.starts(with: [0x01, 0x00]) || what.starts(with: [0x00, 0x00]):
            guard state != .out else { left = nil; break }
            // After the app has just signed out and in again this may be the end of the time before: once 80 ms late, after the answer to the new sign-in (30 December 2026).
            // Whether the piano still knows the app shows when it is asked again.
            if let own = left, .now - own < Self.late {
                left = nil
                ask()
            } else { leave(to: .refused) }   // Its own screen or another program has taken over, or it goes off.
        case 0x10, 0x03:
            // It repeats each of these until it is told that it came.
            if state == .signedIn { tell(0x07, what) }
            if asks, message[2] == 0x10, what == Self.players { heard(values) }
        default: break
        }
    }

    /// So long after a sign-out the piano may still speak of it.
    private static let late = Duration.seconds(1)

    private func ask() {
        deadline?.cancel()
        (state, sings, sound, asks) = (.asked, false, nil, false)
        tell(0x7E, [0x01, 0x01])
        deadline = Task { [weak self] in
            guard (try? await Task.sleep(for: .milliseconds(300))) != nil, let self, self.state == .asked else { return }
            self.leave(to: .refused)
        }
    }

    private func leave(to state: State) {
        deadline?.cancel()
        (self.state, sings, sound, asks) = (state, false, nil, false)
        settle()
    }

    private func settle() {
        let all = waiting
        waiting = []
        all.forEach { $0(state == .signedIn) }
    }

    /// The player's sound is asked for before the voice is set and after it. Another one is put back, and the voice is not used.
    private func compare() {
        guard !asks else { return }
        (asks, sound) = (true, nil)
        tell(0x02, Self.players)
    }

    private func heard(_ now: [UInt8]) {
        guard let before = sound else {
            sound = now
            tell(0x10, Self.singers + (wanted.voice ?? Self.voice))
            tell(0x02, Self.players)
            return
        }
        asks = false
        sings = now == before
        if !sings {
            log.error("the voice changed the player's sound \(before, privacy: .public) to \(now, privacy: .public): put back")
            tell(0x10, Self.players + before)
        }
    }

    private func tell(_ function: UInt8, _ rest: [UInt8]) { send([0x40, 0x7F, function, 0x08, 0x02] + rest) }
}
