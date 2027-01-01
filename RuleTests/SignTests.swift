import Testing

/// The words that stand on the page before the start and in every pause, for each pedal, key and training. Whole sentences of the usual cases stand in PairedTests.
@MainActor struct SignTests {
    init() { begin() }

    /// The sign named the pedal alone, and not the button. With a keyboard it names the play button first and the chosen pedals and keys after it, in each training.
    @Test(arguments: [([66], "the middle pedal"), ([67], "the left pedal"), ([64], "the right pedal"), ([1021], "the key A0"), ([1108], "the key C8"), ([66, 67], "the middle pedal or the left pedal"), ([64, 1061], "the right pedal or the key C♯4")],
          [(false, false), (true, false), (false, true)])
    func thePlayButtonComesFirst(_ start: (own: [Int], names: String), _ training: (sparesRight: Bool, hearsAgain: Bool)) {
        #expect(Act.sign(start.own, hasKeyboard: true, sparesRight: training.sparesRight, hearsAgain: training.hearsAgain).hasPrefix("Press the play button in the top right (or \(start.names)) to start. "))
    }

    /// Where another button starts, that one is named, and which button pauses then.
    @Test(arguments: [
        ([66], "“Begin now”", true, false, true, "Press “Begin now” (or the middle pedal) to start. The pause button in the top right pauses, the middle pedal plays the same once more."),
        ([64], "“Begin now”", true, true, false, "Press “Begin now” (or the right pedal) to start. The pause button in the top right pauses."),
        ([66], "“Start”", false, false, false, "Press “Start” to start. The pause button in the top right pauses."),
    ]) func anotherButtonIsNamed(_ own: [Int], _ button: String, _ hasKeyboard: Bool, _ sparesRight: Bool, _ hearsAgain: Bool, _ words: String) {
        #expect(Act.sign(own, button: button, hasKeyboard: hasKeyboard, sparesRight: sparesRight, hearsAgain: hearsAgain) == words)
    }

    /// Two that play the same once more are named as two.
    @Test func twoPedalsPlayItOnceMore() {
        #expect(Act.sign([66, 1060], hasKeyboard: true, hearsAgain: true) == "Press the play button in the top right (or the middle pedal or the key C4) to start. Press the button again to pause, the middle pedal or the key C4 play the same once more.")
    }

    /// A performance goes on to its end: the start page of Performing named a pause button that is not there.
    @Test func aPerformanceHasNoPause() {
        #expect(Act.sign([66], button: "“Start”", hasKeyboard: true, pauses: false) == "Press “Start” (or the middle pedal) to start. There is no pause.")
        #expect(Subject.allCases.filter { !$0.pauses } == [.performing])
    }

    /// Without a keyboard no pedal is named, whichever is chosen.
    @Test(arguments: [[66], [64], [1021], [66, 67]], [(false, false), (true, false), (false, true)]) func withoutAKeyboardTheButtonAlone(_ own: [Int], _ training: (sparesRight: Bool, hearsAgain: Bool)) {
        #expect(Act.sign(own, hasKeyboard: false, sparesRight: training.sparesRight, hearsAgain: training.hearsAgain) == "Press the play button in the top right to start. Press it again to pause.")
    }
}
