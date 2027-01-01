import Foundation

/// What a changed setting does to the exercise that stands open while the settings are changed.
enum Effect: Int, Comparable {
    /// Only shown or heard, or without a part in it. What comes after it is made anew. It is judged, heard or counted off by other rules.
    case none, next, rules
    /// Another one is necessary where this one is no longer among what is chosen; in any case.
    case choice, made
    static func < (a: Effect, b: Effect) -> Bool { a.rawValue < b.rawValue }

    private static func words(_ all: [(Effect, String)]) -> [String: Effect] { Dictionary(uniqueKeysWithValues: all.flatMap { effect, text in text.split(separator: " ").map { (String($0), effect) } }) }
    /// Of every training with a beat, as far as nothing else is said below. A new setting has its place here or below: tools/check-change.swift fails without.
    private static let all = words([
        (.rules, "metronome earMetronome countdown divides divideBelow divideLeast divideMost judgeTiming timing judgeLength length judgeRests judgeWrongKeys levels leastPlayed reach shortest longest legato staccatoMost staccatoLeast nextShare leastShare aloneShare mostEarly repeatLift longShare yellow mistakeBeats strict fermatas verdictEverywhere verdictIn"),
        (.rules, "options.look options.clickBars options.silentBars options.accompanied options.sings options.rhythmOnly options.dynamics options.melody options.pedal options.melodyLeast"),
        (.made, "options.hands options.transposes options.shift options.into keyCount keyRange"),
        (.next, "once replayDone replayMost gap gapSame countsFree push clean tries goalDays stuckTurns partTurns stuckDays options.shaded"),
        (.none, "options.hidesPlayed options.hideBeats countWait ahead autoAhead weakBeat betweenBeat showsBar cursor scroll showsTask scoresBars saysWhy rightColor offColor wrongColor noteColors lineSize staffSize waitForPedal pedal firstWait motion hidden homeOpen correctsScans"),
        (.none, "practiceLow practiceHigh practiceBlock practiceCheckUp practiceLength practiceWithout practiceWithoutAreas leavesAreas practiceNew practiceBreak practiceCard placeShare mostKeys plan.between plan.round plan.others plan.together plan.technique plan.pieces plan.reading plan.improvising plan.ear plan.theory plan.rhythm"),
        (.none, "pieces.over pieces.days pieces.growth pieces.rest pieces.restGrowth pieces.slowest pieces.right pieces.section pieces.overlap pieces.start pieces.bars pieces.longer pieces.step pieces.above"),
        (.none, "practiceBack errors readings leftButton rightButton alsoPedal alsoLeft alsoRight verdictNear otherBreak breakLength noticeSeconds noticeHolds"),
        // Without a part where nothing is played by chord symbols or heard first; the trainings that have it name it below.
        (.none, "exact playsBass listens showsNew"),
        // What notes, chords and theory ask without a beat: they look at the question itself.
        (.none, "autoNotes autoByEar autoTheory autoChords duration spacing low high keys count repeatCorrect showAnswer roots chords chordSpacing chordRepeat chordShowAnswer byFrequency frequentCount noteRule chordRule byEarRule heardRule theoryRule autoLow autoHigh autoCount showNew askMistaken mistakenWithin noteOrder byEarOrder theoryOrder chordOrder asksNotes autoFrequent autoChosen chordSource inversions otherBass otherWritings omissions rootless rootLowest chordHelp chordHelpAfter chordDuration"),
        (.none, "theory.begins theory.heardKeys theory.far theory.goesBack theory.place theory.kinds theory.met theory.chosen theory.keys theory.first theory.isFree theory.exact theory.bassLevel theory.chordLevel theory.tempo theory.spacing theory.repeats theory.shows theory.help theory.showNew theory.limited"),
        (.none, "rowKinds rowBars autoFinding findingRule findingOrder finding performRule performOrder performing"),
        (.none, "autoOthers othersRule othersOrder autoFingers fingerRule fingerOrder wall"),
        (.none, "autoTogether autoShift shiftRule shiftOrder autoSpare spareRule spareOrder spare.options handReach"),
    ])
    /// By ear what has a beat is heard once more by the new settings.
    private static func byEar(_ name: String) -> [(Effect, String)] {
        [(.rules, "first isFree exact bassLevel chordLevel tempo"), (.choice, "kinds chosen keys limited heardKeys far"), (.next, "begins goesBack"), (.none, "place met spacing repeats shows help showNew")]
            .map { act, names in (act, names.split(separator: " ").map { "\(name).\($0)" }.joined(separator: " ")) }
    }
    private static let own: [Subject: [String: Effect]] = [
        // Whether a row is still asked for has been seen to (EarTrainer.swift).
        .notes: words(byEar("heard") + [(.rules, "duration spacing")]),
        .byEar: words(byEar("byEar") + [(.made, "autoByEar"), (.next, "byEarOrder byEarRule")]),
        .shift: words(byEar("shifted") + [(.made, "autoShift"), (.next, "shiftOrder shiftRule")]),
        .keys: words([(.made, "autoKeys readsFree readsWhole tempo"), (.choice, "wholeMost grade sightKeys levelLow levelHigh autoGrades autoKeysChosen firstSteps reading.chosen reading.kinds reading.metres reading.marks reading.others"),
                      (.next, "perKey easyFirst fitsLevels weakHand gradeSigns keyOrder keyRule tempoStep slowest easySteps reading.byAmount handReach playing.asPrinted"), (.none, "strict")]),
        .technique: words([(.made, "autoTechnique technique.inPieces technique.isFree technique.pushes technique.changes technique.page technique.oneByOne technique.tempo technique.drill"),
                           (.choice, "technique.pieces technique.piecesFrom technique.materials technique.forms technique.patterns technique.leaps technique.reaches technique.keys technique.chosen"),
                           (.next, "technique.order technique.times technique.fingers technique.practice technique.first technique.most technique.slowest technique.varied technique.opens techniqueOrder techniqueRule"), (.rules, "technique.dynamics")]),
        .rhythm: words([(.made, "autoRhythm rhythm.bars rhythm.kind rhythm.on rhythm.hands rhythm.pair rhythm.ratio rhythm.switches rhythm.other rhythm.accompanied rhythm.tempo"),
                        (.choice, "rhythm.skills rhythm.metres rhythm.own rhythm.keys rhythm.chosen rhythm.against"), (.rules, "rhythm.share rhythm.split rhythm.judgesEvenness rhythm.swing"),
                        (.next, "listens rhythm.level rhythm.practice rhythm.most rhythm.slowest rhythm.step rhythm.varied rhythm.bending rhythmOrder rhythmRule"), (.none, "rhythm.timing fermatas")]),
        .harmony: words([(.made, "autoHarmony harmony.isFree harmony.rounds harmony.shown harmony.numbers harmony.pattern harmony.tempo harmony.chosenOwn"), (.choice, "harmony.progressions harmony.voicings harmony.keys chordSource harmony.chosen harmony.rhythms"),
                         (.rules, "playsBass exact harmony.drums harmony.drumming"), (.next, "harmony.own harmony.order listens harmony.practice harmony.most harmony.slowest harmony.step harmony.varied harmony.oneKey showsNew harmonyOrder harmonyRule"),
                         (.none, "harmony.timing strict fermatas")]),
        .others: words([(.made, "autoOthers others.step others.stage others.level others.share others.fixed others.partners others.keys others.style others.pieces others.tunes others.bars others.part"),
                        (.choice, "others.steps"), (.rules, "others.close others.loud others.clicks harmony.drums harmony.drumming"), (.next, "others.tries others.slowest leads.swings othersOrder othersRule"),
                        (.none, "others.voice others.breath others.cursor strict timing judgeTiming judgeLength length judgeRests judgeWrongKeys fermatas")]),
        // What was found and told of a passage stays (Fingerer.swift).
        .fingers: words([(.made, "autoFingers"), (.choice, "fingering.stages fingering.hands fingering.keys"),
                         (.next, "fingering.beats fingering.count fingering.opens fingering.share fingering.most fingering.slowest fingering.rounds fingering.first fingering.ahead fingering.loose fingering.groups fingering.hides fingerOrder fingerRule"),
                         (.none, "fingering.speed fingering.look fingering.wait fingering.reach fingering.tooWide")]),
        .leads: words([(.made, "autoLeads leads.tempo leads.showsNotes leads.accompaniment"), (.choice, "leads.ways leads.keys leads.tunes leads.styles leads.byLevel leads.levelLow leads.levelHigh leads.chosen leads.whole leads.rhythms"),
                       (.rules, "leads.tune playsBass exact"), (.next, "leads.order leads.swings listens leads.first leads.most leads.slowest leads.step showsNew leadsOrder leadsRule leads.oneKey harmony.own harmony.varied"),
                       (.none, "leads.timing strict fermatas")]),
        .transposing: words([(.made, "autoTransposing transposing.hands transposing.tempo transposing.fixed transposing.listens transposing.isFree"),
                             (.choice, "transposing.music transposing.far transposing.way transposing.signs transposing.chosen transposing.written transposing.played transposing.levelLow transposing.levelHigh"), (.rules, "playsBass exact"),
                             (.next, "transposing.perKey transposing.chords transposing.first transposing.most transposing.slowest transposing.step transposingOrder transposingRule"), (.none, "strict")]),
        // Its pages are drawn like those of Sight reading.
        .spare: words([(.made, "autoSpare spare.step spare.listens spare.isFree tempo"), (.choice, "spare.music spare.levelLow spare.levelHigh spare.reading spare.keys"),
                       (.next, "spare.beats spare.wrong spare.easier handReach spareOrder spareRule"), (.none, "strict fermatas")]),
        // The options of Pieces come as those of the exercise; tempo, hands and the way of a piece by itself are chosen where it is opened.
        .passages: words([(.made, "playing.shade"), (.choice, "pieces.apart playing.within playing.heart"), (.rules, "playing.isStrict"), (.next, "playing.practice playing.slowest playing.made playing.varied passageOrder passageRule"),
                          (.none, "playing.options playing.tempo playing.isFree playing.repeats playing.asPrinted playing.pushes playing.numbers")]),
        // Improvisation makes the key that stands open again by the new settings (Soloist.swift).
        .solo: words([(.made, "autoSolo solo.tempo"), (.choice, "solo.progressions solo.ways solo.keys solo.songs solo.songKeys chordSource solo.chosen"),
                      (.next, "solo.order solo.shows solo.listens solo.matches solo.frees solo.writes solo.along solo.rest solo.bars solo.chords solo.bass solo.swing solo.first solo.most solo.slowest solo.step solo.length solo.goal solo.always solo.notes solo.oneKey soloOrder soloRule"), (.none, "verdictEverywhere verdictIn fermatas")]),
    ]
    /// What holds only where the user chooses by hand; the automatic mode has its own.
    private static let byHand: Set = ["technique.inPieces", "technique.changes", "technique.page", "technique.tempo", "technique.drill", "technique.pushes", "technique.isFree", "rhythm.kind", "rhythm.on", "rhythm.hands", "rhythm.pair", "rhythm.ratio", "rhythm.switches",
                                      "rhythm.other", "rhythm.accompanied", "rhythm.tempo", "rhythm.level", "transposing.hands", "transposing.tempo", "others.step", "others.stage", "others.level", "others.share", "fingering.stages", "fingering.hands", "fingering.keys", "fingering.beats", "harmony.shown", "harmony.pattern", "harmony.tempo", "harmony.chosenOwn", "leads.tempo", "leads.showsNotes", "leads.accompaniment", "readsFree", "solo.tempo", "spare.step", "spare.levelLow", "spare.levelHigh"]

    static func of(_ path: String, in subject: Subject, isAutomatic: Bool) -> Effect { isAutomatic && byHand.contains(path) && path != "readsFree" ? .none : own[subject]?[path] ?? all[path] ?? .none }
    static func isKnown(_ path: String) -> Bool { all[path] != nil || own.values.contains { $0[path] != nil } }
}

extension Settings {
    /// Every setting by its name, those of a training by "rhythm.bars".
    var values: [(path: String, value: any Equatable)] {
        Mirror(reflecting: self).children.flatMap { child -> [(String, any Equatable)] in
            let name = child.label!
            guard ["options", "reading", "technique", "rhythm", "harmony", "leads", "transposing", "playing", "solo", "heard", "byEar", "shifted", "theory", "spare", "plan", "pieces", "others", "fingering"].contains(name) else { return [(name, child.value as! any Equatable)] }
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
