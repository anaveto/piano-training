// The app's icon: a key for each of the six areas of the home page, in colours of the app, on its paper.
//   tools/session/build.sh OUT tools/icon.swift; OUT icon.png
import AppKit
let colours = [0xE6B27F, 0x88B8DA, 0xB69ED4, 0x8FC8BF, 0xE49690, 0x9DBF8E], paper = 0xFBF4E8, ink = 0x57504A
let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func fill(_ box: CGRect, _ radius: Double, _ hex: Int) {
    context.setFillColor(CGColor(srgbRed: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1))
    context.addPath(CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.fillPath()
}
fill(CGRect(x: 0, y: 0, width: 1024, height: 1024), 0, paper)
let box = CGRect(x: 132, y: 172, width: 760, height: 680), gap = 16.0, wide = (box.width - 5 * gap) / 6
for (index, colour) in colours.enumerated() { fill(CGRect(x: box.minX + Double(index) * (wide + gap), y: box.minY, width: wide, height: box.height), 34, colour) }
// C sharp, D sharp, F sharp, G sharp: the key to the left, and how far it stands from the gap.
for (index, off) in [(1, -0.08), (2, 0.08), (4, -0.1), (5, 0.0)] {
    let short = CGRect(x: box.minX + Double(index) * (wide + gap) - gap / 2 - wide * 0.3 + off * wide, y: box.minY + box.height * 0.4, width: wide * 0.6, height: box.height * 0.6)
    fill(CGRect(x: short.minX - gap, y: short.minY - gap, width: short.width + 2 * gap, height: short.height + gap + 10), 27, paper)
    fill(short, 24, ink)
}
let place = CommandLine.arguments[1]
reading(place) { try NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: place)) }
