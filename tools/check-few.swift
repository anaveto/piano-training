// Checks the bars that are found in the picture of a page, and what is taken of them.
//   check-few LIST [FOLDER]     LIST: lines of NAME, picture and what the reader wrote of it, with tabs between; FOLDER/NAME.png shows the bars found.     (Bravura.otf stands beside the program)
import Foundation
import ImageIO
import os
import UniformTypeIdentifiers

let log = Logger(subsystem: "check", category: "check")
var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}

func picture(_ path: String) -> CGImage? { CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) } }
func scaled(_ image: CGImage, _ scale: Double) -> CGImage {
    let context = CGContext(data: nil, width: Int(Double(image.width) * scale), height: Int(Double(image.height) * scale), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: context.width, height: context.height))
    return context.makeImage()!
}
func draw(_ found: PictureBars, on image: CGImage, to path: String) {
    let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    for bar in 0..<found.count {
        let box = found.box(bar), own = CGRect(x: box.minX, y: Double(image.height) - box.maxY, width: box.width, height: box.height).insetBy(dx: 2, dy: 2)
        context.setFillColor(bar % 2 == 0 ? CGColor(red: 1, green: 0.5, blue: 0, alpha: 0.2) : CGColor(red: 0, green: 0.5, blue: 1, alpha: 0.2))
        context.fill(own)
    }
    let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(out, scaled(context.makeImage()!, min(1, 1400 / Double(image.width))), nil)
    CGImageDestinationFinalize(out)
}

let lines = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).split(separator: "\n").map { $0.components(separatedBy: "\t") }, wide = Double(ProcessInfo.processInfo.environment["WIDE"] ?? "2000")!
var (pages, bars, alone, times) = (0, 0, 0, [Double]())
for line in lines {
    guard let image = picture(line[1]) else { check(false, "no picture \(line[0])"); continue }
    let scale = min(1, wide / Double(image.width)), start = Date(), found = PictureBars(scale < 1 ? scaled(image, scale) : image).scaled(by: 1 / scale)
    times.append(Date().timeIntervalSince(start))
    if ProcessInfo.processInfo.environment["LINES"] != nil, let ink = ScanInk(scale < 1 ? scaled(image, scale) : image) { print("       space \(ink.space), staves \(ink.staves.map { "\(Int($0.left)) to \(Int($0.right)) at \(Int($0.middle))" })") }
    if CommandLine.arguments.count > 2 { draw(found, on: image, to: CommandLine.arguments[2] + "/" + line[0] + ".png") }
    // Any place in a bar is that bar, and each bar lies on the picture.
    let page = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    for bar in 0..<found.count {
        let box = found.box(bar)
        for (x, y) in [(0.5, 0.5), (0.03, 0.02), (0.97, 0.98), (0.03, 0.98)] where found.bar(at: CGPoint(x: box.minX + x * box.width, y: box.minY + y * box.height)) != bar { check(false, "\(line[0]): a tap in bar \(bar + 1) at \(x), \(y) is bar \((found.bar(at: CGPoint(x: box.minX + x * box.width, y: box.minY + y * box.height)) ?? -2) + 1)") }
        if !page.contains(found.cut(bar..<bar + 1, in: page.size)) || found.cut(bar..<bar + 1, in: page.size).isEmpty { check(false, "\(line[0]): bar \(bar + 1) is cut off the page") }
    }
    guard line.count > 2, let file = FileManager.default.contents(atPath: line[2]), let sheet = try? Sheet(file: file) else { print("    \(line[0]): \(found.lines.map(\.bars.count))"); continue }
    // Each bar that was read is one of the bars found, and no two are the same.
    var own: [Int: Int] = [:], astray = 0
    for bar in sheet.bars.indices {
        let spots = sheet.bars[bar].voices.flatMap { $0.events.compactMap(\.spot) }.filter { $0.y > 0 }, places = Dictionary(grouping: spots.compactMap(found.bar)) { $0 }
        guard let best = places.max(by: { $0.value.count < $1.value.count }), 2 * best.value.count > spots.count else { if !spots.isEmpty { astray += 1 }; continue }
        own[best.key, default: 0] += 1
    }
    let same = own.values.count { $0 == 1 }
    (pages, bars, alone) = (pages + 1, bars + sheet.bars.count, alone + same)
    print("    \(line[0]): \(sheet.bars.count) bars read, \(found.count) found \(found.lines.map(\.bars.count)), \(same) the same, \(own.values.count { $0 > 1 }) hold more than one, \(found.count - own.count) with nothing read, \(astray) astray, \(String(format: "%.2f s", times.last!))")
}
if pages > 0 { check(alone * 10 > bars * 9, "\(pages) pages: \(alone) of \(bars) bars found as they were read; \(String(format: "%.2f", times.sorted()[times.count / 2])) s a page, at most \(String(format: "%.2f", times.max()!))") }
print(failed == 0 ? "all right" : "\(failed) bad")
exit(failed == 0 ? 0 : 1)
