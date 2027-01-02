import Foundation
import SwiftUI
import Testing

/// Each row of the settings changes what its name says, and nothing beside it.
@MainActor struct SettingsRowsTests {
    init() { begin() }

    nonisolated static let trainings: [Change] = [
        Change.on("Notes and chords by ear", lines: """
            Automatic | off | autoNotes
            Length of each note | 0.5 | duration
            Silence after each note | 0.4 | spacing
            Play the answer | off | repeatCorrect
            Play the answer when incorrect | on | showAnswer
            Known after | 9 | noteRule
            Notes in a row, at most | 5 | autoCount
            Introduce a new note by itself | off | showNew
            After a miss, also ask the note that was played | off | askMistaken
            Asked after | 5 | mistakenWithin
            """),
        Change.on("Notes and chords by ear", after: "Automatic = off", lines: "What is asked | Intervals, chords and more | asksNotes"),
        Change.on("Notes and chords by ear › Intervals, chords and more", lines: """
            Tempo | 120 | heard.tempo
            Pause between questions | 1.5 | heard.spacing
            Free tempo | off | heard.isFree
            Play the answer | on | heard.repeats
            Play the answer when incorrect | on | heard.shows
            Known after | 6 | heardRule
            Show the first note | Always | heard.first
            Introduce something new | off | heard.showNew
            The octave has to be right | on | heard.exact
            Loudness of the bass notes | 80 | heard.bassLevel
            Loudness of the chords above | 50 | heard.chordLevel
            """),
        Change.on("Notes and chords by ear › Intervals, chords and more", after: "Free tempo = off", lines: "Metronome by ear | on | earMetronome"),
        Change.on("Playing by ear", lines: """
            Automatic | off | autoByEar
            Free tempo | off | byEar.isFree
            Show the first note | Never | byEar.first
            The octave has to be right | on | byEar.exact
            Tempo | 120 | byEar.tempo
            Known after | 6 | byEarRule
            Easier below | 70 | practiceLow
            Harder above | 95 | practiceHigh
            """),
        Change.on("Chord notation", lines: """
            Automatic | off | autoChords
            Pause between questions | 2 | chordSpacing
            Play the answer | on | chordRepeat
            Show answer when incorrect | on | chordShowAnswer
            Known after | 5 | chordRule
            Most frequent in | Jazz | chordSource
            Most frequent chords | 50 | autoFrequent
            Inversions, as C/E | off | inversions
            Other bass notes, as C/D | off | otherBass
            Only chosen chords | on | autoChosen
            Other ways of writing, as CΔ for Cmaj7 | 50 | otherWritings
            Show the notes of a new chord | off | chordHelp
            Show them after | 8 | chordHelpAfter
            Length of the chord sound | 1 | chordDuration
            The fifth may be missing | off | omissions
            The root may be missing | on | rootless
            The root has to be the lowest note | on | rootLowest
            """),
        Change.on("Chord notation", after: "Automatic = off", lines: "Chords from | Most frequent | byFrequency"),
        Change.on("Keys, intervals, analysis", lines: """
            Automatic | off | autoTheory
            Tempo | 120 | theory.tempo
            Pause between questions | 1.5 | theory.spacing
            Play the answer | off | theory.repeats
            Show answer when incorrect | on | theory.shows
            Known after | 6 | theoryRule
            Introduce something new | on | theory.showNew
            The octave has to be right | on | theory.exact
            Show the notes after | 3 | theory.help
            """),
        Change.on("Rapid fire by ear", lines: """
            Length of the question | 0.3 | rapid
            Time to answer | 1.5 | rapid
            Length of a round | 8 | rapid
            Known after | 6 | rapidRule
            """),
        Change.on("Finding mistakes", lines: """
            Automatic | off | autoFinding
            Tempo | 120 | finding
            Pause between questions | 2.5 | finding
            Known after | 6 | findingRule
            Show something new first | off | finding
            Time to play it right | 6 | finding
            Sight reading | off | finding
            Learn a piece | on | finding
            Performing | on | finding
            Days | 3 | finding
            Mistakes at most | 5 | finding
            """),
        Change.on("Sight reading", lines: """
            Automatic | off | autoKeys
            Extracts or whole pieces | Whole pieces | readsWhole
            Longest whole piece | 5 | wholeMost
            Free tempo | Free tempo | readsFree
            Tempo | 90 | tempo
            Exercises per key | 5 | perKey
            Each passage only once | on | once
            A passage that comes again is done from | 90 | replayDone
            Tries in time, at most | 6 | replayMost
            Bars disappear as they begin | on | options.hidesPlayed
            Look at each exercise before it begins | 10 | options.look
            Bars without the metronome | 2 | options.silentBars
            Hands | Right | options.hands
            App plays the other hand | on | options.accompanied
            App plays the singer's part | on | options.sings
            Rhythm only: any key counts | on | options.rhythmOnly
            Transpose at sight | on | options.transposes
            Dynamics | Counts | options.dynamics
            Signs where the music has none | 80 | options.shaded
            Melody louder | Shown | options.melody
            Right pedal | Counts | options.pedal
            Bach exercises: tempo change | 10 | tempoStep
            Slowest tempo | 40 | slowest
            Weaker hand alone | off | weakHand
            Levels follow your own results | off | fitsLevels
            Begin with first steps: one hand, five notes | off | firstSteps
            Next level of the book after | 5 | gradeSigns
            Bach exercises: fewest notes first | off | easyFirst
            Only chosen keys | on | autoKeysChosen
            Known after | 6 | keyRule
            """),
        Change.on("Sight reading", after: "Automatic = off", lines: "Level to read | 3.0 to 5.0 | levelLow levelHigh"),
        Change.on("Sight reading", after: "Bars disappear as they begin = on", lines: "Bars disappear earlier by | 2 | options.hideBeats"),
        Change.on("Sight reading", after: "Bars without the metronome = 2", lines: "Bars with the metronome | 4 | options.clickBars"),
        Change.on("Sight reading", after: "Transpose at sight = on", lines: "Transpose by | -3 | options.shift"),
        Change.on("Sight reading", after: "Melody louder = Shown", lines: "Louder by at least | 9 | options.melodyLeast"),
        Change.on("Performing", lines: """
            On the home screen | off | performing
            Automatic practice begins with it | on | performing
            A piece is in work for | 30 | performing
            A weak bar becomes a place to begin after | 5 | performing
            A stop is longer than | 3 | performing
            At a fermata, a rest or the end of a section | 8 | performing
            Going back or leaving out: from | 5 | performing
            Most of the notes: from | 80 | performing
            The tempo held up to | 30 | performing
            The take is over after | 5 | performing
            A step is done after | 5 | performRule
            It opens the next one after | 2 | performRule
            Back after | 7 | performRule
            Longer each time | 3 | performRule
            In Automatic practice the result stands for | 20 | performing
            Easier than what you read by | 1 | performing
            Bars, at least | 4 | performing
            Bars, at most | 24 | performing
            Something happens | 3 | performing
            The page goes dark | off | performing
            Somebody coughs | off | performing
            The page is dark for | 10 | performing
            The next bar has to come within | 1 | performing
            Places in a piece, about | 10 | performing
            Places in one turn | 6 | performing
            Of them have to go well | 2 | performing
            Begun within | 8 | performing
            Then without a stop | 4 | performing
            Pieces at first | 3 | performing
            Pieces later | 6 | performing
            Minutes at first, at least | 10 | performing
            Minutes later, at least | 40 | performing
            A recital, at least | 30 | performing
            In a hall somebody coughs about every | 60 | performing
            Loudness of the hall | 30 | performing
            """),
        Change.on("Learn a piece", lines: """
            Fix clear reading errors automatically | off | correctsScans
            Beat | Free tempo | playing.isFree
            Tempo | 80 | playing.tempo
            How often | Again and again | playing.repeats
            How often | Get faster when perfect | playing.pushes
            Repeats as printed | off | playing.asPrinted
            Put away above | 90 | pieces.over
            Put away for | 14 | pieces.days
            Each further time longer by | 3 | pieces.growth
            Other pieces between two cycles | 2 | pieces.rest
            After each cycle more by | 1 | pieces.restGrowth
            Bars of a section | 8 | pieces.section
            More before and after a section | 100 | pieces.overlap
            A section begins at | 80 | pieces.start
            The whole with the metronome, slowest | 70 | pieces.slowest
            Right in the first reading, at least | 60 | pieces.right
            Easier after one that was too hard, by | 1.0 | pieces.step
            Harder to play than to read, at most by | 1.0 | pieces.above
            Bars of a new piece, at most | 24 | pieces.bars
            When no short one is left | 200 | pieces.longer
            Hands apart at first | on | pieces.apart
            New from Sight reading, a day | 3 | playing.made
            Done passages in another rhythm | 20 | playing.varied
            By heart | off | playing.heart
            At the end within the piece | off | playing.within
            Slowest tempo | 40 | playing.slowest
            Dynamics | Counts | playing.options
            Bar numbers | Every bar | playing.numbers
            Loudness | Growing | playing.shade
            Evenness | off | playing.isStrict
            By heart: all notes hidden on | 6 | passageRule
            Back after | 4 | passageRule
            """),
        Change.on("Progressions", lines: """
            Automatic | off | autoHarmony
            Only what is chosen | on | harmony.chosen
            Free tempo | off | harmony.isFree
            Rounds of a short progression | 4 | harmony.rounds
            Listen first | on | listens
            Most frequent in | Songs | chordSource
            Show the notes of new exercises | on | showsNew
            Harder forms of what goes well | 30 | harmony.varied
            The octave has to be right | on | exact
            Numbers instead of numerals | on | harmony.numbers
            Known after | 6 | harmonyRule
            """),
        Change.on("Progressions", after: "Free tempo = off", lines: """
            App plays the bass | off | playsBass
            App plays the drums | off | harmony.drums
            Loudness of the drums | 40 | harmony.drumming
            Fastest | 180 | harmony.most
            Slowest tempo | 40 | harmony.slowest
            Tempo change | 10 | harmony.step
            Timing | 150 | harmony.timing
            """),
        Change.on("Progressions", after: "Automatic = off", lines: """
            What is on the page | Notes | harmony.shown
            Rhythm of the chords | Broken | harmony.pattern
            From key to key | Random | harmony.order
            """),
        Change.on("Progressions", after: "Automatic = off", "Free tempo = off", lines: "Tempo | 100 | harmony.tempo"),
        Change.on("Improvisation", lines: """
            Automatic | off | autoSolo
            Only what is chosen | on | solo.chosen
            Listen first | off | solo.listens
            Copy the line | 2 | solo.matches
            App plays the line along | off | solo.along
            The line is on a staff | on | solo.writes
            Then your own line | 3 | solo.frees
            A silence is a gap from | 5 | solo.rest
            Trading fours in each key | 32 | solo.bars
            Show the notes that fit | off | solo.shows
            App plays the chords | off | solo.chords
            App plays the bass | off | solo.bass
            Swing | 60 | solo.swing
            Most frequent in | Jazz | chordSource
            Tempo at the very start | 60 | solo.first
            Fastest | 180 | solo.most
            Slowest tempo | 40 | solo.slowest
            Tempo change | 10 | solo.step
            Known after | 6 | soloRule
            """),
        Change.on("Improvisation", after: "Automatic = off", lines: """
            From key to key | Fifths | solo.order
            Tempo | 100 | solo.tempo
            """),
        Change.on("Lead sheets", lines: """
            App plays the drums | off | harmony.drums
            Loudness of the drums | 40 | harmony.drumming
            Automatic | off | autoLeads
            Only what is chosen | on | leads.chosen
            App plays the tune | off | leads.tune
            App plays the bass | off | playsBass
            Listen first | on | listens
            Tempo at the very start | 50 | leads.first
            Fastest | 140 | leads.most
            Slowest tempo | 40 | leads.slowest
            Tempo change | 10 | leads.step
            Show the notes of new exercises | on | showsNew
            Timing | 150 | leads.timing
            The octave has to be right | on | exact
            Known after | 6 | leadsRule
            """),
        Change.on("Lead sheets", after: "Automatic = off", lines: """
            Only tunes of some levels | on | leads.byLevel
            Show the notes of the chords | on | leads.showsNotes
            From key to key | Random | leads.order
            Tempo | 100 | leads.tempo
            """),
        Change.on("Transposing at sight", lines: """
            Automatic | off | autoTransposing
            Only what is chosen | on | transposing.chosen
            Exercises per key and distance | 4 | transposing.perKey
            Tempo at the very start | 50 | transposing.first
            Fastest | 140 | transposing.most
            Slowest tempo | 40 | transposing.slowest
            Tempo change | 10 | transposing.step
            Known after | 6 | transposingRule
            """),
        Change.on("Transposing at sight", after: "Automatic = off", lines: """
            Hands | Right alone | transposing.hands
            Tempo | 100 | transposing.tempo
            """),
        Change.on("Transposing at sight › Music and distances", lines: """
            Five fingers | off | transposing.music
            Minor third | off | transposing.far
            Up or down | Up | transposing.way
            Sharps or flats, at most | 3 | transposing.signs
            """),
        Change.on("Rhythm", lines: """
            Automatic | off | autoRhythm
            Only what is chosen | on | rhythm.chosen
            Swing | 60 | rhythm.swing
            Bars of an exercise | 8 | rhythm.bars
            Listen first | on | listens
            Goal tempo for rhythms | 140 | rhythm.most
            Slowest tempo | 40 | rhythm.slowest
            Tempo change in the check-up | 10 | rhythm.step
            Harder forms of what goes well | 30 | rhythm.varied
            Timing | 100 | rhythm.timing
            Timing of fast notes | 40 | rhythm.share
            Evenness | off | rhythm.judgesEvenness
            The right hand's keys begin at | C3 | rhythm.split
            Known after | 6 | rhythmRule
            """),
        Change.on("Rhythm", after: "Automatic = off", lines: """
            Exercise | Echo | rhythm.kind
            Hands | Both | rhythm.hands
            Played on | Scales | rhythm.on
            App plays the other hand | on | rhythm.accompanied
            Tempo | 100 | rhythm.tempo
            """),
        Change.on("Rhythm", after: "Automatic = off", "Played on = In real pieces", lines: """
            How hard | 5 | rhythm.level
            Hands | Left | rhythm.hands
            """),
        Change.on("Rhythm", after: "Automatic = off", "Exercise = Polyrhythm", lines: """
            Right hand | 5 | rhythm.ratio
            Left hand | 4 | rhythm.ratio
            Together in | 2 beats | rhythm.ratio
            In turns with another one | on | rhythm.switches
            Hands | Left | rhythm.pair
            """),
        Change.on("Rhythm", after: "Automatic = off", "Exercise = Polyrhythm", "In turns with another one = on", lines: """
            Its right hand | 5 | rhythm.other
            Its left hand | 5 | rhythm.other
            """),
        Change.on("Fingering", lines: """
            Automatic | off | autoFingers
            Passages of each stage | 10 | fingering.count
            The next stage opens after | 5 | fingering.opens
            Done at | 80 | fingering.share
            But no faster than | 120 | fingering.most
            Slowest tempo | 40 | fingering.slowest
            A passage comes back without numbers | off | fingering.hides
            Tempos at which both ways are played | 5 | fingering.rounds
            The slowest of them | 40 | fingering.first
            One way is better when it was clean | 3 | fingering.ahead
            Also a way without stretching | off | fingering.loose
            Time to look before each round | 4 | fingering.look
            Runs in groups from | 20 | fingering.groups
            Wait before the next passage | 5 | fingering.wait
            Known after | 6 | fingerRule
            """),
        Change.on("Fingering", after: "Automatic = off", lines: """
            Hands | Right | fingering.hands
            Tempo | 100 | fingering.beats
            """),
        Change.on("Playing with others", lines: """
            Automatic | off | autoOthers
            Style of the band | Rock | others.style
            Length | 8 bars | others.bars
            Your part | The tune | others.part
            The other part on the page | off | others.voice
            Sign for the breath | off | others.breath
            Mark the place | on | others.cursor
            Metronome while you play | on | others.clicks
            App plays the drums | off | harmony.drums
            Loudness of the drums | 40 | harmony.drumming
            Tempo | 90 | others.fixed
            Slowest tempo | 40 | others.slowest
            The same music again, at most | 5 | others.tries
            Distance allowed | 120 | others.close
            Loudness of the other part | 80 | others.loud
            Balance | off | others.steps
            Known after | 6 | othersRule
            """),
        Change.on("Playing with others", after: "Automatic = off", lines: """
            What you practise | With a band | others.step
            Stage | 2 | others.stage
            How hard the music is | Level 4 | others.level
            Tempo | 100 | others.share
            """),
        Change.on("Scales and exercises", lines: """
            Automatic | off | autoTechnique
            Only what is chosen | on | technique.chosen
            Dynamics | Counts | technique.dynamics
            Finger numbers | None | technique.fingers
            Leaps: hide the next note | on | technique.oneByOne
            The check-up begins at | 100 | technique.first
            Goal tempo for scales | 520 | technique.most
            Slowest tempo | 40 | technique.slowest
            Wider leaps come when these are clean at | 70 | technique.opens
            Done ones that come back in another way | 30 | technique.varied
            Real pieces after an exercise | off | technique.pieces
            Real pieces come from | 80 | technique.piecesFrom
            Back after | 5 | techniqueRule
            Longer each time | 3 | techniqueRule
            """),
        Change.on("Scales and exercises", after: "Automatic = off", lines: """
            From key to key | Random | technique.order
            What is on the page | The chord symbol or name | technique.page
            Hands | Right | technique.drill
            Another loudness each time | on | technique.changes
            Tempo | 100 | technique.tempo
            Free tempo | on | technique.isFree
            Get faster when perfect | on | technique.pushes
            """),
        Change.on("Scales and exercises", after: "Automatic = off", "Free tempo = on", lines: "Times in each key | 3 | technique.times"),
    ].flatMap { $0 }

    nonisolated static let shared: [Change] = [
        Change.on("", lines: """
            Animations | 0.5 | motion
            Rows under “Most errors” | 8 | errors
            """),
        Change.on("Strictness", lines: """
            Timing | 150 | timing
            Timing | off | judgeTiming
            Note length | 140 | length
            Note length | off | judgeLength
            Rests | off | judgeRests
            Wrong keys | off | judgeWrongKeys
            Early or late, at most | 200 | reach
            Yellow counts | 100 | yellow
            One mistake, not two, within | 2,5 | mistakeBeats
            Too short: next to shorter notes | 30 | nextShare
            Too short: enough up to one beat | 70 | leastShare
            Too short: always under | 30 | aloneShare
            Too short: always when let go earlier than | 1000 | mostEarly
            Too short: before the same key again | 300 | repeatLift
            Too long: fast notes | 500 | shortest
            Too long: slow notes | 400 | longest
            Too long: always when held longer by | 40 | longShare
            Legato: leeway | 60 | legato
            Staccato: held for at most | 50 | staccatoMost
            Staccato: always right up to | 100 | staccatoLeast
            Uneven notes | 20 | strict
            In any case on the beat up to | 40 | strict
            An exercise counts from | 50 | leastPlayed
            An exercise above the target counts as | 3 | easySteps
            """),
        Change.on("Count-off and metronome", lines: """
            Metronome | off | metronome
            Metronome by ear | on | earMetronome
            Count before the start | 8 | countdown
            Wait before the count | 1 | countWait
            Count before free tempo | on | countsFree
            Beats after the first of a bar | 40 | weakBeat
            Fermatas: the beat waits | off | fermatas
            Ticks between slow beats | off | divides
            Ticks between beats below | 80 | divideBelow
            Ticks a minute, at least | 100 | divideLeast
            Ticks a minute, at most | 200 | divideMost
            Loudness of these ticks | 40 | betweenBeat
            Each passage only once | on | once
            A passage that comes again is done from | 94 | replayDone
            Tries in time, at most | 5 | replayMost
            Wait before another key signature | 12 | gap
            Wait in the same key signature | 0 | gapSame
            """),
        Change.on("Tempo and practice round", lines: """
            First tempo | 50 | push
            A new exercise after slower ones | 60 | push
            The next day begins at | 70 | push
            Faster until the first mistake by | 30 | push
            After one day with a mistake by | 15 | push
            After more such days by | 3 | push
            Perfect times before it rests | 2 | push
            Longest time for one exercise | 20 | push
            """),
        Change.on("Loudness signs", lines: """
            ppp | 20 | levels
            mf | 70 | levels
            fff | 120 | levels
            """),
        Change.on("Sheet music and colors", lines: """
            Note colors | off | noteColors
            Say why a note is yellow or red | off | saysWhy
            Cursor that moves with the music | off | showsBar
            Cursor moves | Bar by bar | cursor
            Scroll to the next line | 0.5 | scroll
            Colors for a whole bar, when the next one begins | off | scoresBars
            What to play, in a line above the music | off | showsTask
            Size of the music | 70 | lineSize
            Exercises ready, automatic mode | 6 | autoAhead
            Exercises ready, chosen keys | 6 | ahead
            """),
        Change.on("Questions", lines: """
            Wait before the first question | 2 | firstWait
            Size of the staff | 150 | staffSize
            """),
        Change.on("Pedals", lines: "Wait for the pedal to start | off | waitForPedal"),
        Change.on("Breaks and messages", lines: """
            Suggests a break after | 45 | otherBreak
            Time without practice that is a break | 10 | breakLength
            Messages wait for you | on | noticeHolds
            A message stands for | 12 | noticeSeconds
            """),
        Change.on("Your own verdict first", lines: """
            Rhythm | on | verdictIn
            A mistake counts as found when you mark | The bar | verdictNear
            """),
        Change.on("Home screen and daily targets", lines: "Rhythm | off | hidden"),
        Change.on("Automatic practice › Where a tempo stops", lines: """
            Look for the place where it stops | off | wall
            Turns without a gain | 10 | wall
            A gain is at least | 5 | wall
            At the same place on | 3 | wall
            Only mistakes near the limit | 80 | wall
            Clean below the limit | 90 | wall
            Below the limit means | 75 | wall
            Not when it is nearly done | 90 | wall
            How fast the short groups are | 125 | wall
            Your way and the new way begin at | 70 | wall
            Each way at each of three tempos | 5 | wall
            The whole exercise meanwhile | 75 | wall
            The place has to be clean on | 3 | wall
            Rest after changes that did not help | 7 | wall
            """),
        Change.on("Automatic practice", lines: """
            Rhythm | off | practiceWithout
            Easier below | 75 | practiceLow
            Harder above | 95 | practiceHigh
            Progressions and Improvisation: one exercise on a day, at most | 5 | tries
            Goal tempo for scales | 520 | technique.most
            Goal tempo for rhythms | 140 | rhythm.most
            Done when perfect on | 5 | goalDays
            The hard spot alone after | 4 | partTurns
            Put aside after | 7 | stuckTurns
            Put aside for | 6 | stuckDays
            A session takes about | 10 | practiceBlock
            Other fields between two sessions of one | 1 | plan.between
            Questions in a row | 20 | plan.round
            Octaves, leaps and the like come after | 10 | plan.others
            Shorter notes once the rest is as fast | 90 | plan.together
            New areas a day in each training | 0 | practiceNew
            What you know comes back for at most | 30 | practiceBack
            What comes next is announced for | 8 | practiceCard
            Suggests a break after | 45 | practiceBreak
            A session ends after | 60 | practiceLength
            A check-up takes at most | 6 | practiceCheckUp
            Check-up: harder from | 90 | placeShare
            Check-up of “Scales and exercises”: faster from | 90 | clean
            """),
    ].flatMap { $0 }

    /// The share of each field of Automatic practice, beside the switch of the training of that name.
    @Test(arguments: [("Technique", "plan.technique"), ("Pieces", "plan.pieces"), ("Reading", "plan.reading"), ("Improvising", "plan.improvising"), ("Listening", "plan.ear"), ("Theory", "plan.theory"), ("Rhythm", "plan.rhythm")])
    func eachFieldHasItsShare(_ name: String, _ path: String) throws {
        let menu = OpenMenu(), before = Store.shared.settings
        try menu.set(name, "50", "Automatic practice", in: "Shares of the time")
        #expect(Store.shared.settings.changes(since: before) == [path])
    }

    /// What is typed means what stands there: 1.0 of a level is kept as ten tenths.
    @Test func partsOfALevelAreTypedAsTheyStandThere() throws {
        let menu = OpenMenu()
        try menu.set("Easier after one that was too hard, by", "1.0", "Learn a piece")
        try menu.set("Harder to play than to read, at most by", "1.5", "Learn a piece")
        #expect(Store.shared.settings.pieces.step == 10 && Store.shared.settings.pieces.above == 15)
    }

    @Test(arguments: trainings + shared) func eachChangesItsOwn(_ own: Change) throws {
        // The two settings of whole pieces stand there only where the app has some.
        if own.paths.contains(where: ["readsWhole", "wholeMost"].contains) { Library.given = try WholePiecesTests.library([.init()]) }
        let menu = OpenMenu()
        for step in own.before { try menu.set(step.name, step.said, own.page) }
        let before = Store.shared.settings
        try menu.set(own.name, own.said, own.page)
        #expect(Store.shared.settings.changes(since: before) == own.paths)
    }
}
