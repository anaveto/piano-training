import Foundation
import Observation

/// Which device plays the questions and which the user's keys.
enum Output: String, CaseIterable, Codable {
    case separate = "Questions on the iPad, your keys on the keyboard"
    case keyboard = "Everything on the keyboard"
    case iPad = "Everything on the iPad"
}

/// A keyboard that was paired, with what is set for it alone: a small one on the desk and the piano serve different things.
struct Paired: Codable, Equatable, Identifiable {
    let id: String
    var name: String
    /// MIDI does not tell how many keys it has: its name mostly does, else the user.
    var keys = 88
    var output = Output.separate
    /// What Automatic practice leaves out with it.
    var without: Set<String> = [], withoutAreas: Set<String> = []
    /// Counts up over all of them: the one with the highest number was used last.
    var turn = 0

    init(id: String, name: String, keys: Int? = nil) {
        (self.id, self.name) = (id, name)
        self.keys = keys ?? Self.keys(of: name)
        // Small ones have no sound of their own.
        output = self.keys < 61 ? .iPad : .separate
    }

    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        id = try saved.decode(String.self, forKey: .id)
        name = try saved.decode(String.self, forKey: .name)
        keys = try saved.decodeIfPresent(Int.self, forKey: .keys) ?? keys
        output = try saved.decodeIfPresent(Output.self, forKey: .output) ?? output
        without = try saved.decodeIfPresent(Set<String>.self, forKey: .without) ?? without
        withoutAreas = try saved.decodeIfPresent(Set<String>.self, forKey: .withoutAreas) ?? withoutAreas
        turn = try saved.decodeIfPresent(Int.self, forKey: .turn) ?? turn
    }

    /// As many as keyboards are built with.
    static let sizes = [25, 29, 32, 37, 44, 49, 54, 61, 64, 73, 76, 85, 88]

    /// What a name says of it: "SMK25Mini", "Keystation 49", "microKEY2-37". In the names of Kawai's pianos the number is that of the model: CN25, CN37 and CA49 have 88 keys.
    static func keys(of name: String) -> Int {
        if name.contains(#/^(CA|CN)\d/#) { return 88 }
        if let own = name.matches(of: #/\d+/#).compactMap({ Int($0.output) }).last(where: sizes.contains) { return own }
        return name.localizedCaseInsensitiveContains("mini") ? 25 : 88
    }
}

/// All paired keyboards, and the one in use: what the first page shows, and whose settings hold.
struct KeyboardBook: Codable, Equatable {
    private(set) var all: [Paired] = []
    /// The one in use, or the one that was used last.
    private(set) var used: String?
    /// New ones that the user does not want to be asked about.
    private(set) var refused: Set<String> = []

    var current: Paired? { self[used] }
    subscript(_ id: String?) -> Paired? { all.first { $0.id == id } }

    mutating func pair(_ new: Paired) {
        if self[new.id] == nil { all = (all + [new]).sorted { ($0.name, $0.id) < ($1.name, $1.id) } }
        refused.remove(new.id)
        use(new.id)
    }

    mutating func use(_ id: String) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        used = id
        all[index].turn = 1 + (all.map(\.turn).max() ?? 0)
    }

    mutating func change(_ change: (inout Paired) -> Void) {
        guard let index = all.firstIndex(where: { $0.id == used }) else { return }
        change(&all[index])
    }

    /// The name that it tells now: at first it may have told none.
    mutating func name(_ id: String, _ name: String) {
        if let index = all.firstIndex(where: { $0.id == id }), all[index].name != name { all[index].name = name }
    }

    mutating func forget(_ id: String) {
        all.removeAll { $0.id == id }
        if used == id { used = all.max { $0.turn < $1.turn }?.id }
    }

    mutating func refuse(_ id: String) { refused.insert(id) }

    /// The one that takes over: another paired one that is there while the one in use is not. That one goes first, as long as `waits`.
    func next(there: [String], waits: Bool) -> String? {
        guard !waits, !(used.map(there.contains) ?? false) else { return nil }
        return all.filter { there.contains($0.id) }.max { $0.turn < $1.turn }?.id
    }
}

/// The book, kept, and the settings that go with the keyboard in use. They stand where every page reads them: with another keyboard its own take their place.
@MainActor @Observable final class Keyboards {
    static let shared = Keyboards()

    private(set) var book: KeyboardBook { didSet { if book != oldValue { save() } } }
    /// Without any keyboard; nothing: never chosen.
    private var plain: Output? { didSet { UserDefaults.standard.set(plain?.rawValue, forKey: "output") } }
    /// What the settings leave out of Automatic practice now.
    @ObservationIgnored private var left: (trainings: Set<String>, areas: Set<String>) = ([], [])
    @ObservationIgnored private let file: URL
    /// Nothing was kept yet. Where all were forgotten, an empty book was.
    @ObservationIgnored private let isFirst: Bool
    /// Puts what is set for the keyboard into the settings of the app.
    @ObservationIgnored var adopt: ((_ used: Paired?, _ most: Int) -> Void)?

    init(_ file: URL = .applicationSupportDirectory.appending(path: "keyboards.json")) {
        self.file = file
        plain = UserDefaults.standard.string(forKey: "output").flatMap(Output.init)
        let saved = Kept.read(KeyboardBook.self, file, "the paired keyboards")
        book = saved ?? KeyboardBook()
        isFirst = saved == nil
    }

    func begin(_ settings: Settings) {
        left = (settings.practiceWithout, settings.practiceWithoutAreas)
        // Until version 36 one was chosen, and all was set for that one.
        if isFirst, let id = UserDefaults.standard.string(forKey: "keyboardID") { pair(id, UserDefaults.standard.string(forKey: "keyboardName") ?? "MIDI keyboard") } else { take() }
    }

    /// Without any the app goes by all 88 keys.
    private func take() { adopt?(book.current, book.all.map(\.keys).max() ?? 88) }

    var output: Output {
        get { book.current?.output ?? plain ?? .separate }
        set { if book.current == nil { plain = newValue } else { book.change { $0.output = newValue } } }
    }

    /// Its trainings are at first those of the one that is nearest to it in size. The first one of all takes over what was set before.
    func pair(_ id: String, _ name: String, keys: Int? = nil) {
        var new = Paired(id: id, name: name, keys: keys)
        if let near = book.all.min(by: { abs($0.keys - new.keys) < abs($1.keys - new.keys) }) { (new.without, new.withoutAreas) = (near.without, near.withoutAreas) } else {
            (new.without, new.withoutAreas) = left
            if let plain { new.output = plain }
        }
        turn { $0.pair(new) }
    }
    func use(_ id: String) { turn { $0.use(id) } }
    func forget(_ id: String) { turn { $0.forget(id) } }
    func refuse(_ id: String) { book.refuse(id) }
    func name(_ id: String, _ name: String) { book.name(id, name) }
    func set(keys: Int) {
        book.change { $0.keys = keys }
        take()
    }

    /// What was changed in the settings holds for the keyboard in use.
    func keep(_ settings: Settings) {
        left = (settings.practiceWithout, settings.practiceWithoutAreas)
        guard let current = book.current, current.without != settings.practiceWithout || current.withoutAreas != settings.practiceWithoutAreas else { return }
        book.change { ($0.without, $0.withoutAreas) = (settings.practiceWithout, settings.practiceWithoutAreas) }
    }

    private func turn(_ change: (inout KeyboardBook) -> Void) {
        let before = book.used
        change(&book)
        defer { take() }
        guard let current = book.current, current.id != before else { return }
        log.notice("keyboard in use: \(current.name, privacy: .public), \(current.keys) keys, \(current.output.rawValue, privacy: .public), Automatic practice without \(current.without.sorted(), privacy: .public) \(current.withoutAreas.sorted(), privacy: .public)")
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Kept.write(JSONEncoder().encode(book), to: file)
        } catch { log.error("the paired keyboards are not written: \(error, privacy: .public)") }
    }
}

extension Settings {
    /// What belongs to the keyboard in use.
    mutating func adopt(_ keyboard: Paired?, most: Int) {
        (keyCount, mostKeys) = (keyboard?.keys ?? 88, most)
        if let keyboard { (practiceWithout, practiceWithoutAreas) = (keyboard.without, keyboard.withoutAreas) }
    }
}
