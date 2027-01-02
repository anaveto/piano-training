import SwiftUI

extension Settings {
    static func load() -> Settings {
        guard let data = UserDefaults.standard.data(forKey: "settings") else { return Settings() }
        do { return try Settings(saved: data) } catch {
            log.error("settings not read: \(error, privacy: .public)")
            guard let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                log.error("all settings begin anew, \(data.count) bytes kept as \(log.keep(data, "settings.json"))")
                return Settings()
            }
            // One value that this version does not know takes its first one: all others stay, those of the same training too.
            var anew: [String] = []
            func known(_ saved: [String: Any], _ first: [String: Any], _ place: [String]) -> [String: Any] {
                var own = saved
                for (key, value) in saved {
                    let path = place + [key], alone = path.reversed().reduce(value) { [$1: $0] }
                    if (try? Settings(saved: JSONSerialization.data(withJSONObject: alone))) != nil { continue }
                    if let group = value as? [String: Any], let first = first[key] as? [String: Any] { own[key] = known(group, first, path) } else {
                        own[key] = first[key]
                        anew.append(path.joined(separator: "."))
                    }
                }
                return own
            }
            let first = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(Settings()))) as? [String: Any], own = known(all, first ?? [:], [])
            log.error("settings that begin anew: \(anew.sorted()); all of them kept as \(log.keep(data, "settings.json"))")
            return (try? Settings(saved: JSONSerialization.data(withJSONObject: own))) ?? Settings()
        }
    }

    private mutating func resetQuiz(_ subject: Subject) {
        let first = Settings()[quiz: subject]
        (self[quiz: subject].first, self[quiz: subject].exact, self[quiz: subject].help) = (first.first, first.exact, first.help)
        (self[quiz: subject].isFree, self[quiz: subject].showNew, self[quiz: subject].limited) = (first.isFree, first.showNew, first.limited)
        (self[quiz: subject].bassLevel, self[quiz: subject].chordLevel, self[quiz: subject].goesBack) = (first.bassLevel, first.chordLevel, first.goesBack)
    }

    /// What of the settings of a training stands on the pages of others, too.
    static func shared(_ subject: Subject) -> [String] {
        var all: [String] = []
        if [.chords, .harmony, .solo].contains(subject) { all.append(Words.source.name) }
        if [.harmony, .leads].contains(subject) { all += [Words.showsNew.name, Words.octave.name] }
        if [.harmony, .leads, .others].contains(subject) { all.append(Words.drums.name) }
        if [.keys, .rhythm].contains(subject) { all.append("Weaker hand alone") }
        return all.map { "“\($0)”" }
    }

    /// The first values again for the settings of one training. What all trainings share stays.
    mutating func reset(_ subject: Subject) {
        let first = Settings()
        askVerdict(false, in: subject)
        switch subject {
        case .notes:
            (noteRule, autoLow, autoHigh, autoCount) = (first.noteRule, first.autoLow, first.autoHigh, first.autoCount)
            autoTogether = first.autoTogether
            (showNew, askMistaken, mistakenWithin) = (first.showNew, first.askMistaken, first.mistakenWithin)
            (noteOrder, heardRule) = (first.noteOrder, first.heardRule)
            resetQuiz(subject)
        case .chords:
            (chordRule, autoFrequent, autoChosen) = (first.chordRule, first.autoFrequent, first.autoChosen)
            (chordOrder, chordHelp, chordHelpAfter, chordDuration) = (first.chordOrder, first.chordHelp, first.chordHelpAfter, first.chordDuration)
            (chordSource, inversions, otherBass, otherWritings) = (first.chordSource, first.inversions, first.otherBass, first.otherWritings)
            (omissions, rootless, rootLowest) = (first.omissions, first.rootless, first.rootLowest)
        case .byEar:
            (byEarRule, byEarOrder) = (first.byEarRule, first.byEarOrder)
            resetQuiz(subject)
        case .shift:
            (shiftRule, shiftOrder) = (first.shiftRule, first.shiftOrder)
            resetQuiz(subject)
        case .theory:
            (theoryRule, theoryOrder) = (first.theoryRule, first.theoryOrder)
            resetQuiz(subject)
        case .mistakes:
            (findingRule, findingOrder, finding) = (first.findingRule, first.findingOrder, first.finding)
        case .rapid:
            (rapidRule, rapidOrder, rapid) = (first.rapidRule, first.rapidOrder, first.rapid)
        case .technique:
            (techniqueRule, techniqueOrder) = (first.techniqueRule, first.techniqueOrder)
            (technique.pieces, technique.piecesFrom) = (first.technique.pieces, first.technique.piecesFrom)
            (technique.first, technique.most, technique.varied, technique.opens, technique.practice, technique.slowest) = (first.technique.first, first.technique.most, first.technique.varied, first.technique.opens, first.technique.practice, first.technique.slowest)
        case .harmony:
            (harmonyRule, harmonyOrder) = (first.harmonyRule, first.harmonyOrder)
            (harmony.isFree, harmony.practice, harmony.most, harmony.step, harmony.varied, harmony.slowest, harmony.oneKey, chordSource) = (first.harmony.isFree, first.harmony.practice, first.harmony.most, first.harmony.step, first.harmony.varied, first.harmony.slowest, first.harmony.oneKey, first.chordSource)
            (harmony.timing, exact, showsNew) = (first.harmony.timing, first.exact, first.showsNew)
            (harmony.drums, harmony.drumming) = (first.harmony.drums, first.harmony.drumming)
        case .solo:
            (soloRule, soloOrder, chordSource) = (first.soloRule, first.soloOrder, first.chordSource)
            (solo.first, solo.most, solo.step, solo.slowest, solo.oneKey) = (first.solo.first, first.solo.most, first.solo.step, first.solo.slowest, first.solo.oneKey)
        case .leads:
            (leadsRule, leadsOrder, showsNew) = (first.leadsRule, first.leadsOrder, first.showsNew)
            (leads.first, leads.most, leads.step, leads.slowest, leads.oneKey) = (first.leads.first, first.leads.most, first.leads.step, first.leads.slowest, first.leads.oneKey)
            (leads.timing, exact) = (first.leads.timing, first.exact)
            (harmony.drums, harmony.drumming) = (first.harmony.drums, first.harmony.drumming)
        case .spare:
            (spareRule, spareOrder) = (first.spareRule, first.spareOrder)
            (spare.beats, spare.wrong, spare.easier) = (first.spare.beats, first.spare.wrong, first.spare.easier)
        case .transposing:
            (transposingRule, transposingOrder) = (first.transposingRule, first.transposingOrder)
            (transposing.first, transposing.most, transposing.step, transposing.slowest) = (first.transposing.first, first.transposing.most, first.transposing.step, first.transposing.slowest)
        case .others:
            (othersRule, othersOrder) = (first.othersRule, first.othersOrder)
            (others.tries, others.close, others.loud, others.steps, others.slowest) = (first.others.tries, first.others.close, first.others.loud, first.others.steps, first.others.slowest)
            (harmony.drums, harmony.drumming) = (first.harmony.drums, first.harmony.drumming)
        case .rhythm:
            (rhythmRule, rhythmOrder) = (first.rhythmRule, first.rhythmOrder)
            (rhythm.practice, rhythm.most, rhythm.slowest, rhythm.step, rhythm.varied) = (first.rhythm.practice, first.rhythm.most, first.rhythm.slowest, first.rhythm.step, first.rhythm.varied)
            (rhythm.timing, rhythm.share, rhythm.split, rhythm.judgesEvenness, rhythm.bending) = (first.rhythm.timing, first.rhythm.share, first.rhythm.split, first.rhythm.judgesEvenness, first.rhythm.bending)
            weakHand = first.weakHand
        case .performing: (performRule, performOrder, performing) = (first.performRule, first.performOrder, first.performing)
        case .fingers:
            (fingerRule, fingerOrder) = (first.fingerRule, first.fingerOrder)
            // What the hands reach is no setting, and the stages, the hand, the tempo and the keys stand on the page itself.
            var own = first.fingering
            (own.reach, own.tooWide, own.stages) = (fingering.reach, fingering.tooWide, fingering.stages)
            (own.hands, own.beats, own.keys) = (fingering.hands, fingering.beats, fingering.keys)
            fingering = own
        case .passages:
            (passageRule, passageOrder) = (first.passageRule, first.passageOrder)
            (playing.practice, playing.slowest, playing.made, playing.varied, pieces, playing.within, playing.heart) = (first.playing.practice, first.playing.slowest, first.playing.made, first.playing.varied, first.pieces, first.playing.within, first.playing.heart)
        case .keys:
            (keyRule, tempoStep, slowest, weakHand, easyFirst) = (first.keyRule, first.tempoStep, first.slowest, first.weakHand, first.easyFirst)
            (autoGrades, gradeSigns, autoKeysChosen) = (first.autoGrades, first.gradeSigns, first.autoKeysChosen)
            (keyOrder, fitsLevels, firstSteps) = (first.keyOrder, first.fitsLevels, first.firstSteps)
        }
    }

    /// What several trainings share, as it is in `first`.
    mutating func share(_ first: Settings) {
        (push, easySteps, firstWait, staffSize, errors) = (first.push, first.easySteps, first.firstWait, first.staffSize, first.errors)
        (metronome, earMetronome) = (first.metronome, first.earMetronome)
        (lineSize, showsBar, showsTask) = (first.lineSize, first.showsBar, first.showsTask)
        (cursor, scroll, scoresBars, longest) = (first.cursor, first.scroll, first.scoresBars, first.longest)
        (countdown, countWait, countsFree, weakBeat, gap, gapSame) = (first.countdown, first.countWait, first.countsFree, first.weakBeat, first.gap, first.gapSame)
        (divides, divideBelow, divideLeast, divideMost, betweenBeat) = (first.divides, first.divideBelow, first.divideLeast, first.divideMost, first.betweenBeat)
        (autoAhead, ahead, reach, shortest) = (first.autoAhead, first.ahead, first.reach, first.shortest)
        (judgeTiming, timing, judgeLength, length) = (first.judgeTiming, first.timing, first.judgeLength, first.length)
        (judgeRests, judgeWrongKeys, strict) = (first.judgeRests, first.judgeWrongKeys, first.strict)
        (legato, staccatoMost, staccatoLeast, longShare) = (first.legato, first.staccatoMost, first.staccatoLeast, first.longShare)
        (nextShare, leastShare, aloneShare, repeatLift, saysWhy) = (first.nextShare, first.leastShare, first.aloneShare, first.repeatLift, first.saysWhy)
        (mostEarly, fermatas, noteColors, leastPlayed) = (first.mostEarly, first.fermatas, first.noteColors, first.leastPlayed)
        (yellow, mistakeBeats) = (first.yellow, first.mistakeBeats)
        (once, replayDone, replayMost) = (first.once, first.replayDone, first.replayMost)
        (rightColor, offColor, wrongColor, levels) = (first.rightColor, first.offColor, first.wrongColor, first.levels)
    }

    func color(_ mark: Mark) -> Color {
        let parts = switch mark { case .right: rightColor; case .off: offColor; case .wrong: wrongColor }
        return Color(red: parts[0], green: parts[1], blue: parts[2])
    }
}

#if !RULES
/// The gear: it opens the one menu.
struct SettingsButton: View {
    @Binding var shows: Bool

    var body: some View {
        Button("Settings", systemImage: "gearshape") { shows = true }.focusedSceneValue(\.pageSettings, $shows)
    }
}

extension FocusedValues {
    /// The settings of the page that is open.
    @Entry var pageSettings: Binding<Bool>?
}

/// The menu bar: below the system's "Settings…", which leads to the app's page in the Settings of the iPad, those of the page that is open.
struct MenuBar: Commands {
    @FocusedBinding(\.pageSettings) private var shows

    var body: some Commands {
        CommandGroup(after: .appSettings) { Button("Settings of This Page…") { shows = true }.disabled(shows == nil) }
    }
}
#endif

/// The settings of one training that do not stand on its start page.
struct TrainingRows: Rowed {
    let course: Course
    @Stored var settings

    private var subject: Subject { course.subject }

    var rows: some Part {
        switch subject {
        case .notes:
            Section {
                Toggle(.automatic, isOn: $settings.autoNotes)
                When(!settings.autoNotes, "Automatic", "off") { Choice("What is asked", "One note at a time, or intervals, chords, scales and more.", [true, false], $settings.asksNotes) { $0 ? "Single notes" : "Intervals, chords and more" } }
                NoteAsks()
                NoteAnswers()
                Page("Without “Automatic”", "Which notes come while the app does not choose.", entries: { NoteMaterial().nodes + RowMaterial().nodes + [Leaf(SoundSettings.asked)] }) {
                    PaperForm { NoteMaterial(); RowMaterial(); VStack(spacing: 16) { KeyPicker(SoundSettings.asked.name, SoundSettings.asked.about, keys: $settings.keys) }.spot(SoundSettings.asked.name) }
                }
            }
            rule($settings.noteRule, Settings.first.noteRule, of: "notes")
            notes
            Section {
                Page("Intervals, chords and more", "The same settings for all that is asked besides single notes.") {
                    Section {
                        QuizAsks(subject: subject)
                        QuizAnswers(subject: subject)
                        whatIsAsked
                    }
                    rule($settings.heardRule, Settings.first.heardRule, of: "questions", isTimed: false)
                    quiz
                }
            }
        case .chords:
            Section {
                ChordAsks()
                ChordAnswers()
                When(!settings.autoChords, "Automatic", "off") { Titled("Without “Automatic”") { ChordFrom() } }
            }
            rule($settings.chordRule, Settings.first.chordRule, of: "chords")
            chords
        case .byEar:
            ByEarStart(course: course)
            Section { whatIsAsked }
            ByEarBeat()
            rule($settings.byEarRule, Settings.first.byEarRule, of: "items")
            quiz
        case .shift:
            asked
            rule($settings.shiftRule, Settings.first.shiftRule, of: "items")
            quiz
        case .theory:
            asked
            rule($settings.theoryRule, Settings.first.theoryRule, of: "questions")
            quiz
        case .rapid:
            Section { RapidAsks() }
            rule($settings.rapidRule, Settings.first.rapidRule, of: "questions", isTimed: false)
        case .mistakes:
            Section {
                Toggle(.automatic, isOn: $settings.autoFinding)
                FindingAsks()
                Page("What to find", "The steps, the kinds of mistakes and the music that come while “Automatic” is off.", entries: { FindPicker.nodes }) { FindPicker(own: $settings.finding) }
            }
            rule($settings.findingRule, Settings.first.findingRule, of: "mistakes", isTimed: false)
            finding
        case .performing:
            PerformRows()
            Section("Order of the steps") { orderLink }
        case .keys:
            Section {
                Toggle(.automatic, isOn: $settings.autoKeys)
                When(!settings.autoKeys, "Automatic", "off") {
                    ReadingRange()
                    Page("Keys", "The keys in which the music is written.", entries: { SightKeyPicker(keys: .constant([])).nodes }) { PaperForm { SightKeyPicker(keys: $settings.sightKeys) } }
                }
                Page("What to read", "The books, pieces and kinds of music that come.", entries: { ReadingView.nodes }) { ReadingView(settings: $settings, course: course) }
                ReadingPieces()
                Choice(.free, [false, true], $settings.readsFree) { $0 ? "Free tempo" : "In time" }
                ReadingTempo()
                ReadingTurns()
            }
            OptionsSection(options: $settings.options, metronome: settings.metronome, isFree: settings.readsFree)
            reading
            rule($settings.keyRule, Settings.first.keyRule, of: "keys")
        case .passages:
            passages
            OptionsRows()
            FirstTime(settings: $settings, subject: subject)
            rule($settings.passageRule, Settings.first.passageRule, of: "passages")
        case .harmony:
            HarmonyStart(course: course)
            Section { Page("Progressions, voicings, keys", "What is played while “Automatic” is off, or with “Only what is chosen”.", entries: { HarmonyMaterial.nodes(settings.chordSource) }) { PaperForm { HarmonyMaterial() } } }
            StyleRows(chosen: $settings.harmony.rhythms, about: HarmonyMaterial.styles)
            HarmonyWays()
            HarmonyBeat()
            harmony
            When(settings.harmony.hasBeat(settings.autoHarmony), "Free tempo", "off") { FirstTime(settings: $settings, subject: subject) }
            rule($settings.harmonyRule, Settings.first.harmonyRule, of: "progressions")
        case .solo:
            SoloStart(course: course)
            Section { Page("Ways, progressions, keys", "What is played while “Automatic” is off, or with “Only what is chosen”.", entries: { SoloMaterial.nodes(settings.chordSource) }) { PaperForm { SoloMaterial() } } }
            SoloWays()
            solo
            rule($settings.soloRule, Settings.first.soloRule, of: "improvisations")
        case .leads:
            LeadStart(course: course)
            LeadTunes()
            Section { Page("Ways and keys", "What is played while “Automatic” is off, or with “Only what is chosen”.", entries: { LeadMaterial.nodes }) { PaperForm { LeadMaterial() } } }
            StyleRows(chosen: $settings.leads.rhythms, about: LeadMaterial.styles)
            LeadWays()
            LeadBeat()
            leads
            rule($settings.leadsRule, Settings.first.leadsRule, of: "lead sheet exercises")
        case .spare:
            SpareStart(course: course)
            Section { Page("Keys", "The keys in which the music is written.", entries: { SightKeyPicker(keys: .constant([])).nodes }) { PaperForm { SightKeyPicker(keys: $settings.spare.keys) } } }
            SpareBeat()
            spare
            rule($settings.spareRule, Settings.first.spareRule, of: "steps")
        case .transposing:
            TransposingStart(course: course)
            Section { Page("Music and distances", "What is played while “Automatic” is off, or with “Only what is chosen”.") { TransposingMaterial() } }
            TransposingWays()
            TransposingBeat()
            transposing
            rule($settings.transposingRule, Settings.first.transposingRule, of: "steps")
        case .rhythm:
            RhythmStart(course: course)
            Section { Page("Rhythms, polyrhythms, metres", "What is played while “Automatic” is off, or with “Only what is chosen”.", entries: { RhythmMaterial.nodes(settings.rhythm) }) { PaperForm { RhythmMaterial(isAll: true) } } }
            RhythmWays(level: course.pieceLevel)
            RhythmBeat()
            rhythm
            FirstTime(settings: $settings, subject: subject)
            rule($settings.rhythmRule, Settings.first.rhythmRule, of: "rhythms")
        case .technique:
            TechniqueStart(course: course)
            Section { Page("Notes and ways of playing", "What is played while “Automatic” is off, or with “Only what is chosen”: scales, chords, finger patterns, leaps, keys.", entries: { TechniqueMaterial.nodes(settings.technique) }) { PaperForm { TechniqueMaterial() } } }
            TechniqueWays()
            Section("Tempo") { TechniqueTempo() }
            TechniqueDynamics()
            TechniqueSheet()
            technique
            FirstTime(settings: $settings, subject: subject)
            rule($settings.techniqueRule, Settings.first.techniqueRule, of: "exercises")
        case .fingers:
            FingerStart(course: course)
            fingers
            rule($settings.fingerRule, Settings.first.fingerRule, of: "passages")
        case .others:
            OthersStart(course: course)
            OthersMusic()
            OthersWays()
            others
            rule($settings.othersRule, Settings.first.othersRule, of: "steps")
        }
        Only(subject != .performing) { VerdictRows(subject: subject) }
        Section("The same in all trainings") {
            // By ear, too, what has a beat is judged and shown as it is in Sight reading.
            Only(subject.isPlayed || [.notes, .byEar].contains(subject)) {
                // With a partner only the distance between the two counts.
                Only(subject != .others) { Elsewhere(.strictness) }
                Elsewhere(.beat)
            }
            Only(subject.isPlayed) {
                Only(subject != .others) { Elsewhere(.gettingFaster) }
                Elsewhere(.signs)
            }
            Only(subject.isPlayed || [.notes, .byEar, .mistakes, .performing, .rapid].contains(subject)) { Elsewhere(.look) }
            Only(!subject.isPlayed && ![.byEar, .performing].contains(subject)) { Elsewhere(.questions) }
            Elsewhere(.pedals)
            Aside { ErrorCount() }
        }
        Aside {
            SwiftUI.Section {
                let shared = Settings.shared(subject)
                ResetButton(title: "Default values", loss: "The settings of “\(subject.title)” behind the gear go back to their first values, your own order too. "
                            + (shared.isEmpty ? "The other trainings" : "For the other trainings this goes back, too: \(shared.formatted(.list(type: .and).locale(Locale(identifier: "en")))). What they have for themselves") + ", what all trainings share, answers and progress stay.") {
                    settings.reset(subject)
                }
            }
        }
    }

    @Tree private var asked: some Part {
        Section {
            Toggle(.automatic, isOn: $settings[dynamicMember: \.[autoQuiz: subject]])
            QuizAsks(subject: subject)
            QuizAnswers(subject: subject)
            whatIsAsked
        }
    }

    private var whatIsAsked: some Part {
        let own = $settings[dynamicMember: \.[quiz: subject]]
        return Page(subject == .theory ? "What to ask" : "What to play back", "The kinds, keys and single questions that come while “Automatic” is off.", entries: { QuizPicker.nodes(own.wrappedValue, limits: false) }) { QuizPicker(own: own) }
    }

    // MARK: The automatic mode

    @Tree private func rule(_ rule: Binding<Rule>, _ first: Rule, of items: String, isTimed: Bool? = nil) -> some Part {
        let isKeys = subject.isPlayed, value = rule.wrappedValue, isTimed = isTimed ?? self.isTimed
        // There the exercises are chosen in Climbing.swift, and only what stands here has a say.
        if course.climbs {
            Section("New \(items)") { orderLink }
            Section("Known \(items)") {
                Only(subject == .passages) {
                    Number("By heart: all notes hidden on", "By heart, more of the notes are hidden each day. On this day all of them are.", usual: first.known, rule.known, 1...20) { "day \($0)" }
                }
                comesBack(rule, first)
            }
        } else {
            Section {
                Number("Known after", isKeys ? "How many exercises have to reach the target until something is known. What is known comes less often." : "How many right answers in a row make something known. What is known is asked less often.",
                       usual: first.known, rule.known, 1...20) { isKeys ? "\($0) on target" : "\($0) right in a row" }
                Toggle("The last one on another day", "The last of them has to be right on a later day. What you remember only for the moment does not count as known.", isOn: rule.nextDay)
                Number(isKeys ? "Other exercises between the first two" : "Other questions between the first two",
                       "How many others come after the first right one before the same one comes again. Higher is harder." + ([.harmony, .solo, .rhythm, .fingers].contains(subject) ? " With nothing else left it comes sooner." : ""),
                       usual: first.distance, rule.distance, 0...100) { "\($0)" }
                Factor("Longer in between each time", "How that number grows each time it is right. With 2: first 2 others, then 4, then 8.", usual: first.growth, rule.growth, 1...5) { "\($0) times as many" }
                Number("By chance, more in between", "How many more may come in between, by chance. Without them it is easy to guess what comes next.", usual: first.chance, rule.chance, 0...100, step: 5) { "up to \($0)% more" }
                Number(isKeys ? "An exercise under the target takes back" : "A miss takes back", "How many of the right ones so far you lose. “All of them”: the count begins again.", usual: nil, rule.loss, 0...20) { $0 == 0 ? "all of them" : "\($0) of them" }
                Number("A known \(items.dropLast()) is learned again after", "How many mistakes in a row it takes until something known comes often again.", usual: first.slips, rule.slips, 1...10) { $0 == 1 ? "1 miss" : "\($0) misses in a row" }
                // The times of answers are kept for these two alone.
                Only(isTimed) {
                    Toggle("Slow answers do not count", "A right answer that took long is no mistake, but it does not bring you nearer to knowing the note or the chord.", isOn: rule.judgeSlow)
                    When(value.judgeSlow, "Slow answers do not count") {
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
                Number("Something new when fewer than", "Higher: more new ones at the same time.\(subject == .harmony && !settings.harmony.isFree ? " A new one also comes once each of the others had its turn." : "")", usual: first.few, rule.few, 1...20) { "\($0) \(isKeys ? "come" : "are asked") often" }
                Only(subject != .harmony || settings.harmony.isFree) {
                    Number("New ones at a time, at most", isKeys ? "The most that come often at the same time. When nearly all is right, up to twice as many." : "The most that are asked often at the same time. When nearly all answers are right, up to twice as many.",
                           usual: first.most, rule.most, 1...20) { "\($0)" }
                }
                orderLink
            }
            Section("Known \(items)") {
                Number("How often known ones come", "How many of the \(isKeys ? "exercises" : "questions") go to what is known, so that you do not forget it. The rest go to what is new.", usual: first.fresh, rule.fresh, 0...100, step: 1) { "\($0)%" }
                comesBack(rule, first)
                // Without a word on slow answers a miss that makes it one to be learned again leaves nothing for this.
                When(isKeys || value.slips > 1 || isTimed && value.judgeSlow, "A known \(items.dropLast()) is learned again after", "at 2 or more") {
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

    private var orderLink: some Part {
        Page("Order", "The order in which new ones come in. You can drag each to another place or put it next.", searches: true, entries: { course.path.map { Leaf(course.name($0)) }.once }) { OrderView(course: course, order: order) }
    }

    /// The days until something known comes once more.
    @Tree private func comesBack(_ rule: Binding<Rule>, _ first: Rule) -> some Part {
        Number("Back after", "The time until something that you have just come to know comes again.", usual: first.days, rule.days, 1...365) { counted($0, "day") }
        Factor("Longer each time", "How the days in between grow each time it is right. With 2: after 2 days, then 4, then 8.", usual: first.dayGrowth, rule.dayGrowth, 1...5) { "\($0) times as long" }
    }

    private var order: Binding<[String]> {
        switch subject { case .notes: $settings.noteOrder; case .byEar: $settings.byEarOrder; case .shift: $settings.shiftOrder; case .theory: $settings.theoryOrder; case .chords: $settings.chordOrder; case .keys: $settings.keyOrder; case .harmony: $settings.harmonyOrder; case .solo: $settings.soloOrder; case .leads: $settings.leadsOrder; case .spare: $settings.spareOrder; case .others: $settings.othersOrder; case .transposing: $settings.transposingOrder; case .rhythm: $settings.rhythmOrder; case .fingers: $settings.fingerOrder; case .technique: $settings.techniqueOrder; case .passages: $settings.passageOrder; case .mistakes: $settings.findingOrder; case .rapid: $settings.rapidOrder; case .performing: $settings.performOrder }
    }

    /// The rule in numbers.
    private func distances(_ rule: Rule) -> String {
        let steps = (1..<max(1, rule.known)).filter { !rule.nextDay || $0 < rule.known - 1 }.map { "\(Int(rule.questions(after: $0).rounded()))" }
        var parts = steps.isEmpty || rule.distance == 0 ? [] : ["At least \(steps.joined(separator: ", ")) other \(subject.isPlayed ? "exercises" : "questions") between."]
        if rule.nextDay, rule.known > 1 { parts.append("The last one on another day.") }
        return parts.joined(separator: " ")
    }

    @Tree private var notes: some Part {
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
            Toggle("Introduce a new note by itself", "A new note comes alone the first time and does not count. You hear it and try to find it; once you found it, the app tells its name. Off: it is asked like any other.", isOn: $settings.showNew)
            Toggle("After a miss, also ask the note that was played", "The note that you played by mistake is asked soon, too, so that you learn to tell the two apart.", isOn: $settings.askMistaken)
            When(settings.askMistaken, "After a miss, also ask the note that was played") { Number("Asked after", "How soon that note is asked. A higher number: later.", usual: first.mistakenWithin, $settings.mistakenWithin, 1...20) { $0 == 1 ? "1 other question" : "1 to \($0) other questions" } }
        }
    }

    private var first: Settings { .first }

    @Tree private var chords: some Part {
        Section {
            Choice(.source, ChordSource.allCases, $settings.chordSource, \.title)
            When(!settings.autoChosen, "Only chosen chords", "off") { ChordCount(.frequent, settings: settings, count: $settings.autoFrequent) }
            Toggle("Inversions, as C/E", "Also asks for chords with another of their notes at the bottom, such as C with E.", isOn: $settings.inversions)
            Toggle("Other bass notes, as C/D", "Also asks for chords over a note that is not their own, such as C over D.", isOn: $settings.otherBass)
            Toggle("Only chosen chords", "The app asks only for the chords that are ticked under “Chosen chords”. Off: for all, the most frequent first.", isOn: $settings.autoChosen)
            When(settings.autoChosen || !settings.autoChords && !settings.byFrequency, "Only chosen chords") { Page("Chosen chords", "Which kinds of chord come, and on which notes.", entries: { ChordPicker.nodes(settings) }) { ChordPicker(settings: $settings) } }
            Number("Other ways of writing, as CΔ for Cmaj7", "How often a chord comes with another symbol for it. 0: always the same symbol.", usual: first.otherWritings, $settings.otherWritings, 0...100, step: 1) { "\($0)%" }
            Toggle("Show the notes of a new chord", "The notes of a new chord are shown after a wrong answer, or when you do not answer.", isOn: $settings.chordHelp)
            When(settings.chordHelp, "Show the notes of a new chord") { Seconds("Show them after", "How long the app waits for an answer before it shows the notes.", usual: first.chordHelpAfter, $settings.chordHelpAfter, least: 0, most: 60) }
            Seconds("Length of the chord sound", "How long a chord sounds when the app plays it.", usual: first.chordDuration, $settings.chordDuration, least: 0.1)
        } header: {
            Text("Chord notation")
        }
        Section {
            Toggle("The fifth may be missing", "Chords of four and more notes are right without their fifth, as they are often played; m11 and chords with a 13 without their ninth, 11 and maj11 without their third.", isOn: $settings.omissions)
            Toggle("The root may be missing", "Larger chords are right without their root, as when a bass player has it.", isOn: $settings.rootless)
            Toggle("The root has to be the lowest note", "Only chords with the root at the bottom are right. Off: the notes may lie in any order.", isOn: $settings.rootLowest)
        } header: {
            Text("What is right")
        } footer: {
            Text("Where the symbol changes the fifth, it is needed. With a bass note in the symbol, that one is always the lowest.")
        }
    }

    /// Playing by ear, Transposing by ear, and Theory.
    @Tree private var quiz: some Part {
        let own = $settings[dynamicMember: \.[quiz: subject]], first = first[quiz: subject]
        Section {
            Only(subject == .notes) { Choice("Show the first note", "The first note is shown; of a chord the lowest one, of a progression the first chord. At the very beginning: until your first answer of a kind was right. After that only your ear helps.", Quiz.First.allCases, own.first, \.rawValue) }
            Only(subject != .byEar) {
                Toggle("Introduce something new", subject == .theory ? "A question of a new kind comes with its answer the first time." : "The first question of a new kind does not count. You hear it and try it; once you found it, the app tells its name.", isOn: own.showNew)
                Toggle(.octave, isOn: own.exact)
            }
            Only(subject == .shift) { Toggle("After a miss, first in the key in which it was heard", "You play it back where it sounded, then in the new key again. Off: in the new key at once. With “\(Words.tellAnswer.name)” the next question comes instead.", isOn: own.goesBack) }
            Only(subject == .theory) { Number("Show the notes after", "How many wrong answers it takes until the right notes are shown.", usual: first.help, own.help, 1...20) { $0 == 1 ? "1 miss" : "\($0) misses" } }
            Toggle("Only chosen kinds and keys", "The app keeps to the kinds and keys ticked below. Off: it goes through all, from easy to hard.", isOn: own.limited)
            When(own.limited.wrappedValue, "Only chosen kinds and keys") { Page("Kinds and keys", "What is asked, and in which keys.", entries: { QuizPicker.nodes(own.wrappedValue) }) { QuizPicker(own: own, limits: true) } }
        } header: { Text(subject == .notes ? "Questions" : subject.title) } footer: {
            if subject == .shift { Text("Without the right octave a melody may be played in any one, as long as it stays in it.") }
        }
        Only([.byEar, .shift].contains(subject)) {
            Section { Aim() } header: { Text("Melodies and lines") } footer: {
                Text(subject == .byEar && settings.byEar.isFree ? "A melody counts as known when you found \(settings.bars.first)% of its notes with the first key." : "From \(settings.bars.first)% right the first time, the next one comes.")
            }
        }
        Only(subject == .notes) {
            Section("Bass lines") {
                Number("Loudness of the bass notes", "The louder the bass is beside the chords, the easier it is to follow.", usual: first.bassLevel, own.bassLevel, 1...127) { "\($0) of 127" }
                Number("Loudness of the chords above", "How loud the chords sound over the bass line. Lower lets the bass stand out.", usual: first.chordLevel, own.chordLevel, 1...127) { "\($0) of 127" }
            }
        }
    }

    @Tree private var finding: some Part {
        Section("Questions") {
            Toggle("Show something new first", "The first time with a kind of mistake the answer stands there from the beginning, and nothing counts.", isOn: $settings.finding.showNew)
            Seconds("Time to play it right", "After the answer the beat with the mistake can be played as it is written. While you play the page waits. 0: it is not asked for.", usual: first.finding.fix, $settings.finding.fix, least: 0)
        }
        Section(Finding.Step.own.name) {
            Each(Finding.Source.allCases, id: \.self) { source in
                Toggle(source.name, source.about, isOn: Binding { settings.finding.sources.contains(source.rawValue) } set: { _ in settings.finding.sources.formSymmetricDifference([source.rawValue]) })
            }
            Number("Days", "How far back it goes. 1: only what was played today.", usual: first.finding.days, $settings.finding.days, 1...60) { counted($0, "day") }
            Number("Mistakes at most", "What had more of them does not come.", usual: first.finding.most, $settings.finding.most, 1...9) { counted($0, "mistake") }
        }
    }

    @Tree private var reading: some Part {
        Section {
            Aside { Aim() }
            Number("Bach exercises: tempo change", "Only the Bach exercises get slower when too little is right, and faster again. The other music gets easier or harder.", usual: first.tempoStep, $settings.tempoStep, 1...50) { "\($0) beats a minute" }
            Slowest(subject: .keys)
            Toggle("Weaker hand alone", "When one hand is below the target and the other one is not, the weaker one gets an exercise alone.", isOn: $settings.weakHand)
            Toggle("Levels follow your own results", "What goes worse than its level says, such as leaps, counts as harder from then on and comes later.", isOn: $settings.fitsLevels)
            Toggle("Begin with first steps: one hand, five notes", "The very first exercises are for one hand that stays in its place. Off: it begins with the easiest pieces.", isOn: $settings.firstSteps)
        } header: {
            Text("Automatic mode")
        }
        Section("Exercises") {
            Setting(Words("Levels of the Bach exercises", "\(Words.book.about!) Only the ticked ones come."), also: Course.grades.map(Course.title)) { VStack(alignment: .leading, spacing: 8) {
                Text("Levels of the Bach exercises")
                Explanation(about: "\(Words.book.about!) Only the ticked ones come.")
                HStack(spacing: 6) {
                    ForEach(Course.grades, id: \.self) { grade in
                        Chip(title: Course.title(grade), on: settings.autoGrades.contains(grade)) { settings.autoGrades.formSymmetricDifference([grade]) }
                    }
                }
            } }
            // The user's own order names every key and grade.
            When(settings.keyOrder.isEmpty, "Order", "at its default") {
                Number("Next level of the book after", "With 7 keys, the next level begins when the present one has come to its seven most frequent keys, in major and in minor. 0 keys: all levels side by side.", usual: first.gradeSigns, $settings.gradeSigns, 0...7) { "\($0 == 0 ? 0 : 2 * $0 + 1) keys" }
            }
            Toggle("Bach exercises: fewest notes first", "Exercises with few notes come before fuller ones. Off: in any order.", isOn: $settings.easyFirst)
            Toggle("Only chosen keys", "The app keeps to these keys. Off: all keys, the most frequent ones first.", isOn: $settings.autoKeysChosen)
            When(settings.autoKeysChosen, "Only chosen keys") { SightKeyPicker(keys: $settings.sightKeys) }
        }
    }

    @Tree private var passages: some Part {
        Section {
            Toggle(NoteSign.fixing.name, NoteSign.fixing.text, isOn: $settings.correctsScans)
        } header: { Text("Pieces from a scan or a photo") }
        Section {
            Choice("Beat", "With the metronome the music goes on whatever you play. In free tempo you play as slowly as you like and say when you are done.", [false, true], $settings.playing.isFree) { $0 ? "Free tempo" : "Metronome" }
            When(!settings.playing.isFree, "Beat", "Metronome") { Number("Tempo", "In per cent of the tempo that the piece has.", usual: first.playing.tempo, $settings.playing.tempo, 20...150, step: 5) { "\($0)%" } }
            Choice("How often", "Once, again and again until you pause, or a little faster after each time that was perfect.", Playing.Times.allCases, $settings.playing.times, \.rawValue)
            Toggle("Repeats as printed", "What the page repeats is played twice, with its first and second endings, D.C., D.S., Fine and coda. Off: each bar once.", isOn: $settings.playing.asPrinted)
        } header: { Text("A piece or chosen bars by themselves") } footer: { Text("The same for all pieces, and on the page of each of them.") }
        Section {
            Number("Put away above", "With more of the notes right than this, in the run with the metronome, a piece is put away for the time being.", usual: first.pieces.over, $settings.pieces.over, 50...99) { "\($0)%" }
            Number("Put away for", "After this time it comes back, in free tempo first.", usual: first.pieces.days, $settings.pieces.days, 1...90) { counted($0, "day") }
            Number("Each further time longer by", "So many times as long as the time before.", usual: first.pieces.growth, $settings.pieces.growth, 1...5) { "\($0)×" }
            Number("Other pieces between two cycles", "A piece that is not put away waits until so many others had a cycle.", usual: first.pieces.rest, $settings.pieces.rest, 0...10) { "\($0)" }
            Number("After each cycle more by", "A hard piece comes less and less often, and leaves room for new ones.", usual: first.pieces.restGrowth, $settings.pieces.restGrowth, 1...5) { "\($0)×" }
            Number("Bars of a section", "Where you have not set the sections yourself.", usual: first.pieces.section, $settings.pieces.section, 1...16) { counted($0, "bar") }
            Number("More before and after a section", "So much of a bar on either side, for the way from one section into the next.", usual: first.pieces.overlap, $settings.pieces.overlap, 0...100, step: 25) { "\($0)% of a bar" }
            Number("A section begins at", "In per cent of the tempo of the piece, on its first day.", usual: first.pieces.start, $settings.pieces.start, 20...100, step: 5) { "\($0)%" }
            Number("The whole with the metronome, slowest", "It comes at the tempo that you just played in free tempo, and no slower than this, in per cent of the tempo of the piece.", usual: first.pieces.slowest, $settings.pieces.slowest, 20...100, step: 5) { "\($0)%" }
        } header: { Text("Learned in cycles") } footer: { Text("First the whole piece in free tempo, then each section with the metronome. In every later cycle the whole in free tempo, once with the metronome, and the sections that had a mistake. Then another piece has its turn.") }
        Section {
            Number("Right in the first reading, at least", "With fewer notes right, or slower than the slowest tempo with the metronome, the piece is put back and an easier one comes. A piece that you chose stays.", usual: first.pieces.right, $settings.pieces.right, 0...100, step: 5) { "\($0)%" }
            Number("Easier after one that was too hard, by", "By so much of a level. After one that went well the next is harder by as much again.", usual: first.pieces.step, $settings.pieces.step, 1...20) { "\(Double($0) / 10)" }
            Number("Harder to play than to read, at most by", "So many levels may a new piece be harder to play at its tempo than it is to read.", usual: first.pieces.above, $settings.pieces.above, 0...60, step: 5) { "\(Double($0) / 10)" }
            Number("Bars of a new piece, at most", "Short pieces come first.", usual: first.pieces.bars, $settings.pieces.bars, 8...first.pieces.longer, spins: true) { "\($0)" }
            Number("When no short one is left", "So many bars at most has a new piece then; after that come harder ones.", usual: first.pieces.longer, $settings.pieces.longer, settings.pieces.bars...400, step: 10, spins: true) { "\($0)" }
        } header: { Text("New pieces in Automatic practice") }
        Section {
            Toggle("Hands apart at first", "Off: both hands play a new passage from the beginning. On: on the first day each hand plays it alone.", isOn: $settings.pieces.apart)
            Number("New from Sight reading, a day", "Bars in which you leave out notes twice in Sight reading, in free tempo, become exercises here. This many a day; 0: none.", usual: first.playing.made, $settings.playing.made, 0...10) { "\($0)" }
            Number("Done passages in another rhythm", "How often a passage that is done comes back in long and short notes, or in staccato.", usual: first.playing.varied, $settings.playing.varied, 0...100, step: 5) { "\($0)%" }
            Toggle("By heart", "When a passage is done in all keys, its notes are hidden, more of them each day, until none is left.", isOn: $settings.playing.heart)
            Toggle("At the end within the piece", "When a passage is done, it is played together with the bars around it.", isOn: $settings.playing.within)
            Slowest(subject: .passages)
        } header: { Text("Passages") } footer: { Text(Pushing.about) }
    }

    @Tree private var solo: some Part {
        let own = settings.solo
        Section {
            Aside { Aim() }
            Choice(.source, ChordSource.allCases, $settings.chordSource, \.title)
            Tempo(.firstTempo, usual: first.solo.first, $settings.solo.first, 20...own.most) { "\($0) quarter notes a minute" }
            Tempo(.fastest, usual: first.solo.most, $settings.solo.most, own.first...300) { "\($0) quarter notes a minute" }
            Slowest(subject: .solo)
            Number(.change, usual: first.solo.step, $settings.solo.step, 1...20) { "\($0)%" }
            Toggle(.oneKey, isOn: $settings.solo.oneKey)
        } header: { Text("Automatic mode") } footer: { Text("The keyboard on the page shows what fits until a progression goes well. Then only its chord symbols are there.") }
    }

    @Tree private var fingers: some Part {
        let own = settings.fingering, usual = first.fingering
        Section {
            Number("Passages of each stage", "How many different passages come of each of the ten stages.", usual: usual.count, $settings.fingering.count, 1...30) { "\($0)" }
            Number("The next stage opens after", "So many passages of a stage have to be found before the next one begins. Less: it gets harder sooner.", usual: usual.opens, $settings.fingering.opens, 1...30) { $0 == 1 ? "1 passage" : "\($0) passages" }
            Number("Done at", "This share of the speed at which your scales and pieces go by now: about \(Int((course.fastness().notes(.five) / 10).rounded()) * 10) notes a minute, less for chords and octaves. It grows as they get faster. Higher: you work longer on each passage.", usual: usual.share, $settings.fingering.share, 30...200, step: 5) { "\($0)% of it" }
            Number("But no faster than", "Passages with few notes would get too fast otherwise.", usual: usual.most, $settings.fingering.most, 40...240, step: 5) { "\($0) quarter notes a minute" }
            Slowest(subject: .fingers)
            Toggle("A passage comes back without numbers", "On later days you play your fingers from memory, and a button shows them. Off: the numbers stay on the page.", isOn: $settings.fingering.hides)
        } header: { Text("Automatic mode") }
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
        }
        Section {
            Aside {
                LabeledContent("Right hand", value: own.reached(0))
                LabeledContent("Left hand", value: own.reached(1))
                Button("Ask me again") { (settings.fingering.reach, settings.fingering.tooWide) = (usual.reach, usual.tooWide) }.disabled(own.reach == usual.reach && own.tooWide == usual.tooWide)
            }
        } header: { Text("How far your hands reach") } footer: { Text("The app asks when a passage needs an octave or more: you hold the two keys once, or say that it is too wide.") }
    }

    @Tree private var harmony: some Part {
        Section {
            Aside { Aim() }
            Choice(.source, ChordSource.allCases, $settings.chordSource, \.title)
            When(settings.harmony.hasBeat(settings.autoHarmony), "Free tempo", "off") {
            Tempo(.fastest, usual: first.harmony.most, $settings.harmony.most, settings.push.firstTempo...300) { "\($0) quarter notes a minute" }
            Slowest(subject: .harmony)
            Number(.change, usual: first.harmony.step, $settings.harmony.step, 1...20) { "\($0)%" }
            }
            Toggle(.oneKey, isOn: $settings.harmony.oneKey)
            Toggle(.showsNew, isOn: $settings.showsNew)
            Number("Harder forms of what goes well", "How often a progression that goes well comes with numerals alone or in another rhythm; in Lead sheets with another left hand.", usual: first.harmony.varied, $settings.harmony.varied, 0...100, step: 5) { "\($0)%" }
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("Only the first chord is written out, so that you know where to begin.")
        }
        Section("Exactness") {
            When(settings.harmony.hasBeat(settings.autoHarmony), "Free tempo", "off") { Number(.timing, usual: first.harmony.timing, $settings.harmony.timing, 10...300, step: 5) { "\($0) ms early or late" } }
            Toggle(.octave, isOn: $settings.exact)
        }
        Section {
            Toggle("Numbers instead of numerals", "1 5 6- 4 in place of I V vi IV, as bands in Nashville write chords. In minor the home chord is 6-.", isOn: $settings.harmony.numbers)
        }
    }

    @Tree private var leads: some Part {
        let own = settings.leads
        Section {
            Aside { Aim() }
            Tempo(.firstTempo, usual: first.leads.first, $settings.leads.first, 20...own.most) { "\($0) quarter notes a minute" }
            Tempo(.fastest, usual: first.leads.most, $settings.leads.most, own.first...300) { "\($0) quarter notes a minute" }
            Slowest(subject: .leads)
            Number(.change, usual: first.leads.step, $settings.leads.step, 1...20) { "\($0)%" }
            Toggle(.oneKey, isOn: $settings.leads.oneKey)
            Toggle(.showsNew, isOn: $settings.showsNew)
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("Of the chords only the first one is written out, and none where the left hand is yours. The tempo and the level of the tunes follow how much is right.")
        }
        Section("Exactness") {
            Number(.timing, usual: first.leads.timing, $settings.leads.timing, 10...300, step: 5) { "\($0) ms early or late" }
            Toggle(.octave, isOn: $settings.exact)
        }
    }

    @Tree private var spare: some Part {
        Section {
            Aside { Aim() }
            Number("Strong beats that need a note", "On this many of the strong beats you have to play a note that counts, or the page is not good. Missing two in a row counts as a stop. You also need two of three bass notes. Lower is easier.", usual: first.spare.beats, $settings.spare.beats, 50...100, step: 5) { "\($0)%" }
            Number("Wrong keys, at most", "A key is wrong if it is neither on the page at that beat nor in its chord. One slip on each page is always allowed.", usual: first.spare.wrong, $settings.spare.wrong, 0...30) { "\($0)% of the keys" }
            Toggle("Easier page after a stop", "The next page is easier, and you play only the bass on the strong beats. Off: the same step goes on.", isOn: $settings.spare.easier)
        } header: {
            Text("A good page")
        } footer: {
            Text("After \(counted(settings.spareRule.firm, "good page")) in a row the next step begins, with less help and harder music.")
        }
    }

    @Tree private var transposing: some Part {
        let own = settings.transposing
        Section {
            Aside { Aim() }
            Tempo(.firstTempo, usual: first.transposing.first, $settings.transposing.first, 20...own.most) { "\($0) quarter notes a minute" }
            Tempo(.fastest, usual: first.transposing.most, $settings.transposing.most, own.first...240) { "\($0) quarter notes a minute" }
            Slowest(subject: .transposing)
            Number(.change, usual: first.transposing.step, $settings.transposing.step, 1...20) { "\($0)%" }
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("First the music gets harder, from five fingers to hymns and accompaniments, and within each kind the distance and the keys. What you reach here changes nothing in Sight reading, and the other way round.")
        }
    }

    @Tree private var others: some Part {
        When(settings.autoOthers, "Automatic") { Section {
            SetTempo(tempo: $settings.others.fixed, words: .partnersTempo)
            Slowest(subject: .others)
        } header: { Text("Automatic mode") } }
        Section {
            Number("The same music again, at most", "It comes again until it is good, but not more often than this. What goes wrong on purpose comes once.", usual: first.others.tries, $settings.others.tries, 1...8) { $0 == 1 ? "once" : "\($0) times" }
            Number("Distance allowed", "How far apart two notes that belong together may be, on average, in per cent of what each stage asks for: 80, 50 and 30 thousandths of a second in strict time, 100, 70 and 50 where the tempo is free. Higher is easier.", usual: first.others.close, $settings.others.close, 50...200, step: 10) { "\($0)%" }
            Number("Loudness of the other part", "In per cent of how loud the app plays elsewhere.", usual: first.others.loud, $settings.others.loud, 40...160, step: 5) { "\($0)%" }
        } header: { Text("A good performance") } footer: { Text("You are near enough to each other, enough of your notes come in time, and after a slip you are back in the next bar. The first stage asks for 70% of your notes, the second for 80%, the third for 85%.") }
        Section {
            Each(OthersStep.allCases) { step in
                Toggle(step.name, step.details, isOn: Binding { settings.others.steps.contains(step) } set: { _ in
                    settings.others.steps.formSymmetricDifference([step])
                    if settings.others.steps.isEmpty { settings.others.steps = [step] }
                }).padding(.vertical, 4)
            }
        } header: { Text("Steps that come") } footer: { Text("In the automatic mode. One at least stays on.") }
    }

    @Tree private var rhythm: some Part {
        Section {
            Goal(subject: .rhythm)
            Slowest(subject: .rhythm)
            Number("Tempo change in the check-up", "How much faster or slower the next exercise of the check-up is, after too many or too few right notes. The harder forms follow it, too.", usual: first.rhythm.step, $settings.rhythm.step, 1...20) { "\($0)%" }
            Number("Harder forms of what goes well", "How often a rhythm that goes well comes with written notes instead of any key, or as two polyrhythms in turn.", usual: first.rhythm.varied, $settings.rhythm.varied, 0...100, step: 5) { "\($0)%" }
        } header: {
            Text("Automatic mode")
        } footer: {
            Text("A rhythm gets faster while it is perfect, in the same bars each time, until the first mistake. Then you play it some times in free tempo, and once more at the tempo that was perfect. After that it rests until the next day, and goes on then in smaller steps. It is known when it was perfect at its goal tempo on \(counted(settings.goalDays, "day")). How large the steps are stands under “\(Words.gettingFaster.name)”.")
        }
        Section {
            let usual = first.rhythm.bending, end = { (share: Int) in "to \(share)% of the tempo" }
            Number("A ritardando within a bar", "How slow the music is at its end.", usual: usual.slowShort, $settings.rhythm.bending.slowShort, 40...90, step: 5, text: end)
            Number("A ritardando over two bars or more", nil, usual: usual.slowLong, $settings.rhythm.bending.slowLong, 40...90, step: 5, text: end)
            Number("An accelerando within a bar", "How fast the music is at its end.", usual: usual.fastShort, $settings.rhythm.bending.fastShort, 110...200, step: 5, text: end)
            Number("An accelerando over two bars or more", nil, usual: usual.fastLong, $settings.rhythm.bending.fastLong, 110...200, step: 5, text: end)
        } header: {
            Text(Skill.Group.tempo.rawValue)
        } footer: {
            Text("So it is in real pieces, whose words give only the direction. On other notes it is another number each time, near these. The number stands above the staves.")
        }
        Section {
            Number(.timing, usual: first.rhythm.timing, $settings.rhythm.timing, 10...300, step: 5) { "\($0) ms early or late" }
            Number("Timing of fast notes", "Where notes follow fast, the leeway for timing is no more than this, so that a late note is not taken for the next one.", usual: first.rhythm.share, $settings.rhythm.share, 5...50, step: 5) { "\($0)% of the time to the next note" }
            Toggle(.evenness, isOn: $settings.rhythm.judgesEvenness)
            Number("The right hand's keys begin at", "This key and all above it count as the right hand, all below as the left. C4 is middle C.", usual: nil, $settings.rhythm.split, 36...84) { "\(keyNames[$0 % 12])\($0 / 12 - 1)" }
        } header: {
            Text("Exactness")
        } footer: {
            Text("Beside a note of the other hand it is always nearer to its own time than to that one.")
        }
        Section { Aim() } header: { Text("Echo") } footer: {
            Text("A rhythm that you hear and play back is done from \(settings.bars.first)% right the first time.")
        }
    }

    @Tree private var technique: some Part {
        let own = settings.technique
        Section {
            Number("The check-up begins at", "The check-up begins at this tempo and gets faster while it goes well.", usual: first.technique.first, $settings.technique.first, 20...own.most, step: 20, isTempo: true) { "\($0) notes a minute" }
            Goal(subject: .technique)
            Slowest(subject: .technique)
            Number("Wider leaps come when these are clean at", "When the present leaps are perfect at this share of their goal tempo, wider ones come in. Lower: sooner.", usual: first.technique.opens, $settings.technique.opens, 20...100, step: 5) { "\($0)% of the goal tempo" }
            Toggle("Real pieces after an exercise", "When an exercise goes well enough, some bars of a real piece with the same pattern come after it: easy ones first, harder ones as they go well.", isOn: $settings.technique.pieces)
            When(own.pieces, "Real pieces after an exercise") { Number("Real pieces come from", "How fast an exercise has to be clean in one key before real pieces with its pattern come. What rests at 120 in quarter notes before that has them, too.", usual: first.technique.piecesFrom, $settings.technique.piecesFrom, 10...100, step: 5) { "\($0)% of the goal tempo" } }
            Number("Done ones that come back in another way", "How often an exercise that is done comes back with another touch, with accents, in triplets or in contrary motion.", usual: first.technique.varied, $settings.technique.varied, 0...100, step: 5) { "\($0)%" }
        } header: {
            Text("Automatic mode")
        } footer: {
            Text(Pushing.about)
        }
    }
}

/// How long the lists of the most errors are.
struct ErrorCount: Rowed {
    @Stored var settings

    var rows: some Part { Number(.errors, usual: Settings.first.errors, $settings.errors, 1...10) { "\($0)" } }
}

/// What is right, in every training that is played.
struct StrictRows: Rowed {
    @Stored var settings
    private var first: Settings { .first }

    var rows: some Part {
        Strictness(settings: $settings, subject: .keys)
        Section("Leeway") {
            Number("Early or late, at most", "A key this near to its note counts as early or late. Farther off it is a wrong key, and the note is missed.", usual: first.reach, $settings.reach, 50...1000, step: 50) { "\($0) ms before or after" }
            Number("Yellow counts", "How much a yellow note adds to the percentage. 100: as much as a green one. 0: nothing.", usual: first.yellow, $settings.yellow, 0...100, step: 5) { "\($0)%" }
            Factor("One mistake, not two, within", "A wrong key within this time after a missed note is counted together with it, as one mistake.", usual: first.mistakeBeats, $settings.mistakeBeats, 0...8) { $0 == "1" ? "1 beat" : "\($0) beats" }
            Number("Too short: next to shorter notes", "A note has to last longer than the next shorter kind in the same exercise. With 0 a quarter may be as short as an eighth. Higher is stricter.",
                   usual: first.nextShare, $settings.nextShare, 0...100, step: 5) { "\($0)% of the difference" }
            Number("Too short: enough up to one beat", "Up to one beat, a note held for this much of its length is never too short. A longer one has to reach its last beat. With a tenuto line a note has to last this much in any case.",
                   usual: first.leastShare, $settings.leastShare, 5...100, step: 5) { "\($0)%" }
            Number("Too short: always under", "A note held for less than this much of its length is always too short, however fast the music is. Higher is stricter.",
                   usual: first.aloneShare, $settings.aloneShare, 0...100, step: 5) { "\($0)% of the note" }
            Number("Too short: always when let go earlier than", "The most that a note may end before its time, however long it is. Lower is stricter.",
                   usual: first.mostEarly, $settings.mostEarly, 300...5000, step: 100) { "\($0) ms before the end" }
            Number("Too short: before the same key again", "When the same key comes again as a note ends, the finger has to lift first. The note may end this much earlier and stays green. If the key is struck before the note's end, by either hand, any length is right.",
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
                   usual: first.staccatoMost, $settings.staccatoMost, 5...90, step: 5) { "\($0)% of the note" }
            Number("Staccato: always right up to", "However fast the music is, a staccato note this short is right, as long as it ends before the next note.",
                   usual: first.staccatoLeast, $settings.staccatoLeast, 0...1000, step: 10) { "\($0) ms" }
        }
        Evenly(strict: $settings.strict)
        Section("Results") {
            Number(.counts, usual: first.leastPlayed, $settings.leastPlayed, 0...100, step: 5) { "\($0)% of its notes" }
            Number("An exercise above the target counts as", "An exercise that went better than the target counts more than once. What is easy is known sooner.", usual: first.easySteps, $settings.easySteps, 1...20) { "\($0)" }
        }
    }
}

/// How hard a key is struck for each sign.
struct LoudnessRows: Rowed {
    @Stored var settings
    private var first: Settings { .first }

    var rows: some Part {
        Section {
            Each(Array(settings.levels.indices), id: \.self) { level in
                Number(["ppp", "pp", "p", "mp", "mf", "f", "ff", "fff"][level], nil, usual: nil, $settings.levels[level],
                       (level == 0 ? 1 : settings.levels[level - 1] + 1)...(level == settings.levels.count - 1 ? 127 : settings.levels[level + 1] - 1), spins: true) { "\($0)" }
            }
        } header: { Text("Loudness") } footer: { Text("How hard a key is struck for each sign, from 1 to 127, as the keyboard sends it. Higher: the sign asks for a firmer touch.") }
    }
}

/// The count-off, the ticks and the waits.
struct BeatRows: Rowed {
    @Stored var settings
    private var first: Settings { .first }

    var rows: some Part {
        Section {
            Toggle(.metronome, isOn: $settings.metronome)
            Toggle(.earMetronome, isOn: $settings.earMetronome)
            Number("Count before the start", "How many beats tick before the music begins, and before it goes on after a pause. \(Waits.about)", usual: first.countdown, $settings.countdown, 1...16, text: Waits.name)
            Seconds("Wait before the count", "The silence between the start and the first of these beats.", usual: first.countWait, $settings.countWait, least: 0)
            Toggle("Count before free tempo", "Beats tick before a round in free tempo, too. Off: it has no beat to keep, so it waits for your first key at once. By ear nothing is counted in free tempo.", isOn: $settings.countsFree)
            MetronomeBeatVolume()
            MetronomeSubdivisionVolume()
            SameSoundRow()
            KeyboardBeatSoundRow()
            KeyboardSubdivisionSoundRow()
            IPadBeatSoundRow()
            IPadSubdivisionSoundRow()
            HiddenSoundsRow()
            MetronomeListenTempoRow()
            MetronomeListenTimeSignatureRow()
            MetronomeListenRow()
            Number("Beats after the first of a bar", "Lower lets the first beat of each bar stand out more.", usual: first.weakBeat, $settings.weakBeat, 0...100, step: 5) { "\($0)% as loud" }
            Toggle("Fermatas: the beat waits", "After a fermata the metronome waits for your next key and goes on with it, after 5 seconds without one. Not where the app plays along.", isOn: $settings.fermatas)
            Toggle("Ticks between slow beats", "At slow tempos softer ticks sound between the beats, so that the beat is easier to keep.", isOn: $settings.divides)
            When(settings.divides, "Ticks between slow beats") {
                Tempo("Ticks between beats below", "Below this tempo the ticks between the beats come in.", usual: first.divideBelow, $settings.divideBelow, 20...200) { "\($0) beats a minute" }
                Number("Ticks a minute, at least", "Slow beats are divided until at least this many ticks a minute sound. Higher: more ticks between two beats.",
                       usual: first.divideLeast, $settings.divideLeast, 40...200, step: 5) { "\($0) a minute" }
                Number("Ticks a minute, at most", "A beat is divided into faster ticks than this only where it would have none, as with seven notes to a beat.", usual: first.divideMost, $settings.divideMost, 100...300, step: 10) { "\($0) a minute" }
                Number("Loudness of these ticks", "How loud they are beside the beats after the first of a bar. Lower is softer.", usual: first.betweenBeat, $settings.betweenBeat, 5...100, step: 5) { "\($0)% as loud as those" }
            }
        } header: { Text("Beat") } footer: {
            Text("Ticks between beats are softer and, with the usual sounds, a little higher than a beat. They follow the music: two or four to a beat, three or six where it goes in threes, five or seven where the notes do. Where the hands divide a beat too differently, they go with one of them.")
        }
        Section("Between exercises") {
            OnceEach(settings: $settings)
            Waits(settings: $settings)
        }
    }
}

/// How sheet music looks.
struct LookRows: Rowed {
    @Stored var settings
    private var first: Settings { .first }

    var rows: some Part {
        Section("Note colors") { NoteColors(settings: $settings) }
        Section("Sheet music") {
            Tint("Color of right notes", "The right key at the right time.", $settings.rightColor)
            Tint("Color of notes off the beat or the length", "The right key, but too early, too late, too short or too long.", $settings.offColor)
            Tint("Color of wrong notes", "A wrong key, or a note that was left out.", $settings.wrongColor)
            Toggle("Cursor that moves with the music", "An upright bar shows where the music is. In free tempo there is none, and by ear only with the metronome.", isOn: $settings.showsBar)
            When(settings.showsBar, "Cursor that moves with the music") { Choice("Cursor moves", "It jumps to each note, each beat or each bar, or it glides along without a stop.", Cursor.allCases, $settings.cursor, \.rawValue) }
            Seconds(.scroll, usual: first.scroll, $settings.scroll, least: 0, most: 1)
            Toggle("Colors for a whole bar, when the next one begins", "This way they do not distract you while you play a bar. Off: each note is colored at once.", isOn: $settings.scoresBars)
            Toggle("What to play, in a line above the music", "One sentence that says what the exercise asks of you.", isOn: $settings.showsTask)
            // The lines are engraved for the whole width: larger ones would not fit on the page.
            Number("Size of the music", "How large the notes are: how wide a line of music is on the page. Smaller leaves room for more lines.", usual: first.lineSize, $settings.lineSize, 40...100, step: 5) { "\($0)% of the width" }
            Number("Exercises ready, automatic mode", "How many exercises are on the page in advance, more where there is room. With fewer, a result changes sooner what comes next.", usual: first.autoAhead, $settings.autoAhead, 2...12) { "\($0)" }
            Number("Exercises ready, chosen keys", "The same when the app does not choose what comes.", usual: first.ahead, $settings.ahead, 2...12) { "\($0)" }
        }
    }
}

/// Between which shares of right notes and answers the app keeps the player: one for all trainings and Automatic practice.
struct Aim: Rowed {
    @Stored var settings
    private let first = Settings.first

    var rows: some Part {
        Number("Easier below", "With fewer right notes or answers than this, the app gives you easier questions, easier music or a slower tempo, and new music comes again. From here on it is enough the first time. One setting for Automatic practice and for every training that shows it.", usual: first.practiceLow, $settings.practiceLow, 10...settings.practiceHigh - 2, spins: true) { "\($0)%" }
        Number("Harder above", "With more right notes or answers than this, the app gives you harder questions, harder music or a faster tempo. One setting for Automatic practice and for every training that shows it.", usual: first.practiceHigh, $settings.practiceHigh, settings.practiceLow + 2...100, spins: true) { "\($0)%" }
    }
}

/// How fast a scale or a rhythm gets, among the settings of the training and in Automatic practice.
struct Goal: Rowed {
    let subject: Subject
    @Stored var settings
    private let first = Settings.first

    var rows: some Part {
        if subject == .rhythm { Tempo(.goalRhythms, usual: first.rhythm.most, $settings.rhythm.most, settings.push.firstTempo...300) { "\($0) beats a minute" } } else {
            Number(.goalScales, usual: first.technique.most, $settings.technique.most, settings.technique.first...1200, step: 20, isTempo: true) { "\($0) notes a minute, sixteenths at \($0 / 4)" }
        }
    }
}

/// The slowest tempo to which the app goes by itself, among the settings of each training whose tempo it changes.
struct Slowest: Rowed {
    let subject: Subject
    @Stored var settings
    /// Not above the tempo at which all of it is done.
    private var most: Int {
        switch subject {
        case .rhythm: settings.rhythm.most; case .harmony: settings.harmony.most; case .leads: settings.leads.most; case .solo: settings.solo.most
        case .transposing: settings.transposing.most; case .technique: settings.technique.most / 4; case .fingers: settings.fingering.most; default: 200
        }
    }

    var rows: some Part {
        let all = $settings, usual = Settings.first[slowest: subject]
        Limit(Words.slowest.usual(usual == 0 ? "off" : nil), usual: usual == 0 ? nil : usual, on: Binding { all.wrappedValue[slowest: subject] > 0 } set: { all.wrappedValue[slowest: subject] = $0 ? min(most, max(60, usual)) : 0 },
              Binding { max(Climb.slowest, all.wrappedValue[slowest: subject]) } set: { all.wrappedValue[slowest: subject] = $0 }, Climb.slowest...max(Climb.slowest, most), step: 5, isTempo: true) { "\($0) beats a minute" }
    }
}

/// The first tempo and the steps by which it grows: the same in all trainings that get faster.
struct TempoRows: Rowed {
    @Stored var settings

    var rows: some Part {
        Section("A new exercise") {
            Tempo("First tempo", "The tempo of the first graded round. Slow pieces begin at their own tempo. Used in “Progressions”, “Scales and exercises”, “Rhythm” and “Learn a piece”. In 3/8, 6/8, 9/8 and 12/8: dotted quarter notes.",
                   usual: Settings.first.push.firstTempo, $settings.push.firstTempo, 20...min(settings.rhythm.most, settings.harmony.most)) { "\($0) quarter notes a minute" }
            Number("A new exercise after slower ones", "If your progressions were perfect only below the first tempo, a new one begins at this share of their tempo. So does an exercise of “Key of the day” after the same one in another key.", usual: Settings.first.push.known, $settings.push.known, 40...100, step: 5) { "\($0)% of their tempo" }
        }
        Section { Pushing(push: $settings.push) } header: { Text(Words.pushes.name) } footer: { Text(Pushing.about) }
    }
}

/// How an exercise begins. The round before it is chosen for each training; the first tempo is the same in all four.
struct FirstTime: Rowed {
    @Binding var settings: Settings
    let subject: Subject

    var rows: some Part {
        Section("Practice round") {
            let words = Words("Practice round before each exercise", "Each time an exercise begins, its first round is not graded. In free tempo you play it as you like and say when you are done.")
            Setting(words, also: PracticeRound.allCases.map(\.rawValue)) { VStack(alignment: .leading, spacing: 6) {
                Text(words.name)
                Explanation(about: words.about)
                Segments(words.name, PracticeRound.allCases, $settings[practice: subject]) { $0.rawValue }
            } }
            .padding(.vertical, 4)
        }
    }
}

/// The items of a training in the order in which they come in: dragged to another place, or put next.
struct OrderView: View {
    let course: Course
    @Binding var order: [String]
    @State private var search = ""

    #if !RULES
    var body: some View {
        PaperList {
            Section {
                ForEach(found(search), id: \.self) { item in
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
                    .spot(course.name(item))
                    // Among found ones a place says nothing.
                    .moveDisabled(!search.isEmpty)
                }
                .onMove { move($0, to: $1) }
            } footer: {
                Text("What is known or being learned stays so.")
            }
        }
        .environment(\.editMode, .constant(.active))
        .searchable(text: $search)
        .autocorrectionDisabled().textInputAutocapitalization(.never)
        .navigationTitle("Order")
        .toolbar {
            ResetButton(title: "Default order", loss: "Your own order is lost. Answers and progress stay.") { order = [] }.disabled(order.isEmpty)
        }
    }
    #endif

    /// Those whose name begins with what is typed, "Bb7" and "c#m" for B♭7 and C♯m.
    func found(_ search: String) -> [String] {
        func plain(_ text: String) -> String { text.replacing("♭", with: "b").replacing("♯", with: "#").replacing(" ", with: "") }
        let typed = plain(search)
        return typed.isEmpty ? course.path : course.path.filter { plain(course.name($0)).range(of: typed, options: [.anchored, .caseInsensitive]) != nil }
    }

    /// Before all that has not come in yet.
    func put(_ item: String) {
        var path = course.path.filter { $0 != item }
        path.insert(item, at: path.firstIndex { course[$0].stage == .waiting } ?? path.count)
        order = path
    }

    func move(_ from: IndexSet, to: Int) {
        var path = course.path
        path.move(fromOffsets: from, toOffset: to)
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

/// How new music goes on.
struct OnceEach: Rowed {
    @Binding var settings: Settings

    var rows: some Part {
        Toggle("Each passage only once", "On: the next one follows however it went. Off: one that was below \(settings.bars.first)% right the first time stays, in free tempo and in time in turn. The Skip button leaves it. The \(settings.bars.first)% are “Easier below”.", isOn: $settings.once).padding(.vertical, 6)
        When(!settings.once, "Each passage only once", "off") {
            Number("A passage that comes again is done from", "Once this much of it was right in time, the next one comes. 100%: once it was perfect.", usual: Settings.first.replayDone, $settings.replayDone, 50...100) { "\($0)% right" }.padding(.vertical, 6)
            Number("Tries in time, at most", "After this many the next one comes, however it went. The first time is one of them.", usual: Settings.first.replayMost, $settings.replayMost, 1...10) { $0 == 1 ? "1 try" : "\($0) tries" }.padding(.vertical, 6)
        }
    }
}

/// The drums of the styles, the same in Progressions, in Lead sheets and with the band of Playing with others.
struct Drums: Rowed {
    @Binding var settings: Settings

    var rows: some Part {
        Toggle(.drums, isOn: $settings.harmony.drums).padding(.vertical, 6)
        When(settings.harmony.drums, Words.drums.name) { Number(.drumming, usual: Settings.first.harmony.drumming, $settings.harmony.drumming, 10...100, step: 5) { "\($0)%" }.padding(.vertical, 6) }
    }
}

/// The styles that are chosen, with the page to choose them; `about`: what they do in a training.
struct StyleRows: Rowed {
    @Binding var chosen: Set<String>
    let about: String

    var rows: some Part {
        Section {
            Page("Styles", "Ways to accompany a song: ballad, rock, country, reggae, swing, blues, gospel, funk, bossa nova and others.", detail: chosen.isEmpty ? "None" : chosen.count == 1 ? Style.named[chosen.first!]?.name ?? "1 chosen" : "\(chosen.count) chosen", entries: { StylesPage.nodes }) { StylesPage(chosen: $chosen) }
        } footer: { Text(about) }
    }
}

/// Which styles, from easy to hard.
struct StylesPage: View {
    @Binding var chosen: Set<String>
    static var nodes: [Leaf] { Style.all.map { Leaf(Words($0.name, $0.details)) } }

    #if !RULES
    var body: some View {
        PaperList {
            ForEach(Style.Step.allCases, id: \.self) { step in
                Section(step.name) {
                    ForEach(Style.all.filter { $0.step == step }) { style in
                        Toggle(style.name, style.details, isOn: Binding { chosen.contains(style.id) } set: { _ in chosen.formSymmetricDifference([style.id]) }).padding(.vertical, 4).spot(style.name)
                    }
                }
            }
        }
        .font(.title3)
        .navigationTitle("Styles")
        .navigationBarTitleDisplayMode(.inline)
    }
    #endif
}

/// The beats counted off between two exercises.
struct Waits: Rowed {
    @Binding var settings: Settings
    static let about = "It is a time, in beats at 60 a minute: at 120 twice as many beats are counted, at 30 half as many."
    static func name(_ beats: Int) -> String { counted(beats, "beat") + (beats == 0 ? "" : " at 60") }

    var rows: some Part {
        Number("Wait before another key signature", "The count-off between two exercises when the key signature changes, to look ahead. \(Self.about) At 0 a short one of whole bars stays.",
               usual: Settings.first.gap, $settings.gap, 0...64, text: Self.name).padding(.vertical, 6)
        Number("Wait in the same key signature", "The count-off between two exercises in the same key. \(Self.about) At 0 they follow each other as one piece where metre and tempo stay the same.",
               usual: Settings.first.gapSame, $settings.gapSame, 0...64, text: Self.name).padding(.vertical, 6)
    }
}

/// Leaves what is worked at the moment, in every training; the session goes on with the next. "Too hard" and "Too easy" say why, and what comes goes by that (Levels.swift). In a check-up nobody has
/// to guess: there it is an answer.
struct LeaveButtons: View {
    /// The way on without a word on the level, between them.
    let middle: String?
    var hint = ""
    let action: (Level?) -> Void

    init(_ middle: String?, hint: String = "", action: @escaping (Level?) -> Void) { (self.middle, self.hint, self.action) = (middle, hint, action) }
    init(course: Course, isCheckUp: Bool, action: @escaping (Level?) -> Void) { self.init(!isCheckUp ? "Skip" : course.subject.isPlayed ? "I can’t play this" : "I don’t know", action: action) }

    #if !RULES
    var body: some View {
        // Large text in a narrow window: smaller, as they stand in one row.
        ViewThatFits(in: .horizontal) {
            row
            row.dynamicTypeSize(...DynamicTypeSize.accessibility1)
            row.dynamicTypeSize(...DynamicTypeSize.xLarge)
            row.dynamicTypeSize(...DynamicTypeSize.small)
        }
    }

    private var row: some View {
        HStack(spacing: 10) {
            button(Level.hard.rawValue, .hard)
            if let middle { button(middle, nil).accessibilityHint(hint) }
            button(Level.easy.rawValue, .easy)
        }
    }
    private func button(_ name: String, _ level: Level?) -> some View { Button(name) { action(level) }.buttonStyle(.tall).font(.title3).fixedSize() }
    #endif
}

/// Ends a round in free tempo, as the pedals and keys do that stand below it.
struct DoneButton: View {
    let title: String
    let keys: [Int], isPedal: Bool
    let action: () -> Void

    /// `isPedal`: it can be ended now, by the pedal too. Until then the button is grey, and says what it waits for.
    init(_ title: String = "Done", keys: [Int], isPedal: Bool = true, action: @escaping () -> Void) { (self.title, self.keys, self.isPedal, self.action) = (title, keys, isPedal, action) }

    #if !RULES
    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(title).font(.title3.bold())
                ZStack {
                    if !keys.isEmpty { Text("or \(Act.names(keys))").opacity(isPedal ? 1 : 0) }
                    Text(Self.waits).opacity(isPedal ? 0 : 1)
                }
                .font(.footnote)
            }
            .fixedSize().frame(minWidth: 130, minHeight: 44)
        }
        .buttonStyle(.main).disabled(!isPedal).accessibilityLabel(title).accessibilityHint(isPedal ? "" : Self.waits)
    }
    private static let waits = "after all notes"
    #endif
}

/// When a tempo is a limit that practice alone does not get past, and what comes then (Wall.swift).
struct WallRules: Rowed {
    @Stored var settings
    static let words = Words("Where a tempo stops", "When an exercise or a passage gets no faster although all is clean below, a trial of about a minute shows the place. Then you try another movement or other fingers there, and the piano decides.")

    var rows: some Part {
        let first = Wall.Rule(), rule = settings.wall
        Section {
            Toggle("Look for the place where it stops", "It holds for “Scales and exercises”, “Fingering”, “Learn a piece”, “Rhythm” and “Progressions”. The button “Where does it stop?” on the page of an exercise does the same at any time.", isOn: $settings.wall.isOn)
        }
        When(rule.isOn, "Look for the place where it stops") {
            Section {
                Number("Turns without a gain", "So many times with an exercise, one after the other, it got no faster. A turn is a day on which you play it, whether you play every day or twice a week.", usual: first.turns, $settings.wall.turns, 3...30) { "\($0) turns" }
                Number("A gain is at least", "How much faster than before it has to have been clean.", usual: first.gain, $settings.wall.gain, 1...20) { "\($0)%" }
                Number("At the same place on", "In so many of these turns it went wrong at the same place. A single slip does not show that.", usual: first.days, $settings.wall.days, 1...max(1, rule.turns), spins: true) { counted($0, "turn") }
                Number("Only mistakes near the limit", "What goes wrong slower than this does not count here.", usual: first.near, $settings.wall.near, 50...100, step: 5) { "from \($0)% of it" }
                Number("Clean below the limit", "Otherwise the exercise is not learned yet, and needs time.", usual: first.clean, $settings.wall.clean, 50...100, step: 5) { "\($0) of 100 times" }
                Number("Below the limit means", nil, usual: first.below, $settings.wall.below, 50...100, step: 5) { "up to \($0)% of it" }
                Number("Not when it is nearly done", nil, usual: first.share, $settings.wall.share, 50...100) { "from \($0)% of the goal" }
            } header: { Text("When a tempo is a limit") }
            Section("Finding the place, and changing something there") {
                Number("How fast the short groups are", "The groups of the trial, and the tempo that the place has to reach.", usual: first.trial, $settings.wall.trial, 100...150, step: 5) { "\($0)% of the limit" }
                Number("Your way and the new way begin at", nil, usual: first.slow, $settings.wall.slow, 30...100, step: 5) { "\($0)% of the limit" }
                Number("Each way at each of three tempos", nil, usual: first.again, $settings.wall.again, 1...10) { counted($0, "time") }
                Number("The whole exercise meanwhile", "It goes on every day, but no faster than this, so that you do not practise mistakes.", usual: first.cap, $settings.wall.cap, 50...100, step: 5) { "up to \($0)% of the limit" }
                Number("The place has to be clean on", "Then the whole exercise gets faster again.", usual: first.sure, $settings.wall.sure, 1...10) { counted($0, "day") }
                Number("Rest after changes that did not help", "So many of your turns are left out. If you play an exercise every day that is \(counted(rule.rest, "day")), if every third day \(counted(3 * rule.rest, "day")).", usual: first.rest, $settings.wall.rest, 1...60) { counted($0, "turn") }
            }
            Aside { SwiftUI.Section { ResetButton(title: "Default values", loss: "The numbers on this page go back to their first values.") { settings.wall = first } } }
        }
    }
}

/// Above the music, always in the same place: the tempo with what makes it slower and faster, and beside it the metronome or free tempo.
struct TimingBar: View {
    let engine: any HasTiming

    var body: some View {
        if let now = engine.timing {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { tempo(now); Spacer(minLength: 0); beat(now) }
                // In a narrow window.
                VStack(spacing: 6) { tempo(now); beat(now) }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.horizontal, 20).padding(.vertical, 6).frame(minHeight: 56)
            // In a break the lines that were played go up behind it.
            .background(Color.paper)
            .onAppear { engine.onSetting = { $0(&Store.shared.settings) } }
        }
    }

    /// In free tempo there is none to change; it keeps its place.
    private func tempo(_ now: Timing) -> some View {
        // As it is at this moment: a second press can come before the page is drawn again.
        Spinner("Tempo", Binding { engine.timing?.tempo ?? now.tempo } set: { engine.set(tempo: $0) }, Timing.range, isTempo: true) { "\($0) beats a minute" }
            .frame(minWidth: 220, idealWidth: 420, maxWidth: 480).disabled(now.isFree).opacity(now.isFree ? 0.35 : 1)
    }
    private func beat(_ now: Timing) -> some View {
        SwiftUI.Picker("Beat", selection: Binding { now.isFree } set: { engine.set(free: $0) }) {
            Text("Metronome").tag(false)
            Text("Free tempo").tag(true)
        }
        .pickerStyle(.segmented).frame(maxWidth: 300)
    }
}
