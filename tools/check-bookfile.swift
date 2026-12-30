// What the app finds in a book that came as a PDF (BookFile.swift): its title and its pieces with their pages.
//   swiftc -O -swift-version 5 -o check-bookfile check-bookfile.swift(as main.swift) ../PianoTraining/BookFile.swift part.swift; check-bookfile FILE.pdf [all]...
//   part.swift: struct Book { struct Part { var title: String, page: Int, count: Int } }
import os
import PDFKit

let log = Logger(OSLog.disabled)
let isWhole = CommandLine.arguments.contains("all")
for path in CommandLine.arguments.dropFirst() where path != "all" {
    guard let document = PDFDocument(url: URL(fileURLWithPath: path)) else { print("not opened:", path); continue }
    var file = BookFile(document)
    let began = Date(), title = file.title(), parts = file.parts()
    print("“\(title ?? "-")”, \(document.pageCount) pages, \(parts.count) pieces, \(String(format: "%.1f", Date().timeIntervalSince(began))) s")
    for part in isWhole ? parts[...] : parts.prefix(6) + parts.suffix(4) { print("   page \(part.page + 1), \(part.count):", part.title) }
}
