import Testing

/// The text behind the info button: what stands on the page, what the app plays, and how much of it a check-up gives away.
@MainActor struct GuideTests {
    init() { begin() }

    /// `comesLate`: the right notes of a bar appear with the next bar. The app plays tune and bass.
    private func settings(comesLate: Bool = false) -> Settings {
        var own = Settings()
        (own.leads.tune, own.playsBass, own.scoresBars, own.harmony.numbers) = (true, true, comesLate, false)
        return own
    }
    private func row(_ head: String, _ subject: Subject, _ item: String, _ settings: Settings, _ facts: Guide.Facts = .init()) -> String? { Guide.of(subject, item, settings, facts)?.rows.first { $0.head == head }?.text }

    // MARK: Lead sheets

    /// A chord that is written out is not looked for: where the notes stand there, no bar is called empty and no note comes later.
    @Test(arguments: [("position", Harmony.Shown.notes, "The chord symbols and the notes: the app plays the tune. The chords are written out."),
                      ("position", .symbols, "The chord symbols over empty bars: the app plays the tune. Only the first chord is written out, to show where to begin. Each note appears when its time is over."),
                      ("roots", .notes, "The tune, with the chord symbols above it. The chords are written out."),
                      ("roots", .symbols, "The tune, with the chord symbols above it. Only the first note of the left hand is written out, to show where to begin. Each note appears when its time is over."),
                      ("walking", .notes, "The tune, with the chord symbols above it. The chords are written out. The bass line is written."),
                      ("fills", .notes, "The tune, with the chord symbols above it. The chords are written out. The fills are written out.")])
    func thePageOfALeadSheet(_ way: String, _ shown: Harmony.Shown, _ text: String) { #expect(row("On the page", .leads, way, settings(), .init(shown: shown)) == text) }

    /// Where the app plays no tune, the page names none.
    @Test func withoutTheTune() {
        var own = settings()
        own.leads.tune = false
        #expect(row("On the page", .leads, "position", own, .init(shown: .notes)) == "The chord symbols and the notes. The chords are written out.")
        #expect(row("On the page", .leads, "position", own) == "The chord symbols over empty bars. Only the first chord is written out, to show where to begin. Each note appears when its time is over.")
        #expect(row("What the app plays", .leads, "position", own) == "Only the metronome.")
        #expect(row("What the app plays", .leads, "position", settings())?.hasPrefix("The tune. You accompany it, as you would a singer.") == true)
        #expect(row("What the app plays", .leads, "spread", settings())?.hasPrefix("The tune, and the bass note of each chord. You accompany it") == true, "a chord without its root")
    }

    // MARK: Progressions

    /// "it must be communicated clearly": with close chords the page says that the first one stands on its root, or where it is told that it does not. A bass note alone has no such choice.
    @Test(arguments: [("close", Harmony.Shown.notes, "The notes, with the chord symbols above them."),
                      ("close", .symbols, "Chord symbols over empty bars. Only the first chord is written out, to show where to begin. The first chord of an exercise stands on its root, E G B for Em, whatever was played before. Where it is to begin on another of its notes, that stands under its symbol: “right hand from B up” is B E G. Each note appears when its time is over."),
                      ("root", .symbols, "Chord symbols over empty bars. The first note is written out, to show where to begin. Each note appears when its time is over."),
                      ("close", .numerals, "The chords as Roman numerals over empty bars. Only the first chord is written out, to show where to begin. The first chord of an exercise stands on its root, E G B for Em, whatever was played before. Where it is to begin on another of its notes, that stands under its symbol: “right hand from B up” is B E G. Each note appears when its time is over.")])
    func thePageOfAProgression(_ voicing: String, _ shown: Harmony.Shown, _ text: String) { #expect(row("On the page", .harmony, "I-V-vi-IV:\(voicing)", settings(), .init(shown: shown)) == text) }

    @Test func theChordsAsNumbers() {
        var own = settings(comesLate: true)
        own.harmony.numbers = true
        #expect(row("On the page", .harmony, "I-V-vi-IV:close", own, .init(shown: .numerals)) == "The chords as numbers over empty bars. Only the first chord is written out, to show where to begin. The first chord of an exercise stands on its root, E G B for Em, whatever was played before. Where it is to begin on another of its notes, that stands under its symbol: “right hand from B up” is B E G. The right notes of a bar appear when the next one begins.")
    }

    // MARK: A practice round, and a check-up

    /// Nothing counts in it: what counts and how it goes on are left out.
    @Test func aPracticeRoundSaysThatItIsOne() throws {
        let heads = try #require(Guide.of(.leads, "position", settings(), .init(isPractice: true))).rows.map(\.head)
        #expect(heads.first == "Practice round" && heads.contains("On the page") && !heads.contains("What counts") && !heads.contains("How it goes on"))
    }

    /// The page and what counts are told, and no word is explained: that would answer a question.
    @Test func aCheckUpExplainsNothing() throws {
        let open = try #require(Guide.of(.leads, "position", settings())), asked = try #require(Guide.of(.leads, "position", settings(), .init(isCheckUp: true)))
        #expect(open.rows.contains { $0.head == "Chord symbols" } && !open.words.isEmpty)
        #expect(asked.rows.map(\.head) == ["On the page", "What to play", "Where the bass note lies", "What the app plays", "What counts", "In a check-up"] && asked.words.isEmpty)
    }

    /// An exercise that is not there, or nothing at all, has no text.
    @Test(arguments: [(Subject.leads, "upside-down"), (.harmony, "I-V-vi-IV"), (.harmony, "I-V-vi-IV:upside-down"), (.harmony, "")]) func anUnknownExerciseHasNone(_ subject: Subject, _ item: String) { #expect(Guide.of(subject, item, settings()) == nil) }
}
