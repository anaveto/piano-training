import SwiftUI

/// The page before Transposition: which music, how far, and in which keys.
struct TransposingView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @Stored var settings

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    private var own: Transposing { settings.transposing }
    private var isEmpty: Bool { settings.autoTransposing ? course.isEmpty : own.list.isEmpty }

    var body: some View {
        SetUpPage(player, statistics, course, $settings, errorsBy: "music and distance", isEmpty: isEmpty,
                  note: isEmpty && own.music.contains(where: \.hasMusic) ? "No chosen distance leads from a chosen key of the page to a chosen key to play in." : nil) {
            TransposingStart(course: course)
            if !settings.autoTransposing || own.chosen { TransposingMaterial() }
            TransposingWays()
        } more: { TransposingBeat() }
    }
}

/// What the start page of Transposition begins with.
struct TransposingStart: Rowed {
    let course: Course
    @Stored var settings

    var rows: some Part {
        Section {
            AutomaticRows(course, isOn: $settings.autoTransposing, chosen: $settings.transposing.chosen) {
                if course.hasTuneLevel { LabeledContent("Your level to read", value: Scale.reading.number(course.tuneLevel)).padding(.vertical, 6) }
            }
            When(!settings.autoTransposing, "Automatic", "off") { Levels(.levels, .reading, $settings.transposing.levelLow, $settings.transposing.levelHigh).padding(.vertical, 6) }
        } footer: {
            Text("The page stays in its key and you play it in another one: the line above the music says in which, and how far up or down that is. The music is new each time" + (settings.autoTransposing ? "; only the first step moves tunes that you have played before." : ". The level is that of the key that you play."))
        }
    }
}

/// Which music, and how far.
struct TransposingMaterial: Rowed {
    @Stored var settings
    private var own: Transposing { settings.transposing }

    /// A key that is chosen by itself has as many sharps or flats as it has.
    private func keys(_ own: WritableKeyPath<Transposing, Set<MusicKey>>) -> Binding<Set<MusicKey>> {
        Binding { settings.transposing[keyPath: own] } set: { new in
            let more = new.subtracting(settings.transposing[keyPath: own])
            if more.count == 1 { settings.transposing.signs = max(settings.transposing.signs, abs(more.first!.sharps)) }
            settings.transposing[keyPath: own] = new
        }
    }

    var rows: some Part {
        Section("Music") {
            Each(Transposing.Kind.there) { kind in
                Toggle(kind.name, kind.details + (kind.hasMusic ? "" : " There are none yet."), isOn: Binding { own.music.contains(kind) } set: { _ in settings.transposing.music.formSymmetricDifference([kind]) }).padding(.vertical, 6)
            }
        }
        Section {
            Distances(far: $settings.transposing.far)
            Choice("Up or down", "Whether you play higher or lower than what is written.", Transposing.Way.allCases, $settings.transposing.way, \.rawValue)
            Number("Sharps or flats, at most", "In the key of the page and in the key that you play. Fewer is easier.", usual: Settings.first.transposing.signs, $settings.transposing.signs, 1...7) { "\($0)" }.padding(.vertical, 6)
        } header: { Text("How far") } footer: {
            Text("A part for a wind instrument goes only down: a whole step or a minor third for a clarinet, a fifth for a horn, a major sixth for a saxophone.")
        }
        Section("Keys of the page") { SightKeyPicker(keys: keys(\.written)) }
        Section { SightKeyPicker(keys: keys(\.played)) } header: { Text("Keys to play in") } footer: {
            Text("An exercise comes where both keys, the distance and the number of sharps or flats fit together.")
        }
    }

    private struct Distances: Part {
        @Binding var far: Set<Int>
        private static let all = (1...12).map { far in (far: far, name: Options.distances[far].prefix(1).uppercased() + Options.distances[far].dropFirst()) }

        var nodes: [Leaf] { Self.all.map { Leaf($0.name, also: ["How far"]) } }

        var body: some View {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], spacing: 8) {
                ForEach(Self.all, id: \.far) { one in Chip(title: one.name, on: far.contains(one.far)) { far.formSymmetricDifference([one.far]) }.spot(one.name) }
            }
            .padding(.vertical, 6)
        }
    }
}

/// How it is played.
struct TransposingWays: Rowed {
    @Stored var settings

    var rows: some Part {
        Section("How") {
            When(!settings.autoTransposing, "Automatic", "off") { Choice("Hands", "Which hand plays, and whether the other one plays too.", Transposing.Hands.allCases, $settings.transposing.hands, \.rawValue) }
            Number("Exercises per key and distance", "How many exercises follow each other before the key and the distance change. In a check-up they change each time.", usual: Settings.first.transposing.perKey, $settings.transposing.perKey, 1...20) { "\($0) in a row" }.padding(.vertical, 6)
            Only(Transposing.Kind.there.contains(.leads)) {
                Menued("Chords of a lead sheet", "What your left hand plays from the chord symbols. Whether the app plays the bass and whether the octave has to be right is set in Lead sheets and Progressions.", LeadWay.allCases.filter { $0.group == .tune && !$0.isWritten }, $settings.transposing.chords, \.name)
            }
        }
    }
}

/// The beat and the strictness on that page.
struct TransposingBeat: Rowed {
    @Stored var settings

    var rows: some Part {
        Section("Beat") {
            When(!settings.autoTransposing, "Automatic", "off") { Number(.tempo, usual: nil, $settings.transposing.tempo, 20...240, step: 2) { "\($0) quarter notes a minute" }.padding(.vertical, 6) }
            When(settings.autoTransposing, "Automatic") { SetTempo(tempo: $settings.transposing.fixed) }
            Toggle(.free, isOn: $settings.transposing.isFree).padding(.vertical, 6)
            Toggle(.listen, isOn: $settings.transposing.listens).padding(.vertical, 6)
            OnStart { Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6) }
            OnStart { MetronomeBeatVolume().padding(.vertical, 6) }
            OnStart { MetronomeSubdivisionVolume().padding(.vertical, 6) }
            OnStart { SameSoundRow().padding(.vertical, 6) }
            OnStart { KeyboardBeatSoundRow().padding(.vertical, 6) }
            OnStart { KeyboardSubdivisionSoundRow().padding(.vertical, 6) }
            OnStart { IPadBeatSoundRow().padding(.vertical, 6) }
            OnStart { IPadSubdivisionSoundRow().padding(.vertical, 6) }
            OnStart { HiddenSoundsRow().padding(.vertical, 6) }
            OnStart { MetronomeListenTempoRow().padding(.vertical, 6) }
            OnStart { MetronomeListenTimeSignatureRow().padding(.vertical, 6) }
            OnStart { MetronomeListenRow().padding(.vertical, 6) }
            OnStart { Waits(settings: $settings) }
        }
        OnStart { Strictness(settings: $settings, subject: .transposing) }
    }
}
