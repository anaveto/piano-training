import AVFoundation
import SwiftUI
import Testing

/// Free play: what these keys are called, how they are written, and what stands on the page while hands and pedal move.
@MainActor struct FreePlayTests {
    init() { begin() }

    // MARK: The name of the chord

    nonisolated private static let chords: [([Int], String)] = [
        ([60, 64, 67], "C"), ([64, 67, 72], "C/E"), ([67, 72, 76], "C/G"), ([36, 48, 64, 67, 72], "C"), ([57, 60, 64], "Am"), ([60, 64, 69], "Am/C"), ([64, 69, 72], "Am/E"),
        ([55, 59, 62, 65], "G7"), ([59, 62, 65, 67], "G7/B"), ([62, 65, 67, 71], "G7/D"), ([53, 55, 59, 62], "G/F"), ([63, 67, 70, 74], "E♭maj7"), ([62, 65, 69, 72], "Dm7"), ([57, 60, 64, 67], "Am7"), ([60, 64, 67, 69], "C6"),
        ([60, 65, 67], "Csus4"), ([60, 62, 67], "Csus2"), ([60, 64, 67, 74], "Cadd9"), ([50, 60, 64, 67], "C/D"), ([60, 64, 68], "Caug"), ([59, 62, 65], "Bdim"), ([59, 62, 65, 68], "Bdim7"), ([59, 62, 65, 69], "Bm7♭5"),
        ([54, 58, 61], "G♭"), ([56, 60, 63], "A♭"), ([48, 55, 64, 70, 74], "C9"), ([55, 65, 71, 76], "G13"), ([48, 55], "C5"), ([48, 54, 58, 61], "G♭/C"), ([57, 63, 67, 70], "E♭/A"),
        ([0, 4, 7], "C"), ([60, 65, 68, 71], "Fdim/C"), ([48, 61, 65, 68, 72], "D♭/C"), ([48, 61, 65, 68, 71], "D♭7/C"), ([48, 62, 66, 69, 73], "Dmaj7/C"),
    ]
    /// As musicians write them, over the lowest key; the same notes in both hands or an octave higher are the same chord.
    @Test(arguments: chords) func aChordHasItsName(_ keys: [Int], _ name: String) { #expect(Chord.named(keys)?.symbol == name) }

    nonisolated private static let withoutFifth: [([Int], String)] = [([48, 64, 70], "C7"), ([50, 65, 72], "Dm7"), ([48, 64, 71], "Cmaj7"), ([48, 64, 70, 74], "C9")]
    /// A seventh or ninth chord is often played without its fifth.
    @Test(arguments: withoutFifth) func theFifthMayBeMissing(_ keys: [Int], _ name: String) { #expect(Chord.named(keys)?.symbol == name) }

    nonisolated private static let none: [[Int]] = [[60], [60, 72], [60, 64], [60, 61, 62], [60, 62, 64], Array(21...108), []]
    /// One key, a third, neighbours and all keys at once are no chord: an incomplete one that nobody writes is none either.
    @Test(arguments: none) func noChord(_ keys: [Int]) { #expect(Chord.named(keys) == nil) }

    // MARK: The notes

    nonisolated private static let written: [([Int], String)] = [
        ([60], "C"), ([61], "C♯"), ([63], "E♭"), ([66], "F♯"), ([68], "A♭"), ([70], "B♭"), ([60, 63], "C  E♭"), ([62, 66], "D  F♯"), ([59, 63, 66], "B  D♯  F♯"), ([63, 66, 70], "E♭  G♭  B♭"), ([64, 67, 72], "E  G  C"), ([48, 52, 55, 60], "C  E  G"),
    ]
    /// What the page writes below the chord, and the same letters stand on the staff.
    @Test(arguments: written) func theNotesAreWritten(_ keys: [Int], _ names: String) {
        let play = played(keys)
        #expect(play.names == names && play.notes.map(\.key) == keys)
    }

    // MARK: Hands and pedal

    /// Struck one after the other within a few hundredths of a second, and held.
    private func played(_ keys: [Int], at time: Double = 10) -> FreePlay {
        var play = FreePlay()
        for (place, key) in keys.enumerated() { play.key(key, true, at: time + 0.01 * Double(place)) }
        return play
    }

    @Test func nothingIsShownBeforeTheFirstKey() {
        var play = FreePlay()
        play.rest()
        #expect(play.shown.isEmpty && play.chord == nil && play.names == "")
    }

    /// The fingers leave a chord one after the other: it stays whole, to be read until the next key, also a short one.
    @Test(arguments: [1, 0.12]) func aChordStaysAfterTheHands(_ held: Double) {
        var play = played([60, 64, 67])
        for (key, later) in [(67, 0.0), (60, 0.03), (64, 0.1)] {
            play.key(key, false, at: 10 + held + later)
            #expect(play.shown == [60, 64, 67])
        }
        play.rest()
        #expect(play.shown == [60, 64, 67])
        play.key(65, true, at: 12)
        #expect(play.shown == [65])
    }

    /// In legato the next key is struck before the last one goes up: one note at a time is shown.
    @Test func legatoIsOneNoteAfterTheOther() {
        var play = played([60])
        play.key(62, true, at: 10.5)
        #expect(play.shown == [60, 62])
        play.key(60, false, at: 10.55)
        #expect(play.shown == [62])
    }

    /// Struck key by key and held, then left: as whole as one that was struck at once.
    @Test func aChordThatWasBuiltUpStaysAfterTheHands() {
        var play = FreePlay()
        for (key, time) in [(60, 10.0), (64, 10.5), (67, 11.0)] { play.key(key, true, at: time) }
        for (key, time) in [(60, 13.0), (64, 13.03), (67, 13.1)] {
            play.key(key, false, at: time)
            #expect(play.shown == [60, 64, 67])
        }
        play.rest()
        #expect(play.shown == [60, 64, 67])
    }

    /// A finger that leaves a chord for good leaves the page, too, once nothing else moves.
    @Test func whatIsHeldOnStays() {
        var play = played([60, 64, 67])
        play.key(67, false, at: 12)
        #expect(play.shown == [60, 64, 67])
        play.rest()
        #expect(play.shown == [60, 64])
    }

    /// Over a bass that is held the tune changes, and the bass stays.
    @Test func aBassUnderATune() {
        var play = played([36])
        for (key, time) in [(64, 11.0), (65, 11.5), (67, 12.0)] {
            play.key(key, true, at: time)
            play.key(key, false, at: time + 0.4)
            #expect(play.shown == [36, key])
        }
    }

    /// The pedal holds what the fingers have left: a broken chord is one. Without the pedal it ends, and the last picture stays.
    @Test func thePedalHolds() {
        var play = FreePlay()
        play.pedal(true, at: 9)
        for (place, key) in [48, 55, 64].enumerated() {
            play.key(key, true, at: 10 + Double(place))
            play.key(key, false, at: 10.5 + Double(place))
        }
        play.rest()
        #expect(play.shown == [48, 55, 64] && play.chord?.symbol == "C")
        play.pedal(false, at: 14)
        play.rest()
        #expect(play.shown == [48, 55, 64])
        play.key(62, true, at: 15)
        #expect(play.shown == [62])
    }

    /// The usual way with the pedal: the next chord is struck, then the pedal goes up and down. The chord before goes with it.
    @Test func thePedalIsChanged() {
        var play = FreePlay()
        play.pedal(true, at: 9)
        for key in [60, 64, 67] { play.key(key, true, at: 10) }
        for key in [60, 64, 67] { play.key(key, false, at: 10.8) }
        for key in [65, 69, 72] { play.key(key, true, at: 11) }
        #expect(play.shown == [60, 64, 65, 67, 69, 72])
        play.pedal(false, at: 11.1)
        play.pedal(true, at: 11.2)
        #expect(play.shown == [65, 69, 72] && play.chord?.symbol == "F")
    }

    /// The same key again and again is one note all the time, with the pedal as well.
    @Test(arguments: [false, true]) func quickRepeats(_ hasPedal: Bool) {
        var play = FreePlay(hasPedal: hasPedal)
        for place in 0..<20 {
            play.key(60, true, at: 10 + 0.08 * Double(place))
            #expect(play.shown == [60])
            play.key(60, false, at: 10.04 + 0.08 * Double(place))
            #expect(play.shown == [60])
        }
    }

    /// The lowest and the highest key of a piano are there, and so is what the octave buttons of a small keyboard move beyond them, as far as MIDI goes.
    @Test(arguments: [([21, 108], "A  C"), ([0, 127], "C  G"), ([3, 20, 109], "E♭  A♭  D♭"), ([0, 4, 7], "C  E  G")]) func theEnds(_ keys: [Int], _ names: String) {
        let play = played(keys)
        #expect(play.shown == keys && play.names == names && play.notes.map(\.key) == keys)
    }

    /// Every one of them by itself: written as the key that it is, and whole on the staves.
    @Test func everyKey() {
        for key in 0...127 {
            let play = played([key]), one = staff([key], in: CGSize(width: 352, height: 700))
            #expect(play.notes.map(\.key) == [key] && hasAll(one, 1, right: staff([], in: CGSize(width: 352, height: 700)).glyphs.boundingRect.maxX), "\(key)")
        }
    }

    /// A forearm on the keys: all are there, each name once.
    @Test func allKeysAtOnce() {
        let play = played(Array(21...108))
        #expect(play.notes.map(\.key) == Array(21...108) && play.names.components(separatedBy: "  ").count == 12)
    }

    /// The page opens while keys are held: they are on it, and go as others do.
    @Test func heldAsThePageOpens() {
        var play = FreePlay(held: [60, 64, 67], hasPedal: false)
        #expect(play.chord?.symbol == "C")
        play.key(62, true, at: 10)
        play.key(60, false, at: 10.1)
        play.key(64, false, at: 10.1)
        play.key(67, false, at: 10.1)
        #expect(play.shown == [62])
    }

    /// The keyboard goes while keys and pedal are down: what it shows stays, and after it has come back nothing of that is held.
    @Test func theKeyboardGoes() {
        var play = played([60, 64, 67])
        play.pedal(true, at: 11)
        play.leave()
        #expect(play.shown == [60, 64, 67])
        play.key(62, true, at: 20)
        play.key(62, false, at: 20.5)
        play.key(64, true, at: 21)
        #expect(play.shown == [64])
    }

    /// The piano of the iPad has a sound for each of them, computed here without any output.
    @Test func everyKeySounds() throws {
        let engine = AVAudioEngine(), piano = AVAudioUnitSampler(), format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2))
        engine.attach(piano)
        engine.connect(piano, to: engine.mainMixerNode, format: nil)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        try piano.loadSoundBankInstrument(at: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../PianoTraining/Piano.sf2").standardized, program: 0, bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: 0)
        try engine.start()
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4096)), sound = try #require(buffer.floatChannelData)[0]
        func loudest(_ blocks: Int) throws -> Float {
            try (0..<blocks).map { _ in
                _ = try engine.renderOffline(4096, to: buffer)
                return (0..<Int(buffer.frameLength)).map { abs(sound[$0]) }.max() ?? 0
            }.max() ?? 0
        }
        for key in UInt8(0)...127 {
            piano.startNote(key, withVelocity: 80, onChannel: 0)
            #expect(try loudest(3) > 0.02, "key \(key)")
            piano.stopNote(key, onChannel: 0)
            piano.sendController(120, withValue: 0, onChannel: 0)
            _ = try loudest(2)
        }
    }

    // MARK: The staves

    private func staff(_ keys: [Int], in area: CGSize) -> StaffLayout { StaffLayout.fitting(keys.isEmpty ? [] : [played(keys).notes], StaffLayout.Room.all, 0, nil, in: area) }

    nonisolated private static let many: [[Int]] = [[60], [60, 64, 67], [28, 86], [61, 63, 66, 68, 70], [49, 51, 54, 56, 58, 61, 63, 66, 68, 70], Array(48...72), [21, 33, 96, 108], [0, 126]]
    /// The staves do not move, whatever is played, and all of it has its place on them, right of the clefs: also the signs of ten black keys, both ends of the piano, and what lies beyond them. In a narrow window, too, there is one pair of them.
    @Test(arguments: many, [CGSize(width: 1100, height: 500), CGSize(width: 352, height: 700)]) func theStavesStandStill(_ keys: [Int], _ area: CGSize) {
        let empty = staff([], in: area), full = staff(keys, in: area), clefs = empty.glyphs.boundingRect
        #expect(empty.height < 32 && full.scale(in: area) > 14)
        #expect(full.width == empty.width && full.height == empty.height)
        #expect(hasAll(full, keys.count, right: clefs.maxX))
    }

    private func hasAll(_ staff: StaffLayout, _ count: Int, right edge: Double) -> Bool {
        staff.notes.count == count && staff.notes.map(\.path.boundingRect).allSatisfy { $0.minX > edge && $0.maxX < staff.width && $0.minY > 0 && $0.maxY < staff.height }
    }

    /// With the pedal down one staff can hold its middle and the end of the piano at once, up to all keys: no octave line brings those nearer. The staves grow smaller (by 23 % at most), never below what can be read well, and nothing is cut.
    @Test(arguments: [[60, 108], [21, 59], Array(21...108)], [CGSize(width: 1100, height: 500), CGSize(width: 352, height: 700)]) func fromTheMiddleToTheEnd(_ keys: [Int], _ area: CGSize) {
        let empty = staff([], in: area), full = staff(keys, in: area)
        #expect(full.scale(in: area) >= StaffLayout.least)
        #expect(hasAll(full, keys.count, right: empty.glyphs.boundingRect.maxX))
    }

    /// One, two and three octaves beyond the staff a C stands in the same place, and the sign tells which it is: 8va, 15ma, 22ma, and 8vb, 15mb, 22mb.
    @Test(arguments: [[96, 108, 120], [24, 12, 0]]) func theOctaveSigns(_ keys: [Int]) {
        let all = keys.map { staff([$0], in: CGSize(width: 1100, height: 500)) }
        #expect(Set(all.map { "\($0.heads[0][0])" }).count == 1)
        #expect(Set(all.map { "\($0.glyphs)" }).count == 3)
    }

    /// A note and its neighbour with the same letter, as C and C♯, stand beside each other.
    @Test func twoOfOneLetter() {
        let heads = StaffLayout(moments: [[Written(step: 29, alter: -1), Written(step: 29, alter: 1)]]).heads[0]
        #expect(!heads[0].insetBy(dx: 0.1, dy: 0).intersects(heads[1].insetBy(dx: 0.1, dy: 0)))
    }
}
