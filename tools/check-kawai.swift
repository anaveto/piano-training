// Kawai.swift against a piano: one that answers, one of another make, one whose own sound the voice would change, one that its screen takes back.
import Foundation
import os

let log = Logger(OSLog.disabled)
nonisolated(unsafe) var bad = 0
func check(_ name: String, _ isRight: Bool, _ more: String = "") { if !isRight { bad += 1 }; print(isRight ? "ok " : "BAD", name, more) }

/// By REMOTE_PROTOCOL.md of int11/opengrand: only a port that has signed in gets answers and changes a part of its own.
@MainActor final class Piano {
    var answers = true, isMixed = false, signedIn = false, player: [UInt8] = [0x5F, 0x70, 0x00], part: [UInt8] = [], got: [[UInt8]] = [], open = 0
    var app: Kawai!
    /// How late it answers, and how late it speaks of a sign-out; nil: not at all, as nearly always.
    var delay = 0, farewell: Int?
    /// It keeps its answers until `go`: which comes first, the end of the wait or the answer, hangs on no clock.
    var isHeld = false, held: [[UInt8]] = []
    func go() { isHeld = false; held.forEach { app.receive($0) }; held = [] }
    func say(_ bytes: [UInt8]) {
        let message: [UInt8] = [0x40, 0x7F] + bytes
        if [0x10, 0x03].contains(bytes[0]) { open += 1 }
        var rest: [UInt8] = []
        let back = exclusiveMessages(exclusiveWords(message), &rest)
        check("the packets hold the message", back == [message] && rest.isEmpty)
        if isHeld { held.append(message); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(bytes[0] == 0x7E && bytes[3] == 0x01 ? farewell ?? 0 : delay)) { self.app.receive(message) }
    }
    func take(_ message: [UInt8]) {
        got.append(message)
        guard answers, Array(message.prefix(2)) == [0x40, 0x7F], Array(message[3...4]) == [0x08, 0x02] else { return }
        let what = Array(message.dropFirst(5))
        switch message[2] {
        case 0x7E: signedIn = what[1] == 1; if signedIn { say([0x7E, 0x04, 0x1E, 0x02, 0x00, 0x40]) } else if farewell != nil { say([0x7E, 0x04, 0x1E, 0x01, 0x00]) }
        case 0x02 where signedIn: say([0x10, 0x04, 0x1E, 0x55, 0x00, 0x00] + player); say([0x03, 0x04, 0x1E, 0x55, 0x00, 0x7F])
        case 0x10 where signedIn:
            if what[2] == 0x31, !isMixed { part = Array(what.dropFirst(3)) } else { player = Array(what.dropFirst(3)) }
            say([0x07, 0x04, 0x1E] + what.prefix(3))
        case 0x07: open -= 1
        default: break
        }
    }
}

@MainActor func run() async {
    func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
    /// Until it is so: a Mac with much else to do is late by any time.
    func until(_ isSo: () -> Bool) async { for _ in 0..<1000 where !isSo() { await wait(10) } }
    func pair() -> (Piano, Kawai) {
        let piano = Piano(), app = Kawai { [weak piano] in piano?.take($0) }
        piano.app = app
        return (piano, app)
    }
    var (piano, app) = pair(), clicks: [Bool] = []
    app.begin(voice: Kawai.voice)
    check("the first message is the sign-in", piano.got == [[0x40, 0x7F, 0x7E, 0x08, 0x02, 0x01, 0x01]])
    app.whenKnown { clicks.append($0) }
    check("a click waits for the answer", clicks.isEmpty)
    await wait(50)
    check("the piano clicks", clicks == [true] && app.state == .signedIn)
    check("the voice is on its own part, the player's sound as before", app.sings && piano.part == Kawai.voice && piano.player == [0x5F, 0x70, 0x00])
    check("each message of the piano is confirmed", piano.open == 0)
    app.end()
    check("the end signs out", piano.got.last == [0x40, 0x7F, 0x7E, 0x08, 0x02, 0x01, 0x00] && app.state == .out && !app.sings && !piano.signedIn)
    app.begin()
    await wait(50)
    check("without a singer no sound is touched", app.state == .signedIn && !app.sings && piano.got.last?[2] == 0x7E)
    app.begin(voice: Kawai.violin)
    await wait(50)
    check("then a violin: its sound on the second channel, and nobody takes it for the singer", piano.part == Kawai.violin && app.sings(Kawai.violin) && !app.sings(Kawai.voice) && piano.player == [0x5F, 0x70, 0x00])
    app.begin()
    let count = piano.got.count
    app.relink(false)
    check("without a link there is no metronome", app.state == .out)
    app.relink(true)
    await wait(50)
    check("a new link signs in again", app.state == .signedIn && piano.got.count == count + 1)
    piano.say([0x7E, 0x04, 0x1E, 0x01, 0x00])
    await wait(20)
    clicks = []
    app.whenKnown { clicks.append($0) }
    check("the piano's screen took over: the iPad clicks, and the app does not fight for it", clicks == [false] && app.state == .refused && piano.got.count == count + 1)

    clicks = []
    app.end()
    app.begin(voice: false)
    app.whenKnown { clicks.append($0) }
    await wait(50)
    check("the next time it is asked again, and the piano clicks", clicks == [true] && app.state == .signedIn && piano.got.count == count + 2)

    // Signed out and in again: whenever the piano speaks of the first, before, between and after its answer to the second, it clicks in the end, and no click before that is lost.
    for (gap, farewell, delay) in [0, 20, 41, 120].flatMap({ gap in [0, 10, 41, 45, 80, 200, 600].flatMap { farewell in [0, 37, 53].map { (gap, farewell, $0) } } }) {
        (piano, app) = pair()
        (piano.farewell, piano.delay) = (farewell, delay)
        app.begin(voice: true)
        await wait(90)
        app.end()
        if gap > 0 { await wait(gap) }
        clicks = []
        app.begin(voice: true)
        app.whenKnown { clicks.append($0) }
        await wait(farewell + 3 * delay + 60)
        app.whenKnown { clicks.append($0) }
        await wait(100)
        // On a full Mac its last answer comes later.
        for _ in 0..<60 where clicks.count < 2 || app.state != .signedIn || !app.sings { await wait(50) }
        if clicks != [true, true] || app.state != .signedIn || !app.sings { check("out and in again after \(gap) ms, its word on it after \(farewell) ms, its answers after \(delay) ms: the piano clicks", false, "\(clicks) \(app.state) sings \(app.sings)") }
    }
    check("out and in again in 84 ways", true)
    (piano, app) = pair()
    piano.farewell = 30
    app.begin(voice: false)
    await wait(50)
    app.end()
    await wait(80)
    check("signed out it stays, whatever the piano says of it", app.state == .out)
    (piano, app) = pair()
    piano.isHeld = true
    clicks = []
    let asked = ContinuousClock.now
    app.begin(voice: false)
    app.whenKnown { clicks.append($0) }
    await until { !clicks.isEmpty }
    check("no answer in time: the iPad clicks, and not before the 300 ms are over", clicks == [false] && app.state == .refused && .now - asked >= .milliseconds(300))
    piano.go()
    app.whenKnown { clicks.append($0) }
    check("the answer comes late: from then on the piano clicks", clicks == [false, true] && app.state == .signedIn)

    (piano, app) = pair()
    piano.answers = false
    clicks = []
    app.begin(voice: Kawai.voice)
    app.whenKnown { clicks.append($0) }
    await until { !clicks.isEmpty }
    check("no answer: the iPad clicks", clicks == [false] && app.state == .refused && !app.sings)
    check("and nothing but the sign-in was sent", piano.got.count == 1)
    app.end()
    app.begin(voice: Kawai.voice)
    check("it is not asked again on this link", piano.got.count == 1)
    app.relink(true)
    check("but on the next", piano.got.count == 2)

    (piano, app) = pair()
    piano.isMixed = true
    app.begin(voice: Kawai.voice)
    await wait(80)
    check("a voice that changes the player's sound is not used, and the sound is put back", !app.sings && piano.player == [0x5F, 0x70, 0x00] && app.state == .signedIn)
    var rest: [UInt8] = []
    let long = (0..<40).map { UInt8($0) }, words = exclusiveWords(long)
    var back: [[UInt8]] = []
    for start in stride(from: 0, to: words.count, by: 2) { back += exclusiveMessages([0x10FE0000] + Array(words[start..<start + 2]), &rest) }
    check("a long message in single packets, with other ones between", back == [long])
    print(bad == 0 ? "all checks passed" : "\(bad) BAD")
    exit(bad == 0 ? 0 : 1)
}
Task { @MainActor in await run() }
dispatchMain()
