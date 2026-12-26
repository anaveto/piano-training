import SwiftUI

/// Playing by ear: intervals, scale degrees, chords, melodies, bass lines and progressions.
struct ListeningView: View {
    @Environment(Midi.self) private var midi
    @State private var trainer: Listener
    @State private var settings = Settings.load()
    @State private var chooses = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        _trainer = State(initialValue: Listener(player, statistics, course))
    }

    var body: some View {
        TrainingView(title: "Playing by ear", course: trainer.course, settings: $settings, isCovered: chooses,
                     start: { trainer.start(settings) }, stop: trainer.stop, key: trainer.key) {
            ListeningQuestion(trainer: trainer, settings: settings)
        } controls: {
            ListeningSettings(settings: $settings, course: trainer.course, chooses: $chooses)
        }
        .sheet(isPresented: $chooses) {
            NavigationStack {
                ListeningPicker(settings: $settings).navigationTitle("What to play back").toolbar { Button("Done") { chooses = false } }
            }
            .presentationSizing(.page)
        }
        .onAppear {
            trainer.enter()
            midi.pedal = settings.pedal
            midi.onPedal = { trainer.replay() }
        }
        .onDisappear { midi.onPedal = nil }
        .toolbar { ScoreText(score: trainer.score) }
    }
}

struct ListeningQuestion: View {
    @Environment(Midi.self) private var midi
    let trainer: Listener
    let settings: Settings

    var body: some View {
        VStack(spacing: 14) {
            Text(title).font(.title.bold()).lineLimit(1).minimumScaleFactor(0.6)
            NotationView(moments: shown, room: room, size: Double(settings.staffSize) / 100).frame(maxHeight: .infinity)
            // The chords by their places in the key, as far as they are found.
            Text(names).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.4)
            Button(action: trainer.replay) {
                Image(systemName: "speaker.wave.2.fill").font(.system(size: 30))
                    .frame(width: 88, height: 48).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play again")
            Verdict(correct: trainer.incorrect ? false : trainer.phase == .shown ? true : nil)
            Text(prompt).font(.title2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var isOpen: Bool { trainer.phase == .shown || trainer.helps || trainer.isNew }

    /// The kind, and the key where the answer goes by it.
    private var title: String {
        guard let heard = trainer.heard else { return " " }
        if trainer.isNew { return "New: \(trainer.course.name(heard.item))" }
        switch heard.kind {
        case .interval: return "Interval"
        case .chord: return "Chord"
        case .degree: return "Note in \(heard.key.name)"
        case .melody: return "Melody in \(heard.key.name)"
        case .bass: return "Bass line in \(heard.key.name)"
        case .progression: return "Progression in \(heard.key.name)"
        }
    }

    private var shown: [[Written]] {
        guard let heard = trainer.heard else { return [] }
        return isOpen ? heard.answer : trainer.done >= heard.given.count ? Array(heard.answer.prefix(trainer.done)) : heard.given
    }

    /// The staves for the whole answer, so that they stay while it grows.
    private var room: StaffLayout.Room {
        let steps = trainer.heard?.answer.joined().map(\.step) ?? [], count = trainer.heard?.answer.count ?? 1
        return .init(steps: min(28, steps.min() ?? 28)...max(38, steps.max() ?? 38), count: count, chords: trainer.heard?.answer.contains { $0.count > 1 } == true)
    }

    private var names: String {
        guard let heard = trainer.heard, !heard.names.isEmpty else { return " " }
        return heard.names.enumerated().map { isOpen || $0.offset < trainer.done ? $0.element : heard.names.count > 1 ? "·" : " " }.joined(separator: "   ")
    }

    private var prompt: String {
        if midi.connected == nil { return "Keyboard disconnected" }
        guard let heard = trainer.heard else { return trainer.phase == .stopped || !settings.byEar.list.isEmpty || settings.autoByEar ? " " : "Nothing is chosen" }
        if trainer.isTurned { return "The notes are right, the lowest one is not" }
        let check = settings.autoByEar && trainer.course.isPlacing ? "\(trainer.course.placingText): " : ""
        switch trainer.phase {
        case .shown: return heard.says.isEmpty ? " " : heard.says
        case .answering:
            let count = heard.answer.count
            return check + (count == 1 ? heard.answer[0].count == 1 ? "Play the note" : heard.kind == .interval ? "Play both notes" : "Play the chord"
                : "Play the \(count) \(heard.kind == .progression ? "chords" : "notes"): \(trainer.done) of \(count)")
        default: return check + "Listen"
        }
    }
}

struct ListeningSettings: View {
    @Binding var settings: Settings
    let course: Course
    @Binding var chooses: Bool

    var body: some View {
        HStack(spacing: 16) {
            Toggle("Automatic", isOn: $settings.autoByEar).fixedSize()
            Spacer(minLength: 0)
            LabeledContent("Tempo") { Stepper("\(settings.byEar.tempo)", value: $settings.byEar.tempo, in: 30...240, step: 5).fixedSize() }.fixedSize()
            Spacer(minLength: 0)
            Seconds(title: "Spacing", value: $settings.byEar.spacing, least: 0).fixedSize()
        }
        if settings.autoByEar { CourseView(course: course) } else {
            HStack {
                Text(Listening.Kind.allCases.filter(settings.byEar.kinds.contains).map(\.title).joined(separator: ", ")).lineLimit(1).minimumScaleFactor(0.6)
                Spacer()
                Button("Choose") { chooses = true }
            }
        }
        HStack(spacing: 32) {
            Toggle("Repeat right ones", isOn: $settings.byEar.repeats)
            Toggle("Show answer when incorrect", isOn: $settings.byEar.shows)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// Which kinds, in which keys; `limits`: for the automatic mode, without the single items.
struct ListeningPicker: View {
    @Binding var settings: Settings
    var limits = false

    var body: some View {
        Form {
            Section {
                ForEach(Listening.Kind.allCases) { kind in
                    Toggle(isOn: Binding { settings.byEar.kinds.contains(kind) } set: { _ in settings.byEar.kinds.formSymmetricDifference([kind]) }) {
                        Text(kind.title)
                        Text(kind.details).foregroundStyle(.secondary)
                    }
                }
            } header: { Text("Kinds") } footer: { if !limits { Text("Of each kind everything is asked, or only what is chosen below.") } }
            Section("Keys") { SightKeyPicker(keys: $settings.byEar.keys) }
            if !limits { ForEach(Listening.Kind.allCases.filter(settings.byEar.kinds.contains)) { kind in items(kind) } }
        }
        .font(.title3)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func items(_ kind: Listening.Kind) -> some View {
        let all = Listening.items.filter { Listening.kind($0) == kind }, columns = kind == .bass || kind == .progression ? 2 : 4
        return Section {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 6) {
                ForEach(all, id: \.self) { item in
                    Chip(title: title(item, kind), on: settings.byEar.chosen.contains(item)) { settings.byEar.chosen.formSymmetricDifference([item]) }
                }
            }
            .padding(.vertical, 4)
        } header: {
            HStack {
                Text(kind.title)
                Spacer()
                if !settings.byEar.chosen.isDisjoint(with: all) {
                    Button("All of them") { settings.byEar.chosen.subtract(all) }.textCase(nil).accessibilityLabel("\(kind.title), all of them")
                } else { Text("All").textCase(nil) }
            }
        }
        .buttonStyle(.borderless)
    }

    private func title(_ item: String, _ kind: Listening.Kind) -> String {
        let name = Listening.name(item) ?? item
        return kind == .bass ? name.replacingOccurrences(of: "Bass line of ", with: "") : kind == .melody ? name.replacingOccurrences(of: "Melodies, level", with: "Level") : name
    }
}
