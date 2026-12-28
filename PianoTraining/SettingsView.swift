import SwiftUI

extension Settings {
    static func load() -> Settings {
        guard let data = UserDefaults.standard.data(forKey: "settings") else { return Settings() }
        do { return try Settings(saved: data) } catch {
            log.error("settings not read: \(error, privacy: .public)")
            // One value that this version does not know: all others stay.
            guard let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return Settings() }
            let known = all.filter { key, value in (try? Settings(saved: JSONSerialization.data(withJSONObject: [key: value]))) != nil }
            return (try? Settings(saved: JSONSerialization.data(withJSONObject: known))) ?? Settings()
        }
    }

    /// The first values again for all that stands behind the gear of one training.
    mutating func reset(_ subject: Subject) {
        let first = Settings()
        switch subject {
        case .notes:
            (noteRule, autoLow, autoHigh, autoCount) = (first.noteRule, first.autoLow, first.autoHigh, first.autoCount)
            (showNew, askMistaken, mistakenWithin, firstWait) = (first.showNew, first.askMistaken, first.mistakenWithin, first.firstWait)
            (noteOrder, noteErrors, staffSize) = (first.noteOrder, first.noteErrors, first.staffSize)
        case .chords:
            (chordRule, autoFrequent, autoChosen) = (first.chordRule, first.autoFrequent, first.autoChosen)
            (chordOrder, chordErrors, staffSize) = (first.chordOrder, first.chordErrors, first.staffSize)
            (chordHelp, chordHelpAfter, chordDuration) = (first.chordHelp, first.chordHelpAfter, first.chordDuration)
            (chordSource, inversions, otherBass, otherWritings) = (first.chordSource, first.inversions, first.otherBass, first.otherWritings)
            (omissions, rootless, rootLowest) = (first.omissions, first.rootless, first.rootLowest)
        case .byEar:
            (byEarRule, byEarOrder, byEarErrors, staffSize, firstWait) = (first.byEarRule, first.byEarOrder, first.byEarErrors, first.staffSize, first.firstWait)
            (byEar.given, byEar.exact, byEar.help, byEar.showNew, byEar.limited) = (first.byEar.given, first.byEar.exact, first.byEar.help, first.byEar.showNew, first.byEar.limited)
            (byEar.bassLevel, byEar.chordLevel) = (first.byEar.bassLevel, first.byEar.chordLevel)
        case .theory:
            (theoryRule, theoryOrder, theoryErrors, staffSize, firstWait) = (first.theoryRule, first.theoryOrder, first.theoryErrors, first.staffSize, first.firstWait)
            (theory.exact, theory.help, theory.showNew, theory.limited) = (first.theory.exact, first.theory.help, first.theory.showNew, first.theory.limited)
        case .technique:
            (techniqueRule, techniqueOrder) = (first.techniqueRule, first.techniqueOrder)
            (technique.first, technique.most, technique.varied, technique.opens, technique.practice, push) = (first.technique.first, first.technique.most, first.technique.varied, first.technique.opens, first.technique.practice, first.push)
            (techniqueErrors, easySteps, leastPlayed) = (first.techniqueErrors, first.easySteps, first.leastPlayed)
            resetJudging()
        case .harmony:
            (harmonyRule, harmonyTarget, harmonyMargin, harmonyOrder) = (first.harmonyRule, first.harmonyTarget, first.harmonyMargin, first.harmonyOrder)
            (harmony.practice, harmony.most, harmony.step, harmony.varied, harmony.source) = (first.harmony.practice, first.harmony.most, first.harmony.step, first.harmony.varied, first.harmony.source)
            (push.firstTempo, push.tries) = (first.push.firstTempo, first.push.tries)
            (harmony.timing, harmony.judgeLength, harmony.exact) = (first.harmony.timing, first.harmony.judgeLength, first.harmony.exact)
            (harmony.showsNew, harmony.listens) = (first.harmony.showsNew, first.harmony.listens)
            (harmonyErrors, easySteps, leastPlayed) = (first.harmonyErrors, first.easySteps, first.leastPlayed)
            resetJudging()
        case .solo:
            (soloRule, soloTarget, soloMargin, soloOrder) = (first.soloRule, first.soloTarget, first.soloMargin, first.soloOrder)
            (solo.first, solo.most, solo.step, solo.source) = (first.solo.first, first.solo.most, first.solo.step, first.solo.source)
            (soloErrors, easySteps, scroll) = (first.soloErrors, first.easySteps, first.scroll)
        case .leads:
            (leadsRule, leadsTarget, leadsMargin, leadsOrder) = (first.leadsRule, first.leadsTarget, first.leadsMargin, first.leadsOrder)
            (leads.first, leads.most, leads.step) = (first.leads.first, first.leads.most, first.leads.step)
            (leads.timing, leads.judgeLength, leads.exact) = (first.leads.timing, first.leads.judgeLength, first.leads.exact)
            (leads.showsNew, leads.listens) = (first.leads.showsNew, first.leads.listens)
            (leadsErrors, easySteps, leastPlayed) = (first.leadsErrors, first.easySteps, first.leastPlayed)
            resetJudging()
        case .transposing:
            (transposingRule, transposingTarget, transposingMargin, transposingOrder) = (first.transposingRule, first.transposingTarget, first.transposingMargin, first.transposingOrder)
            (transposing.first, transposing.most, transposing.step) = (first.transposing.first, first.transposing.most, first.transposing.step)
            (transposingErrors, easySteps, leastPlayed) = (first.transposingErrors, first.easySteps, first.leastPlayed)
            resetJudging()
        case .rhythm:
            (rhythmRule, rhythmTarget, rhythmMargin, rhythmOrder) = (first.rhythmRule, first.rhythmTarget, first.rhythmMargin, first.rhythmOrder)
            (rhythm.practice, rhythm.most, rhythm.step, rhythm.varied) = (first.rhythm.practice, first.rhythm.most, first.rhythm.step, first.rhythm.varied)
            (push.firstTempo, push.tries) = (first.push.firstTempo, first.push.tries)
            (rhythm.timing, rhythm.share, rhythm.split) = (first.rhythm.timing, first.rhythm.share, first.rhythm.split)
            (rhythm.judgesEvenness, rhythm.listens) = (first.rhythm.judgesEvenness, first.rhythm.listens)
            (rhythmErrors, weakHand, easySteps, leastPlayed) = (first.rhythmErrors, first.weakHand, first.easySteps, first.leastPlayed)
            resetJudging()
        case .passages:
            (passageRule, passageOrder, push) = (first.passageRule, first.passageOrder, first.push)
            (playing.practice, playing.newKeys, playing.made, playing.varied, playing.apart, playing.within, playing.heart) = (first.playing.practice, first.playing.newKeys, first.playing.made, first.playing.varied, first.playing.apart, first.playing.within, first.playing.heart)
            (passageErrors, easySteps, leastPlayed) = (first.passageErrors, first.easySteps, first.leastPlayed)
            (metronome, noteColors) = (first.metronome, first.noteColors)
            resetJudging()
        case .keys:
            (keyRule, target, margin, tempoStep, slowest) = (first.keyRule, first.target, first.margin, first.tempoStep, first.slowest)
            (easySteps, weakHand, leastPlayed, easyFirst) = (first.easySteps, first.weakHand, first.leastPlayed, first.easyFirst)
            (autoGrades, gradeSigns, autoKeysChosen) = (first.autoGrades, first.gradeSigns, first.autoKeysChosen)
            (keyOrder, keyErrors, fitsLevels, firstSteps) = (first.keyOrder, first.keyErrors, first.fitsLevels, first.firstSteps)
            resetJudging()
        }
    }

    /// What sight reading, Technique and passages share.
    private mutating func resetJudging() {
        let first = Settings()
        (lineSize, showsBar, showsTask) = (first.lineSize, first.showsBar, first.showsTask)
        (cursor, scroll, scoresBars, longest) = (first.cursor, first.scroll, first.scoresBars, first.longest)
        (countWait, autoAhead, weakBeat) = (first.countWait, first.autoAhead, first.weakBeat)
        (divides, divideBelow, divideLeast, divideMost, betweenBeat) = (first.divides, first.divideBelow, first.divideLeast, first.divideMost, first.betweenBeat)
        (countdown, ahead, clickLevel, reach, shortest) = (first.countdown, first.ahead, first.clickLevel, first.reach, first.shortest)
        (legato, staccatoMost, staccatoLeast, longShare) = (first.legato, first.staccatoMost, first.staccatoLeast, first.longShare)
        (nextShare, leastShare, aloneShare, repeatLift, saysWhy) = (first.nextShare, first.leastShare, first.aloneShare, first.repeatLift, first.saysWhy)
        mostEarly = first.mostEarly
        (yellow, mistakeBeats) = (first.yellow, first.mistakeBeats)
        (rightColor, offColor, wrongColor, levels) = (first.rightColor, first.offColor, first.wrongColor, first.levels)
    }

    func color(_ mark: Mark) -> Color {
        let parts = switch mark { case .right: rightColor; case .off: offColor; case .wrong: wrongColor }
        return Color(red: parts[0], green: parts[1], blue: parts[2])
    }
}

/// The button that opens the settings of a training which do not stand on its own page.
struct SettingsButton: View {
    @Binding var shows: Bool

    var body: some View {
        Button("Settings", systemImage: "gearshape") { shows = true }
    }
}

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let course: Course
    @Binding var settings: Settings

    private var subject: Subject { course.subject }

    var body: some View {
        NavigationStack {
            PaperForm {
                switch subject {
                case .notes:
                    rule($settings.noteRule, of: "notes")
                    notes
                case .chords:
                    rule($settings.chordRule, of: "chords")
                    chords
                case .byEar:
                    rule($settings.byEarRule, of: "items")
                    quiz
                case .theory:
                    rule($settings.theoryRule, of: "questions")
                    quiz
                case .keys:
                    reading
                    rule($settings.keyRule, of: "keys")
                    judging
                    look
                case .passages:
                    passages
                    FirstTime(settings: $settings, subject: subject)
                    rule($settings.passageRule, of: "passages")
                    judging
                    look
                case .harmony:
                    harmony
                    FirstTime(settings: $settings, subject: subject)
                    rule($settings.harmonyRule, of: "progressions")
                    judging
                    look
                case .solo:
                    solo
                    rule($settings.soloRule, of: "improvisations")
                case .leads:
                    leads
                    rule($settings.leadsRule, of: "lead sheet exercises")
                    judging
                    look
                case .transposing:
                    transposing
                    rule($settings.transposingRule, of: "steps")
                    judging
                    look
                case .rhythm:
                    rhythm
                    FirstTime(settings: $settings, subject: subject)
                    rule($settings.rhythmRule, of: "rhythms")
                    judging
                    look
                case .technique:
                    technique
                    FirstTime(settings: $settings, subject: subject)
                    rule($settings.techniqueRule, of: "exercises")
                    judging
                    look
                }
                PedalRows(settings: $settings)
                Section {
                    ResetButton(title: "Default values", loss: "Every setting on this page goes back to its first value, your own order too. The other trainings, the settings of the home screen, answers and progress stay.") {
                        settings.reset(subject)
                    }
                }
            }
            .font(.title3)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationSizing(.page)
    }

    // MARK: The automatic mode

    @ViewBuilder private func rule(_ rule: Binding<Rule>, of items: String) -> some View {
        let isKeys = subject.isPlayed, value = rule.wrappedValue
        Section {
            Number(isKeys ? "Exercises on target" : "Right answers in a row", rule.known, 1...20) { "\($0)" }
            if isKeys { Number("An exercise above the target counts as", $settings.easySteps, 1...20) { "\($0)" } }
            Toggle("The last one on another day", isOn: rule.nextDay)
            Number(isKeys ? "Other exercises between the first two" : "Other questions between the first two", rule.distance, 0...100) { "\($0)" }
            Factor("Then each time", rule.growth, 1...5) { "\($0) times as many" }
            Number("By chance, up to", rule.chance, 0...100, step: 5) { "\($0)% more" }
            Number(isKeys ? "An exercise under the target takes back" : "A miss takes back", rule.loss, 0...20) { $0 == 0 ? "all of them" : "\($0) of them" }
            Number("A known \(items.dropLast()) is learned again after", rule.slips, 1...10) { $0 == 1 ? "1 miss" : "\($0) misses in a row" }
            // The times of answers are kept for these two alone.
            if [.notes, .chords].contains(subject) {
                Toggle("Slow answers do not count", isOn: rule.judgeSlow)
                if value.judgeSlow {
                    Factor("Slow: longer than", rule.slow, 1...10) { "\($0) times your usual time" }
                    Seconds(title: "Never slow up to", value: rule.quick, least: 0)
                    Number("Your usual time: from the last", rule.times, 5...500, step: 5) { "\($0) right answers" }
                    Number("None is slow before", rule.timesLeast, 1...100) { "\($0) right answers" }
                }
            }
        } header: {
            Text("Known")
        } footer: {
            Text(distances(value))
        }
        Section("New \(items)") {
            Number("At the very start", rule.start, 1...20) { "\($0)" }
            Number("Drilled until", rule.firm, 1...20) { isKeys ? "\($0) on target" : "\($0) right in a row" }
            Number("The next one comes while fewer than", rule.few, 1...20) { "\($0) are drilled" }
            Number("Drilled at a time, at most", rule.most, 1...20) { "\($0)" }
            NavigationLink("Order") { OrderView(course: course, order: order) }
        }
        Section("Known \(items)") {
            Number(isKeys ? "Share of the exercises" : "Share of the questions", rule.fresh, 0...100, step: 1) { "\($0)%" }
            Number("Back after", rule.days, 1...365) { counted($0, "day") }
            Factor("Then each time", rule.dayGrowth, 1...5) { "\($0) times as long" }
            Number("At the longest", rule.mostDays, 1...365) { counted($0, "day") }
            Number(isKeys ? "After a miss" : value.slips > 1 ? "After a slow answer or a miss" : "After a slow answer", rule.soonDays, 1...30) { counted($0, "day") }
        }
    }

    private var order: Binding<[String]> {
        switch subject { case .notes: $settings.noteOrder; case .byEar: $settings.byEarOrder; case .theory: $settings.theoryOrder; case .chords: $settings.chordOrder; case .keys: $settings.keyOrder; case .harmony: $settings.harmonyOrder; case .solo: $settings.soloOrder; case .leads: $settings.leadsOrder; case .transposing: $settings.transposingOrder; case .rhythm: $settings.rhythmOrder; case .technique: $settings.techniqueOrder; case .passages: $settings.passageOrder }
    }

    /// The rule in numbers.
    private func distances(_ rule: Rule) -> String {
        let steps = (1..<max(1, rule.known)).filter { !rule.nextDay || $0 < rule.known - 1 }.map { "\(Int(rule.questions(after: $0).rounded()))" }
        var parts = steps.isEmpty || rule.distance == 0 ? [] : ["At least \(steps.joined(separator: ", ")) other \(subject.isPlayed ? "exercises" : "questions") between."]
        if rule.nextDay, rule.known > 1 { parts.append("The last one on another day.") }
        return parts.joined(separator: " ")
    }

    @ViewBuilder private var notes: some View {
        Section("Ear training") {
            LabeledContent("Range") {
                HStack(spacing: 6) {
                    NotePicker(title: "Lowest note", value: $settings.autoLow, range: 21...settings.autoHigh)
                    Text("–")
                    NotePicker(title: "Highest note", value: $settings.autoHigh, range: settings.autoLow...108)
                }
                .fixedSize()
            }
            Number("Notes in a row, at most", $settings.autoCount, 1...20) { "\($0)" }
            Toggle("Show a new note before it is asked", isOn: $settings.showNew)
            Toggle("After a miss, also ask the note that was played", isOn: $settings.askMistaken)
            if settings.askMistaken { Number("It comes after", $settings.mistakenWithin, 1...20) { $0 == 1 ? "1 other question" : "1 to \($0) other questions" } }
        }
        Section("Page") {
            Seconds(title: "Wait before the first question", value: $settings.firstWait, least: 0)
            Number("Size of the staff", $settings.staffSize, 40...200, step: 10) { "\($0)%" }
            Number("Rows under “Most errors”", $settings.noteErrors, 1...10) { "\($0)" }
        }
    }

    @ViewBuilder private var chords: some View {
        Section {
            LabeledContent("Frequencies from") {
                Picker("Frequencies from", selection: $settings.chordSource) {
                    ForEach(ChordSource.allCases, id: \.self) { Text($0.title) }
                }
                .pickerStyle(.segmented).fixedSize()
            }
            ChordCount(title: "Most frequent chords", settings: settings, count: $settings.autoFrequent)
            Toggle("Inversions, as C/E", isOn: $settings.inversions)
            Toggle("Other bass notes, as C/D", isOn: $settings.otherBass)
            Toggle("Only chosen chords", isOn: $settings.autoChosen)
            if settings.autoChosen { NavigationLink("Chosen chords") { ChordPicker(settings: $settings).navigationTitle("Chosen chords") } }
            Number("Other ways of writing, as CΔ for Cmaj7", $settings.otherWritings, 0...100, step: 1) { "\($0)%" }
            Toggle("Show the notes of a new chord", isOn: $settings.chordHelp)
            if settings.chordHelp { Seconds(title: "Without an answer, after", value: $settings.chordHelpAfter, least: 0, most: 60) }
            Seconds(title: "Length of the chord sound", value: $settings.chordDuration, least: 0.1)
        } header: {
            Text("Chord notation")
        }
        Section {
            Toggle("The fifth may be missing", isOn: $settings.omissions)
            Toggle("The root may be missing", isOn: $settings.rootless)
            Toggle("The root has to be the lowest note", isOn: $settings.rootLowest)
        } header: {
            Text("What is right")
        } footer: {
            Text("The fifth: in chords of four notes and more, unless the symbol changes it; in thirteenths also the ninth. With a bass note in the symbol, that one is always the lowest.")
        }
        Section("Page") {
            Number("Size of the staff", $settings.staffSize, 40...200, step: 10) { "\($0)%" }
            Number("Rows under “Most errors”", $settings.chordErrors, 1...10) { "\($0)" }
        }
    }

    /// Playing by ear, and Theory.
    @ViewBuilder private var quiz: some View {
        let own = $settings[dynamicMember: \.[quiz: subject]]
        Section {
            if subject == .byEar { Toggle("Show the first note", isOn: own.given) }
            Toggle(subject == .byEar ? "Name and show something new before it is asked" : "Show the answer of something new", isOn: own.showNew)
            Number("Show the notes after", own.help, 1...20) { $0 == 1 ? "1 miss" : "\($0) misses" }
            Toggle("The octave has to be right", isOn: own.exact)
            Toggle("Only chosen kinds and keys", isOn: own.limited)
            if own.limited.wrappedValue { NavigationLink("Kinds and keys") { QuizPicker(own: own, limits: true).navigationTitle("Kinds and keys") } }
        } header: { Text(subject.title) } footer: {
            if subject == .byEar { Text("The first note: of a chord the lowest one, of a progression the first chord. Without the right octave a melody may be played in any one, as long as it stays in it.") }
        }
        if subject == .byEar {
            Section("Bass lines") {
                Number("Loudness of the bass notes", own.bassLevel, 1...127) { "\($0)" }
                Number("Loudness of the chords above", own.chordLevel, 1...127) { "\($0)" }
            }
        }
        Section("Page") {
            Seconds(title: "Wait before the first question", value: $settings.firstWait, least: 0)
            Number("Size of the staff", $settings.staffSize, 40...200, step: 10) { "\($0)%" }
            Number("Rows under “Most errors”", subject == .theory ? $settings.theoryErrors : $settings.byEarErrors, 1...10) { "\($0)" }
        }
    }

    @ViewBuilder private var reading: some View {
        Section {
            Number("Target", $settings.target, 10...100, step: 1) { "\($0)% right" }
            Number("Tolerance", $settings.margin, 0...50) { "\($0)% more or less" }
            Number("Tempo change", $settings.tempoStep, 1...50) { "\($0) beats a minute" }
            Number("Slowest tempo", $settings.slowest, 10...240) { "\($0) beats a minute" }
            Toggle("Weaker hand alone", isOn: $settings.weakHand)
            Number("An exercise counts from", $settings.leastPlayed, 0...100, step: 5) { "\($0)% of its keys" }
            Toggle("Levels follow your own results", isOn: $settings.fitsLevels)
            Toggle("Begin with first steps: one hand, five notes", isOn: $settings.firstSteps)
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("The tempo stays from \(max(0, settings.target - settings.margin)) to \(min(100, settings.target + settings.margin))%. Own results: an extract with leaps counts as harder than its level when leaps go worse than the rest, and so with every other difficulty.")
        }
        Section("Exercises") {
            HStack(spacing: 6) {
                ForEach(Course.grades, id: \.self) { grade in
                    Chip(title: "Grade \(grade)", on: settings.autoGrades.contains(grade)) { settings.autoGrades.formSymmetricDifference([grade]) }
                }
            }
            // The user's own order names every key and grade.
            if settings.keyOrder.isEmpty { Number("The next grade comes later by", $settings.gradeSigns, 0...7) { counted($0, "sign") + " in the key" } }
            Toggle("Fewest notes first", isOn: $settings.easyFirst)
            Toggle("Only chosen keys", isOn: $settings.autoKeysChosen)
            if settings.autoKeysChosen { SightKeyPicker(keys: $settings.sightKeys) }
        }
    }

    @ViewBuilder private var passages: some View {
        Section {
            Toggle("Hands apart at first", isOn: $settings.playing.apart)
            Number("New keys a day", $settings.playing.newKeys, 1...15) { "\($0)" }
            Number("New exercises a day from Sight reading in free tempo, of bars that went wrong twice", $settings.playing.made, 0...10) { "\($0)" }
            Pushing(push: $settings.push)
            Number("Done passages in another rhythm", $settings.playing.varied, 0...100, step: 5) { "\($0)%" }
            Toggle("By heart, once it is known in its key", isOn: $settings.playing.heart)
            Toggle("At the end within the piece", isOn: $settings.playing.within)
            Number("A passage counts from", $settings.leastPlayed, 0...100, step: 5) { "\($0)% of its keys" }
            Toggle("Metronome", isOn: $settings.metronome)
            NoteColors(settings: $settings)
        } header: { Text("Passages") } footer: { Text("Each day a passage goes once through the keys it has reached, faster until the first mistake; the keys that had one are then played alone, and are all that comes until they are past that tempo. By heart: more of the notes are hidden each day, until all are; each appears when it is played. Another rhythm: long and short notes in turn, short and long, or staccato.\n\n\(Pushing.about)") }
    }

    @ViewBuilder private var solo: some View {
        let own = settings.solo
        Section {
            Number("Target", $settings.soloTarget, 10...100, step: 1) { "\($0)% right" }
            Number("Tolerance", $settings.soloMargin, 0...50) { "\($0)% more or less" }
            Choice("The most frequent ones first, in", ChordSource.allCases, $settings.solo.source, \.title)
            Number("Tempo at the very start", $settings.solo.first, 20...own.most, step: 5) { "\($0) quarter notes a minute" }
            Number("Fastest", $settings.solo.most, own.first...300, step: 5) { "\($0) quarter notes a minute" }
            Number("Tempo change", $settings.solo.step, 1...20) { "\($0)%, up to three times as much" }
        } header: { Text("Automatic mode") } footer: { Text("The keyboard on the page shows what fits until a progression is firm. Then only its chord symbols are there.") }
        Section("Page") {
            Seconds(title: "Scroll to the next line", value: $settings.scroll, least: 0, most: 1, about: "How long the page takes to move up by a line. 0: at once.")
            Number("Rows under “Most errors”", $settings.soloErrors, 1...10) { "\($0)" }
        }
    }

    @ViewBuilder private var harmony: some View {
        Section {
            Number("Target", $settings.harmonyTarget, 10...100, step: 1) { "\($0)% right" }
            Number("Tolerance", $settings.harmonyMargin, 0...50) { "\($0)% more or less" }
            Choice("The most frequent ones first, in", ChordSource.allCases, $settings.harmony.source, \.title)
            Number("Fastest", $settings.harmony.most, settings.push.firstTempo...300, step: 5) { "\($0) quarter notes a minute" }
            Number("Tempo change", $settings.harmony.step, 1...20) { "\($0)%, up to three times as much" }
            Toggle("What is new with all its notes", isOn: $settings.harmony.showsNew)
            Number("Firm ones by the numerals alone, or in another pattern", $settings.harmony.varied, 0...100, step: 5) { "\($0)%" }
            Number("An exercise counts from", $settings.leastPlayed, 0...100, step: 5) { "\($0)% of its notes" }
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("Only the first chord is written out, for the position to begin in. A firm progression comes with the numerals alone, too.")
        }
        Section {
            Number("Right up to", $settings.harmony.timing, 10...300, step: 10) { "\($0) ms early or late" }
            Toggle("Note length", isOn: $settings.harmony.judgeLength)
            Toggle("The octave has to be right, also without the notes", isOn: $settings.harmony.exact)
        } header: {
            Text("Exactness")
        }
    }

    @ViewBuilder private var leads: some View {
        let own = settings.leads
        Section {
            Number("Target", $settings.leadsTarget, 10...100, step: 1) { "\($0)% right" }
            Number("Tolerance", $settings.leadsMargin, 0...50) { "\($0)% more or less" }
            Number("Tempo at the very start", $settings.leads.first, 20...own.most, step: 5) { "\($0) quarter notes a minute" }
            Number("Fastest", $settings.leads.most, own.first...300, step: 5) { "\($0) quarter notes a minute" }
            Number("Tempo change", $settings.leads.step, 1...20) { "\($0)%, up to three times as much" }
            Toggle("What is new with all its notes", isOn: $settings.leads.showsNew)
            Number("An exercise counts from", $settings.leastPlayed, 0...100, step: 5) { "\($0)% of its notes" }
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("Of the chords only the first one is written out. The tempo and the difficulty of the tunes follow what is right.")
        }
        Section {
            Number("Right up to", $settings.leads.timing, 10...300, step: 10) { "\($0) ms early or late" }
            Toggle("Note length", isOn: $settings.leads.judgeLength)
            Toggle("The octave of the chords has to be right, also without their notes", isOn: $settings.leads.exact)
        } header: {
            Text("Exactness")
        }
    }

    private var transposing: some View {
        let own = settings.transposing
        return Section {
            Number("Target", $settings.transposingTarget, 10...100, about: "With fewer right notes the music gets easier and slower, with more harder and faster. Automatic practice has its own numbers.") { "\($0) % right" }
            Number("Tolerance", $settings.transposingMargin, 0...50, about: "How far the result may be from the target before anything changes.") { "\($0) % more or less" }
            Number("Tempo at the very start", $settings.transposing.first, 20...own.most, step: 5, about: "The tempo of the very first exercises. After that it follows what is right. What is known was right at this tempo.") { "\($0) quarter notes a minute" }
            Number("Fastest", $settings.transposing.most, own.first...240, step: 5, about: "When all goes well the tempo grows up to here, and no further.") { "\($0) quarter notes a minute" }
            Number("Tempo change", $settings.transposing.step, 1...20, about: "How much faster or slower the next exercise is, after too many or too few right notes. Far from the target it is up to three times as much.") { "\($0) %" }
            Number("An exercise counts from", $settings.leastPlayed, 0...100, step: 5, about: "An exercise of which fewer notes were played, for example after stopping early, is left out of the results.") { "\($0) % of its notes" }
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("First the music gets harder, from five fingers to hymns and accompaniments, and in each kind of it the distance and the number of signs. Sight reading goes its own way: neither changes how hard the other one is.")
        }
    }

    @ViewBuilder private var rhythm: some View {
        Section {
            Number("Fastest", $settings.rhythm.most, settings.push.firstTempo...300, step: 5) { "\($0) beats a minute" }
            Number("Tempo change in the check-up", $settings.rhythm.step, 1...20) { "\($0)%, up to three times as much" }
            Number("Firm rhythms on notes, or two ratios in turns", $settings.rhythm.varied, 0...100, step: 5) { "\($0)%" }
            Number("An exercise counts from", $settings.leastPlayed, 0...100, step: 5) { "\($0)% of its notes" }
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("A rhythm comes, each time in other bars, faster while it is perfect, until its first mistake; then it goes back to before that tempo and is put away until the next day. It is known when it is perfect at the fastest tempo; figures with more than four notes to a beat are known earlier. How large the steps are stands in the settings of Technique.")
        }
        Section {
            Number("Right up to", $settings.rhythm.timing, 10...200, step: 5) { "\($0) ms early or late" }
            Number("At most", $settings.rhythm.share, 5...50, step: 5) { "\($0)% of the time to the next note" }
            Toggle("Evenness, with the limits of Technique", isOn: $settings.rhythm.judgesEvenness)
            Number("The right hand's keys begin at", $settings.rhythm.split, 36...84) { "\(keyNames[$0 % 12])\($0 / 12 - 1)" }
        } header: {
            Text("Exactness")
        } footer: {
            Text("Beside a note of the other hand it is always nearer to its own time than to that one.")
        }
    }

    @ViewBuilder private var technique: some View {
        let own = settings.technique
        Section {
            Number("The check-up begins at", $settings.technique.first, 20...own.most, step: 10) { "\($0) notes a minute" }
            Number("A scale is done at", $settings.technique.most, own.first...1200, step: 20) { "\($0) notes a minute, sixteenths at \($0 / 4)" }
            Pushing(push: $settings.push)
            Number("Wider leaps come when these are clean at", $settings.technique.opens, 20...100, step: 5) { "\($0)% of their last tempo" }
            Number("Done ones that come back in another way", $settings.technique.varied, 0...100, step: 5) { "\($0)%" }
            Number("An exercise counts from", $settings.leastPlayed, 0...100, step: 5) { "\($0)% of its keys" }
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("One exercise of a group at a time goes through all its keys at one tempo, faster until the first mistake. The keys that had one are then played alone, and are all that comes on the next days until they are past that tempo. Chords, octaves and the like are done at less than a scale. Another way: another touch, accents, triplets, another first note, contrary motion, tenths or sixths.\n\n\(Pushing.about)")
        }
    }

    // MARK: Sight reading and Technique, with and without the automatic mode

    @ViewBuilder private var judging: some View {
        Section("Strictness") {
            Number("A key belongs to a note up to", $settings.reach, 50...1000, step: 50) { "\($0) ms before or after" }
            Number("Yellow counts", $settings.yellow, 0...100, step: 5) { "\($0)%" }
            Factor("A wrong key is one with a missed note for", $settings.mistakeBeats, 0...8) { $0 == "1" ? "1 beat" : "\($0) beats" }
            Number("Too short: not longer than the next shorter value in the exercise by", $settings.nextShare, 0...100, step: 5,
                   about: "A note has to last longer than the next shorter kind in the same exercise. With 0 a quarter may be as short as an eighth. Higher is stricter.") { "\($0)% of the difference" }
            Number("Too short: this much of the note is always enough", $settings.leastShare, 5...100, step: 5,
                   about: "Up to one beat, a note held for this much of its length is never too short. A longer one has to reach its last beat.") { "\($0)%" }
            Number("Too short: always under", $settings.aloneShare, 0...100, step: 5,
                   about: "A note held for less than this much of its length is always too short, however fast the music is. Higher is stricter.") { "\($0)% of the note" }
            Number("Too short: always when let go earlier than", $settings.mostEarly, 300...5000, step: 100,
                   about: "The most that a note may end before its time, however long it is. Lower is stricter.") { "\($0) ms before the end" }
            Number("Too short: before the same key again, never when lifted ahead by up to", $settings.repeatLift, 0...2000, step: 50,
                   about: "When the same key comes again, the finger has to lift first. The note may end this much earlier and stays green.") { "\($0) ms" }
            Number("Too long: short notes are judged as if they lasted", $settings.shortest, 0...3000, step: 50,
                   about: "A note shorter than this may be held too long by as much as a note of this length, but by no more than the share below. Higher is easier.") { "\($0) ms" }
            Number("Too long: at the latest after", $settings.longest, 100...3000, step: 50,
                   about: "Even a long note may be held only this much too long. Lower is stricter.") { "\($0) ms" }
            Number("Too long: always when held longer by", $settings.longShare, 10...100, step: 5,
                   about: "However fast the music is, a note may be held too long by this much of its own length at most. Lower is stricter.") { "\($0)% of the note" }
            Number("Legato: share of the tolerance", $settings.legato, 0...200, step: 5) { "\($0)%" }
            Number("Staccato: held for at most", $settings.staccatoMost, 5...100, step: 5,
                   about: "A staccato note that lasts longer than this much of its written length is too long. Shorter is right, too.") { "\($0)% of the note" }
            Number("Staccato: always right up to", $settings.staccatoLeast, 0...1000, step: 10,
                   about: "A staccato note this short is right in any case, however fast the music is.") { "\($0) ms" }
        }
        Section {
            ForEach(settings.levels.indices, id: \.self) { level in
                Number(["ppp", "pp", "p", "mp", "mf", "f", "ff", "fff"][level], $settings.levels[level],
                       (level == 0 ? 1 : settings.levels[level - 1] + 1)...(level == settings.levels.count - 1 ? 127 : settings.levels[level + 1] - 1)) { "\($0)" }
            }
        } header: { Text("Loudness") } footer: { Text("How hard a key is struck for each sign, 1 to 127, as the keyboard sends it.") }
        Section {
            Number("Count before the start", $settings.countdown, 1...16) { counted($0, "beat") }
            Seconds(title: "Wait before the count", value: $settings.countWait, least: 0)
            Number("Metronome volume", $settings.clickLevel, 5...100, step: 5) { "\($0)%" }
            Number("Beats after the first of a bar", $settings.weakBeat, 0...100, step: 5) { "\($0)% as loud" }
            Toggle("Ticks between slow beats", isOn: $settings.divides)
            if settings.divides {
                Number("Slow is below", $settings.divideBelow, 20...200, step: 5,
                       about: "Below this tempo the ticks between the beats come in.") { "\($0) beats a minute" }
                Number("With these ticks at least", $settings.divideLeast, 40...200, step: 5,
                       about: "Slow beats are divided until at least this many ticks a minute sound. Higher: more ticks between two beats.") { "\($0) a minute" }
                Number("And at most", $settings.divideMost, 100...300, step: 10,
                       about: "A beat is not divided into faster ticks than this.") { "\($0) a minute" }
                Number("Ticks between the beats", $settings.betweenBeat, 5...100, step: 5,
                       about: "How loud they are beside the beats after the first of a bar. Lower is softer.") { "\($0)% as loud as those" }
            }
        } header: { Text("Beat") } footer: {
            Text("A slow beat is easier to keep with ticks between. These sound small and high, a beat full and low. They go along with the music: two or four to a beat, three or six where it goes in threes, and none where the hands divide a beat too differently.")
        }
    }

    @ViewBuilder private var look: some View {
        Section("Sheet music") {
            ColorPicker("Color of right notes", selection: color($settings.rightColor), supportsOpacity: false)
            ColorPicker("Color of notes off the beat or the length", selection: color($settings.offColor), supportsOpacity: false)
            ColorPicker("Color of wrong notes", selection: color($settings.wrongColor), supportsOpacity: false)
            Toggle("Cursor that moves with the music", isOn: $settings.showsBar)
            if settings.showsBar {
                LabeledContent("It moves") {
                    Picker("It moves", selection: $settings.cursor) { ForEach(Cursor.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).fixedSize()
                }
            }
            Seconds(title: "Scroll to the next line", value: $settings.scroll, least: 0, most: 1, about: "How long the page takes to move up by a line. 0: at once.")
            Toggle("Colours for a whole bar, when the next one begins", isOn: $settings.scoresBars)
            Toggle("What to play, in a line above the music", isOn: $settings.showsTask)
            // The lines are engraved for the whole width: larger ones would not fit on the page.
            Number("Size", $settings.lineSize, 40...100, step: 5) { "\($0)% of the width" }
            Number("Exercises ready, automatic mode", $settings.autoAhead, 2...12) { "\($0), more where the page has room" }
            Number("Exercises ready, chosen keys", $settings.ahead, 2...12) { "\($0), more where the page has room" }
            Number("Rows under “Most errors”", subject == .technique ? $settings.techniqueErrors : subject == .rhythm ? $settings.rhythmErrors : subject == .harmony ? $settings.harmonyErrors : subject == .leads ? $settings.leadsErrors : subject == .transposing ? $settings.transposingErrors : subject == .passages ? $settings.passageErrors : $settings.keyErrors, 1...10) { "\($0)" }
        }
    }

    private func color(_ parts: Binding<[Double]>) -> Binding<CGColor> {
        Binding {
            CGColor(srgbRed: parts.wrappedValue[0], green: parts.wrappedValue[1], blue: parts.wrappedValue[2], alpha: 1)
        } set: { chosen in
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            guard let found = chosen.converted(to: space, intent: .defaultIntent, options: nil)?.components, found.count >= 3 else { return }
            parts.wrappedValue = found.prefix(3).map { min(1, max(0, Double($0))) }
        }
    }
}

/// How an exercise begins that was never played. The round before it is chosen for each training; the first tempo and the tries there are the same in all four.
struct FirstTime: View {
    @Binding var settings: Settings
    let subject: Subject

    var body: some View {
        Section("Practice round") {
            LabeledContent {
                Picker("Practice round before a new exercise", selection: $settings[practice: subject]) { ForEach(PracticeRound.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).fixedSize()
            } label: {
                Text("Practice round before a new exercise")
                Text("The first time an exercise comes, it is only read. This round is not graded; the graded ones follow. In free tempo the music waits for each note.").font(.callout)
            }
            Number("First tempo", $settings.push.firstTempo, 20...min(settings.rhythm.most, settings.harmony.most), step: 5,
                   about: "Of the first graded round, as the tempo stands above the music. What is slower than that when it is finished, as a slow piece, begins at its own tempo. The same value in Rhythm, Technique, Pieces and Progressions.") { "\($0) beats a minute" }
            Number("Tries at the first tempo", $settings.push.tries, 1...5,
                   about: "Only when the last of them has a mistake, the exercise comes slower. Each key has its own. The same value in Rhythm, Technique, Pieces and Progressions.") { "\($0)" }
        }
    }
}

/// The items of a training in the order in which they come in: dragged to another place, or put next.
struct OrderView: View {
    let course: Course
    @Binding var order: [String]
    @State private var search = ""

    var body: some View {
        PaperList {
            Section {
                ForEach(found, id: \.self) { item in
                    HStack(spacing: 16) {
                        Text(course.name(item))
                        Spacer()
                        switch course[item].stage {
                        case .known: Text("known").foregroundStyle(.secondary)
                        case .learning: Text("learning").foregroundStyle(.secondary)
                        case .waiting:
                            Button("Next") { put(item) }.buttonStyle(.borderless).accessibilityLabel("\(course.name(item)) next")
                        }
                    }
                    // Among found ones a place says nothing.
                    .moveDisabled(!search.isEmpty)
                }
                .onMove { from, to in
                    var path = course.path
                    path.move(fromOffsets: from, toOffset: to)
                    order = path
                }
            } footer: {
                Text("What is known or being learned stays so.")
            }
        }
        .environment(\.editMode, .constant(.active))
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
        .autocorrectionDisabled().textInputAutocapitalization(.never)
        .navigationTitle("Order")
        .toolbar {
            ResetButton(title: "Default order", loss: "Your own order is given up. Answers and progress stay.") { order = [] }.disabled(order.isEmpty)
        }
    }

    /// Those whose name begins with what is typed, "Bb7" and "c#m" for B♭7 and C♯m.
    private var found: [String] {
        func plain(_ text: String) -> String { text.replacing("♭", with: "b").replacing("♯", with: "#").replacing(" ", with: "") }
        let typed = plain(search)
        return typed.isEmpty ? course.path : course.path.filter { plain(course.name($0)).range(of: typed, options: [.anchored, .caseInsensitive]) != nil }
    }

    /// Before all that has not come in yet.
    private func put(_ item: String) {
        var path = course.path.filter { $0 != item }
        path.insert(item, at: path.firstIndex { course[$0].stage == .waiting } ?? path.count)
        order = path
    }
}

/// A button that puts first values back, once that is confirmed.
struct ResetButton: View {
    let title: String
    /// What goes, in a sentence.
    let loss: String
    let reset: () -> Void
    @State private var asks = false

    var body: some View {
        Button(title) { asks = true }
            .alert("\(title)?", isPresented: $asks) {
                Button("Cancel", role: .cancel) {}
                Button("Reset", role: .destructive, action: reset)
            } message: {
                Text(loss)
            }
    }
}

/// How many of the most frequent chords, and how much of all written chords they are. The steps grow with the number.
struct ChordCount: View {
    let title: String
    let settings: Settings
    @Binding var count: Int

    var body: some View {
        let all = settings.frequent.count, now = min(count, all)
        LabeledContent(title) {
            Stepper {
                Text("\(now)\(now == all ? ", all" : ""): \(settings.coverage(now).formatted(.percent.precision(.fractionLength(now == all ? 0 : 1)))) of all written ones")
            } onIncrement: {
                set(now + step(now), all)
            } onDecrement: {
                set(now - step(now - 1), all)
            }
            .fixedSize()
        }
    }

    private func step(_ number: Int) -> Int { number < 20 ? 1 : number < 100 ? 5 : number < 400 ? 20 : 100 }

    /// All stays all, also when more chords are allowed later.
    private func set(_ number: Int, _ all: Int) { count = number >= all ? Settings.allChords : max(1, number) }
}

/// A whole number with its words.
struct Number: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    /// What it does, under its name.
    let about: String?
    let text: (Int) -> String

    init(_ title: String, _ value: Binding<Int>, _ range: ClosedRange<Int>, step: Int = 1, about: String? = nil, text: @escaping (Int) -> String) {
        (self.title, _value, self.range, self.step, self.about, self.text) = (title, value, range, step, about, text)
    }

    var body: some View {
        LabeledContent {
            // With two lines beside it the stepper would lose its name.
            Stepper(text(value), value: $value, in: range, step: step).fixedSize().accessibilityLabel(title)
        } label: {
            Text(title)
            if let about { Text(about).font(.callout) }
        }
    }
}

/// A number in steps of a half.
struct Factor: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let text: (String) -> String

    init(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, text: @escaping (String) -> String) {
        (self.title, _value, self.range, self.text) = (title, value, range, text)
    }

    var body: some View {
        LabeledContent(title) {
            Stepper(text(value.formatted(.number.precision(.fractionLength(0...1)))), value: $value, in: range, step: 0.5).fixedSize()
        }
    }
}

struct NotePicker: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        Picker(title, selection: $value) {
            ForEach(range, id: \.self) { Text("\(keyNames[$0 % 12])\($0 / 12 - 1)").tag($0) }
        }
        .pickerStyle(.menu).labelsHidden()
    }
}

/// The beats counted off between two exercises.
struct Waits: View {
    @Binding var settings: Settings

    var body: some View {
        Number("Wait before another key signature", $settings.gap, 0...64,
               about: "Beats between two exercises when the key signature changes, to look ahead. At 0 a short count-off of whole bars stays.") { counted($0, "beat") }.padding(.vertical, 6)
        Number("Wait in the same key signature", $settings.gapSame, 0...64,
               about: "Beats between two exercises in the same key. At 0 they follow each other as one piece where metre and tempo stay the same.") { counted($0, "beat") }.padding(.vertical, 6)
    }
}

/// In a check-up nobody has to guess.
struct PassButton: View {
    let course: Course
    let action: () -> Void

    var body: some View {
        if course.isPlacing { Button(course.subject.isPlayed ? "I can’t play this" : "I don’t know", action: action).buttonStyle(.tall).font(.title3) }
    }
}
