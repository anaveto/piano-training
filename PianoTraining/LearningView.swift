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
                } header: { Text("Section by section") } footer: { Text("With the metronome, faster when it is clean. A section is secure after three right times in a row, and done when the first try on a later day is right too.") }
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
        .navigationDestination(item: $part) { Same(SightReadingView(player, statistics, course, settings, waiting: false, part: $0)) }
        .modifier(ReturnCount(work: id, isPlayed: part != nil))
        .sheet(isPresented: $changes) { SectionsView(id: id) }
        .onAppear {
            finish()
        }
    }

    private func row(_ own: LearningSteps.Row) -> some View {
        let hold = own.hold, isNext = own.isNext
        return Button { go(own.stage) } label: {
            HStack(spacing: 14) {
                Image(systemName: hold == .done ? "checkmark.circle.fill" : hold == .firm ? "checkmark.circle" : isNext ? "play.circle.fill" : "circle")
                    .opacity(midi.connected == nil ? 0.35 : 1)
                    .foregroundStyle(hold ?? .new >= .firm ? Color.good : isNext ? Color.accentColor : Color.track).font(.title2)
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
        let own = LearningSteps(piece: piece).part(stage)
        running = (stage, piece.plays)
        log.notice("step by step \(id, privacy: .public): \(String(describing: stage), privacy: .public), tempo \(own.tempo) of \(piece.sheet.tempo)\(own.pushes || own.isFree ? "" : ", steady", privacy: .public)")
        part = own
    }

    /// What the last step brought, once its page is closed.
    private func finish() {
        guard part == nil, let running else { return }
        self.running = nil
        pieces.finish(id, running.stage, running.before)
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
                    let begins = Set(piece.sections.map(\.lowerBound))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 10)], spacing: 10) {
                        ForEach(piece.sheet.bars.indices, id: \.self) { bar in
                            Button(piece.sheet.number(bar) == 0 ? "Upbeat" : "\(piece.sheet.number(bar))") {
                                change { $0.begins = LearningSteps(piece: piece).begins(turning: bar) }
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
