import SwiftUI

/// The way in which a piece is learned, step by step, with what each step brought. Every step can be taken at any time.
struct LearningView: View {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let course: Course
    let id: String
    @State private var pieces = Pieces.shared
    @State private var settings = Settings.load()
    @State private var part: SightReader.Part?
    /// What is played now, and how often each bar had been played before.
    @State private var running: (stage: Work.Stage, before: [Int: Int])?
    @State private var changes = false

    private var piece: Work? { pieces[id] }

    var body: some View {
        PaperList {
            if let piece {
                let next = piece.next, way = piece.way ?? Way()
                if midi.connected == nil { Text("Connect the keyboard to begin.").foregroundStyle(.secondary) }
                Section {
                    row("First reading", way.readings.first.map(words) ?? "Your own tempo: the music waits for you", next == .firstReading, hold: way.readings.isEmpty ? nil : .done) { go(.firstReading) }
                    row("Second reading", way.readings.count > 1 ? compared(way.readings) : "Once more, to compare with the first", next == .secondReading, hold: way.readings.count > 1 ? .done : nil) { go(.secondReading) }
                } header: { Text("Read it") }
                Section {
                    ForEach(piece.sections, id: \.self) { section in
                        row(Work.name(section).capitalizedFirst, said(piece.hold(section)), next == .section(section), hold: piece.hold(section)) { go(.section(section)) }
                        if let join = piece.joins.first(where: { $0.lowerBound == section.upperBound - 1 }), piece.hold(section) >= .firm {
                            row("Into the next section, \(Work.name(join))", said(piece.hold(join)), next == .join(join), hold: piece.hold(join)) { go(.join(join)) }
                        }
                    }
                    Button("Change the sections") { changes = true }
                } header: { Text("Section by section") } footer: { Text("With the metronome, faster when it is clean. A section is firm after three right times in a row, and done when the first try on a later day is right as well.") }
                if !piece.weak.isEmpty {
                    Section { ForEach(piece.weak, id: \.self) { bars in row(Work.name(bars).capitalizedFirst, "Goes wrong again and again", false) { go(.section(bars)) } } } header: { Text("Hard spots") }
                }
                Section {
                    row("The whole piece with the metronome", way.wholes.last.map(words) ?? "When the sections are firm", next == .whole, hold: way.wholes.contains { $0.share >= 0.95 } ? .done : nil) { go(.whole) }
                    row("The whole piece, free", way.frees.last.map(words) ?? "Without a beat: the music follows you", next == .free, hold: way.frees.isEmpty ? nil : .done) { go(.free) }
                } header: { Text("All together") }
            }
        }
        .font(.title3)
        .background(Color.paper)
        .navigationTitle("Learn it step by step")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $part) { SightReadingView(player, statistics, course, settings, waiting: false, part: $0) }
        .sheet(isPresented: $changes) { SectionsView(id: id) }
        .onAppear {
            settings = .load()
            finish()
        }
    }

    private func row(_ title: String, _ text: String, _ isNext: Bool, hold: Work.Hold? = nil, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 14) {
                Image(systemName: hold == .done ? "checkmark.circle.fill" : hold == .firm ? "checkmark.circle" : isNext ? "play.circle.fill" : "circle")
                    .foregroundStyle(hold ?? .new >= .firm ? Color.good : isNext ? Color.accentColor : Color.track).font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(Color.primary).bold(isNext)
                    Text(text).font(.body).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(midi.connected == nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isNext ? [.isButton, .isSelected] : .isButton)
    }

    private func said(_ hold: Work.Hold) -> String { switch hold { case .new: "Not begun"; case .begun: "Begun"; case .firm: "Firm; play it again on another day"; case .done: "Done" } }
    private func words(_ one: Way.Reading) -> String { "\(SkillReport.percent(one.share)) right" + (one.slow == 0 ? "" : ", stood still in \(one.slow) bar\(one.slow == 1 ? "" : "s")") }
    private func compared(_ all: [Way.Reading]) -> String { words(all.last!) + "; the first time \(words(all[0]))" }

    private func go(_ stage: Work.Stage) {
        guard let piece else { return }
        let bars: Range<Int>, isFree: Bool, pushes: Bool
        switch stage {
        case .firstReading, .secondReading, .free: (bars, isFree, pushes) = (0..<piece.sheet.bars.count, true, false)
        case .section(let own), .join(let own): (bars, isFree, pushes) = (own, false, true)
        case .whole: (bars, isFree, pushes) = (0..<piece.sheet.bars.count, false, false)
        }
        running = (stage, piece.plays.mapValues(\.count))
        // A section begins well below the piece's tempo.
        let tempo = max(10, piece.sheet.tempo * (pushes ? 60 : 100) / 100)
        part = SightReader.Part(id: id, bars: bars, tempo: tempo, isFree: isFree, repeats: false, pushes: pushes)
    }

    /// What the last step brought, once its page is closed.
    private func finish() {
        guard part == nil, let running, var piece else { return }
        self.running = nil
        // Bars that were reached now have one result more; of forty the oldest one goes.
        let new = piece.plays.filter { $0.value.count > running.before[$0.key] ?? 0 || $0.value.count == 40 }
        guard !new.isEmpty else { return }
        Repertoire.shared.worked(on: id)
        guard new.count * 2 > piece.sheet.bars.count else { return }
        let last = new.values.compactMap(\.last), reading = Way.Reading(day: Date.days(since: 2026), share: last.reduce(0) { $0 + $1.share } / Double(last.count), slow: last.filter(\.isSlow).count)
        var way = piece.way ?? Way()
        switch running.stage {
        case .firstReading: way.readings = way.readings.isEmpty ? [reading] : way.readings + [reading]
        case .secondReading: way.readings = way.readings.isEmpty ? [reading] : [way.readings[0], reading]
        case .whole: way.wholes = (way.wholes + [reading]).suffix(10)
        case .free: way.frees = (way.frees + [reading]).suffix(10)
        case .section, .join: return
        }
        piece.way = way
        pieces.save(piece)
    }
}

/// Where the sections begin: a tap on a bar sets or removes a beginning.
private struct SectionsView: View {
    @Environment(\.dismiss) private var dismiss
    let id: String

    var body: some View {
        NavigationStack {
            ScrollView {
                if let piece = Pieces.shared[id] {
                    let begins = Set(piece.sections.map(\.lowerBound))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 10)], spacing: 10) {
                        ForEach(piece.sheet.bars.indices, id: \.self) { bar in
                            Button("\(bar + 1)") {
                                var own = begins
                                if own.contains(bar) { own.remove(bar) } else { own.insert(bar) }
                                change { $0.begins = own.sorted() }
                            }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(begins.contains(bar) ? Color.button : Color.card, in: .rect(cornerRadius: 10))
                            .foregroundStyle(Color.primary).buttonStyle(.plain).disabled(bar == 0)
                            .accessibilityLabel("Bar \(bar + 1)" + (begins.contains(bar) ? ", a section begins" : ""))
                        }
                    }
                    .padding(20)
                }
            }
            .font(.title3)
            .background(Color.paper)
            .navigationTitle("A section begins at the blue bars")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("As proposed") { change { $0.begins = nil } } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationSizing(.page)
    }

    private func change(_ how: (inout Way) -> Void) {
        guard var piece = Pieces.shared[id] else { return }
        var way = piece.way ?? Way()
        how(&way)
        piece.way = way
        Pieces.shared.save(piece)
    }
}
