import SwiftUI
import Testing
@testable import PianoTraining

/// The menu bar of the iPad: below the system's own settings those of the page that is open.
@MainActor @Suite(.serialized, .shown) struct MenuBarTests {
    /// What the app puts into the menus while the system builds them.
    private final class Menus: NSObject, UIMenuBuilder {
        var system: UIMenuSystem { .main }
        private(set) var added: [UIMenu] = []
        private func take(_ menu: UIMenu) { added.append(menu) }
        func menu(for identifier: UIMenu.Identifier) -> UIMenu? { UIMenu(title: identifier.rawValue, identifier: identifier) }
        func action(for identifier: UIAction.Identifier) -> UIAction? { nil }
        func __command(forAction action: Selector, propertyList: Any?) -> UICommand? { nil }
        func replace(menu replaced: UIMenu.Identifier, with menu: UIMenu) { take(menu) }
        func replaceChildren(ofMenu parent: UIMenu.Identifier, from children: ([UIMenuElement]) -> [UIMenuElement]) { take(UIMenu(title: parent.rawValue, children: children([]))) }
        func insertSibling(_ sibling: UIMenu, beforeMenu identifier: UIMenu.Identifier) { take(sibling) }
        func insertSibling(_ sibling: UIMenu, afterMenu identifier: UIMenu.Identifier) { take(sibling) }
        func insertChild(_ child: UIMenu, atStartOfMenu identifier: UIMenu.Identifier) { take(child) }
        func insertChild(_ child: UIMenu, atEndOfMenu identifier: UIMenu.Identifier) { take(child) }
        func remove(menu identifier: UIMenu.Identifier) {}
        func replace(menu replaced: UIMenu.Identifier, with elements: [UIMenuElement]) { take(UIMenu(title: replaced.rawValue, children: elements)) }
        func replace(action replaced: UIAction.Identifier, with elements: [UIMenuElement]) { take(UIMenu(children: elements)) }
        func __replaceCommand(forAction replaced: Selector, propertyList: Any?, with elements: [UIMenuElement]) { take(UIMenu(children: elements)) }
        func insertElements(_ elements: [UIMenuElement], beforeMenu sibling: UIMenu.Identifier) { take(UIMenu(children: elements)) }
        func insertElements(_ elements: [UIMenuElement], afterMenu sibling: UIMenu.Identifier) { take(UIMenu(children: elements)) }
        func insertElements(_ elements: [UIMenuElement], beforeAction sibling: UIAction.Identifier) { take(UIMenu(children: elements)) }
        func insertElements(_ elements: [UIMenuElement], afterAction sibling: UIAction.Identifier) { take(UIMenu(children: elements)) }
        func __insert(_ elements: [UIMenuElement], beforeCommandForAction sibling: Selector, propertyList: Any?) { take(UIMenu(children: elements)) }
        func __insert(_ elements: [UIMenuElement], afterCommandForAction sibling: Selector, propertyList: Any?) { take(UIMenu(children: elements)) }
        func insertElements(_ elements: [UIMenuElement], atStartOfMenu parent: UIMenu.Identifier) { take(UIMenu(children: elements)) }
        func insertElements(_ elements: [UIMenuElement], atEndOfMenu parent: UIMenu.Identifier) { take(UIMenu(children: elements)) }
        func remove(action identifier: UIAction.Identifier) {}
        func __removeCommand(forAction command: Selector, propertyList: Any?) {}
    }

    /// The command stands there.
    @Test func theSettingsOfThePage() throws {
        let menus = Menus()
        func titles(_ menu: UIMenu) -> [String] { menu.children.flatMap { ($0 as? UIMenu).map(titles) ?? [$0.title] } }
        UIApplication.shared.buildMenu(with: menus)
        (UIApplication.shared.delegate as? UIResponder)?.buildMenu(with: menus)
        #expect(menus.added.flatMap(titles).contains("Settings of This Page…"), "\(menus.added.map { "\($0.title) \(titles($0))" })")
    }
}
