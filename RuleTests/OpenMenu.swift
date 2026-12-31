import Foundation
import SwiftUI
import Testing

/// The settings as the player has them open: each page by the names that lead to it, "Rhythm › Order", with the rows that stand there, what they say, and what a change of one does.
@MainActor struct OpenMenu {
    /// A row that stands on a page.
    @MainActor struct Line {
        let section: String, name: String, about: String, isGrey: Bool
        let row: (any Adjustable)?
        /// What stands beside the name: a number with its words, what is chosen, or whether it is on.
        var says: String { row?.says ?? "" }
    }

    /// The keyboards that can be switched on, and what the app has of them.
    let cables = Cables(), midi: Midi, player = Player(), statistics = Statistics(scratch.appending(path: UUID().uuidString))
    var pages: SettingsPages { SettingsPages(midi: midi, player: player, statistics: statistics) }

    /// As at the first start but for this.
    init(_ change: (inout Settings) -> Void = { _ in }) {
        var own = Settings()
        change(&own)
        Store.shared.settings = own
        // As the first page does it: what another test had set is not what these trainings go by.
        Courses.shared.adopt(own)
        midi = cables.start()
    }

    /// A keyboard is paired, and it is on. `takesNotes`: something can be sent to it, too.
    func connect(_ name: String, takesNotes: Bool) {
        pair(name)
        cables.on(Cables.Keys(name: name, uuid: Cables.pianoID, ports: [(11, name)], device: 10, takesNotes: takesNotes))
    }
    func pair(_ name: String) { midi.select(Keyboard(id: Cables.pianoID, name: name, online: false)) }

    /// The top page has no name. A training is there also where its music is not.
    private func look(_ page: String) -> Look {
        let names = page.isEmpty ? [] : page.components(separatedBy: " › "), look = Look(Array(names))
        if let subject = Subject.allCases.first(where: { $0.title == names.first }) {
            look.way.removeFirst()
            look.enter(TrainingRows(course: Courses.shared[subject]))
        } else { look.enter(pages) }
        return look
    }

    func lines(_ page: String) -> [Line] { look(page).lines }
    /// The same rows on the start page of a training, where more of them stand.
    func start(_ part: any Part) -> [Line] { let look = Look([], isStart: true); look.enter(part); return look.lines }
    func startTexts(_ part: any Part) -> [String] { let look = Look([], isStart: true); look.enter(part); return look.texts }
    /// The names of what stands there, in order, pages too.
    func names(_ page: String) -> [String] { lines(page).map(\.name) }
    /// What is written between the rows and below them.
    func texts(_ page: String) -> [String] { look(page).texts }
    func shows(_ name: String, _ page: String) -> Bool { names(page).contains(name) }
    func line(_ name: String, _ page: String, in section: String? = nil, _ place: SourceLocation = #_sourceLocation) throws -> Line {
        let lines = lines(page)
        return try #require(lines.first { $0.name == name && (section == nil || $0.section == section) }, "“\(name)” does not stand on “\(page)”: \(lines.map(\.name))", sourceLocation: place)
    }
    func says(_ name: String, _ page: String, in section: String? = nil, _ place: SourceLocation = #_sourceLocation) throws -> String { try line(name, page, in: section, place).says }

    /// The player turns a switch "on" or "off", chooses by the name, or types a number.
    func set(_ name: String, _ said: String, _ page: String, in section: String? = nil, _ place: SourceLocation = #_sourceLocation) throws {
        let line = try line(name, page, in: section, place), row = try #require(line.row, "nothing is set by “\(name)”", sourceLocation: place)
        #expect(!line.isGrey, "“\(name)” is grey", sourceLocation: place)
        row.set(said)
    }

    /// What goes with a button that puts first values back, in its words.
    func loss(_ title: String, _ page: String) throws -> String { try #require(look(page).resets.first { $0.title == title }).loss }
    /// Pressed and confirmed.
    func reset(_ title: String, _ page: String) throws { try #require(look(page).resets.first { $0.title == title }).reset() }
}

/// Goes through what a page is made of.
@MainActor final class Look {
    /// The names of the pages that still have to open.
    var way: [String]
    var lines: [OpenMenu.Line] = [], texts: [String] = [], resets: [ResetButton] = []

    /// The start page of a training, not the menu.
    let isStart: Bool

    init(_ way: [String], isStart: Bool = false) { (self.way, self.isStart) = (way, isStart) }

    func enter(_ part: any Part, section: String = "", isGrey: Bool = false) {
        if let row = part as? any Row {
            if way.isEmpty { lines.append(.init(section: section, name: row.words.name, about: row.words.about ?? "", isGrey: isGrey, row: row as? any Adjustable)) }
        } else if let holding = part as? any Holding { holding.show(self, section, isGrey) } else if let rowed = part as? any Rowed { enter(rowed.rows, section: section, isGrey: isGrey) } else if let link = part as? Elsewhere {
            if way.isEmpty { lines.append(.init(section: section, name: link.name, about: link.about ?? "", isGrey: isGrey, row: nil)) }
        } else if way.isEmpty {
            lines += part.nodes.map { .init(section: section, name: $0.words.name, about: $0.words.about ?? "", isGrey: isGrey, row: nil) }
        }
    }

    func open(_ name: String, _ about: String, _ section: String, _ content: (() -> any Part)?) {
        guard let next = way.first else { return lines.append(.init(section: section, name: name, about: about, isGrey: false, row: nil)) }
        guard next == name, let content else { return }
        way.removeFirst()
        enter(content())
        // Nothing of the pages after it.
        way = ["none"]
    }

    /// What stands between the rows is no row: its words, its buttons, and rows that have their place elsewhere.
    func read(_ view: Any, section: String, depth: Int = 0) {
        if let part = view as? any Part { return enter(part, section: section) }
        guard way.isEmpty, depth < 14 else { return }
        if let button = view as? ResetButton { return resets.append(button) }
        if let text = view as? Text { return texts.append(Self.words(text)) }
        if let own = view as? Explanation { return texts += [own.about].compactMap { $0 } }
        let mirror = Mirror(reflecting: view)
        if mirror.displayStyle != .class { for child in mirror.children { read(child.value, section: section, depth: depth + 1) } }
    }

    /// Without what stands in it for a number: "From %lld%% right".
    static func words(_ view: Any, depth: Int = 0) -> String {
        if let text = view as? String { return text }
        guard depth < 12 else { return "" }
        return Mirror(reflecting: view).children.map { words($0.value, depth: depth + 1) }.joined()
    }
}

/// What holds other rows.
@MainActor private protocol Holding { func show(_ look: Look, _ section: String, _ isGrey: Bool) }
extension Parts: Holding { fileprivate func show(_ look: Look, _ section: String, _ isGrey: Bool) { for part in repeat each parts { look.enter(part, section: section, isGrey: isGrey) } } }
extension Either: Holding { fileprivate func show(_ look: Look, _ section: String, _ isGrey: Bool) { switch self { case .first(let part): look.enter(part, section: section, isGrey: isGrey); case .second(let part): look.enter(part, section: section, isGrey: isGrey) } } }
extension Placed: Holding { fileprivate func show(_ look: Look, _ section: String, _ isGrey: Bool) { look.enter(row, section: section, isGrey: isGrey) } }
extension Changed: Holding { fileprivate func show(_ look: Look, _ section: String, _ isGrey: Bool) { look.enter(part, section: section, isGrey: isGrey || isOff) } }
extension Titled: Holding { fileprivate func show(_ look: Look, _ section: String, _ isGrey: Bool) { look.enter(content, section: title, isGrey: isGrey) } }
extension When: Holding { fileprivate func show(_ look: Look, _ section: String, _ isGrey: Bool) { if isOn { look.enter(content, section: section, isGrey: isGrey) } } }
extension Only: Holding { fileprivate func show(_ look: Look, _ section: String, _ isGrey: Bool) { if isThere { look.enter(content(), section: section, isGrey: isGrey) } } }
extension Each: Holding { fileprivate func show(_ look: Look, _ section: String, _ isGrey: Bool) { for value in values { look.enter(content(value), section: section, isGrey: isGrey) } } }
extension Aside: Holding { fileprivate func show(_ look: Look, _ section: String, _ isGrey: Bool) { look.read(content, section: section) } }
extension OnStart: Holding { fileprivate func show(_ look: Look, _ section: String, _ isGrey: Bool) { if look.isStart { look.read(content, section: section) } } }
extension Page: Holding { fileprivate func show(_ look: Look, _ section: String, _ isGrey: Bool) { look.open(words.name, detail ?? words.about ?? "", section, content.map { content in { content() } }) } }
/// A section without rows has no title and no words either.
extension Block: Holding {
    fileprivate func show(_ look: Look, _ section: String, _ isGrey: Bool) {
        guard isSeen(atStart: look.isStart) else { return }
        let title = Look.words(header)
        look.enter(content, section: section.isEmpty ? title : section, isGrey: isGrey)
        if look.way.isEmpty { look.read(footer, section: section) }
    }
}

/// A row that can be changed: what it says, and what the player sets it to.
@MainActor protocol Adjustable { var says: String { get }; func set(_ said: String) }
extension Toggle: Adjustable {
    var says: String { isOn ? "on" : "off" }
    func set(_ said: String) { isOn = said == "on" }
}
extension Choice: Adjustable {
    var says: String { name(chosen) }
    func set(_ said: String) { if let own = values.first(where: { name($0) == said }) { chosen = own } }
}
extension Menued: Adjustable {
    var says: String { name(chosen) }
    func set(_ said: String) { if let own = values.first(where: { name($0) == said }) { chosen = own } }
}
extension Number: Adjustable {
    var says: String { text(value) }
    /// Where nothing can be typed, as for the name of a key, the stepper goes there.
    func set(_ said: String) { if typed.isThere { typed.leave(said) } else if let own = range.first(where: { text($0) == said }) { value = own } }
}
extension Tempo: Adjustable {
    var says: String { text(value) }
    func set(_ said: String) { if let own = Int(said), range.contains(own) { value = own } }
}
extension Factor: Adjustable { var says: String { typed.text }; func set(_ said: String) { typed.leave(said) } }
extension Seconds: Adjustable { var says: String { typed.text }; func set(_ said: String) { typed.leave(said) } }
extension ChordCount: Adjustable { var says: String { typed.text }; func set(_ said: String) { typed.leave(said) } }
extension Limit: Adjustable {
    var says: String { on ? typed.text : "off" }
    func set(_ said: String) { if ["on", "off"].contains(said) { on = said == "on" } else { typed.leave(said) } }
}
/// "1.0 to 3.5".
extension Levels: Adjustable {
    var says: String { "\(typed("from", $low).text) \(typed("to", $high).text)" }
    func set(_ said: String) {
        let ends = said.components(separatedBy: " to ")
        typed("from", $low).leave(ends[0])
        typed("to", $high).leave(ends[1])
    }
}

/// One change on a page of the settings, and which of them it is to change.
struct Change: Sendable, CustomTestStringConvertible {
    let page: String, before: [(name: String, said: String)], name: String, said: String, paths: [String]
    var testDescription: String { "\(page): \(name) to \(said)" }

    /// One in each line: name | what it is set to | what of the settings changes. `after`: "Automatic = off", what the player has to set on this page before.
    static func on(_ page: String, after: String..., lines: String) -> [Change] {
        func parts(_ text: String, _ sign: String) -> [String] { text.components(separatedBy: sign).map { $0.trimmingCharacters(in: .whitespaces) } }
        let before = after.map { parts($0, " = ") }.map { (name: $0[0], said: $0[1]) }
        return lines.split(separator: "\n").map { parts(String($0), " | ") }.map { Change(page: page, before: before, name: $0[0], said: $0[1], paths: parts($0[2], " ")) }
    }
}
