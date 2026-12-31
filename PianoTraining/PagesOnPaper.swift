import PDFKit

/// Pages as they were published on the paper that was chosen: whole, as large as the paper takes them, and in their own colours.
enum PagesOnPaper {
    /// What no printer reaches at the edge, in millimetres.
    static let edge = 5.0

    /// How a scan looks, from a small picture of it. Places in points from the lower left corner of the page as it is read.
    struct Look {
        /// Where something is printed; a speck of dust does not count, nor does the dark edge.
        var ink = CGRect.zero
        /// The sheet without what lay around it.
        var sheet = CGRect.zero
        /// The colour of the sheet.
        var paper = [1.0, 1.0, 1.0]
        var hasEdge = false
        /// Clean, it would look otherwise.
        var isStained: Bool { hasEdge || paper.contains { $0 < 0.93 } }
    }

    /// `cleans`: without the dark edge of a scan, and its yellow paper white.
    static func pdf(_ document: PDFDocument, _ pages: [Int], _ paper: PrintedScore.Paper, title: String, cleans: Bool = false) throws -> Data {
        let out = NSMutableData(), point = PrintedScore.point, area = CGSize(width: paper.page.width * point, height: paper.page.height * point)
        var box = CGRect(x: 0, y: 0, width: paper.sheet.width * point, height: paper.sheet.height * point)
        guard let consumer = CGDataConsumer(data: out), let context = CGContext(consumer: consumer, mediaBox: &box, [kCGPDFContextTitle: title] as CFDictionary) else { throw PrintedScore.Unprintable(description: "no PDF") }
        for side in paper.sides(pages.count) {
            context.beginPDFPage(nil)
            for (place, number) in side.enumerated() {
                guard let number, let page = document.page(at: pages[number]) else { continue }
                context.saveGState()
                context.translateBy(x: CGFloat(place) * area.width, y: 0)
                context.clip(to: CGRect(origin: .zero, size: area))
                draw(page, on: area, turns: paper != .booklet, cleans: cleans, in: context)
                context.restoreGState()
            }
            context.endPDFPage()
        }
        context.closePDF()
        return out as Data
    }

    /// How a page stands to be read.
    static func size(of page: PDFPage) -> CGSize {
        let box = page.bounds(for: .cropBox)
        return page.rotation % 180 == 0 ? box.size : CGSize(width: box.height, height: box.width)
    }

    /// `turns`: a page that is wider than high lies along the paper.
    private static func draw(_ page: PDFPage, on area: CGSize, turns: Bool, cleans: Bool, in context: CGContext) {
        let whole = size(of: page)
        guard whole.width > 0, whole.height > 0 else { return }
        let look = look(at: page, whole), box = cleans ? look.sheet : CGRect(origin: .zero, size: whole), lies = turns && box.width > box.height
        let area = lies ? CGSize(width: area.height, height: area.width) : area
        if lies { context.translateBy(x: area.height, y: 0); context.rotate(by: .pi / 2) }
        let spot = place(box.size, look.ink.isEmpty ? .zero : look.ink.offsetBy(dx: -box.minX, dy: -box.minY), on: area)
        context.translateBy(x: spot.x, y: spot.y)
        context.scaleBy(x: spot.scale, y: spot.scale)
        context.translateBy(x: -box.minX, y: -box.minY)
        context.clip(to: box)
        page.draw(with: .cropBox, to: context)
        guard cleans, look.isStained else { return }
        // Each colour divided by that of the sheet: the sheet comes out white, and the ink as dark as it was.
        context.setBlendMode(.colorDodge)
        context.setFillColor(red: 1 - look.paper[0], green: 1 - look.paper[1], blue: 1 - look.paper[2], alpha: 1)
        context.fill(box)
    }

    /// The whole page in the middle. Only where ink would lie at the edge, out of a printer's reach, is it moved or made smaller.
    static func place(_ page: CGSize, _ ink: CGRect, on area: CGSize) -> (x: CGFloat, y: CGFloat, scale: CGFloat) {
        let edge = edge * PrintedScore.point
        var scale = min(area.width / page.width, area.height / page.height)
        if abs(scale - 1) < 0.012 { scale = 1 }
        if !ink.isEmpty { scale = min(scale, (area.width - 2 * edge) / ink.width, (area.height - 2 * edge) / ink.height) }
        func shift(_ whole: CGFloat, _ page: CGFloat, _ from: CGFloat, _ to: CGFloat) -> CGFloat {
            let middle = (whole - page * scale) / 2
            return ink.isEmpty ? middle : max(edge - from * scale, min(whole - edge - to * scale, middle))
        }
        return (shift(area.width, page.width, ink.minX, ink.maxX), shift(area.height, page.height, ink.minY, ink.maxY), scale)
    }

    static func look(at page: PDFPage, _ own: CGSize) -> Look {
        var look = Look(sheet: CGRect(origin: .zero, size: own))
        let scale = 300 / max(own.width, own.height), width = max(1, Int(own.width * scale)), height = max(1, Int(own.height * scale))
        var bytes = [UInt8](repeating: 255, count: 4 * width * height)
        let isDrawn = bytes.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 4 * width, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.scaleBy(x: scale, y: scale)
            page.draw(with: .cropBox, to: context)
            return true
        }
        guard isDrawn else { return look }
        let dots = (0..<width * height).map { (Int(bytes[4 * $0]) + Int(bytes[4 * $0 + 1]) + Int(bytes[4 * $0 + 2])) / 3 }
        // Paper is what most of the page is that is not dark.
        let light = dots.filter { $0 > 110 }.sorted(), paper = light.isEmpty ? 255 : light[light.count / 2], limit = min(paper - 60, 170)
        var isInk = dots.map { $0 < limit }
        // The dark edge of a scan is no ink: all that hangs together with the border.
        var next = (0..<width).flatMap { [$0, (height - 1) * width + $0] } + (0..<height).flatMap { [$0 * width, $0 * width + width - 1] }, isEdge = [Bool](repeating: false, count: dots.count)
        while let dot = next.popLast() {
            guard isInk[dot] else { continue }
            (isInk[dot], isEdge[dot]) = (false, true)
            let column = dot % width, row = dot / width
            if column > 0 { next.append(dot - 1) }
            if column < width - 1 { next.append(dot + 1) }
            if row > 0 { next.append(dot - width) }
            if row < height - 1 { next.append(dot + width) }
        }
        /// The columns or rows of which this holds, from the first to the last.
        func span(_ count: Int, _ holds: (Int) -> Bool) -> Range<Int>? { (0..<count).first(where: holds).flatMap { first in (0..<count).last(where: holds).map { first..<$0 + 1 } } }
        /// The first row of the dots is the upper one.
        func box(_ columns: Range<Int>, _ rows: Range<Int>) -> CGRect { CGRect(x: CGFloat(columns.lowerBound) / scale, y: CGFloat(height - rows.upperBound) / scale, width: CGFloat(columns.count) / scale, height: CGFloat(rows.count) / scale) }
        if isEdge.count(where: { $0 }) * 50 > dots.count,
           let columns = span(width, { column in (0..<height).count { !isEdge[$0 * width + column] } * 2 > height }), let rows = span(height, { row in (0..<width).count { !isEdge[row * width + $0] } * 2 > width }), columns.count * 3 > width, rows.count * 3 > height {
            (look.hasEdge, look.sheet) = (true, box(columns, rows))
        }
        if let columns = span(width, { column in (0..<height).count { isInk[$0 * width + column] } > 1 }), let rows = span(height, { row in (0..<width).count { isInk[row * width + $0] } > 1 }) { look.ink = box(columns, rows).intersection(look.sheet) }
        let near = (0..<dots.count).filter { abs(dots[$0] - paper) < 12 && !isEdge[$0] }
        if !near.isEmpty { look.paper = (0..<3).map { part in Double(near.reduce(0) { $0 + Int(bytes[4 * $1 + part]) }) / Double(near.count) / 255 } }
        return look
    }
}

/// "3-7, 9" from pages that are counted from 0, and back.
enum PageNumbers {
    static func name(_ pages: [Int]) -> String {
        pages.reduce(into: [ClosedRange<Int>]()) { all, page in
            if let last = all.last, last.upperBound + 1 == page { all[all.count - 1] = last.lowerBound...page } else { all.append(page...page) }
        }.map { $0.count == 1 ? "\($0.lowerBound + 1)" : "\($0.lowerBound + 1)-\($0.upperBound + 1)" }.joined(separator: ", ")
    }
    static func pages(_ text: String, of count: Int) -> [Int] {
        text.components(separatedBy: CharacterSet(charactersIn: ",; ")).flatMap { part -> [Int] in
            let ends = part.components(separatedBy: CharacterSet(charactersIn: "-–")).compactMap { Int($0) }
            guard let first = ends.first, let last = ends.last, max(first, last) < 10_000 else { return [] }
            return first <= last ? Array(first...last) : Array((last...first).reversed())
        }.map { $0 - 1 }.filter { (0..<count).contains($0) }
    }
}
