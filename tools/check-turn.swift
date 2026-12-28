// Draws the sign of the turn in its three states, as wide as the page upright and across.
//   { echo 'import SwiftUI'; sed -n '/^enum Turn/p' ../PianoTraining/Work.swift; sed -n '/^extension ShapeStyle/,/^}/p; /^extension Color {/,/^}/p' ../PianoTraining/Palette.swift; } > parts.swift
//   swiftc -swift-version 5 -parse-as-library -o check-turn check-turn.swift parts.swift ../PianoTraining/TurnSign.swift; check-turn FOLDER
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

@main struct Draw {
    @MainActor static func main() {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        for (name, width) in [("upright", 834.0), ("across", 1194.0), ("narrow", 360.0)] {
            let page = VStack(spacing: 24) { ForEach([Turn.listen, .soon(4), .play], id: \.words) { TurnSign(turn: $0) } }.padding(.vertical, 24).frame(width: width).background(Color.paper)
            let renderer = ImageRenderer(content: page), url = folder.appending(path: "turn-\(name).png")
            guard let image = renderer.cgImage, let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { print("BAD  \(name)"); continue }
            CGImageDestinationAddImage(file, image, nil)
            print(CGImageDestinationFinalize(file) ? "ok   \(url.path) \(image.width) x \(image.height)" : "BAD  \(name)")
        }
    }
}
