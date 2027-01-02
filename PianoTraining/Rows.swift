import SwiftUI

/// What a setting is called, and what it does where the name does not say it all. Every row asks for both: where there is nothing to explain, `nil` says so.
struct Words {
    let name: String, about: String?

    init(_ name: String, _ about: String?) { (self.name, self.about) = (name, about) }

    /// With the value that it begins with.
    func usual(_ value: String?) -> Words { value.map { Words(name, [about, "Usual: \($0)."].compactMap { $0 }.joined(separator: " ")) } ?? self }
}

/// The name, and the explanation under it.
struct Named: View {
    let words: Words
    /// Where nothing around it puts one under the other.
    var stacked = false

    init(_ words: Words, stacked: Bool = false) { (self.words, self.stacked) = (words, stacked) }

    #if !RULES
    var body: some View { if stacked { VStack(alignment: .leading, spacing: 2) { lines } } else { lines } }

    @ViewBuilder private var lines: some View {
        // Where a page has little height, each goes on in as many lines as it needs: none ends with "…".
        Text(words.name).fixedSize(horizontal: false, vertical: true)
        if let about = words.about { Text(about).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    }
    #endif
}

/// The explanation by itself.
struct Explanation: View {
    let about: String?

    #if !RULES
    var body: some View {
        if let about { Text(about).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    }
    #endif
}

/// The switch of the app. It has the name of SwiftUI's own one, as `Picker` has: a row without a word about its explanation is not compiled.
struct Toggle<Name: View>: Row {
    @Binding var isOn: Bool
    let words: Words
    let name: Name

    init(_ words: Words, isOn: Binding<Bool>) where Name == Named { (_isOn, self.words, name) = (isOn, words, Named(words)) }
    init(_ name: String, _ about: String?, isOn: Binding<Bool>) where Name == Named { self.init(Words(name, about), isOn: isOn) }
    /// With more in the row than its name.
    init(_ words: Words, isOn: Binding<Bool>, @ViewBuilder name: () -> Name) { (_isOn, self.words, self.name) = (isOn, words, name()) }

    #if !RULES
    var body: some View {
        // It is called by its name alone, and the rest is said after it.
        if Name.self == Named.self { SwiftUI.Toggle(isOn: $isOn) { name }.accessibilityLabel(words.name).accessibilityHint(words.about ?? "") } else { SwiftUI.Toggle(isOn: $isOn) { name } }
    }
    #endif
}

struct Picker<Value: Hashable, Rows: View>: Row {
    let words: Words
    @Binding var selection: Value
    let rows: Rows

    init(_ words: Words, selection: Binding<Value>, @ViewBuilder rows: () -> Rows) { (self.words, _selection, self.rows) = (words, selection, rows()) }
    init(_ name: String, _ about: String?, selection: Binding<Value>, @ViewBuilder rows: () -> Rows) { self.init(Words(name, about), selection: selection, rows: rows) }

    var body: some View { SwiftUI.Picker(selection: $selection) { rows } label: { Named(words) } }
}

/// One of several, in a menu, where they are too long for a row.
struct Menued<Value: Hashable>: Row {
    let words: Words, values: [Value]
    @Binding var chosen: Value
    let name: (Value) -> String

    var said: [String] { values.map(name) }

    init(_ words: Words, _ values: [Value], _ chosen: Binding<Value>, _ name: @escaping (Value) -> String) { (self.words, self.values, _chosen, self.name) = (words, values, chosen, name) }
    init(_ title: String, _ about: String?, _ values: [Value], _ chosen: Binding<Value>, _ name: @escaping (Value) -> String) { self.init(Words(title, about), values, chosen, name) }

    var body: some View {
        Picker(words, selection: $chosen) { ForEach(values, id: \.self) { Text(name($0)) } }.pickerStyle(.menu).padding(.vertical, 6)
    }
}

/// One of a few values side by side: beside the name, or under it where the explanation would have too little room.
struct Choice<Value: Hashable>: Row {
    let words: Words, values: [Value]
    @Binding var chosen: Value
    let name: (Value) -> String

    var said: [String] { values.map(name) }

    init(_ words: Words, _ values: [Value], _ chosen: Binding<Value>, _ name: @escaping (Value) -> String) { (self.words, self.values, _chosen, self.name) = (words, values, chosen, name) }
    init(_ title: String, _ about: String?, _ values: [Value], _ chosen: Binding<Value>, _ name: @escaping (Value) -> String) { self.init(Words(title, about), values, chosen, name) }

    #if !RULES
    var body: some View {
        Group {
            if words.about == nil {
                ViewThatFits(in: .horizontal) {
                    LabeledContent(words.name) { picker.fixedSize() }
                    VStack(alignment: .leading, spacing: 6) {
                        label
                        picker
                    }
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        label.frame(minWidth: 300, idealWidth: 300, maxWidth: .infinity, alignment: .leading)
                        picker.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        label
                        picker
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }
    #endif

    private var label: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(words.name)
            Explanation(about: words.about)
        }
    }

    private var picker: some View { Segments(words.name, values, $chosen, name) }
}

/// A row with something else beside its name.
struct Labeled<Content: View>: Row {
    @Environment(\.isTight) private var isTight
    let words: Words
    let content: Content

    init(_ words: Words, @ViewBuilder content: () -> Content) { (self.words, self.content) = (words, content()) }
    init(_ name: String, _ about: String?, @ViewBuilder content: () -> Content) { self.init(Words(name, about), content: content) }

    var body: some View {
        if isTight {
            VStack(alignment: .leading, spacing: 8) {
                Named(words, stacked: true)
                content
            }
        } else { LabeledContent { content } label: { Named(words) } }
    }
}

#if !RULES
/// Words with something to tap beside them; it stands below where the words would have too little room, and one of them would break.
struct Beside<Name: View, Content: View>: View {
    /// As wide as the longest word, "Improvisation".
    @ScaledMetric(relativeTo: .title3) private var least = 130.0
    @ViewBuilder let words: Name
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { words.frame(minWidth: 0, idealWidth: least, maxWidth: .infinity, alignment: .leading); content.fixedSize() }
            VStack(alignment: .leading, spacing: 8) { words; content }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// What is known of something: its name and the value beside it. Wider than a whole row they stand under each other, and what is still too long goes on in the next line.
struct Fact<Value: View>: View {
    let name: Text, value: Value
    var line = VerticalAlignment.center

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: line, spacing: 10) { name; value }
            VStack(alignment: .leading, spacing: 2) { name; value }.lineLimit(nil).fixedSize(horizontal: false, vertical: true)
        }
    }
}
#endif

/// The number beside a stepper or above a spinner. A tap on it opens a field, to type it.
struct TypedNumber: View {
    let name: String, text: String
    /// What it is, and from where to where it goes, as the page shows it.
    let now: Double, ends: ClosedRange<Double>
    let hasParts: Bool, isThere: Bool
    let take: (Double) -> Void
    @State private var isOpen = false
    @State private var typed = ""
    @FocusState private var isTyping: Bool

    init(_ name: String, _ value: Binding<Int>, _ range: ClosedRange<Int>, _ text: @escaping (Int) -> String) {
        let typing = Typing(range: range, text: text)
        (self.name, self.text, now, ends, hasParts, isThere) = (name, text(value.wrappedValue), typing.shown(value.wrappedValue), typing.ends, typing.ends.lowerBound != typing.ends.lowerBound.rounded(), typing.isThere)
        take = { if let own = typing.value($0) { value.wrappedValue = own } }
    }
    /// With parts after the point, in steps of `grain`.
    init(_ name: String, _ text: String, _ value: Binding<Double>, _ ends: ClosedRange<Double>, grain: Double = 0.1) {
        (self.name, self.text, now, self.ends, hasParts, isThere) = (name, text, value.wrappedValue, ends, true, true)
        take = { value.wrappedValue = min(ends.upperBound, max(ends.lowerBound, ($0 / grain).rounded() * grain)) }
    }

    private func said(_ number: Double) -> String { number.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) }
    /// What was typed, if it can be taken.
    func number(_ typed: String) -> Double? { Double(typed.trimmingCharacters(in: .whitespaces).replacing(",", with: ".").replacing("−", with: "-")).flatMap { ends.contains($0) ? $0 : nil } }
    func isOut(_ typed: String) -> Bool { !typed.isEmpty && number(typed) == nil }
    /// Below the field.
    func told(_ typed: String) -> String { "\(isOut(typed) ? "Only from" : "From") \(said(ends.lowerBound)) to \(said(ends.upperBound))" }
    /// The field closes: left empty or out of range the old one stays.
    func leave(_ typed: String) { if let number = number(typed) { take(number) } }

    #if !RULES
    var body: some View {
        if !isThere { Text(text) } else {
            Text(text).underline(pattern: .dot, color: .secondary).contentShape(.rect)
                .onTapGesture { isOpen = true }
                .popover(isPresented: $isOpen) { field }
        }
    }

    /// Above a spinner, where no stepper says whose number it is.
    var spoken: some View { accessibilityElement(children: .combine).accessibilityLabel("\(text), \(name)").accessibilityAddTraits(isThere ? .isButton : []) }

    private var field: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(name).font(.headline)
            HStack(spacing: 12) {
                TextField(said(now), text: $typed).keyboardType(ends.lowerBound < 0 ? .numbersAndPunctuation : hasParts ? .decimalPad : .numberPad).textFieldStyle(.roundedBorder).focused($isTyping).frame(width: 120)
                    .accessibilityLabel(name).onSubmit { if !isOut(typed) { isOpen = false } }
                Button("Done") { isOpen = false }.disabled(isOut(typed))
            }
            Text(told(typed)).font(.callout).foregroundStyle(isOut(typed) ? Color.badText : .secondary)
        }
        .font(.title3).padding(20)
        .presentationCompactAdaptation(.popover)
        .onAppear { (typed, isTyping) = ("", true) }
        .onDisappear { leave(typed) }
    }
    #endif
}

/// A whole number with its words. `usual`: the value that it begins with, where the explanation is to name it.
struct Number: Row {
    let words: Words
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    /// Out of a large range it has a spinner, otherwise a plus and minus.
    let stops: Stops?
    var spins: Bool { stops != nil }
    let text: (Int) -> String

    /// `spins`: where the ends move with other settings, so that the row does not change with them; `isTempo`: the same for a tempo, which has all its buttons.
    init(_ words: Words, usual: Int?, _ value: Binding<Int>, _ range: ClosedRange<Int>, step: Int = 1, spins: Bool = false, isTempo: Bool = false, text: @escaping (Int) -> String) {
        (self.words, _value, self.range, self.step, self.text) = (words.usual(usual.map(text)), value, range, step, text)
        stops = spins || isTempo || Stops.areMany(range, step) ? Stops(range, step: step, isTempo: isTempo) : nil
    }
    /// On stops of its own.
    init(_ words: Words, _ value: Binding<Int>, _ stops: Stops, text: @escaping (Int) -> String) { (self.words, _value, range, step, self.stops, self.text) = (words, value, stops.range, 1, stops, text) }
    init(_ name: String, _ about: String?, usual: Int?, _ value: Binding<Int>, _ range: ClosedRange<Int>, step: Int = 1, spins: Bool = false, isTempo: Bool = false, text: @escaping (Int) -> String) {
        self.init(Words(name, about), usual: usual, value, range, step: step, spins: spins, isTempo: isTempo, text: text)
    }

    var typed: TypedNumber { TypedNumber(words.name, $value, range, text) }

    #if !RULES
    var body: some View {
        // With two lines beside it the stepper would lose its name.
        if let stops { Spun(words: words, typed: typed, spinner: Spinner(words.name, $value, stops, text: text)) } else {
            Labeled(words) { Stepper(value: $value, in: range, step: step) { typed }.fixedSize().accessibilityLabel(words.name) }
        }
    }
    #endif
}

/// How loud the beat clicks of the metronome are: one number for every training and the listen button.
struct MetronomeBeatVolume: Row {
    @Environment(Player.self) private var player
    let words = Words("Beat volume", "How loud the metronome's beat clicks are, in every training and in Listen, from the iPad and from the piano. It changes at once, also while you play.")

    #if !RULES
    var body: some View {
        @Bindable var player = player
        Number(words, usual: 100, $player.beatLevel, Player.clickLevels, step: 5) { "\($0)%" }
    }
    #endif
}

/// How loud the subdivision clicks of the metronome are, separately from the beats.
struct MetronomeSubdivisionVolume: Row {
    @Environment(Player.self) private var player
    let words = Words("Subdivision volume", "How loud the metronome's subdivision clicks between beats are, in every training and in Listen, from the iPad and from the piano. It changes at once, also while you play.")

    #if !RULES
    var body: some View {
        @Bindable var player = player
        Number(words, usual: 100, $player.subdivisionLevel, Player.clickLevels, step: 5) { "\($0)%" }
    }
    #endif
}

extension EnvironmentValues {
    /// Outside a list, as at the metronome's button: iOS leaves out the name of a menu there, and there is little room for explanations.
    @Entry var isBrief = false
}

/// The sounds of the metronome, one after another: the arrows and the menu, and the eye that hides the one that is chosen, or brings it back.
struct SoundPicker<Sound: ListedSound>: View {
    @Environment(Player.self) private var player
    @Environment(\.isBrief) private var isBrief
    @Environment(\.isTight) private var isTight
    let words: Words, spoken: String
    @Binding var sound: Sound
    let hidden: HiddenSounds<Sound>
    let hide: (Sound, Bool) -> Void

    private var isHidden: Bool { hidden.hidden.contains(sound) }

    #if !RULES
    var body: some View {
        if isTight {
            VStack(alignment: .leading, spacing: 8) {
                named
                HStack(spacing: 24) { previous; next; eye }
            }
        } else {
            HStack(spacing: 8) {
                previous
                // The arrows stand at the same place for every sound and in every row.
                named.frame(maxWidth: .infinity, alignment: .leading)
                next
                eye
            }
        }
    }

    private var named: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The menu says it, too.
            if isBrief { Text(words.name).accessibilityHidden(true) }
            menu
        }
    }
    private var previous: some View { arrow(-1, "chevron.left", "Previous \(spoken)") }
    private var next: some View { arrow(1, "chevron.right", "Next \(spoken)") }
    private var eye: some View {
        Button { hide(sound, !isHidden) } label: { symbol(isHidden ? "eye.slash" : "eye") }
            .buttonStyle(.borderless).disabled(!isHidden && !hidden.canHide(sound))
            .accessibilityLabel(isHidden ? "Bring back \(sound.name), \(spoken)" : "Hide \(sound.name), \(spoken)")
    }

    private var menu: some View {
        SwiftUI.Picker(selection: $sound) {
            if player.showsHidden {
                SwiftUI.Section("Hidden") { names(hidden.away) }
                SwiftUI.Section("In the list") { names(hidden.shown) }
            } else { names(hidden.shown) }
        } label: { Named(words) }
            .pickerStyle(.menu)
    }

    private func names(_ sounds: [Sound]) -> some View { ForEach(sounds, id: \.self) { Text($0.name).tag($0) } }

    private func symbol(_ name: String) -> some View { Image(systemName: name).frame(minWidth: 36, minHeight: 36).contentShape(.rect) }

    private func arrow(_ delta: Int, _ name: String, _ label: String) -> some View {
        let next = hidden.next(after: sound, by: delta, among: player.showsHidden)
        return Button { sound = next } label: { symbol(name) }.buttonStyle(.borderless).disabled(next == sound).accessibilityLabel(label)
    }
    #endif
}

/// One sound for the beat and the subdivision: one press of an arrow changes both.
struct SameSoundRow: Row {
    @Environment(Player.self) private var player
    let words = Words("Same sound for beat and subdivision", "One choice for both, each at its own volume. Off: each has its own sound again.")

    #if !RULES
    var body: some View {
        @Bindable var player = player
        Toggle(words, isOn: $player.sameSound.isOn)
    }
    #endif
}

/// The piano's beat sound: every channel-10 percussion sound of the Standard Set that is not hidden.
struct KeyboardBeatSoundRow: Row {
    @Environment(Player.self) private var player
    let words = Words("Keyboard beat sound", "Which drum sound of the piano plays each beat. Usual: Low Wood Block (77).")
    var said: [String] { PianoDrumSound.all.map(\.name) }

    #if !RULES
    var body: some View {
        @Bindable var player = player
        SoundPicker(words: player.sameSound.isOn ? Words("Keyboard sound", "Which drum sound of the piano plays the beats and what is between them.") : words, spoken: "keyboard beat sound",
                    sound: player.sameSound.isOn ? $player.sameSound.keyboard : $player.keyboardBeatSound, hidden: player.hiddenKeyboard, hide: player.hide)
    }
    #endif
}

/// The piano's subdivision sound, from the same list.
struct KeyboardSubdivisionSoundRow: Row {
    @Environment(Player.self) private var player
    let words = Words("Keyboard subdivision sound", "Which drum sound of the piano plays between beats. Usual: Hi Wood Block (76).")
    var said: [String] { PianoDrumSound.all.map(\.name) }

    #if !RULES
    var body: some View {
        @Bindable var player = player
        if player.sameSound.isOn { AsTheBeat(words: words) } else {
            SoundPicker(words: words, spoken: "keyboard subdivision sound", sound: $player.keyboardSubdivisionSound, hidden: player.hiddenKeyboard, hide: player.hide)
        }
    }
    #endif
}

/// The iPad's beat sound: Korg KDM-3 by default, Piano Marvel, Mechanical, Woodblock or Beep.
struct IPadBeatSoundRow: Row {
    @Environment(Player.self) private var player
    let words = Words("iPad beat sound", "Which sound of the app plays each beat when the iPad plays the metronome. Usual: Korg KDM-3.")
    var said: [String] { MetronomeSound.allCases.map(\.rawValue) }

    #if !RULES
    var body: some View {
        @Bindable var player = player
        SoundPicker(words: player.sameSound.isOn ? Words("iPad sound", "Which sound of the app plays the beats and what is between them when the iPad plays the metronome.") : words, spoken: "iPad beat sound",
                    sound: player.sameSound.isOn ? $player.sameSound.ipad : $player.ipadBeatSound, hidden: player.hiddenIPad, hide: player.hide)
    }
    #endif
}

/// The iPad's subdivision sound, from the same five WAV pairs.
struct IPadSubdivisionSoundRow: Row {
    @Environment(Player.self) private var player
    let words = Words("iPad subdivision sound", "Which sound of the app plays between beats when the iPad plays the metronome. Usual: Korg KDM-3.")
    var said: [String] { MetronomeSound.allCases.map(\.rawValue) }

    #if !RULES
    var body: some View {
        @Bindable var player = player
        if player.sameSound.isOn { AsTheBeat(words: words) } else {
            SoundPicker(words: words, spoken: "iPad subdivision sound", sound: $player.ipadSubdivisionSound, hidden: player.hiddenIPad, hide: player.hide)
        }
    }
    #endif
}

/// In place of the subdivision's own choice while one sound plays both. Its volume holds as before.
private struct AsTheBeat: View {
    let words: Words

    var body: some View { LabeledContent(words.name) { Text("as the beat") }.foregroundStyle(.secondary) }
}

/// The way to what is hidden: while it is on, the arrows go through the hidden sounds, and the eye brings them back.
struct HiddenSoundsRow: Row {
    @Environment(Player.self) private var player
    let words = Words("Hidden metronome sounds", "The eye beside a sound hides it from the lists. “Show” lets the arrows go through the hidden ones, to hear them; the eye then brings them back.")

    #if !RULES
    var body: some View {
        let count = player.hiddenKeyboard.away.count + player.hiddenIPad.away.count
        Labeled(words) {
            Button(player.showsHidden ? "Done" : count == 0 ? "None" : "Show \(count)") { player.showsHidden.toggle() }
                .buttonStyle(.bordered).disabled(!player.showsHidden && count == 0)
                .accessibilityLabel(player.showsHidden ? "Done with hidden sounds" : count == 0 ? "No hidden sounds" : "Show \(count) hidden sounds")
        }
    }
    #endif
}

/// The tempo of the listen button, from 1 to 500 quarter notes a minute.
struct MetronomeListenTempoRow: Row {
    @Environment(Player.self) private var player
    let words = Words("Listen tempo", "How fast the listen metronome goes. In 3/8, 6/8, 9/8 and 12/8 the beats are dotted notes.")

    #if !RULES
    var body: some View {
        @Bindable var player = player
        Tempo(words, usual: 60, $player.listenTempo, MetronomeAudition.tempoRange) { "\($0) quarter notes a minute" }
    }
    #endif
}

/// The time signature of the listen button.
struct MetronomeListenTimeSignatureRow: Row {
    @Environment(Player.self) private var player
    @Environment(\.dynamicTypeSize) private var type
    @State private var isOpen = false
    let words = Words("Listen time signature", "How many beats a bar the listen metronome has. “Other…” takes any time signature. In 3/8 the whole bar is one beat; in 6/8, 9/8 and 12/8 a beat is a dotted note. The beats subdivide in two, or in three for dotted beats, up to 600 clicks a minute; in the trainings only slow beats do.")
    var said: [String] { MetronomeMetre.all.map(\.name) }

    #if !RULES
    var body: some View {
        @Bindable var player = player
        let own = player.listenMetre
        SwiftUI.Picker(selection: Binding<MetronomeMetre?> { own } set: { if let metre = $0 { player.listenMetre = metre } else { isOpen = true } }) {
            // Below the 29 it would lie under the edge of the menu, which opens at its top.
            Text("Other…").tag(MetronomeMetre?.none)
            if !MetronomeMetre.all.contains(own) { Text(own.written).tag(Optional(own)) }
            ForEach(MetronomeMetre.all) { Text($0.name).tag(Optional($0)) }
        } label: { Named(words) }
            .pickerStyle(.menu)
            // With the largest text the row is so high that beside the whole of it the keyboard leaves no room for the button.
            .popover(isPresented: $isOpen, attachmentAnchor: type.isAccessibilitySize ? .point(.bottom) : .rect(.bounds)) { TypedMetre(name: words.name, metre: $player.listenMetre, isOpen: $isOpen) }
    }
    #endif
}

#if !RULES
/// The field for a time signature that is not in the list, written as in a score.
private struct TypedMetre: View {
    let name: String
    @Binding var metre: MetronomeMetre
    @Binding var isOpen: Bool
    @Environment(\.dynamicTypeSize) private var type
    @State private var typed = ""
    @FocusState private var isTyping: Bool

    private var own: MetronomeMetre? { MetronomeMetre.named(typed) }
    private var isOut: Bool { !typed.isEmpty && own == nil }

    var body: some View {
        // At the largest text the words below the field are higher than what the keyboard leaves of the page: they scroll, and the field stays in sight.
        ScrollView { field }.scrollBounceBehavior(.basedOnSize).frame(width: 340)
            .presentationCompactAdaptation(.popover)
            .onAppear { (typed, isTyping) = ("", true) }
            // Left empty or not to be read the old one stays.
            .onDisappear { if let own { metre = own } }
    }
    private var field: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(name).font(.headline)
            // Large text: the button below the field, whole.
            (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))) {
                TextField(metre.written, text: $typed).keyboardType(.numbersAndPunctuation).autocorrectionDisabled().textFieldStyle(.roundedBorder).focused($isTyping).frame(width: 200)
                    .accessibilityLabel(name).onSubmit { if !isOut { isOpen = false } }
                // The page behind it has a "Done" of its own.
                Button("Done") { isOpen = false }.disabled(isOut).fixedSize().accessibilityLabel("Done with the time signature")
            }
            Text(own?.written ?? "As 15/16, or with its groups as 2+2+3/8: 1 to 99 beats of whole notes (1) to 128ths").font(.callout).foregroundStyle(isOut ? Color.badText : .secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.title3).padding(20).frame(width: 340, alignment: .leading)
    }
}
#endif

/// Starts and stops the beat and subdivision sounds at the chosen tempo and time signature.
struct MetronomeListenRow: Row {
    @Environment(Player.self) private var player
    @Stored var settings
    let words = Words("Listen to the metronome", "Plays the beat and subdivision sounds at the chosen tempo and time signature, from the piano when it plays the metronome, else from the iPad. Tap again to stop.")

    #if !RULES
    var body: some View {
        Labeled(words) {
            Button(player.isListening ? "Stop" : "Listen", systemImage: player.isListening ? "stop.fill" : "play.fill") {
                player.toggleListening(weak: Float(settings.weakBeat) / 100, between: Float(settings.betweenBeat) / 100, subdivision: settings.subdivision)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(player.isListening ? "Stop listening" : "Listen to the metronome")
        }
    }
    #endif
}

#if !RULES
/// The same while it ticks, with where it comes from.
struct MetronomeButton: View {
    @Environment(Player.self) private var player
    @State private var isShown = false

    var body: some View {
        @Bindable var player = player
        Button("Metronome sound", systemImage: "metronome") { isShown = true }
            .popover(isPresented: $isShown) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(Words.metronomeSound.name).font(.headline)
                        MetronomeBeatVolume()
                        MetronomeSubdivisionVolume()
                        MetronomeListenTempoRow()
                        MetronomeListenRow()
                        SameSoundRow()
                        KeyboardBeatSoundRow()
                        KeyboardSubdivisionSoundRow()
                        IPadBeatSoundRow()
                        IPadSubdivisionSoundRow()
                        HiddenSoundsRow()
                        HStack {
                            Text("Listen time signature").accessibilityHidden(true)
                            Spacer()
                            MetronomeListenTimeSignatureRow()
                        }
                        if player.output == .keyboard { Toggle(.pianoClicks, isOn: $player.clicksOnKeyboard) }
                    }
                    .font(.title3).padding(20).frame(width: 460).fixedSize(horizontal: false, vertical: true)
                }
                .environment(\.isBrief, true)
                .frame(width: 460).presentationBackground(Color.paper)
                .onDisappear { player.showsHidden = false }
            }
    }
}
#endif

/// The tempo where the app chooses: as it goes, kept as 0, or one that stays.
struct SetTempo: Rowed {
    @Binding var tempo: Int
    var words = Words.setTempo

    var rows: some Part {
        Number(words, Binding { max(10, tempo) } set: { tempo = $0 < 20 ? 0 : $0 }, Stops(noneOr: 20...240)) { $0 < 20 ? "as it goes" : "\($0) quarter notes a minute" }.padding(.vertical, 6)
    }
}

/// The same in a bar where there is no room for its name.
struct BareNumber<Value: Strideable>: Row {
    let words: Words
    @Binding var value: Value
    let range: ClosedRange<Value>
    let step: Value.Stride
    let number: TypedNumber
    /// Out of a large range.
    let spinner: Spinner?

    init(_ name: String, _ about: String?, _ value: Binding<Int>, _ range: ClosedRange<Int>, step: Int = 1, text: @escaping (Int) -> String) where Value == Int {
        (words, _value, self.range, self.step, number) = (Words(name, about), value, range, step, TypedNumber(name, value, range, text))
        spinner = Stops.areMany(range, step) ? Spinner(name, value, range, step: step, text: text) : nil
    }
    init(_ name: String, _ about: String?, _ value: Binding<Double>, _ range: ClosedRange<Double>, step: Double = 1, text: @escaping (Double) -> String) where Value == Double {
        (words, _value, self.range, self.step, number, spinner) = (Words(name, about), value, range, step, TypedNumber(name, text(value.wrappedValue), value, range), nil)
    }

    #if !RULES
    var body: some View {
        if let spinner {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { number.spoken; spinner.frame(width: spinner.stops.ways.count > 1 ? spinner.usual : 250) }
                VStack(spacing: 6) { number.spoken; spinner }
            }
        } else {
            Stepper(value: $value, in: range, step: step) { number }.fixedSize().accessibilityLabel(words.name).accessibilityHint(words.about ?? "")
        }
    }
    #endif
}

/// From one level to another, on the app's scale in steps of a half; kept in tenths of the own measure.
struct Levels: Row {
    let words: Words
    let scale: Scale
    @Binding var low: Int
    @Binding var high: Int

    init(_ words: Words, _ scale: Scale, _ low: Binding<Int>, _ high: Binding<Int>) { (self.words, self.scale, _low, _high) = (words, scale, low, high) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Where it is too narrow for one line, the numbers go below the name.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) { Text(words.name); Spacer(minLength: 0); limits }
                VStack(alignment: .leading, spacing: 6) { Text(words.name); HStack(spacing: 20) { limits } }
                VStack(alignment: .leading, spacing: 6) { Text(words.name); limits }
            }
            Explanation(about: words.about)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var limits: some View {
        limit("from", $low)
        limit("to", $high)
    }

    private func limit(_ word: String, _ own: Binding<Int>) -> some View {
        Stepper(value: shown(own), in: scale.halves, step: 0.5) { typed(word, own) }.fixedSize()
    }

    /// `word`: "from" or "to".
    func typed(_ word: String, _ own: Binding<Int>) -> TypedNumber { TypedNumber("\(words.name), \(word)", "\(word) \(scale.half(own.wrappedValue).formatted(.number.precision(.fractionLength(1))))", shown(own), scale.halves, grain: 0.5) }

    func shown(_ own: Binding<Int>) -> Binding<Double> { Binding { scale.half(own.wrappedValue) } set: { own.wrappedValue = scale.tenths($0) } }
}

/// One level on the app's scale, or none.
struct OwnLevel: Row {
    let words: Words
    @Binding var level: Double?
    /// As it stands there; a guess is no single number.
    let shown: String?

    init(_ name: String, _ about: String?, _ level: Binding<Double?>, shown: String?) { (words, _level, self.shown) = (Words(name, about), level, shown) }

    /// 0 is none.
    var own: Binding<Double> { Binding { level ?? 0 } set: { level = $0 == 0 ? nil : $0 } }
    var typed: TypedNumber { TypedNumber(words.name, shown ?? "not set", own, 0...12, grain: 0.5) }

    var body: some View { Labeled(words) { Stepper(value: own, in: 0...12, step: 0.5) { typed }.fixedSize().accessibilityLabel(words.name) } }
}

/// A number in steps of a half.
struct Factor: Row {
    let words: Words
    @Binding var value: Double
    let range: ClosedRange<Double>
    let text: (String) -> String

    init(_ name: String, _ about: String?, usual: Double?, _ value: Binding<Double>, _ range: ClosedRange<Double>, text: @escaping (String) -> String) {
        (words, _value, self.range, self.text) = (Words(name, about).usual(usual.map { text(Self.said($0)) }), value, range, text)
    }

    private static func said(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1))) }

    var typed: TypedNumber { TypedNumber(words.name, text(Self.said(value)), $value, range) }

    var body: some View {
        Labeled(words) { Stepper(value: $value, in: range, step: 0.5) { typed }.fixedSize().accessibilityLabel(words.name) }
    }
}

struct Seconds: Row {
    let words: Words
    @Binding var value: Double
    let least: Double, most: Double

    init(_ words: Words, usual: Double?, _ value: Binding<Double>, least: Double, most: Double = 10) { (self.words, _value, self.least, self.most) = (words.usual(usual.map(Self.said)), value, least, most) }
    init(_ name: String, _ about: String?, usual: Double?, _ value: Binding<Double>, least: Double, most: Double = 10) { self.init(Words(name, about), usual: usual, value, least: least, most: most) }

    private static func said(_ value: Double) -> String { "\(value.formatted(.number.precision(.fractionLength(1)))) s" }

    /// By the plus and minus: whole tenths, also after many steps.
    var stepped: Binding<Double> { Binding(get: { value }, set: { value = ($0 * 10).rounded() / 10 }) }
    var typed: TypedNumber { TypedNumber(words.name, Self.said(value), $value, least...most) }

    /// The spinner goes by tenths of a second, its buttons by whole ones.
    var tenths: ClosedRange<Int> { Int((10 * least).rounded())...Int((10 * most).rounded()) }
    var inTenths: Binding<Int> { Binding { Int((10 * value).rounded()) } set: { value = Double($0) / 10 } }
    var spins: Bool { Stops.areMany(tenths, 1) }

    #if !RULES
    var body: some View {
        if spins {
            Spun(words: words, typed: typed, spinner: Spinner(words.name, inTenths, Stops(tenths), by: 1, label: { (Double($0) / 10).formatted(.number.precision(.fractionLength(1))) }) { Self.said(Double($0) / 10) })
        } else {
            Labeled(words) { Stepper(value: stepped, in: least...most, step: 0.1) { typed }.fixedSize().accessibilityLabel(words.name) }
        }
    }
    #endif
}

/// Something that is judged or not, and how far off is still green.
struct Limit: Row {
    let words: Words
    @Binding var on: Bool
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    /// A tempo has the spinner, however few are left between its ends.
    let isTempo: Bool
    var spins: Bool { isTempo || Stops.areMany(range, step) }
    let text: (Int) -> String

    init(_ words: Words, usual: Int?, on: Binding<Bool>, _ value: Binding<Int>, _ range: ClosedRange<Int>, step: Int, isTempo: Bool = false, text: @escaping (Int) -> String) {
        (self.words, _on, _value, self.range, self.step, self.isTempo, self.text) = (words.usual(usual.map(text)), on, value, range, step, isTempo, text)
    }
    init(_ name: String, _ about: String?, usual: Int?, on: Binding<Bool>, _ value: Binding<Int>, _ range: ClosedRange<Int>, step: Int, text: @escaping (Int) -> String) {
        self.init(Words(name, about), usual: usual, on: on, value, range, step: step, text: text)
    }

    #if !RULES
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if spins { HStack(spacing: 16) { name; toggle } } else {
                // In large letters the number goes below the name.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        name
                        if on { stepper.fixedSize() }
                        toggle
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 16) { name; toggle }
                        if on { stepper }
                    }
                }
            }
            Explanation(about: words.about)
            if on, spins {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { Spacer(minLength: 0); typed.spoken; spinner.frame(width: spinner.usual) }
                    VStack(alignment: .leading, spacing: 4) { typed.spoken; spinner }
                }
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 6)
    }
    #endif

    @ViewBuilder private var name: some View { Text(words.name); Spacer(minLength: 0) }
    var typed: TypedNumber { TypedNumber(words.name, $value, range, text) }
    var spinner: Spinner { Spinner(words.name, $value, range, step: step, isTempo: isTempo, text: text) }
    private var stepper: some View { Stepper(value: $value, in: range, step: step) { typed } }
    private var toggle: some View { Toggle(words.name, nil, isOn: $on).labelsHidden() }
}

/// How many of the most frequent chords, and how much of all written chords they are.
struct ChordCount: Row {
    let words: Words
    let settings: Settings
    @Binding var count: Int

    init(_ words: Words, settings: Settings, count: Binding<Int>) { (self.words, self.settings, _count) = (words, settings, count) }

    #if !RULES
    var body: some View { Spun(words: words, typed: typed, spinner: spinner) }
    #endif

    private var all: Int { settings.frequent.count }
    private var now: Int { min(count, all) }
    private func shown(_ all: Int) -> Binding<Int> { Binding { now } set: { set($0, all) } }
    private func text(_ number: Int, _ all: Int) -> String { "\(number)\(number == all ? ", all" : ""): \(settings.coverage(number).formatted(.percent.precision(.fractionLength(number == all ? 0 : 1)))) of all written ones" }
    var typed: TypedNumber {
        let all = all
        return TypedNumber(words.name, shown(all), 1...max(1, all)) { text($0, all) }
    }
    var spinner: Spinner {
        let all = all
        return Spinner(words.name, shown(all), Stops(upTo: all), by: 10, label: { "\($0)" }) { text($0, all) }
    }

    /// All stays all, also when more chords are allowed later.
    private func set(_ number: Int, _ all: Int) { count = number >= all ? Settings.allChords : max(1, number) }
}

/// A color, by its red, green and blue from 0 to 1.
struct Tint: Row {
    let words: Words
    @Binding var parts: [Double]

    init(_ name: String, _ about: String?, _ parts: Binding<[Double]>) { (words, _parts) = (Words(name, about), parts) }

    var body: some View { ColorPicker(selection: color, supportsOpacity: false) { Named(words) } }

    var color: Binding<CGColor> {
        Binding {
            CGColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: 1)
        } set: { chosen in
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            guard let found = chosen.converted(to: space, intent: .defaultIntent, options: nil)?.components, found.count >= 3 else { return }
            parts = found.prefix(3).map { min(1, max(0, Double($0))) }
        }
    }
}

/// Something to type, with its name in the empty field.
struct Typed: Row {
    let words: Words
    @Binding var text: String

    init(_ name: String, _ about: String?, text: Binding<String>) { (words, _text) = (Words(name, about), text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            TextField(words.name, text: $text, prompt: Text(words.name).foregroundStyle(.secondary))
            Explanation(about: words.about)
        }
    }
}

extension Settings {
    /// The values that the app begins with.
    static let first = Settings()
}

/// The pages that several trainings lead to.
extension Words {
    static let strictness = Words("Strictness", "What is right, early, late, too short or too long, and how even it has to be.")
    static let beat = Words("Count-off and metronome", "The count before the start, the ticks while you play, how loud they are, and more of them where the beats are slow.")
    static let gettingFaster = Words("Tempo and practice round", "How fast a new exercise begins, and by which steps it gets faster.")
    static let signs = Words("Loudness signs", "How hard a key is struck for each sign, from ppp to fff.")
    static let look = Words("Sheet music and colors", "The colors of right and wrong notes, the size of the music, the cursor, and when the page moves on.")
    static let notices = Words("Breaks and messages", "When the app suggests a break, and how long a message stands on the page or whether practice waits for you.")
    static let verdict = Words("Your own verdict first", "In which trainings you say first whether it was right, before the app shows its own verdict.")
    static let questions = Words("Questions", "The wait before the first one, and the size of the staff.")
    static let pedals = Words("Pedals", "Which pedals or keys of the piano start, pause, answer and press the buttons on the page, each to be chosen, and whether an exercise waits for them.")
    static let keystrokes = Words("Keyboard shortcuts", "Which keys of a keyboard with letters change and choose notes in the editor and open this search, each to be chosen.")
}

/// Settings that stand on more than one page: the same words everywhere.
extension Words {
    static let automatic = Words("Automatic", "The app chooses what comes next, by what went right and wrong before. Off: only what is chosen on this page.")
    static let chosen = Words("Only what is chosen", "The app keeps to what is ticked below. Off: it goes through everything, from easy to hard.")
    static let counts = Words("An exercise counts from", "If you play fewer notes than this, for example because you stop early, the exercise is left out of the results.")
    static let source = Words("Most frequent in", "Which music tells how frequent a chord or a progression is. The most frequent ones come first.")
    static let firstTempo = Words("Tempo at the very start", "The tempo of the very first exercises. After that it follows how much is right.")
    static let fastest = Words("Fastest", "When all goes well the tempo grows up to here, and no further.")
    static let change = Words("Tempo change", "How much faster or slower the next exercise is after too many or too few right notes. Far from the target it is up to three times as much. Until it was too fast for the second time it grows in the larger steps of “Get faster when perfect”.")
    static let slowest = Words("Slowest tempo", "The app goes no slower than this by itself, however often something goes wrong. You can still set a slower tempo on the page of an exercise. Off: it goes down to 20.")
    static let goalScales = Words("Goal tempo for scales", "A scale gets faster up to here and is done when it is perfect at this tempo. Chords, octaves and leaps are done at less.")
    static let goalRhythms = Words("Goal tempo for rhythms", "A rhythm gets faster up to here and is done when it is perfect at this tempo. Fast figures, and rhythms that get faster by themselves, are done at less. A beat is a quarter; in 3/8, 6/8, 9/8 and 12/8 a dotted quarter.")

    static let tempo = Words("Tempo", "How fast it goes, in beats a minute.")
    static let partnersTempo = Words("Tempo", "As it goes: 80, 90 or 100% of the usual tempo, by the stage. A tempo that you set stays, with the band and with one player. The music still gets harder and the steps go on, but no step is known at a slower tempo than it has as it goes.")
    static let setTempo = Words("Tempo", "As it goes: the app makes it faster or slower by how much is right. A tempo that you set stays as it is.")
    static let metronome = Words("Metronome", "Ticks while you play, on the beats of the metre: quarters in 4/4, halves in 2/2, dotted quarters in 6/8 and in 3/8, which has one beat to the bar here. Books also count 3/8 in three. Where a piece gives its tempo in eighths, each eighth ticks. Off: only the count before the start ticks.")
    static let pianoClicks = Words("Metronome from the piano", "The piano plays the chosen keyboard beat and subdivision sounds as its own drum clicks, also in its headphones. Off, or where the piano does not answer: the iPad plays the chosen iPad sounds.")
    static let earMetronome = Words("Metronome by ear", "Ticks while you listen and while you play by ear. Off: only the count-off ticks, and you find the rhythm by ear, too. Reading has a switch of its own.")
    static let metronomeSound = Words("Metronome sound", "What it sounds like: the piano's keyboard beat and subdivision sounds, the iPad beat and subdivision sounds, separate beat and subdivision volumes, and a listen button at any tempo and time signature.")
    static let oneKey = Words("One key first", "The next key comes once the first one was right, with a beat at the first tempo. Off: the keys do not wait for each other.")
    static let listen = Words("Listen first", "The app plays the exercise, or the line to copy, once before you play it. The sign at the top says when to listen and when to play.")
    static let tune = Words("App plays the tune", "Where you only accompany, the app plays the tune. Off: you play the chords with the metronome alone.")
    static let bass = Words("App plays the bass", "Where the hands leave out the lowest note of a chord, the app plays it. You do not play that note.")
    static let drums = Words("App plays the drums", "Drums play with you in the styles, such as rock or bossa nova, and with the band of “Playing with others”. Off: the metronome ticks. The style “ballad” has none.")
    static let drumming = Words("Loudness of the drums", nil)
    static let otherHand = Words("App plays the other hand", "If you play with one hand, the app plays the part of the other one.")
    static let free = Words("Free tempo", "No beat: you play each exercise as you like, as often as you like, and say when you are done. Otherwise it goes on in time, whatever you play.")
    static let whole = Words("Extracts or whole pieces", "Extracts have up to four bars. A whole piece goes from its first bar to its last; of a sonata or a suite one whole movement comes. Automatic practice gives both the same time.")
    static let wholeMost = Words("Longest whole piece", "So long a piece or a movement may take at its full tempo, with the repeats that are played. Longer ones do not come. At the tempo at which you read it, it may take longer.")
    static let seeks = Words("Free tempo", "The app plays, and you find the keys, as slowly as you like. There is no count-off and no metronome, and once you have found them all, the next one comes. Off: after a count-off you play it back in time.")
    static let chordsFree = Words("Free tempo", "No beat and no count-off: each chord waits until you have found its keys, and after the last one the next progression comes. Off: they come with the metronome and get faster. In a style and with the left hand of a piece they always do.")
    static let pushes = Words("Get faster when perfect", "After each perfect time it gets faster, beyond the tempo that you set, until the first mistake. Off: an exercise is done when it is perfect at the tempo that you set.")
    static let swung = Words("Swing", "On where the score says so. Tap it to have the piece played and graded the other way.")
    static let swing = Words("Swing", "The first of two eighths gets this share of the beat, the second the rest. 67 : 33 is triplet swing; fast swing is nearer to 50 : 50.")
    static let scroll = Words("Scroll to the next line", "How long the page takes to move up by a line. 0: at once. With a finger you scroll at any time, also while the music goes on; its next line brings the page back.")

    static let timing = Words("Timing", "A note this much too early or too late is still green, beyond it yellow. Higher is easier. 100 ms is a tenth of a second. Each note of a chord counts by itself: where evenness does not count, a chord may come a little apart.")
    static let noteLength = Words("Note length", "A note that you let go too early or hold too long turns yellow.")
    static let octave = Words("The octave has to be right", "An answer or a chord counts only in the right octave. Off: any octave is right, unless the notes are on the page; of chords that follow one another the nearest one is.")
    static let evenness = Words("Evenness", "Each note is compared with the ones around it, and uneven ones turn yellow.")

    static let order = Words("From key to key", "Which key comes next. Fourths: C, F, B♭. Fifths: C, G, D. Half steps: C, D♭, D. Random: any.")
    static let page = Words("What is on the page", "How much is written down: all notes, or only a symbol or a name. What is hidden appears after you play it.")
    static let showsNew = Words("Show the notes of new exercises", "A new exercise has its chords written out until it was right once. Off: only the chord symbols from the start.")

    static let pause = Words("Pause between questions", "How long the answer stays before the next question comes. Shorter is faster.")
    static let playAnswer = Words("Play the answer", "After a right answer the app plays the notes, so that you hear them once more.")
    static let showAnswer = Words("Show answer when incorrect", "The right answer is shown and the next question follows. Off: the same question stays until it is right.")
    static let tellAnswer = Words("Play the answer when incorrect", "After a second mistake the right answer stands there and sounds, and you play it. Off: the same question stays until it is right.")
    static let nextAfter = Words("Pause after you let go", "So long after you let go of the last key the next question comes.")
    static let firstWait = Words("Wait before the first question", "The silence between the start and the first question.")
    static let staffSize = Words("Size of the staff", "How large the notes are. The same in “Notes and chords by ear”, “Playing by ear”, “Transposing by ear”, “Chord notation” and “Keys, intervals, analysis”.")
    static let errors = Words("Rows under “Most errors”", "How many lines the list of most errors has, in every training.")
    static let frequent = Words("Most frequent chords", "How many of the most frequent chords are asked. The percentage: how much of all written chords they are.")
    static let levels = Words("Level to read", "Only music between these two levels comes. The scale is the same in the whole app: 0 is the easiest, 12 the hardest. 1 to 8 are about the grades of the exams of the Associated Board (ABRSM), 9 to 11 its diplomas.")
    static let tunes = Words("Level to read", "Only tunes between these two levels come. The scale is the same in the whole app, from 0 to 12; the tunes here go up to 6.")
    static let book = Words("Bach exercises, level to read", "How hard they are to read. The book's own number is in brackets.")
    static let range = Words("Range", "The lowest and the highest note that is asked.")
}

#if !RULES
/// The arrow of a row that unfolds in its place: down while it is closed, up while it is open. The grey one to the right belongs to a row that opens a page.
struct UnfoldSign: View {
    let isOpen: Bool

    var body: some View { Image(systemName: "chevron.down").font(.footnote.bold()).foregroundStyle(.primary).rotationEffect(.degrees(isOpen ? 180 : 0)) }
}
#endif

extension View {
    #if !RULES
    /// A row that is deleted by a swipe once the question beside it is answered; `leaving` is the row that is asked about. The button in the swipe has no role: with
    /// `.destructive` the list takes the row away at the tap and brings it back, because it is still there.
    func deletes<ID: Equatable>(_ title: String, _ about: String, word: String = "Delete", id: ID, leaving: Binding<ID?>, delete: @escaping () -> Void) -> some View {
        swipeActions { Button(word) { leaving.wrappedValue = id }.tint(.badText) }
            .confirmationDialog("\(word) “\(title)”?", isPresented: Binding { leaving.wrappedValue == id } set: { if !$0 { leaving.wrappedValue = nil } }, titleVisibility: .visible) {
                Button(word, role: .destructive) {
                    // Answered first: a row that leaves with its question open asks once more.
                    leaving.wrappedValue = nil
                    withAnimation { delete() }
                }
            } message: { Text(about) }
    }
    #endif
}
