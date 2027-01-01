import Foundation

/// The trainings' automatic modes.
@MainActor
struct Courses {
    let notes: Course, byEar: Course, chords: Course, harmony: Course, leads: Course, transposing: Course, theory: Course, keys: Course, rhythm: Course, technique: Course, passages: Course, solo: Course, shift: Course, spare: Course, mistakes: Course, performing: Course, fingers: Course, others: Course, rapid: Course

    /// `folder`: where the progress is kept.
    init(_ settings: Settings, _ folder: URL = .applicationSupportDirectory.appending(path: "course")) {
        func course(_ subject: Subject) -> Course { Course(subject, settings, folder) }
        (notes, chords, keys, technique, harmony, byEar) = (course(.notes), course(.chords), course(.keys), course(.technique), course(.harmony), course(.byEar))
        (theory, leads, transposing, solo, rhythm, passages) = (course(.theory), course(.leads), course(.transposing), course(.solo), course(.rhythm), course(.passages))
        (shift, spare, mistakes, performing) = (course(.shift), course(.spare), course(.mistakes), course(.performing))
        (fingers, others, rapid) = (course(.fingers), course(.others), course(.rapid))
        // How hard its pages are hangs on what is read in Sight reading.
        (spare.reading, others.reading) = (keys, keys)
    }

    subscript(_ subject: Subject) -> Course { switch subject { case .notes: notes; case .byEar: byEar; case .shift: shift; case .chords: chords; case .harmony: harmony; case .leads: leads; case .transposing: transposing; case .theory: theory; case .keys: keys; case .rhythm: rhythm; case .technique: technique; case .passages: passages; case .solo: solo; case .spare: spare; case .mistakes: mistakes; case .performing: performing; case .rapid: rapid; case .fingers: fingers; case .others: others } }

    /// Every training goes on by these settings.
    func adopt(_ settings: Settings) { for subject in Subject.allCases { self[subject].adopt(settings) } }

    /// Those whose selection holds nothing that could be played: they would show an empty page.
    func empty(_ settings: Settings) -> [Subject] {
        Subject.there.filter { subject in
            guard ![.passages, .performing].contains(subject), !settings.practiceWithout.contains(subject.rawValue) else { return false }
            return subject == .keys && settings.reading.isEmpty || self[subject].isEmpty
        }
    }

    /// Those that automatic practice leads through. Sight reading needs its exercises, and Pieces a passage. `hasTunes`, `hasMusic`: whether this app has tunes and music to play from, where a test says it.
    func all(_ settings: Settings, hasTunes: Bool? = nil, hasMusic: Bool? = nil) -> [Subject: Course] {
        var all: [Subject: Course] = [.notes: notes, .byEar: byEar, .shift: shift, .chords: chords, .harmony: harmony, .theory: theory, .rhythm: rhythm, .technique: technique, .solo: solo, .transposing: transposing, .rapid: rapid]
        if hasTunes ?? LeadBook.isThere { all[.leads] = leads }
        if hasMusic ?? Fingering.isThere { all[.fingers] = fingers }
        if hasMusic ?? Others.isThere { all[.others] = others }
        if hasMusic ?? Finding.isThere { all[.mistakes] = mistakes }
        if hasMusic ?? !performing.path.isEmpty { all[.performing] = performing }
        if hasMusic ?? (Bank.isThere || !Library.shared.extracts.isEmpty) { all[.keys] = keys }
        if hasMusic ?? !Library.shared.extracts.isEmpty { all[.spare] = spare }
        let empty = empty(settings)
        all = all.filter { !settings.practiceWithout.contains($0.key.rawValue) && !empty.contains($0.key) }
        // Passages of pieces, and the exercises that were made in Technique.
        if passages.parts.contains(where: { !Area(subject: .passages, part: $0).isOff(settings) }) { all[.passages] = passages }
        return all
    }
}

// MARK: The home screen

extension Courses {
    /// What the button of Automatic practice says under its name: with what it begins, and why. `isOpen`: there is a training for it.
    struct Offer: Equatable { let isOpen: Bool, words: String? }
    func offer(_ settings: Settings) -> Offer {
        let chosen = all(settings)
        return .init(isOpen: !chosen.isEmpty, words: Practice.needed(chosen).map { "\($0.title). \($0.reason)" })
    }

    /// What would otherwise go wrong without a word. `lost`: what could not be read.
    func notices(_ settings: Settings, lost: [String] = Kept.lost) -> [String] {
        let none = empty(settings), waiting = none.filter { self[$0].lacksKeys }, empty = none.filter { !waiting.contains($0) }
        return lost + (empty.isEmpty ? [] : ["Left out of Automatic practice, because nothing goes with what is chosen there: " + empty.map(\.title).joined(separator: " · ")])
            + (waiting.isEmpty ? [] : ["Left out of Automatic practice until a keyboard with more keys is connected: " + waiting.map(\.title).joined(separator: " · ")])
    }
}

extension Settings {
    /// Those that were not switched off.
    var shown: [Subject] { Subject.there.filter { !hidden.contains($0.rawValue) } }

    /// The numbers of the home screen take little room until they are opened; what was opened stays so.
    mutating func open(_ card: String, _ isOpen: Bool) { if isOpen { homeOpen.insert(card) } else { homeOpen.remove(card) } }
}

// MARK: The cards, and the pages behind them

/// What a line on a card of the home screen opens: a training, or what is none, the site of Sight Reading Factory, free play and the two lists of pieces.
enum Place: Hashable, Identifiable {
    case training(Subject), factory, freePlay, repertoire, performances

    var id: String { switch self { case .training(let subject): subject.rawValue; case .factory: "factory"; case .freePlay: "freePlay"; case .repertoire: "repertoire"; case .performances: "performances" } }
    var title: String { switch self { case .training(let subject): subject.title; case .factory: "Sight Reading Factory"; case .freePlay: "Free play"; case .repertoire: "Repertoire"; case .performances: "Great performances" } }
    var subject: Subject? { if case .training(let subject) = self { subject } else { nil } }
    static let lists: [Place] = (PieceList.isThere ? [.repertoire] : [])   // no fault: the tests run where the list of pieces is; a copy of the app without it has no such page
        + (Performances.isThere ? [.performances] : [])   // no fault: the same for the recordings
}

extension Category {
    var places: [Place] {
        among(Subject.there).map(Place.training) + (self == .reading ? [.factory] : self == .music ? [.freePlay] : self == .pieces ? Place.lists : [])
    }

    /// Without those that were switched off.
    func places(_ settings: Settings) -> [Place] { places.filter { !settings.hidden.contains($0.id) } }

    /// The cards of the home screen; one with nothing on it does not stand there. Of three columns each is nearly as high as the others when Pieces, the longer card, stands under the shorter one.
    static func cards(_ settings: Settings, columns: Int) -> [Category] {
        (columns == 3 ? [.reading, .listening, .theory, .technique, .pieces, .music] : allCases).filter { !$0.places(settings).isEmpty }
    }
    static func columns(_ width: Double, isLarge: Bool) -> Int { isLarge ? (width < 700 ? 1 : 2) : width < 360 ? 1 : width < 800 ? 2 : 3 }
    /// The cards go from left to right, and then below the first ones.
    static func column(_ number: Int, of count: Int, _ all: [Category]) -> [Category] { stride(from: number, to: all.count, by: count).map { all[$0] } }
}

/// The page of a category: the training that is chosen on it, and the one that stands there.
struct Opened {
    var place: Place { didSet { if place != oldValue { open = nil } } }
    /// The one whose page stands there. None on the way from one to another: the work of the one that is left has stopped before the next one begins.
    private(set) var open: Place?
    /// Seconds of the training today, before its page opened.
    private(set) var before = 0.0

    init(_ place: Place) { self.place = place }

    /// Nothing stands there any more: the chosen one opens.
    @MainActor mutating func turn(_ statistics: Statistics) {
        if let subject = place.subject { before = statistics.today(subject) }
        open = place
    }

    /// The number of the chosen one in the switch at the top.
    subscript(among places: [Place]) -> Int {
        get { places.firstIndex(of: place) ?? 0 }
        set { place = places[newValue] }
    }
}

/// Where the switch between the trainings of a category stands: in the bar between its buttons, in a row of its own below it, or folded into a menu. One training alone has none.
enum Switch {
    case none, bar, row, menu

    /// `wanted`: its width with all names.
    init(_ count: Int, wanted: Double, width: Double, isCompact: Bool) { self = count < 2 ? .none : isCompact || wanted > width - 32 ? .menu : wanted > width - 420 ? .row : .bar }
}
