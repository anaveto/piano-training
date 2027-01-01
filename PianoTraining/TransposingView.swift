import SwiftUI

#if !RULES
/// The page before Transposition: which music, how far, and in which keys.
struct TransposingView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @Stored var settings

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    var body: some View {
        SetUpPage(player, statistics, course, $settings, errorsBy: "music and distance", isEmpty: TransposingMaterial.isEmpty(settings, course), note: TransposingMaterial.note(settings, course)) {
            TransposingStart(course: course)
            if TransposingMaterial.isAsked(settings) { TransposingMaterial() }
            TransposingWays()
        } more: { TransposingBeat() }
    }
}
#endif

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
    /// On the start page it stands where something is chosen by hand.
    static func isAsked(_ settings: Settings) -> Bool { !settings.autoTransposing || settings.transposing.chosen }
    /// Nothing can come of what is chosen.
    static func isEmpty(_ settings: Settings, _ course: Course) -> Bool { settings.autoTransposing ? course.isEmpty : settings.transposing.list.isEmpty }
    /// Why, where there would be music for it.
    static func note(_ settings: Settings, _ course: Course) -> String? {
        isEmpty(settings, course) && settings.transposing.music.contains(where: \.hasMusic) ? "No chosen distance leads from a chosen key of the page to a chosen key to play in." : nil
    }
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
            Each(Self.distances, id: \.far) { one in
                Toggle(one.name, one.about, isOn: Binding { own.far.contains(one.far) } set: { _ in settings.transposing.far.formSymmetricDifference([one.far]) }).padding(.vertical, 6)
            }
            Choice("Up or down", "Whether you play higher or lower than what is written.", Transposing.Way.allCases, $settings.transposing.way, \.rawValue)
            Number("Sharps or flats, at most", "In the key of the page and in the key that you play. Fewer is easier.", usual: Settings.first.transposing.signs, $settings.transposing.signs, 1...7) { "\($0)" }.padding(.vertical, 6)
        } header: { Text("How far") } footer: {
            Text("A part for a wind instrument goes only down: a whole step for a trumpet or clarinet in B♭, a minor third for a clarinet in A, a fifth for a horn in F, a major sixth for an alto saxophone in E♭.")
        }
        Section("Keys of the page") { SightKeyPicker(keys: keys(\.written)) }
        Section { SightKeyPicker(keys: keys(\.played)) } header: { Text("Keys to play in") } footer: {
            Text("An exercise comes where both keys, the distance and the number of sharps or flats fit together.")
        }
    }

    /// From a half step to an octave, and what C on the page becomes.
    private static let distances: [(far: Int, name: String, about: String)] = zip(1..., [
        "C on the page becomes D♭ or B. Helps a singer for whom one note lies too high or too low.",
        "C on the page becomes D or B♭. A clarinet or trumpet in B♭ sounds this much lower than its part.",
        "C on the page becomes E♭ or A. A clarinet in A sounds this much lower than its part.",
        "C on the page becomes E or A♭.",
        "C on the page becomes F or G.",
        "C on the page becomes F♯ or G♭, as far from it upward as downward.",
        "C on the page becomes G or F. A horn in F sounds this much lower than its part.",
        "C on the page becomes A♭ or E.",
        "C on the page becomes A or E♭. An alto saxophone sounds this much lower than its part.",
        "C on the page becomes B♭ or D.",
        "C on the page becomes B or D♭.",
        "The same notes an octave higher or lower. A guitar or double bass sounds this much lower than its part."
    ]).map { far, about in (far, Options.distances[far].prefix(1).uppercased() + Options.distances[far].dropFirst(), about) }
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
            When(!settings.autoTransposing, "Automatic", "off") { Tempo(.tempo, usual: nil, $settings.transposing.tempo, 20...240) { "\($0) quarter notes a minute" }.padding(.vertical, 6) }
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
