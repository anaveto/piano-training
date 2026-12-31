import Charts
import SwiftUI

/// How a piece is learned in cycles: where it stands, what comes next, and what each step brought. Every step can be taken at any time.
struct LearningView: OpenPage {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let course: Course
    let id: String
    nonisolated var page: String { id }
    @State private var pieces = Pieces.shared
    @State private var turns = PieceTurns.shared
    @Stored var settings
    @State private var part: SightReader.Part?
    /// What is played now, and each bar's results before it.
    @State private var running: (step: PieceTurns.Step, before: [Int: [Work.Play]])?
    @State private var changes = false

    private var piece: Work? { pieces[id] }

    var body: some View {
        PaperList {
            if let piece {
                let turn = turns.turn(piece), way = piece.way ?? Way(), sections = piece.sections(of: turns.rules.section)
                if midi.connected == nil { Text("Connect the keyboard to begin.").foregroundStyle(.secondary) }
                if sections.count > 1 {
                    Section {
                        row("The whole piece in free tempo", (way.frees.last ?? way.readings.last).map(words) ?? "Your own tempo, as you like: you say when you are done", .free, turn)
                        row("The whole piece with the metronome", way.wholes.last.map(words) ?? "Once, at the tempo that you played in free tempo", .metronome, turn)
                        if let curve = way.curve, curve.compactMap(\.self).count > 2 { TempoCurve(tempos: curve, first: piece.sheet.number(0)) }
                    } header: { Text(standing(turn)) } footer: { Text(turn.cycle == 1 ? "First the whole piece in free tempo, then each section with the metronome." : "The whole piece in free tempo, once with the metronome, then each section that had a mistake.") }
                }
                Section {
                    ForEach(sections, id: \.self) { section in row(piece.sheet.name(section).capitalizedFirst, said(section, piece, turn), .section(section), turn) }
                    Button("Change the sections") { changes = true }
                } header: { Text(sections.count > 1 ? "Section by section" : standing(turn)) } footer: {
                    Text("Hands together: in free tempo first, then with the metronome, faster when it is clean, up to the tempo of the piece. Each section has some beats more before and after it, so that you practise the way into the next one, too.")
                }
                if !piece.weak.isEmpty {
                    Section { ForEach(piece.weak, id: \.self) { bars in row(piece.sheet.name(bars).capitalizedFirst, bars.allSatisfy { (piece.plays[$0] ?? []).suffix(3).allSatisfy { $0.share >= 0.9 } } ? "The notes are right, but you stop there" : "Goes wrong again and again", .section(bars)) } } header: { Text("Hard spots") }
                }
            }
        }
        .font(.title3)
        .onPaper()
        .navigationTitle("Learn it step by step")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $part) { Same(SightReadingView(player, statistics, course, settings, waiting: false, part: $0)) }
        .sheet(isPresented: $changes) { SectionsView(id: id) }
        .onAppear {
            finish()
        }
    }

    /// `turn`: nothing for a step that belongs to no cycle.
    private func row(_ title: String, _ text: String, _ kind: PieceTurns.Kind, _ turn: PieceTurns.Turn? = nil) -> some View {
        let isNext = turn?.left.first == kind, isDone = turn.map { $0.isBegun && !$0.left.contains(kind) && ($0.cycle > 1 || kind != .metronome) } ?? false
        return Button { go(kind) } label: {
            HStack(spacing: 14) {
                Image(systemName: isDone ? "checkmark.circle.fill" : isNext ? "play.circle.fill" : "circle")
                    .opacity(midi.connected == nil ? 0.35 : 1)
                    .foregroundStyle(isDone ? Color.good : isNext ? Color.accentColor : Color.track).font(.title2)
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

    /// Where the piece stands among the others.
    private func standing(_ turn: PieceTurns.Turn) -> String {
        if let due = turn.due, !turn.isBegun {
            let days = due - turns.today()
            return "Put away for now, " + (days > 0 ? "back in \(days) day\(days == 1 ? "" : "s")" : "back today")
        }
        let waits = turns.waits(turn)
        return "Cycle \(turn.cycle)" + (waits > 0 ? ", after \(waits) cycle\(waits == 1 ? "" : "s") of other pieces" : "")
    }
    private func said(_ section: Range<Int>, _ piece: Work, _ turn: PieceTurns.Turn) -> String {
        let isLeft = turn.left.contains(.section(section)), clean = turns.clean(section, of: piece).map { $0 < 1 ? "clean at \(Int(100 * $0))% of the piece's tempo" : "clean at the piece's tempo" }
        let now = turn.faulty.contains(section) ? isLeft ? "Mistakes with the metronome" : "Practised after the mistakes" : nil
        return now == nil && clean == nil ? "Not practised yet" : [now, clean].compactMap(\.self).joined(separator: ", ").capitalizedFirst
    }
    private func words(_ one: Way.Reading) -> String { "\(SkillReport.percent(one.share)) of the notes right" + (one.slow == 0 ? "" : ", stopped in \(one.slow) bar\(one.slow == 1 ? "" : "s")") }

    private func go(_ kind: PieceTurns.Kind) {
        guard let piece else { return }
        let step = turns.step(kind, of: piece, settings)
        running = (step, piece.plays)
        part = turns.part(of: step, settings)
        log.notice("step by step \(id, privacy: .public), cycle \(step.cycle): \(String(describing: kind), privacy: .public), tempo \(part?.tempo ?? 0) of \(piece.sheet.tempo)")
    }

    /// What the last step brought, once its page is closed.
    private func finish() {
        guard part == nil, let running else { return }
        self.running = nil
        guard let result = turns.result(of: running.step, since: running.before) else { return log.notice("step by step \(id, privacy: .public): \(String(describing: running.step.kind), privacy: .public) left before its end") }
        turns.count(running.step, result)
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
                    let begins = Set(piece.sections(of: PieceTurns.shared.rules.section).map(\.lowerBound))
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
                ToolbarItem(placement: .cancellationAction) { Button("As suggested") { change { $0.begins = nil } } }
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
