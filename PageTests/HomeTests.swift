import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// The first page: its cards, the ways from it and back, and what stays as it was left.
@MainActor @Suite(.serialized) struct HomeTests {
    /// The numbers are closed at first, all of them on the screen of an iPad held upright; they open by a tap, and stay so at the next start.
    @Test(arguments: [("Weakest area", "Skills"), ("Past 7 days", "7 days Scales and exercises: ")]) func numbersStayAsTheyWereLeft(_ name: String, _ inside: String) async throws {
        var app = try await Visit()
        func card() -> String? { app.everything.first { $0.label!.hasPrefix(name + ": ") && $0.traits.contains(.button) }?.value }
        func isInside() -> Bool { app.everything.contains { $0.label!.hasPrefix(inside) } }
        #expect(card() == "closed" && !isInside())
        #expect(app.one(name + ": ", .button, begins: true)?.isHittable == true)
        try await app.tap(name + ": ", begins: true)
        #expect(card() == "open" && isInside())
        try await app.close()
        app = try await Visit(kept: true)
        #expect(card() == "open" && isInside())
        try await app.scroll(to: name + ": ", .button, begins: true)
        try await app.tap(name + ": ", begins: true)
        #expect(card() == "closed" && !isInside())
        try await app.close()
    }

    /// As large as the app is beside another one, on an iPad held across and upright.
    nonisolated static let windows = [CGSize(width: 585, height: 820), CGSize(width: 400, height: 1180)]

    /// Each training stands under the name of its category and no other, high enough for a finger, beside the others and within the page: with large text and beside another app, too.
    @Test(arguments: [(Drawn.upright, DynamicTypeSize.large), (Drawn.upright, .xxxLarge), (Drawn.upright, .accessibility2), (Drawn.across, .large), (Drawn.across, .xxxLarge), (Drawn.across, .accessibility2), (windows[0], .large), (windows[1], .large)])
    func cards(_ size: CGSize, _ type: DynamicTypeSize) async throws {
        let app = try await Visit(#"{"homeOpen":["weakest","week"]}"#, size, type: type), all = app.everything
        let heads = Category.allCases.compactMap { category in all.first { $0.label == category.rawValue && $0.traits.contains(.header) }.map { (category, $0.frame) } }
        #expect(heads.count == Category.allCases.count)
        var before: [(name: String, frame: CGRect)] = []
        for category in Category.allCases {
            for name in category.places.map(\.title) {
                let frame = try #require(all.first { $0.label == name && $0.traits.contains(.button) }, "\(name)").frame
                // Its heading: the lowest one above it in the same column.
                let own = heads.filter { $1.maxY <= frame.minY + 1 && $1.minX >= frame.minX - 2 && $1.minX < frame.maxX }.max { $0.1.maxY < $1.1.maxY }?.0
                #expect(own == category && frame.height >= 44 && frame.minX >= 0 && frame.maxX <= size.width, "\(name): \(frame)")
                for other in before { #expect(!frame.insetBy(dx: 1, dy: 1).intersects(other.frame), "\(name) over \(other.name)") }
                before.append((name, frame))
            }
        }
        try await app.close()
    }

    /// A keyboard of the screen comes and goes, by the messages of the system; the last one still names the place where it stood, as on an iPad held across. A page that leaves
    /// its room to iPadOS ends above that place from then on, those of the app do not. While the keyboard is there, both do.
    @Test(arguments: [Drawn.across, Drawn.upright], [0, 1, 2]) func aKeyboardThatHasGone(_ size: CGSize, _ way: Int) async throws {
        final class Seen { var height = 0.0 }
        func heights(_ page: (AnyView) -> AnyView) async throws -> [Double] {
            let seen = Seen(), app = try await Visit(on: page(AnyView(Color.clear.onGeometryChange(for: Double.self) { $0.size.height } action: { seen.height = $0 })), size)
            let window = app.drawn.window, low = CGRect(x: 0, y: size.height - 300, width: size.width, height: 300)
            let place = window.convert(low, to: window.windowScene!.screen.coordinateSpace), away = window.convert(low.offsetBy(dx: 0, dy: 300), to: window.windowScene!.screen.coordinateSpace)
            func tell(_ names: [Notification.Name], _ from: CGRect, _ to: CGRect) async throws {
                for name in names {
                    NotificationCenter.default.post(name: name, object: window.windowScene!.screen, userInfo: [UIResponder.keyboardFrameBeginUserInfoKey: from, UIResponder.keyboardFrameEndUserInfoKey: to,
                        UIResponder.keyboardAnimationDurationUserInfoKey: 0.0, UIResponder.keyboardAnimationCurveUserInfoKey: 7, UIResponder.keyboardIsLocalUserInfoKey: true])
                }
                try await app.drawn.settle()
            }
            var out = [seen.height]
            try await tell([UIResponder.keyboardWillShowNotification, UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardDidShowNotification, UIResponder.keyboardDidChangeFrameNotification], away, place)
            out.append(seen.height)
            switch way {
            case 0: try await tell([UIResponder.keyboardWillHideNotification, UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardDidHideNotification, UIResponder.keyboardDidChangeFrameNotification], place, place)
            case 1: try await tell([UIResponder.keyboardWillHideNotification, UIResponder.keyboardDidHideNotification], place, away); try await tell([UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardDidChangeFrameNotification], place, place)
            default: try await tell([UIResponder.keyboardWillHideNotification], place, place)
            }
            out.append(seen.height)
            try await tell([UIResponder.keyboardWillHideNotification, UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardDidHideNotification, UIResponder.keyboardDidChangeFrameNotification], place, away)
            try await app.close()
            return out
        }
        let own = try await heights { AnyView($0.onPaper()) }, plain = try await heights { $0 }
        print("KEYBOARD \(size) way \(way): own \(own), plain \(plain)")
        #expect(plain[1] < plain[0] - 200 && plain[2] < plain[0] - 200, "the fault is not there: \(plain)")
        #expect(own[1] < own[0] - 200 && own[2] == own[0], "\(own)")
    }

    /// A page of a category leads to the others of it by the switch in the bar, and by one step back to the first page, however many were opened.
    @Test(arguments: Category.allCases.filter { $0.places.count > 1 }) func others(_ category: PianoTraining.Category) async throws {
        let app = try await Visit(), names = category.places.map(\.title)
        try await app.tap(names[0])
        for name in names.dropFirst() + [names[0]] {
            try await app.tap(name)
            #expect(app.one(name, [.button, .selected]) != nil, "\(name) is not chosen")
        }
        try await app.back()
        try await app.see("Automatic practice")
        try await app.close()
    }

    /// Beside another app the others of a category stand in a menu, whose name is not cut off.
    @Test(arguments: Category.allCases.filter { $0.places.count > 1 }, windows) func othersInAMenu(_ category: PianoTraining.Category, _ size: CGSize) async throws {
        let app = try await Visit("{}", size), names = category.places.map(\.title)
        func menu(_ name: String) -> ElementSnapshot? { app.drawn.bar.flatMap { bar in app.all.first { $0.label == name && $0.traits.contains(.button) && bar.convert(bar.bounds, to: app.drawn.window).contains($0.frame) } } }
        try await app.scroll(to: names[0], .button)
        try await app.tap(names[0])
        for name in names.dropFirst() {
            let before = names[names.firstIndex(of: name)! - 1]
            try await app.wait(5, "no menu at \(before)") { menu(before) != nil }
            #expect(try #require(menu(before)).frame.minX >= 0)
            try await app.tap(before)
            try await app.tap(name)
            try await app.wait(5, "\(name) does not open") { menu(name) != nil }
        }
        try await app.back()
        try await app.see("Automatic practice")
        try await app.scroll(to: "Past 7 days: ", .button, begins: true)
        try await app.close()
    }

    /// One alone has no switch.
    @Test func oneAlone() async throws {
        let app = try await Visit()
        try await app.tap("Improvisation")
        #expect(app.one("Improvisation", .button) == nil && app.one("Improvisation") != nil)
        try await app.close()
    }

    /// What one was left for hears the keys, and the one that was left does not any more.
    @Test func theNextOneHearsTheKeys() async throws {
        let app = try await Visit()
        func answers(_ subject: Subject) -> Int { Drawn.statistics.session(subject).values.reduce(0) { $0 + $1.count } }
        try await app.tap("Chord notation")
        try await app.tap("Begin")
        try await app.wait(20, "an answer") { answers(.chords) > 0 }
        try await app.tap("Keys, intervals, analysis")
        try await app.tap("Begin")
        let before = answers(.chords)
        try await app.wait(30, "an answer to the next one") { answers(.theory) > 0 }
        #expect(answers(.chords) == before)
        try await app.close()
    }

    /// A training that is switched off in the menu leaves its card and the switch, and a card with none goes.
    @Test func hiddenTrainings() async throws {
        let app = try await Visit(), hidden = ["Rhythm", "Improvisation"] + (PieceList.isThere ? ["Repertoire"] : [])
        try await app.tap("Settings")
        try await app.tap("Home screen and daily targets")
        for name in hidden { try await app.turn(name) }
        try await app.tap("Done")
        try await app.see("Scales and exercises")
        for name in hidden + ["Making music"] { #expect(!app.everything.contains { $0.label == name }, "\(name)") }
        try await app.tap("Scales and exercises")
        #expect(app.one("Rhythm") == nil)
        try await app.close()
    }

    /// Automatic practice never takes a training that is switched off.
    @Test func switchedOffTraining() throws {
        let first = Settings(), all = Set(Courses.shared.all(first).keys), without = try Settings(saved: Data(#"{"practiceWithout":["byEar"]}"#.utf8))
        #expect(all.contains(.byEar) && Set(Courses.shared.all(without).keys) == all.subtracting([.byEar]))
    }
}
