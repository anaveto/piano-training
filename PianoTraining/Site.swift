import Foundation

/// A site that opens on a page of the app, with the piano and the pedals (SiteView.swift). Another one is a case here, with an act for each button that a pedal presses on it (`Act`).
enum Site: String, CaseIterable {
    case factory, marvel

    var name: String { switch self { case .factory: "Sight Reading Factory"; case .marvel: "Piano Marvel" } }
    /// Where it opens. Signed out, it asks for the account first.
    var page: URL { switch self { case .factory: URL(string: "https://www.sightreadingfactory.com/sight-reading")!; case .marvel: URL(string: "https://pianomarvel.com/en/nextgen/dashboard")! } }
    /// The site, and all that ends in this name, may hear through the microphone.
    var host: String { switch self { case .factory: "sightreadingfactory.com"; case .marvel: "pianomarvel.com" } }
    /// What the browser calls itself behind the system's own words. Piano Marvel asks for a piano only in Chrome, Edge, Opera and Firefox; what it asks for, the page has.
    var browser: String? { switch self { case .factory: nil; case .marvel: "Chrome/143.0.0.0 Safari/605.1.15" } }

    /// `called`: all that it may be called, in small letters and from the first to the last: other buttons have these words in their names, too.
    /// `at`: where it stands (a CSS selector), for one without words. `key`: where the site's own key for it, by its number, says more than a click.
    struct Button: Equatable {
        struct Key: Equatable { let at: String, number: Int }
        let act: Act, name: String, called: String
        var at: String?, key: Key?
    }
    /// Where one pedal has several of them, the first one that stands on the page is pressed.
    var buttons: [Button] {
        switch self {
        // Before an exercise "Start" and "Next" stand there, while it is played none of them, and after it "Next" and "Retry" (the iPad's log, 1 January 2027).
        case .factory: [.init(act: .factoryStart, name: "Start", called: "start( (now|exercise|recording|assessment))?"), .init(act: .factoryNext, name: "Next", called: "next( (exercise|example|piece))?"),
                        .init(act: .factoryRetry, name: "Retry", called: "retry( (now|exercise|example|assessment))?|try again")]
        // Read in the site's public scripts, 1 January 2027. Most are pictures without words. While a piece is played "Play" is gone and the next piece is switched off (`disabled`), so that the right pedal is a pedal then.
        // In the sight reading test "Play" stands there while the time to look runs, and "Next" after the score.
        case .marvel: [.init(act: .marvelPlay, name: "Play and stop", called: "play again", at: "img.stop-img, .playing-sasr > img:not(.disabled *)", key: Self.space),
                       .init(act: .marvelNext, name: "Next", called: "next song", at: "#mp-next-song, .playing-sasr > .fa-arrow-right, .btn-next:not(.disabled) > div"),
                       .init(act: .marvelAgain, name: "Play again", called: "play again|retry", key: Self.space)]
        }
    }
    /// Assessment and practice stand side by side: the space bar plays the one that was played last.
    private static let space = Button.Key(at: "img[alt=play]:not(.disabled *), img[alt=practice]:not(.disabled *)", number: 32)
    var acts: [Act] { buttons.map(\.act) }
}

/// The presses of the pedals on the page of a site.
struct SitePress {
    /// A button that could be pressed now. `isInSight`: without scrolling.
    struct Found: Equatable, Decodable { let act: Act, isInSight: Bool }

    private var times: [[Act]: Double] = [:]
    /// A second press of the same pedal within so many seconds belongs to the first one: it would go past an exercise that nobody has seen.
    static let rest = 0.5

    mutating func takes(_ acts: [Act], at now: Double) -> Bool {
        guard now - times[acts, default: -.infinity] >= Self.rest else { return false }
        times[acts] = now
        return true
    }

    /// The place among those found of the one that is pressed. None: what the pedal stands for is not on the page, and it does nothing.
    static func place(_ acts: [Act], _ all: [Found]) -> Int? {
        for isInSight in [true, false] {
            for act in acts { if let place = all.firstIndex(of: Found(act: act, isInSight: isInSight)) { return place } }
        }
        return nil
    }
}
