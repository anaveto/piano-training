import Testing

/// What comes from a keyboard and goes to it, in the packets of Core MIDI (Universal MIDI Packet, M2-104-UM): every key and pedal is found in them, and nothing is taken for one that is none.
@MainActor struct PacketTests {
    init() { begin() }

    /// C4 goes down on the first channel and comes up, the right pedal goes down on the third.
    @Test func keysAndPedals() {
        #expect(voiceMessages([0x2090_3C50, 0x2080_3C40, 0x20B2_407F]) == [[0x90, 60, 80], [0x80, 60, 64], [0xB2, 64, 127]])
        #expect(voiceMessages([]).isEmpty)
    }

    /// Key pressure, another sound, pressure and the wheel are neither key nor pedal.
    @Test(arguments: [0x20A0_3C50, 0x20C0_0500, 0x20D0_4000, 0x20E0_0040]) func whatIsNoKey(_ word: UInt32) { #expect(voiceMessages([word, 0x2090_3E50]) == [[0x90, 62, 80]]) }

    /// Beside the keys other packets come, of one to four words. What stands in them is no key, and the key behind them is found.
    @Test(arguments: [(0, 1), (1, 1), (3, 2), (4, 2), (5, 4), (6, 1), (7, 1), (8, 2), (9, 2), (10, 2), (11, 3), (12, 3), (13, 4), (14, 4), (15, 4)] as [(UInt32, Int)])
    func theKeyBehindAnotherPacket(_ kind: UInt32, _ size: Int) {
        #expect(voiceMessages([kind << 28 | 0x0090_3C50] + Array(repeating: 0x2090_3C50, count: size - 1) + [0x2090_3E50]) == [[0x90, 62, 80]])
    }

    /// A message of the maker's own goes out six bytes at a time: whole, or its beginning, what goes on, and its end.
    @Test(arguments: [
        ([0x7E, 0x7F, 0x06], [0x3003_7E7F, 0x0600_0000]),
        ([1, 2, 3, 4, 5, 6], [0x3006_0102, 0x0304_0506]),
        ([1, 2, 3, 4, 5, 6, 7], [0x3016_0102, 0x0304_0506, 0x3031_0700, 0]),
        ([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13], [0x3016_0102, 0x0304_0506, 0x3026_0708, 0x090A_0B0C, 0x3031_0D00, 0]),
        ([], []),
    ] as [([UInt8], [UInt32])])
    func aMessageOfTheMakersOwn(_ bytes: [UInt8], _ words: [UInt32]) {
        #expect(exclusiveWords(bytes) == words)
        // It comes back the same way.
        var rest: [UInt8] = []
        #expect(exclusiveMessages(words, &rest) == (bytes.isEmpty ? [] : [bytes]) && rest.isEmpty)
    }

    /// Its parts come one by one, a key and a sign of life between them.
    @Test func itsPartsComeOneByOne() {
        var rest: [UInt8] = []
        #expect(exclusiveMessages([0x3016_0102, 0x0304_0506], &rest).isEmpty)
        #expect(exclusiveMessages([0x2090_3C50, 0x10FE_0000], &rest).isEmpty)
        #expect(exclusiveMessages([0x10FE_0000, 0x3031_0700, 0], &rest) == [[1, 2, 3, 4, 5, 6, 7]])
        #expect(rest.isEmpty)
    }

    /// One that breaks off is not mixed with the next one, and half a packet is none.
    @Test func oneThatBreaksOff() {
        var rest: [UInt8] = []
        #expect(exclusiveMessages([0x3016_0102, 0x0304_0506], &rest).isEmpty)
        #expect(exclusiveMessages([0x3002_0908, 0], &rest) == [[9, 8]])
        #expect(exclusiveMessages([0x3002_0908], &rest).isEmpty)
        #expect(exclusiveMessages([0x3002_0908, 0, 0x3001_0A00, 0], &rest) == [[9, 8], [10]])
    }
}
