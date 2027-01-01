import Foundation

/// Performing: a piece played once from beginning to end, as before listeners. Nobody counts it in or stops it; what came of it is said afterwards.
struct Performing: Codable, Equatable {
    /// The way to a recital; each step is an item and an area of the training.
    enum Step: String, CaseIterable, Identifiable {
        case take, cold, on, start, heart, row, listeners, recital

        var id: String { rawValue }
        var name: String {
            switch self {
            case .take: "One take"
            case .cold: "Cold"
            case .on: "Going on"
            case .start: "Starting anywhere"
            case .heart: "By heart, cold"
            case .row: "Several in a row"
            case .listeners: "Listeners"
            case .recital: "A recital"
            }
        }
        /// The task in the middle of a sentence.
        var about: String { task.prefix(1).lowercased() + task.dropFirst().dropLast() }
        var task: String {
            switch self {
            case .take: "A short, easy piece, once, from the page."
            case .cold: "The piece you are working on, first thing that day."
            case .on: "The page goes dark, or somebody coughs. You play on."
            case .start: "The app names a place in the piece. You begin there."
            case .heart: "A whole piece that you can play, by heart, before you practise it that day."
            case .row: "Pieces one after the other, with the pauses between them."
            case .listeners: "The same pieces, and somebody listens: a hall, a camera, one person."
            case .recital: "By heart, for people."
            }
        }
        /// When it went well.
        var right: String {
            switch self {
            case .take, .cold: "It goes well when you reach the end and play nothing twice."
            case .on: "It goes well when the next bar comes in time, and you do not go back."
            case .start: "It goes well when you begin there, one bar earlier or later at most, within a few seconds, and then play on without a stop."
            case .heart: "It goes well when you reach the end."
            case .row: "It goes well when you reach the end of each piece and begin none again."
            case .listeners: "It goes well when you reach the end of each piece."
            case .recital: "It goes well when you reach the end of each piece and pass every slip by going on."
            }
        }
        /// Pieces one after the other.
        var isProgramme: Bool { [.row, .listeners, .recital].contains(self) }
    }

    /// Who listens.
    enum Listener: String, Codable, CaseIterable {
        case hall = "A hall", camera = "A camera", person = "Somebody"
        var about: String {
            switch self {
            case .hall: "Applause from the iPad before and after, coughs in between."
            case .camera: "Put up a phone and let it film you."
            case .person: "Ask one person to sit down and listen."
            }
        }
    }

    /// What the app has the music for: short extracts, and pieces of the user's own.
    static func items(hasExtracts: Bool, hasPieces: Bool) -> [String] {
        Step.allCases.filter { $0 == .take ? hasExtracts || hasPieces : hasPieces }.map(\.rawValue)
    }

    // MARK: What counts

    /// Seconds longer than the music asks for that are a stop, and the same at a fermata, a rest and the end of a section.
    var stop = 2.0
    var pause = 5.0
    /// From so many chords on that come again, or that are left out, it is a jump and no slip of the finger.
    var again = 3
    /// Of 100 notes; and by how many per cent the tempo may change from the first third to the last.
    var good = 90
    var held = 20
    /// The take is over when it was silent for so many seconds after the last note.
    var silence = 3.0

    // MARK: The cold start

    /// It stands on the home screen until the first key of the day; and Automatic practice begins with it.
    var isShown = true
    var isFirst = false
    /// A piece is in work when it was played in the last so many days.
    var recent = 14
    /// A bar that broke on so many mornings becomes a place to begin at.
    var breaks = 3

    // MARK: The other steps

    /// One take: so many levels below what is read, and bars at least and at most.
    var below = 2.5
    var shortest = 8
    var longest = 16
    var lengths: ClosedRange<Int> { shortest...max(shortest, longest) }
    /// Going on: how often something happens, what, for how many seconds the page is dark, and in how many bars' time the next bar has to come.
    var times = 2
    var darkens = true
    var coughs = true
    var dark = 5.0
    var within = 2
    /// Starting anywhere: about so many places in a piece, so many of them in a turn, and how many have to go well; begun within so many seconds, and so many bars without a stop.
    var places = 6
    var starts = 4
    var startsGood = 3
    var begin = 5.0
    var bars = 8
    /// Several in a row: pieces and minutes at least, at first and later; and the minutes of a recital.
    var few = 2
    var many = 4
    var minutesFew = 6
    var minutesMany = 25
    var recital = 15
    /// A hall coughs about every so many seconds; and how loud it is, in per cent of the recording.
    var cough = 40
    var loud = 60
    /// In Automatic practice what came of a take stands for so many seconds.
    var shown = 12
}
