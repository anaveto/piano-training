import Foundation

/// What a changed setting does to the exercise that stands open while the settings are changed.
enum Act: Int, Comparable {
    /// Only shown or heard, or without a part in it. What comes after it is made anew. It is judged, heard or counted off by other rules.
    case none, next, rules
    /// Another one is necessary where this one is no longer among what is chosen; in any case.
    case choice, made
    static func < (a: Act, b: Act) -> Bool { a.rawValue < b.rawValue }

    private static func words(_ all: [(Act, String)]) -> [String: Act] { Dictionary(uniqueKeysWithValues: all.flatMap { act, text in text.split(separator: " ").map { (String($0), act) } }) }
    /// Of every training with a beat, as far as nothing else is said below. A new setting has its place here or below: tools/check-change.swift fails without.
    private static let all = words([
        (.rules, "metronome earMetronome countdown divides divideBelow divideLeast divideMost judgeTiming timing judgeLength length judgeRests judgeWrongKeys levels leastPlayed reach shortest longest legato staccatoMost staccatoLeast nextShare leastShare aloneShare mostEarly repeatLift longShare yellow mistakeBeats strict"),
        (.rules, "options.look options.clickBars options.silentBars options.accompanied options.sings options.rhythmOnly options.dynamics options.melody options.pedal options.melodyLeast"),
        (.made, "options.hands options.transposes options.shift"),
        (.next, "once replayDone replayMost gap gapSame push clean tries goalDays stuckTurns partTurns stuckDays options.shaded"),
        (.none, "options.hidesPlayed options.hideBeats countWait ahead autoAhead weakBeat betweenBeat showsBar cursor scroll showsTask scoresBars saysWhy rightColor offColor wrongColor noteColors lineSize staffSize waitForPedal pedal firstWait motion hidden homeOpen correctsScans"),
        (.none, "practiceLow practiceHigh practiceBlock practiceCheckUp practiceLength practiceWithout practiceWithoutAreas leavesAreas practiceNew practiceBreak practiceCard placeShare plan.between plan.round plan.technique plan.pieces plan.reading plan.improvising plan.ear plan.theory plan.rhythm"),
        (.none, "keyErrors techniqueErrors harmonyErrors soloErrors leadsErrors rhythmErrors passageErrors noteErrors byEarErrors theoryErrors chordErrors readings"),
        // What notes, chords and theory ask without a beat: they look at the question itself.
        (.none, "autoNotes autoByEar autoTheory autoChords duration spacing low high keys count repeatCorrect showAnswer roots chords chordSpacing chordRepeat chordShowAnswer byFrequency frequentCount noteRule chordRule byEarRule heardRule theoryRule autoLow autoHigh autoCount showNew askMistaken mistakenWithin noteOrder byEarOrder theoryOrder chordOrder asksNotes autoFrequent autoChosen chordSource inversions otherBass otherWritings omissions rootless rootLowest chordHelp chordHelpAfter chordDuration"),
        (.none, "theory.place theory.kinds theory.met theory.chosen theory.keys theory.first theory.isFree theory.exact theory.bassLevel theory.chordLevel theory.tempo theory.spacing theory.repeats theory.shows theory.help theory.showNew theory.limited"),
    ])
    /// By ear what has a beat is heard once more by the new settings.
    private static func byEar(_ name: String) -> [(Act, String)] {
        [(.rules, "first isFree exact bassLevel chordLevel tempo"), (.choice, "kinds chosen keys limited"), (.none, "place met spacing repeats shows help showNew")]
            .map { act, names in (act, names.split(separator: " ").map { "\(name).\($0)" }.joined(separator: " ")) }
    }
    private static let own: [Subject: [String: Act]] = [
        // Whether a row is still asked for has been seen to (EarTrainer.swift).
        .notes: words(byEar("heard") + [(.rules, "duration spacing")]),
        .byEar: words(byEar("byEar") + [(.made, "autoByEar"), (.next, "byEarOrder byEarRule")]),
        .keys: words([(.made, "autoKeys readsFree tempo"), (.choice, "grade sightKeys levelLow levelHigh autoGrades autoKeysChosen firstSteps reading.chosen reading.kinds reading.metres reading.marks"),
                      (.next, "perKey easyFirst fitsLevels weakHand gradeSigns keyOrder keyRule target margin tempoStep slowest easySteps reading.byAmount"), (.none, "strict")]),
        .technique: words([(.made, "autoTechnique technique.isFree technique.pushes technique.changes technique.page technique.oneByOne technique.tempo technique.drill"),
                           (.choice, "technique.materials technique.forms technique.patterns technique.leaps technique.reaches technique.keys technique.chosen"),
                           (.next, "technique.order technique.times technique.fingers technique.practice technique.first technique.most technique.varied technique.opens techniqueOrder techniqueRule"), (.rules, "technique.dynamics")]),
        .rhythm: words([(.made, "autoRhythm rhythm.bars rhythm.kind rhythm.on rhythm.hands rhythm.pair rhythm.ratio rhythm.switches rhythm.other rhythm.accompanied rhythm.tempo"),
                        (.choice, "rhythm.skills rhythm.metres rhythm.own rhythm.keys rhythm.chosen rhythm.against"), (.rules, "rhythm.share rhythm.split rhythm.judgesEvenness rhythm.swing"),
                        (.next, "rhythm.listens rhythm.practice rhythm.most rhythm.step rhythm.varied rhythmOrder rhythmRule rhythmTarget rhythmMargin"), (.none, "rhythm.timing rhythm.judgeLength")]),
        .harmony: words([(.made, "autoHarmony harmony.rounds harmony.shown harmony.pattern harmony.tempo harmony.chosenOwn"), (.choice, "harmony.progressions harmony.voicings harmony.keys harmony.source harmony.chosen"),
                         (.rules, "harmony.bass harmony.exact"), (.next, "harmony.own harmony.order harmony.listens harmony.practice harmony.most harmony.step harmony.varied harmony.showsNew harmonyOrder harmonyRule harmonyTarget harmonyMargin"),
                         (.none, "harmony.timing harmony.judgeLength strict")]),
        .leads: words([(.made, "autoLeads leads.tempo leads.showsNotes leads.accompaniment"), (.choice, "leads.ways leads.keys leads.tunes leads.styles leads.byLevel leads.levelLow leads.levelHigh leads.chosen"),
                       (.rules, "leads.tune leads.bass leads.exact"), (.next, "leads.order leads.swings leads.listens leads.first leads.most leads.step leads.showsNew leadsOrder leadsRule leadsTarget leadsMargin harmony.own harmony.varied"),
                       (.none, "leads.timing leads.judgeLength strict")]),
        // The options of Pieces come as those of the exercise; tempo, hands and the way of a piece by itself are chosen where it is opened.
        .passages: words([(.made, "playing.shade"), (.choice, "playing.apart playing.within playing.heart"), (.rules, "playing.isStrict"), (.next, "playing.practice playing.made playing.varied passageOrder passageRule"),
                          (.none, "playing.options playing.tempo playing.isFree playing.repeats playing.pushes playing.asPrinted playing.numbers")]),
        // Improvisation makes the key that stands open again by the new settings (Soloist.swift).
        .solo: words([(.made, "autoSolo solo.tempo"), (.choice, "solo.progressions solo.ways solo.keys solo.source solo.chosen"),
                      (.next, "solo.order solo.shows solo.listens solo.matches solo.frees solo.writes solo.along solo.rest solo.bars solo.chords solo.bass solo.swing solo.first solo.most solo.step soloOrder soloRule soloTarget soloMargin")]),
    ]
    /// What holds only where the user chooses by hand; the automatic mode has its own.
    private static let byHand: Set = ["technique.changes", "technique.page", "technique.tempo", "technique.drill", "technique.pushes", "technique.isFree", "rhythm.kind", "rhythm.on", "rhythm.hands", "rhythm.pair", "rhythm.ratio", "rhythm.switches",
                                      "rhythm.other", "rhythm.accompanied", "rhythm.tempo", "harmony.shown", "harmony.pattern", "harmony.tempo", "harmony.chosenOwn", "leads.tempo", "leads.showsNotes", "leads.accompaniment", "readsFree", "solo.tempo"]

    static func of(_ path: String, in subject: Subject, isAutomatic: Bool) -> Act { isAutomatic && byHand.contains(path) && path != "readsFree" ? .none : own[subject]?[path] ?? all[path] ?? .none }
    static func isKnown(_ path: String) -> Bool { all[path] != nil || own.values.contains { $0[path] != nil } }
}

extension Settings {
    /// Every setting by its name, those of a training by "rhythm.bars".
    var values: [(path: String, value: any Equatable)] {
        Mirror(reflecting: self).children.flatMap { child -> [(String, any Equatable)] in
            let name = child.label!
            guard ["options", "reading", "technique", "rhythm", "harmony", "leads", "playing", "solo", "heard", "byEar", "theory"].contains(name) else { return [(name, child.value as! any Equatable)] }
            return Mirror(reflecting: child.value).children.map { ("\(name).\($0.label!)", $0.value as! any Equatable) }
        }
    }

    /// The names of those that are not as they were.
    func changes(since old: Settings) -> [String] {
        func isSame<Value: Equatable>(_ a: Value, _ b: Any) -> Bool { a == b as? Value }
        return zip(values, old.values).compactMap { new, old in
            let value: any Equatable = new.value
            return isSame(value, old.value) ? nil : new.path
        }
    }
}
