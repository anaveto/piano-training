import SwiftUI

extension Settings {
    static func load() -> Settings {
        guard let data = UserDefaults.standard.data(forKey: "settings") else { return Settings() }
        do { return try Settings(saved: data) } catch {
            log.error("settings not read: \(error, privacy: .public)")
            // One value that this version does not know: all others stay.
            guard let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                log.error("all settings begin anew, \(data.count) bytes kept as \(log.keep(data, "settings.json"))")
                return Settings()
            }
            let known = all.filter { key, value in (try? Settings(saved: JSONSerialization.data(withJSONObject: [key: value]))) != nil }
            log.error("settings that begin anew: \(all.keys.filter { known[$0] == nil }.sorted()); all of them kept as \(log.keep(data, "settings.json"))")
            return (try? Settings(saved: JSONSerialization.data(withJSONObject: known))) ?? Settings()
        }
    }

    private mutating func resetQuiz(_ subject: Subject) {
        let first = Settings()[quiz: subject]
        (self[quiz: subject].given, self[quiz: subject].exact, self[quiz: subject].help) = (first.given, first.exact, first.help)
        (self[quiz: subject].showNew, self[quiz: subject].limited) = (first.showNew, first.limited)
        (self[quiz: subject].bassLevel, self[quiz: subject].chordLevel) = (first.bassLevel, first.chordLevel)
    }

    /// The first values again for all that stands behind the gear of one training.
    mutating func reset(_ subject: Subject) {
        let first = Settings()
        askVerdict(false, in: subject)
        switch subject {
        case .notes:
            (noteRule, autoLow, autoHigh, autoCount) = (first.noteRule, first.autoLow, first.autoHigh, first.autoCount)
            autoTogether = first.autoTogether
            (showNew, askMistaken, mistakenWithin, firstWait) = (first.showNew, first.askMistaken, first.mistakenWithin, first.firstWait)
            (noteOrder, noteErrors, staffSize, heardRule) = (first.noteOrder, first.noteErrors, first.staffSize, first.heardRule)
            resetQuiz(subject)
        case .chords:
            (chordRule, autoFrequent, autoChosen) = (first.chordRule, first.autoFrequent, first.autoChosen)
            (chordOrder, chordErrors, staffSize) = (first.chordOrder, first.chordErrors, first.staffSize)
            (chordHelp, chordHelpAfter, chordDuration) = (first.chordHelp, first.chordHelpAfter, first.chordDuration)
            (chordSource, inversions, otherBass, otherWritings) = (first.chordSource, first.inversions, first.otherBass, first.otherWritings)
            (omissions, rootless, rootLowest) = (first.omissions, first.rootless, first.rootLowest)
        case .byEar:
            (byEarRule, byEarOrder, byEarErrors, staffSize, firstWait) = (first.byEarRule, first.byEarOrder, first.byEarErrors, first.staffSize, first.firstWait)
            resetQuiz(subject)
        case .shift:
            (shiftRule, shiftOrder, shiftErrors, staffSize, firstWait) = (first.shiftRule, first.shiftOrder, first.shiftErrors, first.staffSize, first.firstWait)
            resetQuiz(subject)
        case .theory:
            (theoryRule, theoryOrder, theoryErrors, staffSize, firstWait) = (first.theoryRule, first.theoryOrder, first.theoryErrors, first.staffSize, first.firstWait)
            resetQuiz(subject)
        case .mistakes:
            (findingRule, findingOrder, findingErrors, finding, firstWait) = (first.findingRule, first.findingOrder, first.findingErrors, first.finding, first.firstWait)
        case .technique:
            (techniqueRule, techniqueOrder) = (first.techniqueRule, first.techniqueOrder)
            (technique.pieces, technique.piecesFrom) = (first.technique.pieces, first.technique.piecesFrom)
            (technique.first, technique.most, technique.varied, technique.opens, technique.keysADay, technique.practice, push) = (first.technique.first, first.technique.most, first.technique.varied, first.technique.opens, first.technique.keysADay, first.technique.practice, first.push)
            (techniqueErrors, easySteps, leastPlayed) = (first.techniqueErrors, first.easySteps, first.leastPlayed)
            resetJudging()
        case .harmony:
            (harmonyRule, harmonyTarget, harmonyMargin, harmonyOrder) = (first.harmonyRule, first.harmonyTarget, first.harmonyMargin, first.harmonyOrder)
            (harmony.practice, harmony.most, harmony.step, harmony.varied, harmony.source) = (first.harmony.practice, first.harmony.most, first.harmony.step, first.harmony.varied, first.harmony.source)
            (push.firstTempo, push.tries) = (first.push.firstTempo, first.push.tries)
            (harmony.timing, harmony.judgeLength, harmony.exact) = (first.harmony.timing, first.harmony.judgeLength, first.harmony.exact)
            (harmony.showsNew, harmony.listens, harmony.drums, harmony.drumming) = (first.harmony.showsNew, first.harmony.listens, first.harmony.drums, first.harmony.drumming)
            (harmonyErrors, easySteps, leastPlayed) = (first.harmonyErrors, first.easySteps, first.leastPlayed)
            resetJudging()
        case .solo:
            (soloRule, soloTarget, soloMargin, soloOrder) = (first.soloRule, first.soloTarget, first.soloMargin, first.soloOrder)
            (solo.first, solo.most, solo.step, solo.source, solo.toolProgressions, solo.toolKeys) = (first.solo.first, first.solo.most, first.solo.step, first.solo.source, first.solo.toolProgressions, first.solo.toolKeys)
            (soloErrors, easySteps, scroll) = (first.soloErrors, first.easySteps, first.scroll)
        case .leads:
            (leadsRule, leadsTarget, leadsMargin, leadsOrder) = (first.leadsRule, first.leadsTarget, first.leadsMargin, first.leadsOrder)
            (leads.first, leads.most, leads.step) = (first.leads.first, first.leads.most, first.leads.step)
            (leads.timing, leads.judgeLength, leads.exact) = (first.leads.timing, first.leads.judgeLength, first.leads.exact)
            (leads.showsNew, leads.listens, harmony.drums, harmony.drumming) = (first.leads.showsNew, first.leads.listens, first.harmony.drums, first.harmony.drumming)
            (leadsErrors, easySteps, leastPlayed) = (first.leadsErrors, first.easySteps, first.leastPlayed)
            resetJudging()
        case .spare:
            (spareRule, spareTarget, spareMargin, spareOrder) = (first.spareRule, first.spareTarget, first.spareMargin, first.spareOrder)
            (spare.beats, spare.wrong, spareErrors, leastPlayed) = (first.spare.beats, first.spare.wrong, first.spareErrors, first.leastPlayed)
        case .transposing:
            (transposingRule, transposingTarget, transposingMargin, transposingOrder) = (first.transposingRule, first.transposingTarget, first.transposingMargin, first.transposingOrder)
            (transposing.first, transposing.most, transposing.step) = (first.transposing.first, first.transposing.most, first.transposing.step)
            (transposingErrors, easySteps, leastPlayed) = (first.transposingErrors, first.easySteps, first.leastPlayed)
            resetJudging()
        case .others:
            (othersRule, othersOrder, othersErrors, scroll) = (first.othersRule, first.othersOrder, first.othersErrors, first.scroll)
            (others.tries, others.close, others.loud, others.steps) = (first.others.tries, first.others.close, first.others.loud, first.others.steps)
            (harmony.drums, harmony.drumming) = (first.harmony.drums, first.harmony.drumming)
        case .rhythm:
            (rhythmRule, rhythmTarget, rhythmMargin, rhythmOrder) = (first.rhythmRule, first.rhythmTarget, first.rhythmMargin, first.rhythmOrder)
            (rhythm.practice, rhythm.most, rhythm.step, rhythm.varied) = (first.rhythm.practice, first.rhythm.most, first.rhythm.step, first.rhythm.varied)
            (push.firstTempo, push.tries) = (first.push.firstTempo, first.push.tries)
            (rhythm.timing, rhythm.share, rhythm.split) = (first.rhythm.timing, first.rhythm.share, first.rhythm.split)
            (rhythm.judgesEvenness, rhythm.listens) = (first.rhythm.judgesEvenness, first.rhythm.listens)
            (rhythmErrors, weakHand, easySteps, leastPlayed) = (first.rhythmErrors, first.weakHand, first.easySteps, first.leastPlayed)
            resetJudging()
        case .fingers:
            (fingerRule, fingerOrder, fingerErrors, push) = (first.fingerRule, first.fingerOrder, first.fingerErrors, first.push)
            // What the hands reach is no setting, and the stages stand on the page itself.
            let (reach, tooWide, stages) = (fingering.reach, fingering.tooWide, fingering.stages)
            fingering = first.fingering
            (fingering.reach, fingering.tooWide, fingering.stages) = (reach, tooWide, stages)
            resetJudging()
        case .passages:
            (passageRule, passageOrder, push) = (first.passageRule, first.passageOrder, first.push)
            (playing.practice, playing.newKeys, playing.made, playing.varied, playing.apart, playing.within, playing.heart) = (first.playing.practice, first.playing.newKeys, first.playing.made, first.playing.varied, first.playing.apart, first.playing.within, first.playing.heart)
            (passageErrors, easySteps, leastPlayed) = (first.passageErrors, first.easySteps, first.leastPlayed)
            (metronome, noteColors) = (first.metronome, first.noteColors)
            resetJudging()
        case .performing: (performRule, performOrder, performing, lineSize, scroll) = (first.performRule, first.performOrder, first.performing, first.lineSize, first.scroll)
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
                    rule($settings.noteRule, Settings.first.noteRule, of: "notes")
                    notes
                    Section {
                        NavigationLink {
                            PaperForm {
                                rule($settings.heardRule, Settings.first.heardRule, of: "questions", isTimed: false)
                                quiz
                            }
                            .font(.title3).navigationTitle("Intervals, chords and more")
                        } label: {
                            Text("Intervals, chords and more")
                            Explanation(about: "The same settings for all that is asked besides single notes.")
                        }
                        .accessibilityLabel("Intervals, chords and more")
                    }
                case .chords:
                    rule($settings.chordRule, Settings.first.chordRule, of: "chords")
                    chords
                case .byEar:
                    rule($settings.byEarRule, Settings.first.byEarRule, of: "items")
                    quiz
                case .shift:
                    rule($settings.shiftRule, Settings.first.shiftRule, of: "items")
                    quiz
                case .theory:
                    rule($settings.theoryRule, Settings.first.theoryRule, of: "questions")
                    quiz
                case .mistakes:
                    rule($settings.findingRule, Settings.first.findingRule, of: "mistakes", isTimed: false)
                    finding
                case .keys:
                    reading
                    rule($settings.keyRule, Settings.first.keyRule, of: "keys")
                    judging
                    look
                case .passages:
                    passages
                    FirstTime(settings: $settings, subject: subject)
                    rule($settings.passageRule, Settings.first.passageRule, of: "passages")
                    judging
                    look
                case .performing: PerformRows(settings: $settings)
                case .harmony:
                    harmony
                    FirstTime(settings: $settings, subject: subject)
                    rule($settings.harmonyRule, Settings.first.harmonyRule, of: "progressions")
                    judging
                    look
                case .solo:
                    solo
                    rule($settings.soloRule, Settings.first.soloRule, of: "improvisations")
                case .leads:
                    leads
                    rule($settings.leadsRule, Settings.first.leadsRule, of: "lead sheet exercises")
                    judging
                    look
                case .spare:
                    spare
                    rule($settings.spareRule, Settings.first.spareRule, of: "steps")
                case .transposing:
                    transposing
                    rule($settings.transposingRule, Settings.first.transposingRule, of: "steps")
                    judging
                    look
                case .others:
                    others
                    FirstTime(settings: $settings, subject: subject)
                    rule($settings.othersRule, Settings.first.othersRule, of: "steps")
                case .rhythm:
                    rhythm
                    FirstTime(settings: $settings, subject: subject)
                    rule($settings.rhythmRule, Settings.first.rhythmRule, of: "rhythms")
                    judging
                    look
                case .fingers:
                    fingers
                    rule($settings.fingerRule, Settings.first.fingerRule, of: "passages")
                    judging
                case .technique:
                    technique
                    FirstTime(settings: $settings, subject: subject)
                    rule($settings.techniqueRule, Settings.first.techniqueRule, of: "exercises")
                    judging
                    look
                }
                if subject != .performing { VerdictRows(settings: $settings, subject: subject) }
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

    @ViewBuilder private func rule(_ rule: Binding<Rule>, _ first: Rule, of items: String, isTimed: Bool? = nil) -> some View {
        let isKeys = subject.isPlayed, value = rule.wrappedValue, isTimed = isTimed ?? self.isTimed
        // There the exercises are chosen in Climbing.swift, and only what stands here has a say.
        if course.climbs {
            Section("New \(items)") { orderLink }
            Section("Known \(items)") {
                if subject == .passages {
                    Number("By heart: all notes hidden on", "By heart, more of the notes are hidden each day. On this day all of them are.", usual: first.known, rule.known, 1...20) { "day \($0)" }
                }
                comesBack(rule, first)
            }
        } else {
            Section {
                Number("Known after", isKeys ? "How many exercises have to reach the target until something is known. What is known comes less often." : "How many right answers in a row make something known. What is known is asked less often.",
                       usual: first.known, rule.known, 1...20) { isKeys ? "\($0) on target" : "\($0) right in a row" }
                if isKeys {
                    Number("An exercise above the target counts as", "An exercise that went better than the target counts more than once. What is easy is known sooner.", usual: Settings.first.easySteps, $settings.easySteps, 1...20) { "\($0)" }
                }
                Toggle("The last one on another day", "The last of them has to be right on a later day. What you remember only for the moment does not count as known.", isOn: rule.nextDay)
                Number(isKeys ? "Other exercises between the first two" : "Other questions between the first two",
                       "How many others come after the first right one before the same one comes again. Higher is harder." + ([.harmony, .solo, .rhythm, .fingers].contains(subject) ? " With nothing else left it comes sooner." : ""),
                       usual: first.distance, rule.distance, 0...100) { "\($0)" }
                Factor("Longer in between each time", "How that number grows each time it is right. With 2: first 2 others, then 4, then 8.", usual: first.growth, rule.growth, 1...5) { "\($0) times as many" }
                Number("By chance, more in between", "How many more may come in between, by chance. Without them it is easy to guess what comes next.", usual: first.chance, rule.chance, 0...100, step: 5) { "up to \($0)% more" }
                Number(isKeys ? "An exercise under the target takes back" : "A miss takes back", "How many of the right ones so far you lose. “All of them”: the count begins again.", usual: nil, rule.loss, 0...20) { $0 == 0 ? "all of them" : "\($0) of them" }
                Number("A known \(items.dropLast()) is learned again after", "How many mistakes in a row it takes until something known comes often again.", usual: first.slips, rule.slips, 1...10) { $0 == 1 ? "1 miss" : "\($0) misses in a row" }
                // The times of answers are kept for these two alone.
                if isTimed {
                    Toggle("Slow answers do not count", "A right answer that took long is no mistake, but it does not bring you nearer to knowing the note or the chord.", isOn: rule.judgeSlow)
                    if value.judgeSlow {
                        Factor("Slow: longer than", "An answer is slow when it takes this many times as long as usual. What is usual is measured from your answers.", usual: first.slow, rule.slow, 1...10) { "\($0) times your usual time" }
                        Seconds("Never slow up to", "An answer within this time is never slow, even if you are usually faster.", usual: first.quick, rule.quick, least: 0)
                        Number("Your usual time: from the last", "How many of your last right answers show what is usual. Fewer: it changes sooner with a good or a bad day.", usual: first.times, rule.times, 5...500, step: 5) { "\($0) right answers" }
                        Number("No answer is slow before", "Your usual time has to be known first. It takes this many answers.", usual: first.timesLeast, rule.timesLeast, 1...100) { "\($0) right answers" }
                    }
                }
            } header: {
                Text("Known")
            } footer: {
                Text(distances(value))
            }
            Section("New \(items)") {
                Number("At the very start", "How many new ones the very first session begins with.", usual: first.start, rule.start, 1...20) { "\($0)" }
                Number(isKeys ? "Comes often until" : "Asked often until", isKeys ? "How many exercises have to reach the target before something new comes less often." : "How often something new has to be right in a row before it is asked less often.",
                       usual: first.firm, rule.firm, 1...20) { isKeys ? "\($0) on target" : "\($0) right in a row" }
                Number("Something new when fewer than", "Higher: more new ones at the same time.", usual: first.few, rule.few, 1...20) { "\($0) \(isKeys ? "come" : "are asked") often" }
                Number("New ones at a time, at most", isKeys ? "The most that come often at the same time. When nearly all is right, up to twice as many." : "The most that are asked often at the same time. When nearly all answers are right, up to twice as many.",
                       usual: first.most, rule.most, 1...20) { "\($0)" }
                orderLink
            }
            Section("Known \(items)") {
                Number("How often known ones come", "How many of the \(isKeys ? "exercises" : "questions") go to what is known, so that you do not forget it. The rest go to what is new.", usual: first.fresh, rule.fresh, 0...100, step: 1) { "\($0)%" }
                comesBack(rule, first)
                // Without a word on slow answers a miss that makes it one to be learned again leaves nothing for this.
                if isKeys || value.slips > 1 || isTimed && value.judgeSlow {
                    Number(isKeys || value.slips > 1 ? "Back after a mistake" : "Back after a slow answer",
                           isKeys ? "How soon something known comes again after an exercise under the target." : value.slips == 1 ? "How soon something known is asked again after a slow answer. After a mistake it is asked often anyway."
                               : isTimed && value.judgeSlow ? "How soon something known is asked again after a wrong or a slow answer." : "How soon something known is asked again after a wrong answer.",
                           usual: first.soonDays, rule.soonDays, 1...30) { counted($0, "day") }
                }
            }
        }
    }

    /// The times of answers are kept.
    private var isTimed: Bool { [.notes, .chords].contains(subject) }

    private var orderLink: some View {
        NavigationLink { OrderView(course: course, order: order) } label: {
            Text("Order")
            Explanation(about: "The order in which new ones come in. You can drag each to another place or put it next.")
        }
        .accessibilityLabel("Order")
    }

    /// The days until something known comes once more.
    @ViewBuilder private func comesBack(_ rule: Binding<Rule>, _ first: Rule) -> some View {
        Number("Back after", "The time until something that you have just come to know comes again.", usual: first.days, rule.days, 1...365) { counted($0, "day") }
        Factor("Longer each time", "How the days in between grow each time it is right. With 2: after 2 days, then 4, then 8.", usual: first.dayGrowth, rule.dayGrowth, 1...5) { "\($0) times as long" }
        Number("At the longest", "The longest time until something known comes again, however often it was right.", usual: first.mostDays, rule.mostDays, 1...365) { counted($0, "day") }
    }

    private var order: Binding<[String]> {
        switch subject { case .notes: $settings.noteOrder; case .byEar: $settings.byEarOrder; case .shift: $settings.shiftOrder; case .theory: $settings.theoryOrder; case .chords: $settings.chordOrder; case .keys: $settings.keyOrder; case .harmony: $settings.harmonyOrder; case .solo: $settings.soloOrder; case .leads: $settings.leadsOrder; case .spare: $settings.spareOrder; case .others: $settings.othersOrder; case .transposing: $settings.transposingOrder; case .rhythm: $settings.rhythmOrder; case .fingers: $settings.fingerOrder; case .technique: $settings.techniqueOrder; case .passages: $settings.passageOrder; case .mistakes: $settings.findingOrder; case .performing: $settings.performOrder }
    }

    /// The rule in numbers.
    private func distances(_ rule: Rule) -> String {
        let steps = (1..<max(1, rule.known)).filter { !rule.nextDay || $0 < rule.known - 1 }.map { "\(Int(rule.questions(after: $0).rounded()))" }
        var parts = steps.isEmpty || rule.distance == 0 ? [] : ["At least \(steps.joined(separator: ", ")) other \(subject.isPlayed ? "exercises" : "questions") between."]
        if rule.nextDay, rule.known > 1 { parts.append("The last one on another day.") }
        return parts.joined(separator: " ")
    }

    @ViewBuilder private var notes: some View {
        Section("Single notes") {
            Labeled(.range) {
                HStack(spacing: 6) {
                    NotePicker(title: "Lowest note", value: $settings.autoLow, range: 21...settings.autoHigh)
                    Text("–")
                    NotePicker(title: "Highest note", value: $settings.autoHigh, range: settings.autoLow...108)
                }
                .fixedSize()
            }
            Number("Notes in a row, at most", "The most notes in one question. It begins with one note and gets longer when all goes well.", usual: first.autoCount, $settings.autoCount, 1...20) { "\($0)" }
            Toggle("Several notes at once, two hands, bars of pieces", "After single notes come thirds, sixths and octaves in a row, chords among the notes, both hands, and bars of real pieces. Off: only one note after the other.", isOn: $settings.autoTogether)
            Toggle("Introduce a new note by itself", "A new note comes alone the first time and does not count. You hear it and try to find it, then it is shown with its name. Off: it is asked like any other.", isOn: $settings.showNew)
            Toggle("After a miss, also ask the note that was played", "The note that you played by mistake is asked soon, too, so that you learn to tell the two apart.", isOn: $settings.askMistaken)
            if settings.askMistaken { Number("Asked after", "How soon that note is asked. A higher number: later.", usual: first.mistakenWithin, $settings.mistakenWithin, 1...20) { $0 == 1 ? "1 other question" : "1 to \($0) other questions" } }
        }
        Section("Page") {
            Seconds(.firstWait, usual: first.firstWait, $settings.firstWait, least: 0)
            staffSize
            Number(.errors, usual: first.noteErrors, $settings.noteErrors, 1...10) { "\($0)" }
        }
    }

    private var first: Settings { .first }
    private var staffSize: some View { Number(.staffSize, usual: first.staffSize, $settings.staffSize, 40...200, step: 10) { "\($0)%" } }

    @ViewBuilder private var chords: some View {
        Section {
            Choice(.source, ChordSource.allCases, $settings.chordSource, \.title)
            ChordCount(.frequent, settings: settings, count: $settings.autoFrequent)
            Toggle("Inversions, as C/E", "Also asks for chords with another of their notes at the bottom, such as C with E.", isOn: $settings.inversions)
            Toggle("Other bass notes, as C/D", "Also asks for chords over a note that is not their own, such as C over D.", isOn: $settings.otherBass)
            Toggle("Only chosen chords", "The app asks only for the chords that are ticked under “Chosen chords”. Off: for all, the most frequent first.", isOn: $settings.autoChosen)
            if settings.autoChosen { NavigationLink("Chosen chords") { ChordPicker(settings: $settings).navigationTitle("Chosen chords") } }
            Number("Other ways of writing, as CΔ for Cmaj7", "How often a chord comes with another symbol for it. 0: always the same symbol.", usual: first.otherWritings, $settings.otherWritings, 0...100, step: 1) { "\($0)%" }
            Toggle("Show the notes of a new chord", "The notes of a new chord are shown after a wrong answer, or when you do not answer.", isOn: $settings.chordHelp)
            if settings.chordHelp { Seconds("Show them after", "How long the app waits for an answer before it shows the notes.", usual: first.chordHelpAfter, $settings.chordHelpAfter, least: 0, most: 60) }
            Seconds("Length of the chord sound", "How long a chord sounds when the app plays it.", usual: first.chordDuration, $settings.chordDuration, least: 0.1)
        } header: {
            Text("Chord notation")
        }
        Section {
            Toggle("The fifth may be missing", "Chords of four and more notes are right without their fifth, as they are often played.", isOn: $settings.omissions)
            Toggle("The root may be missing", "Larger chords are right without their root, as when a bass player has it.", isOn: $settings.rootless)
            Toggle("The root has to be the lowest note", "Only chords with the root at the bottom are right. Off: the notes may lie in any order.", isOn: $settings.rootLowest)
        } header: {
            Text("What is right")
        } footer: {
            Text("Where the symbol changes the fifth, it is needed. In thirteenths the ninth may be missing, too. With a bass note in the symbol, that one is always the lowest.")
        }
        Section("Page") {
            staffSize
            Number(.errors, usual: first.chordErrors, $settings.chordErrors, 1...10) { "\($0)" }
        }
    }

    /// Playing by ear, Transposing by ear, and Theory.
    @ViewBuilder private var quiz: some View {
        let own = $settings[dynamicMember: \.[quiz: subject]], first = first[quiz: subject]
        Section {
            if subject == .notes { Toggle("Show the first note", "The first note is shown; of a chord the lowest one, of a progression the first chord. Off: only your ear helps.", isOn: own.given) }
            Toggle("Introduce something new", subject == .theory ? "A question of a new kind comes with its answer the first time." : "The first question of a new kind does not count. You hear it and try it, then it is shown with its name.", isOn: own.showNew)
            Number("Show the notes after", "How many wrong answers it takes until the right notes are shown.", usual: first.help, own.help, 1...20) { $0 == 1 ? "1 miss" : "\($0) misses" }
            Toggle(.octave, isOn: own.exact)
            Toggle("Only chosen kinds and keys", "The app keeps to the kinds and keys ticked below. Off: it goes through all, from easy to hard.", isOn: own.limited)
            if own.limited.wrappedValue { NavigationLink("Kinds and keys") { QuizPicker(own: own, limits: true).navigationTitle("Kinds and keys") } }
        } header: { Text(subject == .notes ? "Questions" : subject.title) } footer: {
            if [.byEar, .shift].contains(subject) { Text("Without the right octave a melody may be played in any one, as long as it stays in it.") }
        }
        if subject == .notes {
            Section("Bass lines") {
                Number("Loudness of the bass notes", "The louder the bass is beside the chords, the easier it is to follow.", usual: first.bassLevel, own.bassLevel, 1...127) { "\($0) of 127" }
                Number("Loudness of the chords above", nil, usual: first.chordLevel, own.chordLevel, 1...127) { "\($0) of 127" }
            }
        }
        if subject != .notes {
            Section("Page") {
                Seconds(.firstWait, usual: Settings.first.firstWait, $settings.firstWait, least: 0)
                staffSize
                Number(.errors, usual: subject == .theory ? Settings.first.theoryErrors : subject == .shift ? Settings.first.shiftErrors : Settings.first.byEarErrors, subject == .theory ? $settings.theoryErrors : subject == .shift ? $settings.shiftErrors : $settings.byEarErrors, 1...10) { "\($0)" }
            }
        }
    }

    private var finding: some View {
        Section("Questions") {
            Toggle("Show something new first", "The first time with a kind of mistake the answer stands there from the beginning, and nothing counts.", isOn: $settings.finding.showNew)
            Seconds(Words("Time to play it right", "After the answer the beat with the mistake can be played as it is written. While you play the page waits. 0: it is not asked for."), usual: first.finding.fix, $settings.finding.fix, least: 0)
            Seconds(.firstWait, usual: first.firstWait, $settings.firstWait, least: 0)
            Number(.errors, usual: first.findingErrors, $settings.findingErrors, 1...10) { "\($0)" }
        }
    }

    /// How near to the target the results are to stay.
    @ViewBuilder private func aim(_ target: Binding<Int>, _ margin: Binding<Int>, _ usual: (target: Int, margin: Int)) -> some View {
        Number(.target, usual: usual.target, target, 10...100, step: 1) { "\($0)% right" }
        Number(.leeway, usual: usual.margin, margin, 0...50) { "\($0)% more or less" }
    }

    private var leastPlayed: some View { Number(.counts, usual: first.leastPlayed, $settings.leastPlayed, 0...100, step: 5) { "\($0)% of its notes" } }

    @ViewBuilder private var reading: some View {
        Section {
            aim($settings.target, $settings.margin, (first.target, first.margin))
            Number("Bach exercises: tempo change", "Only the Bach exercises get slower when too little is right, and faster again. The other music gets easier or harder.", usual: first.tempoStep, $settings.tempoStep, 1...50) { "\($0) beats a minute" }
            Number("Bach exercises: slowest tempo", "The Bach exercises get no slower than this.", usual: first.slowest, $settings.slowest, 10...240) { "\($0) beats a minute" }
            Toggle("Weaker hand alone", "When one hand is below the target and the other one is not, the weaker one gets an exercise alone.", isOn: $settings.weakHand)
            leastPlayed
            Toggle("Levels follow your own results", "What goes worse than its level says, such as leaps, counts as harder from then on and comes later.", isOn: $settings.fitsLevels)
            Toggle("Begin with first steps: one hand, five notes", "The very first exercises are for one hand that stays in its place. Off: it begins with the easiest pieces.", isOn: $settings.firstSteps)
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("The tempo stays from \(max(0, settings.target - settings.margin)) to \(min(100, settings.target + settings.margin))%.")
        }
        Section("Exercises") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Levels of the Bach exercises")
                Explanation(about: "\(Words.book.about!) Only the ticked ones come.")
                HStack(spacing: 6) {
                    ForEach(Course.grades, id: \.self) { grade in
                        Chip(title: Course.title(grade), on: settings.autoGrades.contains(grade)) { settings.autoGrades.formSymmetricDifference([grade]) }
                    }
                }
            }
            // The user's own order names every key and grade.
            if settings.keyOrder.isEmpty {
                Number("Next level of the book after", "With 7 keys, the next level begins when the present one has come to its seven most frequent keys, in major and in minor. 0 keys: all levels side by side.", usual: first.gradeSigns, $settings.gradeSigns, 0...7) { "\($0 == 0 ? 0 : 2 * $0 + 1) keys" }
            }
            Toggle("Bach exercises: fewest notes first", "Exercises with few notes come before fuller ones. Off: in any order.", isOn: $settings.easyFirst)
            Toggle("Only chosen keys", "The app keeps to these keys. Off: all keys, the most frequent ones first.", isOn: $settings.autoKeysChosen)
            if settings.autoKeysChosen { SightKeyPicker(keys: $settings.sightKeys) }
        }
    }

    @ViewBuilder private var passages: some View {
        Section {
            Toggle(NoteSign.fixing.name, NoteSign.fixing.text, isOn: $settings.correctsScans)
        } header: { Text("Pieces from a scan or a photo") }
        Section {
            Toggle("Hands apart at first", "A new passage is played by each hand alone on the first day, before both play it.", isOn: $settings.playing.apart)
            Number("New keys a day", "How many keys a passage goes on to each day, until it has been in all of them.", usual: first.playing.newKeys, $settings.playing.newKeys, 1...15) { "\($0)" }
            Number("New from Sight reading, a day", "Bars that go wrong twice in Sight reading, in free tempo, become exercises here. This many a day; 0: none.", usual: first.playing.made, $settings.playing.made, 0...10) { "\($0)" }
            Pushing(push: $settings.push)
            Number("Done passages in another rhythm", "How often a passage that is done comes back in long and short notes, or in staccato.", usual: first.playing.varied, $settings.playing.varied, 0...100, step: 5) { "\($0)%" }
            Toggle("By heart", "When a passage is done in all keys, its notes are hidden, more of them each day, until none is left.", isOn: $settings.playing.heart)
            Toggle("At the end within the piece", "When a passage is done, it is played together with the bars around it.", isOn: $settings.playing.within)
            leastPlayed
            Toggle(.metronome, isOn: $settings.metronome)
            NoteColors(settings: $settings)
        } header: { Text("Passages") } footer: { Text(Pushing.about) }
    }

    @ViewBuilder private var solo: some View {
        let own = settings.solo
        Section {
            aim($settings.soloTarget, $settings.soloMargin, (first.soloTarget, first.soloMargin))
            Choice(.source, ChordSource.allCases, $settings.solo.source, \.title)
            Number(.firstTempo, usual: first.solo.first, $settings.solo.first, 20...own.most, step: 5) { "\($0) quarter notes a minute" }
            Number(.fastest, usual: first.solo.most, $settings.solo.most, own.first...300, step: 5) { "\($0) quarter notes a minute" }
            Number(.change, usual: first.solo.step, $settings.solo.step, 1...20) { "\($0)%" }
        } header: { Text("Automatic mode") } footer: { Text("The keyboard on the page shows what fits until a progression goes well. Then only its chord symbols are there.") }
        Section {
            Number("Progressions that have to be known", "Your own ideas come once so many progressions go well, in each way of playing for itself. 0: from the beginning.", usual: first.solo.toolProgressions, $settings.solo.toolProgressions, 0...81) { $0 == 0 ? "none" : "\($0)" }
            Number("Keys for each of them", "In so many keys each of these has to be known.", usual: first.solo.toolKeys, $settings.solo.toolKeys, 0...15) { $0 == 1 ? "1 key" : "\($0) keys" }
        } header: { Text("Before you play your own ideas") } footer: { Text("Until then you copy an idea, change one thing of it, and play one like it. Tunes that you change and whole songs wait for the same.") }
        Section("Page") {
            scroll
            Number(.errors, usual: first.soloErrors, $settings.soloErrors, 1...10) { "\($0)" }
        }
    }

    @ViewBuilder private var fingers: some View {
        let own = settings.fingering, usual = first.fingering
        Section {
            Number("Passages of each stage", "How many different passages come of each of the ten stages.", usual: usual.count, $settings.fingering.count, 1...30) { "\($0)" }
            Number("The next stage opens after", "So many passages of a stage have to be found before the next one begins. Less: it gets harder sooner.", usual: usual.opens, $settings.fingering.opens, 1...30) { $0 == 1 ? "1 passage" : "\($0) passages" }
            Number("Done at", "A passage is done when it runs at this speed. Higher: you work longer on each.", usual: usual.goal, $settings.fingering.goal, 60...900, step: 20) { "\($0) notes a minute" }
            Number("But no faster than", "Passages with few notes would get too fast otherwise.", usual: usual.most, $settings.fingering.most, 40...240, step: 5) { "\($0) quarter notes a minute" }
            Toggle("A passage comes back without numbers", "On later days you play your fingers from memory, and a button shows them. Off: the numbers stay on the page.", isOn: $settings.fingering.hides)
            Pushing(push: $settings.push)
        } header: { Text("Automatic mode") } footer: { Text("The rows about mistakes and tempo are the same as in “\(Subject.technique.title)”.") }
        Section {
            Number("Tempos at which both ways are played", "Each of them once with your fingers and once with the other ones. More: the result is surer, and it takes longer.", usual: usual.rounds, $settings.fingering.rounds, 1...8) { "\($0)" }
            Number("The slowest of them", "The last one is always the speed at which the passage is done.", usual: usual.first, $settings.fingering.first, 20...100, step: 5) { "\($0)% of it" }
            Number("One way is better when it was clean", "With less than that between them your own fingers stay. When it is close, both come once more.", usual: usual.ahead, $settings.fingering.ahead, 1...8) { $0 == 1 ? "once more" : $0 == 2 ? "twice more" : "\($0) times more" }
            Toggle("Also a way without stretching", "Beside the other way the app offers one in which the hand moves along instead of opening.", isOn: $settings.fingering.loose)
            Seconds("Time to look before each round", "To see whose fingers come next.", usual: usual.look, $settings.fingering.look, least: 0, most: 20)
        } header: { Text("Both ways at speed") }
        Section("Page") {
            Number("Runs in groups from", "For a long run in one hand the page offers to play it in groups that each lie under the hand.", usual: usual.groups, $settings.fingering.groups, 0...40) { $0 == 0 ? "never" : "\($0) notes on" }
            Seconds("Wait before the next passage", "The time to read what was said of the last one.", usual: usual.wait, $settings.fingering.wait, least: 0, most: 60)
            Number(.errors, usual: first.fingerErrors, $settings.fingerErrors, 1...10) { "\($0)" }
        }
        Section {
            LabeledContent("Right hand", value: own.reached(0))
            LabeledContent("Left hand", value: own.reached(1))
            Button("Ask me again") { (settings.fingering.reach, settings.fingering.tooWide) = (usual.reach, usual.tooWide) }.disabled(own.reach == usual.reach && own.tooWide == usual.tooWide)
        } header: { Text("How far your hands reach") } footer: { Text("The app asks when a passage needs an octave or more: you hold the two keys once, or say that it is too wide.") }
    }

    private var scroll: some View { Seconds(.scroll, usual: first.scroll, $settings.scroll, least: 0, most: 1) }

    @ViewBuilder private var harmony: some View {
        Section {
            aim($settings.harmonyTarget, $settings.harmonyMargin, (first.harmonyTarget, first.harmonyMargin))
            Choice(.source, ChordSource.allCases, $settings.harmony.source, \.title)
            Number(.fastest, usual: first.harmony.most, $settings.harmony.most, settings.push.firstTempo...300, step: 5) { "\($0) quarter notes a minute" }
            Number(.change, usual: first.harmony.step, $settings.harmony.step, 1...20) { "\($0)%" }
            Toggle(.showsNew, isOn: $settings.harmony.showsNew)
            Number("Harder forms of what goes well", "How often a progression that goes well comes with numerals alone or in another rhythm; in Lead sheets with another left hand.", usual: first.harmony.varied, $settings.harmony.varied, 0...100, step: 5) { "\($0)%" }
            leastPlayed
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("Only the first chord is written out, so that you know where to begin.")
        }
        Section {
            Toggle("Numbers instead of numerals", "1 5 6- 4 in place of I V vi IV, as bands in Nashville write chords. In minor the home chord is 6-.", isOn: $settings.harmony.numbers)
        }
        Section("Styles") { Drums(settings: $settings) }
        Section {
            Number(.timing, usual: first.harmony.timing, $settings.harmony.timing, 10...300, step: 10) { "\($0) ms early or late" }
            Toggle(.noteLength, isOn: $settings.harmony.judgeLength)
            Toggle(.octave, isOn: $settings.harmony.exact)
        } header: {
            Text("Exactness")
        }
    }

    @ViewBuilder private var leads: some View {
        let own = settings.leads
        Section {
            aim($settings.leadsTarget, $settings.leadsMargin, (first.leadsTarget, first.leadsMargin))
            Number(.firstTempo, usual: first.leads.first, $settings.leads.first, 20...own.most, step: 5) { "\($0) quarter notes a minute" }
            Number(.fastest, usual: first.leads.most, $settings.leads.most, own.first...300, step: 5) { "\($0) quarter notes a minute" }
            Number(.change, usual: first.leads.step, $settings.leads.step, 1...20) { "\($0)%" }
            Toggle(.showsNew, isOn: $settings.leads.showsNew)
            leastPlayed
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("Of the chords only the first one is written out, and none where the left hand is yours. The tempo and the level of the tunes follow how much is right.")
        }
        Section("Styles") { Drums(settings: $settings) }
        Section {
            Number(.timing, usual: first.leads.timing, $settings.leads.timing, 10...300, step: 10) { "\($0) ms early or late" }
            Toggle(.noteLength, isOn: $settings.leads.judgeLength)
            Toggle(.octave, isOn: $settings.leads.exact)
        } header: {
            Text("Exactness")
        }
    }

    @ViewBuilder private var spare: some View {
        Section {
            aim($settings.spareTarget, $settings.spareMargin, (first.spareTarget, first.spareMargin))
            Number("Strong beats that need a note", "On this many of the strong beats you have to play a note that counts, or the page is not good. Missing two in a row counts as a stop. You also need two of three bass notes. Lower is easier.", usual: first.spare.beats, $settings.spare.beats, 50...100, step: 5) { "\($0)%" }
            Number("Wrong keys, at most", "A key is wrong if it is neither on the page at that beat nor in its chord. One slip on each page is always allowed.", usual: first.spare.wrong, $settings.spare.wrong, 0...30) { "\($0)% of the keys" }
            leastPlayed
        } header: {
            Text("A good page")
        } footer: {
            Text("After \(counted(settings.spareRule.firm, "good page")) in a row the next step begins, with less help and harder music. After a stop you get an easier page, where you play only the bass on the strong beats.")
        }
    }

    @ViewBuilder private var transposing: some View {
        let own = settings.transposing
        Section {
            aim($settings.transposingTarget, $settings.transposingMargin, (first.transposingTarget, first.transposingMargin))
            Number(.firstTempo, usual: first.transposing.first, $settings.transposing.first, 20...own.most, step: 5) { "\($0) quarter notes a minute" }
            Number(.fastest, usual: first.transposing.most, $settings.transposing.most, own.first...240, step: 5) { "\($0) quarter notes a minute" }
            Number(.change, usual: first.transposing.step, $settings.transposing.step, 1...20) { "\($0)%" }
            leastPlayed
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("First the music gets harder, from five fingers to hymns and accompaniments, and within each kind the distance and the keys. What you reach here changes nothing in Sight reading, and the other way round.")
        }
    }

    @ViewBuilder private var others: some View {
        Section {
            Number("The same music again, at most", "It comes again until it is good, but not more often than this. What goes wrong on purpose comes once.", usual: first.others.tries, $settings.others.tries, 1...8) { $0 == 1 ? "once" : "\($0) times" }
            Number("Distance allowed", "How far apart two notes that belong together may be, on average, in per cent of what each stage asks for: 80, 50 and 30 thousandths of a second in strict time, 100, 70 and 50 where the tempo is free. Higher is easier.", usual: first.others.close, $settings.others.close, 50...200, step: 10) { "\($0)%" }
            Number("Loudness of the other part", "In per cent of how loud the app plays elsewhere.", usual: first.others.loud, $settings.others.loud, 40...160, step: 5) { "\($0)%" }
        } header: { Text("A good performance") } footer: { Text("You are near enough to each other, enough of your notes come in time, and after a slip you are back in the next bar. The first stage asks for 70% of your notes, the second for 80%, the third for 85%.") }
        Section {
            ForEach(OthersStep.allCases) { step in
                Toggle(step.name, step.details, isOn: Binding { settings.others.steps.contains(step) } set: { _ in
                    settings.others.steps.formSymmetricDifference([step])
                    if settings.others.steps.isEmpty { settings.others.steps = [step] }
                }).padding(.vertical, 4)
            }
        } header: { Text("Steps that come") } footer: { Text("In the automatic mode. One at least stays on.") }
        Section("With a band") { Drums(settings: $settings) }
        Section("Page") {
            scroll
            Number(.errors, usual: first.othersErrors, $settings.othersErrors, 1...10) { "\($0)" }
        }
    }

    @ViewBuilder private var rhythm: some View {
        Section {
            Number(.goalRhythms, usual: first.rhythm.most, $settings.rhythm.most, settings.push.firstTempo...300, step: 5) { "\($0) quarter notes a minute" }
            Number("Tempo change in the check-up", "How much faster or slower the next exercise of the check-up is, after too many or too few right notes. The harder forms follow it, too.", usual: first.rhythm.step, $settings.rhythm.step, 1...20) { "\($0)%" }
            Number("Harder forms of what goes well", "How often a rhythm that goes well comes with written notes instead of any key, or as two polyrhythms in turn.", usual: first.rhythm.varied, $settings.rhythm.varied, 0...100, step: 5) { "\($0)%" }
            leastPlayed
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("A rhythm gets faster while it is perfect, in other bars each time, until the first mistake. Then it goes back to just below that tempo and rests until the next day. It is known when it was perfect at its goal tempo on \(counted(settings.goalDays, "day")). How large the steps are stands in the settings of “Scales and exercises”.")
        }
        Section {
            Number(.timing, usual: first.rhythm.timing, $settings.rhythm.timing, 10...200, step: 5) { "\($0) ms early or late" }
            Number("Timing of fast notes", "Where notes follow fast, the leeway for timing is no more than this, so that a late note is not taken for the next one.", usual: first.rhythm.share, $settings.rhythm.share, 5...50, step: 5) { "\($0)% of the time to the next note" }
            Toggle(.evenness, isOn: $settings.rhythm.judgesEvenness)
            Number("The right hand's keys begin at", "This key and all above it count as the right hand, all below as the left. C4 is middle C.", usual: nil, $settings.rhythm.split, 36...84) { "\(keyNames[$0 % 12])\($0 / 12 - 1)" }
        } header: {
            Text("Exactness")
        } footer: {
            Text("Beside a note of the other hand it is always nearer to its own time than to that one.")
        }
    }

    @ViewBuilder private var technique: some View {
        let own = settings.technique
        Section {
            Number("The check-up begins at", "The check-up begins at this tempo and gets faster while it goes well.", usual: first.technique.first, $settings.technique.first, 20...own.most, step: 10) { "\($0) notes a minute" }
            Number(.goalScales, usual: first.technique.most, $settings.technique.most, own.first...1200, step: 20) { "\($0) notes a minute, sixteenths at \($0 / 4)" }
            Pushing(push: $settings.push)
            Number("Keys a day", "In how many of its 15 keys an exercise comes on one day, each up to the limit and back. Fewer: its turn is shorter and more areas fit into a day, but each key comes on fewer days.", usual: first.technique.keysADay, $settings.technique.keysADay, 2...15) { $0 == 15 ? "all" : "\($0)" }
            Number("Wider leaps come when these are clean at", "When the present leaps are perfect at this share of their goal tempo, wider ones come in. Lower: sooner.", usual: first.technique.opens, $settings.technique.opens, 20...100, step: 5) { "\($0)% of the goal tempo" }
            Toggle("Real pieces after an exercise", "When an exercise goes well enough, some bars of a real piece with the same pattern come after it: easy ones first, harder ones as they go well.", isOn: $settings.technique.pieces)
            if own.pieces { Number("They come from", "How fast an exercise has to be clean in every key before real pieces with its pattern come.", usual: first.technique.piecesFrom, $settings.technique.piecesFrom, 10...100, step: 5) { "\($0)% of the goal tempo" } }
            Number("Done ones that come back in another way", "How often an exercise that is done comes back with another touch, with accents, in triplets or in contrary motion.", usual: first.technique.varied, $settings.technique.varied, 0...100, step: 5) { "\($0)%" }
            leastPlayed
        } header: {
            Text("Automatic mode")
        } footer: {
            Text(Pushing.about)
        }
    }

    // MARK: Sight reading and Technique, with and without the automatic mode

    @ViewBuilder private var judging: some View {
        Section("Strictness") {
            Number("Early or late, at most", "A key this near to its note counts as early or late. Farther off it is a wrong key, and the note is missed.", usual: first.reach, $settings.reach, 50...1000, step: 50) { "\($0) ms before or after" }
            Number("Yellow counts", "How much a yellow note adds to the percentage. 100: as much as a green one. 0: nothing.", usual: first.yellow, $settings.yellow, 0...100, step: 5) { "\($0)%" }
            Factor("One mistake, not two, within", "A wrong key within this time after a missed note is counted together with it, as one mistake.", usual: first.mistakeBeats, $settings.mistakeBeats, 0...8) { $0 == "1" ? "1 beat" : "\($0) beats" }
            Number("Too short: next to shorter notes", "A note has to last longer than the next shorter kind in the same exercise. With 0 a quarter may be as short as an eighth. Higher is stricter.",
                   usual: first.nextShare, $settings.nextShare, 0...100, step: 5) { "\($0)% of the difference" }
            Number("Too short: enough up to one beat", "Up to one beat, a note held for this much of its length is never too short. A longer one has to reach its last beat.",
                   usual: first.leastShare, $settings.leastShare, 5...100, step: 5) { "\($0)%" }
            Number("Too short: always under", "A note held for less than this much of its length is always too short, however fast the music is. Higher is stricter.",
                   usual: first.aloneShare, $settings.aloneShare, 0...100, step: 5) { "\($0)% of the note" }
            Number("Too short: always when let go earlier than", "The most that a note may end before its time, however long it is. Lower is stricter.",
                   usual: first.mostEarly, $settings.mostEarly, 300...5000, step: 100) { "\($0) ms before the end" }
            Number("Too short: before the same key again", "When the same key comes again, the finger has to lift first. The note may end this much earlier and stays green.",
                   usual: first.repeatLift, $settings.repeatLift, 0...2000, step: 50) { "\($0) ms" }
            Number("Too long: fast notes", "A note shorter than this may be held too long by as much as a note of this length, but by no more than the share below. Higher is easier.",
                   usual: first.shortest, $settings.shortest, 0...3000, step: 50) { "\($0) ms" }
            Number("Too long: slow notes", "Even a long note may be held only this much too long. Lower is stricter.",
                   usual: first.longest, $settings.longest, 100...3000, step: 50) { "\($0) ms" }
            Number("Too long: always when held longer by", "However fast the music is, a note may be held too long by this much of its own length at most. Lower is stricter.",
                   usual: first.longShare, $settings.longShare, 10...100, step: 5) { "\($0)% of the note" }
            Number("Legato: leeway", "Under a slur the notes have to join. This much of the leeway for note length is left there. Lower is stricter.",
                   usual: first.legato, $settings.legato, 0...200, step: 5) { "\($0)%" }
            Number("Staccato: held for at most", "A staccato note that lasts longer than this much of its written length is too long. Shorter is right, too.",
                   usual: first.staccatoMost, $settings.staccatoMost, 5...100, step: 5) { "\($0)% of the note" }
            Number("Staccato: always right up to", "A staccato note this short is right in any case, however fast the music is.",
                   usual: first.staccatoLeast, $settings.staccatoLeast, 0...1000, step: 10) { "\($0) ms" }
        }
        Section {
            ForEach(settings.levels.indices, id: \.self) { level in
                Number(["ppp", "pp", "p", "mp", "mf", "f", "ff", "fff"][level], nil, usual: nil, $settings.levels[level],
                       (level == 0 ? 1 : settings.levels[level - 1] + 1)...(level == settings.levels.count - 1 ? 127 : settings.levels[level + 1] - 1)) { "\($0)" }
            }
        } header: { Text("Loudness") } footer: { Text("How hard a key is struck for each sign, from 1 to 127, as the keyboard sends it. Higher: the sign asks for a firmer touch.") }
        Section {
            Number("Count before the start", "How many beats tick before the music begins, and before it goes on after a pause.", usual: first.countdown, $settings.countdown, 1...16) { counted($0, "beat") }
            Seconds("Wait before the count", "The silence between the start and the first of these beats.", usual: first.countWait, $settings.countWait, least: 0)
            Number("Metronome volume", nil, usual: nil, $settings.clickLevel, 5...100, step: 5) { "\($0)%" }
            Number("Beats after the first of a bar", "Lower lets the first beat of each bar stand out more.", usual: first.weakBeat, $settings.weakBeat, 0...100, step: 5) { "\($0)% as loud" }
            Toggle("Ticks between slow beats", "At slow tempos softer ticks sound between the beats, so that the beat is easier to keep.", isOn: $settings.divides)
            if settings.divides {
                Number("Ticks between beats below", "Below this tempo the ticks between the beats come in.", usual: first.divideBelow, $settings.divideBelow, 20...200, step: 5) { "\($0) beats a minute" }
                Number("Ticks a minute, at least", "Slow beats are divided until at least this many ticks a minute sound. Higher: more ticks between two beats.",
                       usual: first.divideLeast, $settings.divideLeast, 40...200, step: 5) { "\($0) a minute" }
                Number("Ticks a minute, at most", "A beat is divided into faster ticks than this only where it would have none, as with seven notes to a beat.", usual: first.divideMost, $settings.divideMost, 100...300, step: 10) { "\($0) a minute" }
                Number("Loudness of these ticks", "How loud they are beside the beats after the first of a bar. Lower is softer.", usual: first.betweenBeat, $settings.betweenBeat, 5...100, step: 5) { "\($0)% as loud as those" }
            }
        } header: { Text("Beat") } footer: {
            Text("Ticks between beats sound light and high, a beat full and low. They follow the music: two or four to a beat, three or six where it goes in threes, and none where the hands divide a beat too differently.")
        }
    }

    @ViewBuilder private var look: some View {
        Section("Sheet music") {
            Tint("Color of right notes", nil, $settings.rightColor)
            Tint("Color of notes off the beat or the length", nil, $settings.offColor)
            Tint("Color of wrong notes", nil, $settings.wrongColor)
            Toggle("Cursor that moves with the music", "An upright bar shows where the music is.", isOn: $settings.showsBar)
            if settings.showsBar { Choice("Cursor moves", "It jumps to each note, each beat or each bar, or it glides along without a stop.", Cursor.allCases, $settings.cursor, \.rawValue) }
            scroll
            Toggle("Colors for a whole bar, when the next one begins", "This way they do not distract you while you play a bar. Off: each note is colored at once.", isOn: $settings.scoresBars)
            Toggle("What to play, in a line above the music", nil, isOn: $settings.showsTask)
            // The lines are engraved for the whole width: larger ones would not fit on the page.
            Number("Size of the music", "How wide a line of music is on the page. Smaller leaves room for more lines.", usual: first.lineSize, $settings.lineSize, 40...100, step: 5) { "\($0)% of the width" }
            Number("Exercises ready, automatic mode", "How many exercises are on the page in advance, more where there is room. With fewer, a result changes sooner what comes next.", usual: first.autoAhead, $settings.autoAhead, 2...12) { "\($0)" }
            Number("Exercises ready, chosen keys", "The same when the app does not choose what comes.", usual: first.ahead, $settings.ahead, 2...12) { "\($0)" }
            Number(.errors, usual: Settings.first[keyPath: errors], $settings[dynamicMember: errors], 1...10) { "\($0)" }
        }
    }

    private var errors: WritableKeyPath<Settings, Int> {
        switch subject { case .technique: \.techniqueErrors; case .rhythm: \.rhythmErrors; case .fingers: \.fingerErrors; case .harmony: \.harmonyErrors; case .leads: \.leadsErrors; case .spare: \.spareErrors; case .others: \.othersErrors; case .transposing: \.transposingErrors; case .passages: \.passageErrors; default: \.keyErrors }
    }
}

/// How an exercise begins that was never played. The round before it is chosen for each training; the first tempo and the tries there are the same in all four.
struct FirstTime: View {
    @Binding var settings: Settings
    let subject: Subject

    var body: some View {
        Section("Practice round") {
            VStack(alignment: .leading, spacing: 6) {
                let words = Words("Practice round before a new exercise", "The first time through a new exercise is not graded. In free tempo the music waits for each note.")
                Text(words.name)
                Explanation(about: words.about)
                Picker(words, selection: $settings[practice: subject]) { ForEach(PracticeRound.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).labelsHidden()
            }
            .padding(.vertical, 4)
            Number("First tempo", "The tempo of the first graded round. Slow pieces begin at their own tempo. Used in “Progressions”, “Scales and exercises”, “Rhythm” and “Learn a piece”. In 6/8, 9/8 and 12/8: dotted quarter notes.",
                   usual: Settings.first.push.firstTempo, $settings.push.firstTempo, 20...min(settings.rhythm.most, settings.harmony.most), step: 5) { "\($0) quarter notes a minute" }
            Number("Tries at the first tempo", "A new exercise gets slower only if the last try has a mistake. Each key has its own tries, but after three failed keys all get slower. Used in “Progressions”, “Scales and exercises”, “Rhythm” and “Learn a piece”.",
                   usual: Settings.first.push.tries, $settings.push.tries, 1...5) { "\($0)" }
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
            ResetButton(title: "Default order", loss: "Your own order is lost. Answers and progress stay.") { order = [] }.disabled(order.isEmpty)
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

struct NotePicker: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        Picker(title, nil, selection: $value) {
            ForEach(range, id: \.self) { Text("\(keyNames[$0 % 12])\($0 / 12 - 1)").tag($0) }
        }
        .pickerStyle(.menu).labelsHidden()
    }
}

/// The beats counted off between two exercises.
struct Waits: View {
    @Binding var settings: Settings

    var body: some View {
        Number("Wait before another key signature", "Beats between two exercises when the key signature changes, to look ahead. At 0 a short count-off of whole bars stays.",
               usual: Settings.first.gap, $settings.gap, 0...64) { counted($0, "beat") }.padding(.vertical, 6)
        Number("Wait in the same key signature", "Beats between two exercises in the same key. At 0 they follow each other as one piece where metre and tempo stay the same.",
               usual: Settings.first.gapSame, $settings.gapSame, 0...64) { counted($0, "beat") }.padding(.vertical, 6)
    }
}

/// The drums of the styles, the same in Progressions and in Lead sheets.
struct Drums: View {
    @Binding var settings: Settings

    var body: some View {
        Toggle(.drums, isOn: $settings.harmony.drums).padding(.vertical, 6)
        if settings.harmony.drums { Number(.drumming, usual: Settings.first.harmony.drumming, $settings.harmony.drumming, 10...100, step: 5) { "\($0)%" }.padding(.vertical, 6) }
    }
}

/// Which styles, from easy to hard.
struct StylesPage: View {
    @Binding var chosen: Set<String>

    var body: some View {
        PaperList {
            ForEach(Style.Step.allCases, id: \.self) { step in
                Section(step.name) {
                    ForEach(Style.all.filter { $0.step == step }) { style in
                        Toggle(style.name, style.details, isOn: Binding { chosen.contains(style.id) } set: { _ in chosen.formSymmetricDifference([style.id]) }).padding(.vertical, 4)
                    }
                }
            }
        }
        .font(.title3)
        .navigationTitle("Styles")
        .navigationBarTitleDisplayMode(.inline)
    }

    static func link(_ chosen: Binding<Set<String>>) -> some View {
        NavigationLink { StylesPage(chosen: chosen) } label: {
            LabeledContent("Styles") { Text(chosen.wrappedValue.isEmpty ? "None" : chosen.wrappedValue.count == 1 ? Style.named[chosen.wrappedValue.first!]?.name ?? "1 chosen" : "\(chosen.wrappedValue.count) chosen") }.padding(.vertical, 6)
        }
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

/// When a tempo is a limit that practice alone does not get past, and what comes then (Wall.swift).
struct WallRules: View {
    @Binding var rule: Wall.Rule
    private let first = Wall.Rule()

    var body: some View {
        PaperForm {
            Section {
                Toggle("Look for the place where it stops", "It holds for “Scales and exercises”, “Fingering” and “Learn a piece”. The button “Where does it stop?” on the page of an exercise does the same at any time.", isOn: $rule.isOn)
            }
            if rule.isOn {
                Section {
                    Number("Turns without a gain", "So many days with an exercise, one after the other, on which it got no faster.", usual: first.turns, $rule.turns, 3...30) { "\($0) turns" }
                    Number("All of them within", nil, usual: first.within, $rule.within, 3...90) { counted($0, "day") }
                    Number("A gain is at least", "How much faster than before it has to have been clean.", usual: first.gain, $rule.gain, 1...20) { "\($0)%" }
                    Number("At the same place on", "On so many of these days it went wrong at the same place. Slips fall anywhere.", usual: first.days, $rule.days, 1...max(1, rule.turns)) { counted($0, "day") }
                    Number("Only mistakes near the limit", "What goes wrong slower than this does not count here.", usual: first.near, $rule.near, 50...100, step: 5) { "from \($0)% of it" }
                    Number("Clean below the limit", "Otherwise the exercise is not learned yet, and needs time.", usual: first.clean, $rule.clean, 50...100, step: 5) { "\($0) of 100 times" }
                    Number("Below the limit means", nil, usual: first.below, $rule.below, 50...100, step: 5) { "up to \($0)% of it" }
                    Number("Not when it is nearly done", nil, usual: first.share, $rule.share, 50...100) { "from \($0)% of the goal" }
                } header: { Text("When a tempo is a limit") }
                Section("Finding the place, and changing something there") {
                    Number("How fast the short groups are", "The groups of the trial, and the tempo that the place has to reach.", usual: first.trial, $rule.trial, 100...150, step: 5) { "\($0)% of the limit" }
                    Number("Your way and the new way begin at", nil, usual: first.slow, $rule.slow, 30...100, step: 5) { "\($0)% of the limit" }
                    Number("Each way at each of three tempos", nil, usual: first.again, $rule.again, 1...10) { counted($0, "time") }
                    Number("The whole exercise meanwhile", "It goes on every day, but no faster than this, so that you do not practise mistakes.", usual: first.cap, $rule.cap, 50...100, step: 5) { "up to \($0)% of the limit" }
                    Number("The place has to be clean on", "Then the whole exercise gets faster again.", usual: first.sure, $rule.sure, 1...10) { counted($0, "day") }
                    Number("Rest after two changes that did not help", nil, usual: first.rest, $rule.rest, 1...60) { counted($0, "day") }
                }
                Section { ResetButton(title: "Default values", loss: "The numbers on this page go back to their first values.") { rule = first } }
            }
        }
        .navigationTitle("Where a tempo stops")
    }
}
