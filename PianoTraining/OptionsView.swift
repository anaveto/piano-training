import SwiftUI

/// How music is read, for sight reading and for Pieces.
struct OptionsSection: Rowed {
    @Binding var options: Options
    let metronome: Bool
    /// Pieces have a choice of hands of their own.
    var hasHands = true
    /// In free tempo, where some of them have no use.
    var isFree = false

    var rows: some Part {
        Section(hasHands ? "While reading" : "While playing") {
            Only(isFree) { Aside { Explanation(about: "In free tempo the grey rows do nothing: they need the beat, or the app would have to play along.").padding(.vertical, 6) } }
            Toggle("Bars disappear as they begin", "Each bar vanishes when it begins, so that your eyes have to be ahead of your hands.", isOn: $options.hidesPlayed).disabled(isFree).padding(.vertical, 6)
            When(options.hidesPlayed && !isFree, "Bars disappear as they begin") { Number("Bars disappear earlier by", "How long before its beginning a bar vanishes. Higher is harder.", usual: nil, $options.hideBeats, 0...16) { counted($0, "beat") }.padding(.vertical, 6) }
            Number("Look at each exercise before it begins", "Quiet time before the beats are counted. 0: the count begins at once.", usual: nil, $options.look, 0...60, step: 5) { "\($0) s" }.disabled(isFree).padding(.vertical, 6)
            When(metronome, "Metronome") {
                Number("Bars without the metronome", "How many bars the metronome falls silent for, again and again. You keep the beat without it.", usual: nil, $options.silentBars, 0...16) { $0 == 0 ? "none" : "\($0)" }.padding(.vertical, 6)
                When(options.silentBars > 0, "Bars without the metronome") { Number("Bars with the metronome", "How many bars tick before the silent ones come.", usual: Options().clickBars, $options.clickBars, 1...16) { "\($0)" }.padding(.vertical, 6) }
            }
            Only(hasHands) {
                Choice("Hands", "Which hand you play. The app can play the other one.", [2, 0, 1], $options.hands) { ["Right", "Left", "Both"][$0] }
            }
            Toggle(.otherHand, isOn: $options.accompanied).disabled(isFree).padding(.vertical, 6)
            Only(hasHands) { Toggle("App plays the singer's part", "In songs for voice and piano the app plays the voice along with your part. You do not play those notes.", isOn: $options.sings).disabled(isFree).padding(.vertical, 6) }
            Toggle("Rhythm only: any key counts", "Only the moment at which each note begins is judged, not the key and not how long you hold it.", isOn: $options.rhythmOnly).disabled(isFree).padding(.vertical, 6)
        }
        Section {
            Toggle("Transpose at sight", "The page stays in one key; the key to play in is above it. Off: the music still comes in every key, written out in it.", isOn: $options.transposes).disabled(isFree).padding(.vertical, 6)
            When(options.transposes && !isFree, "Transpose at sight") { Number("Transpose by", "How many half steps higher or lower than written. “Changes each time”: up to five, by chance.", usual: nil, $options.shift, -6...6) { $0 == 0 ? "changes each time" : Options.steps($0) }.padding(.vertical, 6) }
        }
        Section {
            choice("Dynamics", "Whether you follow the signs for loud and soft in the music. Only the signs count, not the words cresc. and dim. How much louder accents are is told and not judged, except in rhythms with accents.", $options.dynamics)
            When(options.dynamics != .no, "Dynamics") { Number("Signs where the music has none", "How much of the music without p, f or crescendo gets such signs from the app.", usual: Options().shaded, $options.shaded, 0...100, step: 10) { $0 == 0 ? "never" : "in \($0)% of the exercises" }.padding(.vertical, 6) }
            choice("Melody louder", "Whether the highest note of the right hand sounds louder than the rest. Only for music that has its melody there.", $options.melody)
            When(options.melody != .no, "Melody louder") { Number("Louder by at least", "How much louder the melody has to be, in 127 steps from softest to loudest. Higher is harder.", usual: Options().melodyLeast, $options.melodyLeast, 1...40) { "\($0) of 127" }.padding(.vertical, 6) }
            choice("Right pedal", "Whether the right pedal follows its signs or, where there are none, changes with the bass. Up to a third of a second early or late is right.", $options.pedal)
        } header: { Text("Expression") } footer: {
            Text(Self.about)
        }
    }

    static let about = "Shown: said after each exercise, and never a mistake. Counts: what did not come is yellow, and the exercise is not perfect."

    private func choice(_ title: String, _ about: String?, _ value: Binding<Options.Judged>) -> Choice<Options.Judged> { Choice(title, about, Options.Judged.allCases, value, \.rawValue) }
}

/// The options of Pieces.
struct OptionsRows: Rowed {
    @Stored var settings

    var rows: some Part {
        OptionsSection(options: $settings.playing.options, metronome: settings.metronome, hasHands: false)
        Section("Sheet music") { Choice("Bar numbers", "Also in print.", BarNumbers.allCases, $settings.playing.numbers, \.rawValue) }
        Section { Shading(shade: $settings.playing.shade) } header: { Text("A passage by itself") } footer: { Text("Free: the signs of the piece itself.") }
        Section("With the metronome") { Toggle(.evenness, isOn: $settings.playing.isStrict).padding(.vertical, 6) }
    }
}

#if !RULES
/// The same on the page of a piece, with what it shares with the other trainings.
struct OptionsPage: OpenPage {
    @Stored var settings

    var body: some View {
        PaperList {
            OptionsRows()
            if settings.playing.isStrict || settings.playing.pushes { Evenly(strict: $settings.strict) }
            Section { Pushing(push: $settings.push).padding(.vertical, 6) } header: { Text(Words.pushes.name) } footer: { Text(Pushing.about) }
        }
            .font(.title3)
            .navigationTitle("Options")
            .navigationBarTitleDisplayMode(.inline)
    }
}
#endif

/// How uneven the eighths of a beat are.
struct Swing: Rowed {
    @Binding var swing: Int

    var rows: some Part {
        Number(.swing, usual: nil, $swing, 50...75) { $0 == 50 ? "off" : "\($0) : \(100 - $0)" + ($0 == 67 ? ", as in triplets" : "") }.padding(.vertical, 6)
    }
}
