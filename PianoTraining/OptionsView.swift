import SwiftUI

/// How music is read, for sight reading and for Pieces.
struct OptionsSection: View {
    @Binding var options: Options
    let metronome: Bool
    /// Pieces have a choice of hands of their own.
    var hasHands = true

    var body: some View {
        Section(hasHands ? "While reading" : "While playing") {
            Toggle("Bars disappear as they begin", isOn: $options.hidesPlayed).padding(.vertical, 6)
            if options.hidesPlayed { Number("Earlier by", $options.hideBeats, 0...16) { counted($0, "beat") }.padding(.vertical, 6) }
            Number("Look at each exercise before it begins", $options.look, 0...60, step: 5) { "\($0) s" }.padding(.vertical, 6)
            if metronome {
                Number("Bars without the metronome", $options.silentBars, 0...16) { $0 == 0 ? "none" : "\($0)" }.padding(.vertical, 6)
                if options.silentBars > 0 { Number("Bars with it before those", $options.clickBars, 1...16) { "\($0)" }.padding(.vertical, 6) }
            }
            if hasHands {
                LabeledContent("Hands") {
                    Picker("Hands", selection: $options.hands) {
                        Text("Both").tag(2)
                        Text("Right").tag(0)
                        Text("Left").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                .padding(.vertical, 6)
            }
            Toggle("The app plays the other hand when one is alone", isOn: $options.accompanied).padding(.vertical, 6)
            if hasHands { Toggle("Songs: the app plays the singer's line", isOn: $options.sings).padding(.vertical, 6) }
            Toggle("Rhythm only: any key counts", isOn: $options.rhythmOnly).padding(.vertical, 6)
        }
        Section {
            Swing(swing: $options.swing)
            if options.swing > 50 { Toggle("Swing in every style, not only in jazz", isOn: $options.swingsAll).padding(.vertical, 6) }
            Toggle(isOn: $options.transposes) {
                Text("Transpose at sight")
                Text("The page stays in its key; above it stands the key to play in.").font(.callout).foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            if options.transposes { Number("How far", $options.shift, -6...6) { $0 == 0 ? "changes each time" : Options.steps($0) }.padding(.vertical, 6) }
        }
        Section {
            choice("Dynamics", $options.dynamics)
            if options.dynamics != .no { Number("Signs where the music has none", $options.shaded, 0...100, step: 10) { $0 == 0 ? "never" : "in \($0) % of the exercises" }.padding(.vertical, 6) }
            choice("Melody louder", $options.melody)
            if options.melody != .no { Number("Louder by at least", $options.melodyLeast, 1...40) { "\($0) of 127" }.padding(.vertical, 6) }
            choice("Pedal", $options.pedal)
        } header: { Text("Expression") } footer: {
            Text("Shown: said after each exercise. Counts: part of what is right. Dynamics follow the signs in the music; the melody is the right hand's highest note; the pedal follows its signs, or else has to change with the bass.")
        }
    }

    private func choice(_ title: String, _ value: Binding<Options.Judged>) -> some View {
        LabeledContent(title) {
            Picker(title, selection: value) { ForEach(Options.Judged.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).fixedSize()
        }
        .padding(.vertical, 6)
    }
}

/// The options of Pieces.
struct OptionsPage: View {
    @Binding var settings: Settings

    var body: some View {
        PaperList {
            OptionsSection(options: $settings.playing.options, metronome: settings.metronome, hasHands: false)
            Section { Shading(shade: $settings.playing.shade) } header: { Text("A passage by itself") } footer: { Text("Free: the signs of the piece itself.") }
            Section("With the metronome") { Toggle("Judge how even it is", isOn: $settings.playing.isStrict).padding(.vertical, 6) }
            if settings.playing.isStrict || settings.playing.pushes { Evenly(strict: $settings.strict) }
            Section("Push the speed") { Pushing(push: $settings.push) }
        }
            .font(.title3)
            .navigationTitle("Options")
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// How uneven the eighths of a beat are.
struct Swing: View {
    @Binding var swing: Int

    var body: some View {
        Number("Swing", $swing, 50...75) { $0 == 50 ? "off" : "\($0) : \(100 - $0)" + ($0 == 67 ? ", as in triplets" : "") }.padding(.vertical, 6)
    }
}
