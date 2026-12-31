import Charts
import SwiftUI

/// The way in which a piece is learned, step by step, with what each step brought. Every step can be taken at any time.
struct LearningView: OpenPage {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let course: Course
    let id: String
    nonisolated var page: String { id }
    @State private var pieces = Pieces.shared
    @Stored var settings
    @State private var part: SightReader.Part?
    /// What is played now, and each bar's results before it.
    @State private var running: (stage: Work.Stage, before: [Int: [Work.Play]])?
    @State private var changes = false

    private var piece: Work? { pieces[id] }

    var body: some View {
        PaperList {
            if let piece {
                let next = piece.next, way = piece.way ?? Way()
                if midi.connected == nil { Text("Connect the keyboard to begin.").foregroundStyle(.secondary) }
                let today = Date.days(since: 2026)
                if piece.isBack(on: today) {
                    Section {
                        ForEach(piece.spots, id: \.self) { spot in
                            row(piece.sheet.name(spot).capitalizedFirst, piece.isOver(spot, on: today) ? "Played today" : "Once right, or three tries", next == .spot(spot), hold: piece.isOver(spot, on: today) ? .firm : nil) { go(.spot(spot)) }
                        }
                        row("The whole piece with the metronome", way.wholes.last.map { "The last time \(words($0))" } ?? "", next == .whole) { go(.whole) }
                    } header: { Text("It comes back today") } footer: { Text("The bars that were the hardest come first, then the whole piece.") }
                }
                Section {
                    row("First reading", way.readings.first.map(words) ?? "Your own tempo, as you like: you say when you are done", next == .firstReading, hold: way.readings.isEmpty ? nil : .done) { go(.firstReading) }
                    row("Second reading", way.readings.count > 1 ? compared(way.readings) : "Once more, to compare with the first", next == .secondReading, hold: way.readings.count > 1 ? .done : nil) { go(.secondReading) }
                } header: { Text("Read it") }
                Section {
                    ForEach(piece.sections, id: \.self) { section in
                        row(piece.sheet.name(section).capitalizedFirst, said(piece.hold(section)) + rest(section), next == .section(section), hold: piece.hold(section)) { go(.section(section)) }
                        if let join = piece.joins.first(where: { $0.lowerBound == section.upperBound - 1 }) {
                            row("Into the next section, \(piece.sheet.name(join))", said(piece.hold(join)) + rest(join), next == .join(join), hold: piece.hold(join)) { go(.join(join)) }
                        }
                    }
                    Button("Change the sections") { changes = true }
                } header: { Text("Section by section") } footer: { Text("With the metronome, faster when it is clean. A section is secure after three right times in a row, and done when the first try on a later day is right too.") }
                if !piece.weak.isEmpty {
                    Section { ForEach(piece.weak, id: \.self) { bars in row(piece.sheet.name(bars).capitalizedFirst, bars.allSatisfy { (piece.plays[$0] ?? []).suffix(3).allSatisfy { $0.share >= 0.9 } } ? "The notes are right, but you stop there" : "Goes wrong again and again", false) { go(.section(bars)) } } } header: { Text("Hard spots") }
                }
                Section {
                    row("The whole piece with the metronome", way.wholes.last.map(words) ?? "When the sections are secure", next == .whole, hold: way.wholes.contains { $0.share >= 0.95 } ? .done : nil) { go(.whole) }
                    row("The whole piece, free", way.frees.last.map(words) ?? "Without a beat: the music follows you", next == .free, hold: way.frees.isEmpty ? nil : .done) { go(.free) }
                    if let curve = way.curve, curve.compactMap(\.self).count > 2 { TempoCurve(tempos: curve, first: piece.sheet.number(0)) }
                } header: { Text("All together") }
            }
        }
        .font(.title3)
        .onPaper()
        .navigationTitle("Learn it step by step")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $part) { Same(SightReadingView(player, statistics, course, settings, waiting: false, part: $0)) }
        .modifier(ReturnCount(work: id, isPlayed: part != nil))
        .sheet(isPresented: $changes) { SectionsView(id: id) }
        .onAppear {
            finish()
        }
    }

    private func row(_ title: String, _ text: String, _ isNext: Bool, hold: Work.Hold? = nil, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 14) {
                Image(systemName: hold == .done ? "checkmark.circle.fill" : hold == .firm ? "checkmark.circle" : isNext ? "play.circle.fill" : "circle")
                    .opacity(midi.connected == nil ? 0.35 : 1)
                    .foregroundStyle(hold ?? .new >= .firm ? Color.good : isNext ? Color.accentColor : Color.track).font(.title2)
                    // A check mark would tell that the row is selected, which is said of the next one only.
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(midi.connected == nil ? Color.reading : .primary).bold(isNext)
                    Text(text).font(.body).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // `disabled` would dim the results, too.
        .allowsHitTesting(midi.connected != nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isNext ? [.isButton, .isSelected] : .isButton)
    }

    private func said(_ hold: Work.Hold) -> String { switch hold { case .new: "Not begun"; case .begun: "Begun"; case .firm: "Secure; play it again another day"; case .done: "Done" } }
    /// Its speed is put away until tomorrow.
    private func rest(_ bars: Range<Int>) -> String { piece.map { Speeds.shared.rests(section(bars, $0).speed, 0) } == true ? "; it had its turn today and comes at a steady tempo" : "" }
    private func words(_ one: Way.Reading) -> String { "\(SkillReport.percent(one.share)) of the notes right" + (one.slow == 0 ? "" : ", stopped in \(one.slow) bar\(one.slow == 1 ? "" : "s")") }
    private func compared(_ all: [Way.Reading]) -> String { words(all.last!) + "; the first time \(words(all[0]))" }

    private func go(_ stage: Work.Stage) {
        guard let piece else { return }
        let own = switch stage {
        case .section(let bars), .join(let bars): SightReader.Part.steady(section(bars, piece))
        case .spot(let bars): SightReader.Part(id: id, bars: bars, tempo: max(10, Int(piece.sheet.speed(at: bars.lowerBound))))
        case .firstReading, .secondReading, .free, .whole: SightReader.Part(id: id, bars: 0..<piece.sheet.bars.count, tempo: max(10, Int(piece.sheet.speed(at: 0))), isFree: stage != .whole, asPrinted: stage == .whole || stage == .free)
        }
        running = (stage, piece.plays)
        log.notice("step by step \(id, privacy: .public): \(String(describing: stage), privacy: .public), tempo \(own.tempo) of \(piece.sheet.tempo)\(own.pushes || own.isFree ? "" : ", steady", privacy: .public)")
        part = own
    }

    /// A section begins well below the piece's tempo.
    private func section(_ bars: Range<Int>, _ piece: Work) -> SightReader.Part { SightReader.Part(id: id, bars: bars, tempo: max(10, Int(piece.sheet.speed(at: bars.lowerBound)) * 60 / 100), pushes: true) }

    /// What the last step brought, once its page is closed.
    private func finish() {
        guard part == nil, let running, var piece else { return }
        self.running = nil
        // The bars that were reached now. When it was played more than once, a first reading is the first time, everything else the last.
        let new = piece.plays.filter { $0.value != running.before[$0.key] ?? [] }
        guard !new.isEmpty else { return log.notice("step by step \(id, privacy: .public): \(String(describing: running.stage), privacy: .public) left without a note") }
        guard new.count * 2 > piece.sheet.bars.count else { return }
        let results = new.compactMap { bar, plays -> (play: Work.Play, notes: Double)? in
            let before = running.before[bar]?.count ?? 0
            guard let play = running.stage == .firstReading && before < plays.count ? plays[before] : plays.last else { return nil }
            return (play, Double(max(1, piece.sheet.bars[bar].voices.reduce(0) { $0 + $1.events.reduce(0) { $0 + $1.pitches.count } })))
        }
        let notes = results.reduce(0) { $0 + $1.notes }
        let reading = Way.Reading(day: Date.days(since: 2026), share: results.reduce(0) { $0 + $1.play.share * $1.notes } / notes, slow: results.filter(\.play.isSlow).count)
        log.notice("step by step \(id, privacy: .public): \(String(describing: running.stage), privacy: .public) over, \(new.count) of \(piece.sheet.bars.count) bars, \(Int(1000 * reading.share)) of 1000 right, stood still in \(reading.slow)")
        var way = piece.way ?? Way()
        switch running.stage {
        case .firstReading: way.readings = way.readings.isEmpty ? [reading] : way.readings + [reading]
        case .secondReading: way.readings = way.readings.isEmpty ? [reading] : [way.readings[0], reading]
        case .whole: way.wholes = (way.wholes + [reading]).suffix(10)
        case .free:
            way.frees = (way.frees + [reading]).suffix(10)
            if let own = pieces.freely, own.id == id, own.first == 0 { way.curve = own.tempos }
        case .section, .join, .spot: return
        }
        piece.way = way
        pieces.save(piece)
    }
}

/// Where time was given and taken: the tempo of each bar beside the usual one.
private struct TempoCurve: View {
    let tempos: [Double?]
    /// The number of the first bar.
    let first: Int

    var body: some View {
        let known = tempos.enumerated().compactMap { bar, tempo in tempo.map { (bar: bar + first, tempo: $0) } }, usual = known.map(\.tempo).sorted()[known.count / 2]
        VStack(alignment: .leading, spacing: 10) {
            Text("Your tempo, bar by bar").foregroundStyle(.secondary).font(.body)
            Chart {
                RuleMark(y: .value("Usual", usual)).foregroundStyle(Color.track)
                ForEach(known, id: \.bar) { LineMark(x: .value("Bar", $0.bar), y: .value("Quarter notes a minute", min(2 * usual, max(usual / 2, $0.tempo)))).interpolationMethod(.monotone).foregroundStyle(Color.accentColor) }
            }
            // From half to twice the usual one, as far down as up: one long wait stands at the edge and does not flatten all the rest.
            .chartYScale(domain: usual / 2...usual * 2, type: .log)
            .chartYAxis {
                AxisMarks(values: [usual / 2, usual, usual * 2]) { mark in
                    AxisGridLine()
                    AxisValueLabel { Text("\(Int((mark.as(Double.self) ?? usual).rounded()))").font(.footnote) }
                }
            }
            .chartXScale(domain: first...first + max(1, tempos.count - 1))
            .chartPlotStyle { $0.clipped() }
            .frame(height: 170)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your tempo, bar by bar: usually \(Int(usual.rounded())) quarter notes a minute")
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
                            Button(piece.sheet.number(bar) == 0 ? "Upbeat" : "\(piece.sheet.number(bar))") {
                                var own = begins
                                if own.contains(bar) { own.remove(bar) } else { own.insert(bar) }
                                change { $0.begins = own.sorted() }
                            }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(begins.contains(bar) ? Color.button : Color.card, in: .rect(cornerRadius: 10))
                            .foregroundStyle(Color.primary).buttonStyle(.plain).disabled(bar == 0)
                            .accessibilityLabel(piece.sheet.name(bar..<bar + 1).capitalizedFirst + (begins.contains(bar) ? ", a section begins" : ""))
                        }
                    }
                    .padding(20)
                }
            }
            .font(.title3)
            .onPaper()
            .navigationTitle("Sections begin at the blue bars")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .bottomBar) { Button("As suggested") { change { $0.begins = nil } }.disabled(Pieces.shared[id]?.way?.begins == nil) }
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
