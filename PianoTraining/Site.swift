import Foundation

/// A site that opens on a page of the app, with the piano and the pedals (SiteView.swift). Another one is a case here, with an act for each button that a pedal presses on it (`Act`).
enum Site: String, CaseIterable {
    case factory

    var name: String { switch self { case .factory: "Sight Reading Factory" } }
    /// Where it opens. Signed out, it asks for the account first.
    var page: URL { switch self { case .factory: URL(string: "https://www.sightreadingfactory.com/sight-reading")! } }
    /// The site, and all that ends in this name, may hear through the microphone.
    var host: String { switch self { case .factory: "sightreadingfactory.com" } }

    /// `called`: all that it may be called, in small letters and from the first to the last: other buttons have these words in their names, too.
    struct Button: Equatable { let act: Act, name: String, called: String }
    /// Where one pedal has several of them, the first one that stands on the page is pressed.
    var buttons: [Button] {
        switch self {
        // Before an exercise "Start" and "Next" stand there, while it is played none of them, and after it "Next" and "Retry" (the iPad's log, 1 January 2027).
        case .factory: [.init(act: .factoryStart, name: "Start", called: "start( (now|exercise|recording|assessment))?"), .init(act: .factoryNext, name: "Next", called: "next( (exercise|example|piece))?"),
                        .init(act: .factoryRetry, name: "Retry", called: "retry( (now|exercise|example|assessment))?|try again")]
        }
    }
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
