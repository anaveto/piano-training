import SwiftUI
import Testing
@testable import PianoTraining

@MainActor struct PagesTests {
    @Test(arguments: [Drawn.upright, Drawn.across]) func home(_ size: CGSize) async throws {
        let midi = Midi(), player = Player(midi)
        let page = Drawn(HomeView(courses: .shared).environment(midi).environment(player).environment(Statistics()), size)
        try await Task.sleep(for: .milliseconds(300))
        var names: [String] = []
        page.walk { one, name, frame, path in names.append("\(name.prefix(40)) \(one.accessibilityTraits.rawValue) \(frame.integral) \(path.count)") }
        print("ELEMENTS \(names.count)"); names.prefix(60).forEach { print("  ", $0) }
        try page.picture.pngData()?.write(to: URL(filePath: "/tmp/claude-501/home-\(Int(size.width)).png"))
        #expect(names.contains { $0.hasPrefix("Automatic practice") })
    }
}
