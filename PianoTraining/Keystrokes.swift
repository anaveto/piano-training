import SwiftUI

/// A key of a keyboard with letters, and those that are held with it.
struct Keystroke: Hashable, Codable {
    /// Numbered as UIKeyModifierFlags has them.
    struct Held: OptionSet, Hashable, Codable {
        let rawValue: Int
        static let shift = Held(rawValue: 1 << 17), control = Held(rawValue: 1 << 18), option = Held(rawValue: 1 << 19), command = Held(rawValue: 1 << 20)
        static let all: Held = [.shift, .control, .option, .command]
    }
    /// What stands on it, in small letters, or its name among `signs`.
    let key: String, held: Held
    init(_ key: String, _ held: Held = []) { (self.key, self.held) = (key.lowercased(), held) }

    /// The keys without a letter, and how a menu writes them.
    static let signs = ["up": "↑", "down": "↓", "left": "←", "right": "→", "delete": "⌫", "return": "↩", "space": "Space", "home": "↖", "end": "↘", "page up": "⇞", "page down": "⇟"]
        .merging((1...12).map { ("f\($0)", "F\($0)") }) { $1 }
    /// "⇧⌘Z", in the order of Apple's menus.
    var title: String { [(Held.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")].filter { held.contains($0.0) }.map(\.1).joined() + (Self.signs[key] ?? key.uppercased()) }
    static func title(_ all: [Keystroke]) -> String { all.map(\.title).joined(separator: " or ") }
}

/// What the keys of a keyboard with letters do: in the editor of notes (SheetEditor.swift), and on every page of the settings.
enum KeyAct: Hashable {
    case undo, redo, delete, up, down
    /// 0: none.
    case finger(Int)
    /// The next finger takes over the same key, or is on it at the same time.
    case after, together
    /// `chooses`: all that lies between stays chosen.
    case go(Step, chooses: Bool)
    case search

    static let changes: [KeyAct] = [.undo, .redo, .delete, .up, .down], fingers: [KeyAct] = (1...5).map { .finger($0) } + [.finger(0), .after, .together]
    static let steps: [KeyAct] = [false, true].flatMap { isUpright in (isUpright ? Step.upright : Step.along).flatMap { size in [false, true].map { .go(Step(size: size, isUpright: isUpright, isOn: $0), chooses: false) } } }
    static let choices: [KeyAct] = Step.along.flatMap { size in [false, true].map { .go(Step(size: size, isUpright: false, isOn: $0), chooses: true) } }
    /// Where several have the same key, the first one here has it.
    static let editor = changes + fingers + steps + choices, all = editor + [search]

    /// Its name in the saved settings.
    var id: String {
        switch self {
        case .finger(let number): "finger \(number)"
        case .go(let step, let chooses): (chooses ? "choose " : "go ") + step.name.lowercased()
        default: "\(self)"
        }
    }

    /// The keys that it has until others are chosen.
    var usual: [Keystroke] {
        switch self {
        case .undo: return [.init("z", .command)]
        case .redo: return [.init("z", [.shift, .command])]
        case .delete: return [.init("delete")]
        case .up: return [.init("up")]
        case .down: return [.init("down")]
        case .finger(let number): return [.init("\(number)")]
        case .after: return [.init("-")]
        // On some keyboards it stands above another sign.
        case .together: return [.init("+"), .init("+", .shift)]
        case .search: return [.init("f", .command)]
        case .go(let step, let chooses):
            let held: Keystroke.Held = switch (step.size, step.isUpright) {
            case (.note, false): []
            case (.beat, _), (.note, true): .option
            case (.bar, _), (.hand, _): .command
            case (.row, _): [.option, .command]
            }
            return [.init(step.isUpright ? step.isOn ? "down" : "up" : step.isOn ? "right" : "left", chooses ? held.union(.shift) : held)]
        }
    }

    var words: Words {
        switch self {
        case .undo: Words("Undo", nil)
        case .redo: Words("Redo", nil)
        case .delete: Words("Delete", nil)
        case .up: Words("Higher", "Moves the chosen notes by a step.")
        case .down: Words("Lower", nil)
        case .finger(0): Words("No finger", nil)
        case .finger(let number): Words("Finger \(number)", nil)
        case .after: Words("Then another finger", "The next finger takes over the same key: 2-3.")
        case .together: Words("And another finger", "The next finger is on the key at the same time: 2+3.")
        case .go(let step, false): Words(step.name, nil)
        case .go(let step, true): Words("Also choose: \(step.name.lowercased())", nil)
        case .search: Words("Search the settings", nil)
        }
    }
}

extension Settings {
    subscript(typing typing: KeyAct) -> [Keystroke] {
        get { typed[typing.id] ?? typing.usual }
        set { typed[typing.id] = newValue == typing.usual ? nil : newValue }
    }

    /// Gives it one more key, or takes it away again. What else that key does stays.
    mutating func turn(_ stroke: Keystroke, for typing: KeyAct) { if self[typing: typing].contains(stroke) { self[typing: typing].removeAll { $0 == stroke } } else { self[typing: typing].append(stroke) } }

    /// What each key does in the editor.
    var typings: [Keystroke: KeyAct] { Dictionary(KeyAct.editor.flatMap { typing in self[typing: typing].map { ($0, typing) } }) { first, _ in first } }

    /// The one in the editor that has one of its keys before it, and these keys.
    func rival(of typing: KeyAct) -> (typing: KeyAct, shared: [Keystroke])? {
        let all = typings
        guard KeyAct.editor.contains(typing), let other = self[typing: typing].compactMap({ all[$0] }).first(where: { $0 != typing }) else { return nil }
        return (other, self[typing: typing].filter { all[$0] == other })
    }
}

/// The keys of every act; they hold for a keyboard with letters, and not for the piano.
struct KeystrokeRows: Rowed {
    @Binding var settings: Settings

    var rows: some Part {
        part("Editor of notes", KeyAct.changes, "These keys need a keyboard with letters that is connected to the iPad. Each line can have one or more, with or without ⌃, ⌥, ⇧ and ⌘, or none. In a field for text they write as always.")
        part("Fingers", KeyAct.fingers, nil)
        part("Go to another note", KeyAct.steps, nil)
        part("Choose more notes", KeyAct.choices, nil)
        part("Settings", [.search], nil)
        Aside {
            SwiftUI.Section { ResetButton(title: "Default keyboard shortcuts", loss: "Every line gets the keys back that it had at first.") { settings.typed = [:] }.disabled(settings.typed.isEmpty) }
        }
    }

    private func part(_ title: String, _ all: [KeyAct], _ more: String?) -> some Part {
        Titled(title) { Section { Each(all, id: \.self) { KeystrokeRow($0, $settings) } } header: { Text(title) } footer: { if let more { Text(more) } } }
    }
}

private struct KeystrokeRow: Row {
    let typing: KeyAct
    @Binding var settings: Settings
    var words: Words { typing.words }

    init(_ typing: KeyAct, _ settings: Binding<Settings>) { (self.typing, _settings) = (typing, settings) }

    #if !RULES
    private var listening: Listening { .shared }
    var body: some View {
        let own = settings[typing: typing]
        BoundRow(words: words, now: Keystroke.title(own), waits: listening.typing == typing ? "Press it on the keyboard now" : nil, another: "Another key…", isAlone: false,
                 choices: own.map { stroke in (stroke.title, Binding { settings[typing: typing].contains(stroke) } set: { _ in settings.turn(stroke, for: typing) }) },
                 first: own == typing.usual ? nil : Keystroke.title(typing.usual), rival: settings.rival(of: typing).map { ($0.typing.words.name, Keystroke.title($0.shared)) }) { listening.typing = $0 ? typing : nil } reset: { settings[typing: typing] = typing.usual }
            .background {
                if listening.typing == typing {
                    KeystrokeEar { stroke in
                        if let stroke, !settings[typing: typing].contains(stroke) { settings.turn(stroke, for: typing) }
                        listening.typing = nil
                    }
                }
            }
    }
    #endif
}

#if !RULES
/// The line that waits for a key: until it has one no key does anything else.
@MainActor @Observable final class Listening {
    static let shared = Listening()
    var typing: KeyAct?
}

extension Keystroke {
    private static let inputs: [String: String] = ["up": UIKeyCommand.inputUpArrow, "down": UIKeyCommand.inputDownArrow, "left": UIKeyCommand.inputLeftArrow, "right": UIKeyCommand.inputRightArrow, "delete": UIKeyCommand.inputDelete,
        "return": "\r", "space": " ", "home": UIKeyCommand.inputHome, "end": UIKeyCommand.inputEnd, "page up": UIKeyCommand.inputPageUp, "page down": UIKeyCommand.inputPageDown]
        .merging(zip(1..., [UIKeyCommand.f1, UIKeyCommand.f2, UIKeyCommand.f3, UIKeyCommand.f4, UIKeyCommand.f5, UIKeyCommand.f6, UIKeyCommand.f7, UIKeyCommand.f8, UIKeyCommand.f9, UIKeyCommand.f10, UIKeyCommand.f11, UIKeyCommand.f12]).map { ("f\($0)", $1) }) { $1 }
    /// As UIKit and as SwiftUI name it.
    var input: String { Self.inputs[key] ?? key }
    var equivalent: KeyEquivalent? {
        let own: [String: KeyEquivalent] = ["up": .upArrow, "down": .downArrow, "left": .leftArrow, "right": .rightArrow, "delete": .delete, "return": .return, "space": .space, "home": .home, "end": .end, "page up": .pageUp, "page down": .pageDown]
        // AppKit's numbers of the keys F1 to F12.
        return own[key] ?? (key.count == 1 ? KeyEquivalent(Character(key)) : Int(key.dropFirst()).flatMap { UnicodeScalar(0xF703 + $0) }.map { KeyEquivalent(Character($0)) })
    }
    var modifiers: EventModifiers { [(Held.shift, EventModifiers.shift), (.control, .control), (.option, .option), (.command, .command)].reduce(into: []) { if held.contains($1.0) { $0.insert($1.1) } } }

    /// One that came from the keyboard; none for a key that is only held with others.
    init?(_ key: UIKey) {
        // As in https://github.com/jbrayton/KeyboardShortcutRecorderForUIKit: without the lock for capitals and the sign of the number pad.
        let text = key.charactersIgnoringModifiers
        guard !text.isEmpty else { return nil }
        self.init(Self.inputs.first { $0.value == text }?.key ?? text, Held(rawValue: key.modifierFlags.rawValue).intersection(.all))
    }
}

/// Takes the next key of a keyboard with letters. `nil`: Escape, or the field was left.
private struct KeystrokeEar: UIViewRepresentable {
    let take: (Keystroke?) -> Void
    func makeUIView(context: Context) -> Ear { Ear() }
    func updateUIView(_ ear: Ear, context: Context) { ear.take = take }

    final class Ear: UIView {
        var take: (Keystroke?) -> Void = { _ in }
        override var canBecomeFirstResponder: Bool { true }
        override func didMoveToWindow() { if window != nil { becomeFirstResponder() } }
        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            for key in presses.compactMap(\.key) {
                if key.keyCode == .keyboardEscape { return take(nil) }
                if let stroke = Keystroke(key) { return take(stroke) }
            }
        }
    }
}

/// Hears the keys on a page while no field is open: a field moves its cursor with the arrows and writes with the rest. iPadOS keeps the arrows for itself where a key command does not ask to come first, and `keyboardShortcut` never asks.
struct KeystrokeKeys: UIViewRepresentable {
    let isOn: Bool, all: [Keystroke: KeyAct], press: (KeyAct) -> Void

    func makeUIView(context: Context) -> Ear { Ear() }
    func updateUIView(_ ear: Ear, context: Context) {
        (ear.isOn, ear.press, ear.all) = (isOn, press, all)
        // After the update: what listened until now may answer with one of its own.
        DispatchQueue.main.async { ear.listen() }
    }

    final class Ear: UIView {
        var isOn = false, all: [Keystroke: KeyAct] = [:], press: (KeyAct) -> Void = { _ in }
        override var canBecomeFirstResponder: Bool { isOn }
        override var keyCommands: [UIKeyCommand]? {
            all.map { stroke, typing in
                // With its name it stands in the list that iPadOS shows while ⌘ is held.
                let own = UIKeyCommand(title: typing.words.name, action: #selector(pressed), input: stroke.input, modifierFlags: UIKeyModifierFlags(rawValue: stroke.held.rawValue), propertyList: [stroke.key, stroke.held.rawValue] as [Any])
                own.wantsPriorityOverSystemBehavior = true
                return own
            }
        }
        override func didMoveToWindow() { listen() }
        func listen() { if isOn, window != nil, !isFirstResponder { becomeFirstResponder() } }
        @objc private func pressed(_ own: UIKeyCommand) {
            guard isOn, let list = own.propertyList as? [Any], let key = list.first as? String, let held = list.last as? Int, let typing = all[Keystroke(key, .init(rawValue: held))] else { return }
            press(typing)
        }
    }
}
#endif
