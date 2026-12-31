// compare-print PRINT.pdf ORIGINAL(.pdf|.jpg|.png|FOLDER/) [first-last]: each page of a print beside the page it was made from, both drawn at 100 dpi.
//   tools/session/build.sh OUT tools/compare-print.swift -O
// Says for each page: size of the sheet, how much larger or smaller the music is, the mean difference of the greys (0 to 255) and the share of points that differ by more than 64.
import AppKit
import PDFKit

let dpi = 100.0
func grey(_ width: Int, _ height: Int, _ draw: (CGContext) -> Void) -> [UInt8] {
    var out = [UInt8](repeating: 255, count: width * height)
    out.withUnsafeMutableBytes { bytes in
        let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        context.setFillColor(gray: 1, alpha: 1); context.fill(CGRect(x: 0, y: 0, width: width, height: height)); context.interpolationQuality = .high
        draw(context)
    }
    return out
}
let print_ = PDFDocument(url: CommandLine.file(1)) ?? stop("\(CommandLine.arguments[1]) is no PDF")
let source = CommandLine.file(2)
let original: PDFDocument
if source.pathExtension.lowercased() == "pdf" { original = PDFDocument(url: source) ?? stop("\(source.path) is no PDF") } else {
    // A picture, or a folder with one for each page.
    original = PDFDocument()
    let files = source.hasDirectoryPath ? reading(source.path) { try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: nil) }.sorted { $0.path < $1.path } : [source]
    for file in files { original.insert(NSImage(contentsOf: file).flatMap { PDFPage(image: $0) } ?? stop("\(file.path) is no picture"), at: original.pageCount) }
}
var pages = Array(0..<original.pageCount)
if CommandLine.arguments.count > 3 { let ends = CommandLine.numbers(3); if ends.last! > original.pageCount { stop("the original has \(original.pageCount) pages") }; pages = Array(ends[0] - 1...ends.last! - 1) }
print("print: \(print_.pageCount) pages, original: \(pages.count) pages")
for (place, number) in pages.enumerated() where place < print_.pageCount {
    let made = print_.page(at: place)!, own = original.page(at: number)!
    let sheet = made.bounds(for: .cropBox), box = own.bounds(for: .cropBox)
    let turned = own.rotation % 180 != 0, size = turned ? CGSize(width: box.height, height: box.width) : box.size
    let width = Int((sheet.width / 72 * dpi).rounded()), height = Int((sheet.height / 72 * dpi).rounded())
    let one = grey(width, height) { c in c.scaleBy(x: Double(width) / sheet.width, y: Double(height) / sheet.height); c.translateBy(x: -sheet.minX, y: -sheet.minY); made.draw(with: .cropBox, to: c) }
    // The original drawn so that its ink lies where the print has it: the print may move a page or make it smaller, so that nothing stands out of the printer's reach.
    func ink(_ bytes: [UInt8]) -> CGRect {
        var (left, right, top, bottom) = (width, -1, height, -1)
        for y in 0..<height { for x in 0..<width where bytes[y * width + x] < 128 { (left, right, top, bottom) = (min(left, x), max(right, x), min(top, y), max(bottom, y)) } }
        return right < 0 ? .zero : CGRect(x: left, y: height - 1 - bottom, width: right - left + 1, height: bottom - top + 1)
    }
    func drawn(_ scale: Double, _ x: Double, _ y: Double) -> [UInt8] {
        grey(width, height) { c in c.translateBy(x: x, y: y); c.scaleBy(x: scale, y: scale); own.draw(with: .cropBox, to: c) }
    }
    let here = ink(one), fit = min(Double(width) / size.width, Double(height) / size.height), first = drawn(fit, 0, 0), there = ink(first)
    var best = (off: Double.infinity, far: 0.0, scale: 0.0)
    for more in [here.width / max(1, there.width), here.height / max(1, there.height), 1] {
        let scale = fit * more, x = here.midX - there.midX * more, y = here.midY - there.midY * more
        for dx in [-0.5, 0, 0.5] { for dy in [-0.5, 0, 0.5] {
            let two = drawn(scale, x + dx, y + dy)
            var sum = 0, far = 0
            for (a, b) in zip(one, two) { let off = abs(Int(a) - Int(b)); sum += off; if off > 64 { far += 1 } }
            let off = Double(sum) / Double(one.count)
            if off < best.off { best = (off, Double(far) / Double(one.count), scale / dpi * 72) }
        } }
    }
    print(String(format: "page %d of the print, %d of the original: sheet %.0f x %.0f mm, page %.0f x %.0f mm, at %.1f %%, mean difference %.2f, points far off %.2f %%", place + 1, number + 1,
                 sheet.width / 72 * 25.4, sheet.height / 72 * 25.4, size.width / 72 * 25.4, size.height / 72 * 25.4, best.scale * 100, best.off, best.far * 100))
}
