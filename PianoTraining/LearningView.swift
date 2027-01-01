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
    @State private var turn = LearningTurn()
    @State private var changes = false

    private var piece: Work? { pieces[id] }

    var body: some View {
        PaperList {
            if let piece {
                let steps = LearningSteps(piece: piece), back = steps.back, hard = steps.hard
                if midi.connected == nil { Text("Connect the keyboard to begin.").foregroundStyle(.secondary) }
                if !back.isEmpty {
                    Section {
                        ForEach(back, id: \.stage) { row($0) }
                    } header: { Text("It comes back today") } footer: { Text("The bars that were the hardest come first, then the whole piece.") }
                }
                Section {
                    ForEach(steps.readings, id: \.stage) { row($0) }
                } header: { Text("Read it") }
                Section {
                    ForEach(steps.sections, id: \.stage) { row($0) }
                    Button("Change the sections") { changes = true }
                } header: { Text("Section by section") } footer: { Text("With the metronome, faster after each right time. Right means 95% of the notes and no stop. A section is secure after three right times in a row, and done when the first try on a later day is right too.") }
                if !hard.isEmpty {
                    Section { ForEach(hard, id: \.stage) { row($0) } } header: { Text("Hard spots") }
                }
                Section {
                    ForEach(steps.whole, id: \.stage) { row($0) }
                    if let tempos = steps.tempos { TempoCurve(tempos: tempos, first: piece.sheet.number(0), count: piece.way?.curve?.count ?? 0) }
                } header: { Text("All together") }
            }
        }
        .font(.title3)
        .onPaper()
        .navigationTitle("Learn it step by step")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $turn.part) { Same(SightReadingView(player, statistics, course, settings, waiting: false, part: $0)) }
        .modifier(ReturnCount(work: id, isPlayed: turn.part != nil))
        .sheet(isPresented: $changes) { SectionsView(id: id) }
        .onAppear { turn.finish(id) }
    }

    private func row(_ own: LearningSteps.Row) -> some View {
        let isNext = own.isNext
        return Button { go(own.stage) } label: {
            HStack(spacing: 14) {
                Image(systemName: own.image)
                    .opacity(midi.connected == nil ? 0.35 : 1)
                    .foregroundStyle(own.isReached ? Color.good : isNext ? Color.accentColor : Color.track).font(.title2)
                    // A check mark would tell that the row is selected, which is said of the next one only.
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(own.title.capitalizedFirst).foregroundStyle(midi.connected == nil ? Color.reading : .primary).bold(isNext)
                    Text(own.text).font(.body).foregroundStyle(.secondary)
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

    private func go(_ stage: Work.Stage) {
        guard let piece else { return }
        turn.begin(stage, of: piece)
        guard let own = turn.part else { return }
        log.notice("step by step \(id, privacy: .public): \(String(describing: stage), privacy: .public), tempo \(own.tempo) of \(piece.sheet.tempo)\(own.pushes || own.isFree ? "" : ", steady", privacy: .public)")
    }
}

/// Where time was given and taken: the tempo of each bar beside the usual one.
private struct TempoCurve: View {
    let tempos: LearningSteps.Tempos
    /// The number of the first bar, and how many bars there are.
    let first: Int, count: Int

    var body: some View {
        let usual = tempos.usual
        return VStack(alignment: .leading, spacing: 10) {
            Text("Your tempo, bar by bar").foregroundStyle(.secondary).font(.body)
            Chart {
                RuleMark(y: .value("Usual", usual)).foregroundStyle(Color.track)
                ForEach(tempos.points, id: \.bar) { LineMark(x: .value("Bar", $0.bar), y: .value("Quarter notes a minute", $0.tempo)).interpolationMethod(.monotone).foregroundStyle(Color.accentColor) }
            }
            .chartYScale(domain: usual / 2...usual * 2, type: .log)
            .chartYAxis {
                AxisMarks(values: [usual / 2, usual, usual * 2]) { mark in
                    AxisGridLine()
                    AxisValueLabel { Text("\(Int((mark.as(Double.self) ?? usual).rounded()))").font(.footnote) }
                }
            }
            .chartXScale(domain: first...first + max(1, count - 1))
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
                    let steps = LearningSteps(piece: piece), bars = steps.bars
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 10)], spacing: 10) {
                        ForEach(bars.indices, id: \.self) { bar in
                            Button(bars[bar].name) { Pieces.shared.setSections(steps.begins(turning: bar), of: id) }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(bars[bar].begins ? Color.button : Color.card, in: .rect(cornerRadius: 10))
                            .foregroundStyle(Color.primary).buttonStyle(.plain).disabled(bars[bar].isFirst)
                            .accessibilityLabel(bars[bar].spoken.capitalizedFirst)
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
                ToolbarItem(placement: .bottomBar) { Button("As suggested") { Pieces.shared.setSections(nil, of: id) }.disabled(Pieces.shared[id].map { LearningSteps(piece: $0).isAsSuggested } ?? true) }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationSizing(.page)
    }
}
