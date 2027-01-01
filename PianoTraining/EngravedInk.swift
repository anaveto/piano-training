import CoreGraphics
import Foundation

/// What a program for notes drew on a page of a PDF: each sign of its fonts, each line and each area, and where. No picture is looked at.
/// In points from the top left corner of the page as it is seen.
struct EngravedInk {
    /// A sign of a font. `at`: where it begins, on its base line.
    struct Glyph {
        var font: String, text: String, name: String?, code: Int, at: CGPoint, size: Double, width: Double
        /// The sign in a font for notes, nothing in one for letters.
        var sign: EngravedSign?
        var x: Double { at.x }
        var y: Double { at.y }
        var isOrnament: Bool { [.mark("turn"), .mark("trill-mark"), .mark("mordent"), .mark("inverted-mordent"), .mark("inverted-turn")].contains(sign) }
        /// One for quarters of a tone, or by a name that is not known here; brackets around one change nothing.
        var isUnknownAccidental: Bool {
            guard sign == .other else { return false }
            if let name, name.hasPrefix("accidentals.") { return !name.contains("paren") }
            return text.unicodeScalars.first.map { (0xE265...0xE2FF).contains($0.value) && !(0xE26A...0xE26D).contains($0.value) } ?? false
        }
    }
    struct Stroke {
        var from: CGPoint, to: CGPoint, width: Double
        var isLevel: Bool { abs(from.y - to.y) < 0.05 && abs(from.x - to.x) > 0.2 }
        var isUpright: Bool { abs(from.x - to.x) < 0.05 && abs(from.y - to.y) > 0.2 }
        var left: Double { min(from.x, to.x) }
        var right: Double { max(from.x, to.x) }
        var top: Double { min(from.y, to.y) }
        var bottom: Double { max(from.y, to.y) }
    }
    /// A filled area, or a curve that was drawn as a line.
    struct Shape {
        var points: [CGPoint], isCurved: Bool, isFilled: Bool
        var box: CGRect { points.dropFirst().reduce(CGRect(origin: points[0], size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) } }
    }

    var size = CGSize.zero
    var glyphs: [Glyph] = [], strokes: [Stroke] = [], shapes: [Shape] = []
    /// Pictures on the page: a scan is one of its size.
    var pictures: [CGRect] = []

    init(_ page: CGPDFPage) {
        let box = page.getBoxRect(.cropBox), isTurned = page.rotationAngle % 180 != 0
        size = isTurned ? CGSize(width: box.height, height: box.width) : box.size
        let upright = page.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: size), rotate: 0, preserveAspectRatio: true)
        let reader = Reader(upright.concatenating(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: size.height)))
        reader.read(CGPDFContentStreamCreateWithPage(page))
        (glyphs, strokes, shapes, pictures) = (reader.glyphs, Self.single(reader.strokes), reader.shapes, reader.pictures)
    }

    /// Some programs draw a line as its area and again as its edges: lines beside each other that touch and are equally long are one.
    private static func single(_ all: [Stroke]) -> [Stroke] {
        var out = all.filter { !$0.isUpright && !$0.isLevel }
        for isUpright in [true, false] {
            /// Where it stands, how thick it is, and its two ends.
            typealias Line = (at: Double, width: Double, from: Double, to: Double)
            let lines = all.filter { isUpright ? $0.isUpright : $0.isLevel }.map { line -> Line in isUpright ? (line.from.x, line.width, line.top, line.bottom) : (line.from.y, line.width, line.left, line.right) }.sorted { $0.at < $1.at }
            var kept: [Line] = []
            for line in lines {
                var place = kept.count - 1, isKnown = false
                while place >= 0, line.at - kept[place].at < 1.5 {
                    let other = kept[place]
                    if abs(other.from - line.from) < 0.35, abs(other.to - line.to) < 0.35, line.at - other.at < (line.width + other.width) / 2 + 0.1 {
                        let low = min(other.at - other.width / 2, line.at - line.width / 2), high = max(other.at + other.width / 2, line.at + line.width / 2)
                        kept[place] = ((low + high) / 2, high - low, min(other.from, line.from), max(other.to, line.to))
                        isKnown = true
                        break
                    }
                    place -= 1
                }
                if !isKnown { kept.append(line) }
            }
            out += kept.map { line in
                isUpright ? Stroke(from: CGPoint(x: line.at, y: line.from), to: CGPoint(x: line.at, y: line.to), width: line.width) : Stroke(from: CGPoint(x: line.from, y: line.at), to: CGPoint(x: line.to, y: line.at), width: line.width)
            }
        }
        return out
    }

    /// Follows the commands of a page.
    private final class Reader {
        struct State {
            var matrix: CGAffineTransform, width = 1.0, font: Font? = nil, size = 1.0, between = 0.0, words = 0.0, wide = 1.0, leading = 0.0, rise = 0.0, mode = 0
        }
        var state: State, kept: [State] = []
        var text = CGAffineTransform.identity, line = CGAffineTransform.identity
        /// The path so far: its points on the page, whether a part of it is a curve.
        var paths: [(points: [CGPoint], isCurved: Bool, isClosed: Bool)] = []
        var glyphs: [Glyph] = [], strokes: [Stroke] = [], shapes: [Shape] = [], pictures: [CGRect] = []
        private var fonts: [CGPDFDictionaryRef: Font] = [:]
        /// What is being read: the page, and the forms one inside the other.
        private var streams: [CGPDFContentStreamRef] = []
        private var seen: Set<String> = []

        init(_ matrix: CGAffineTransform) { state = State(matrix: matrix) }

        func read(_ stream: CGPDFContentStreamRef) {
            guard streams.count < 8, let table = CGPDFOperatorTableCreate() else { return }
            // A page without commands gives none to read, and `removeLast` ends the app on such a one.
            let outer = streams
            streams.append(stream)
            defer { streams = outer }
            for (name, call) in Self.calls { CGPDFOperatorTableSetCallback(table, name, call) }
            let scanner = CGPDFScannerCreate(stream, table, Unmanaged.passUnretained(self).toOpaque())
            CGPDFScannerScan(scanner)
            CGPDFScannerRelease(scanner)   // no fault: gives memory back
            CGPDFOperatorTableRelease(table)   // no fault: gives memory back
        }

        /// Of a form, or where it has none of that name, of what it stands in.
        func resource(_ kind: String, _ name: UnsafePointer<CChar>) -> CGPDFObjectRef? { streams.reversed().lazy.compactMap { CGPDFContentStreamGetResource($0, kind, name) }.first }

        static func own(_ info: UnsafeMutableRawPointer?) -> Reader { Unmanaged<Reader>.fromOpaque(info!).takeUnretainedValue() }
        static func numbers(_ scanner: CGPDFScannerRef, _ count: Int) -> [Double] {
            Array((0..<count).map { _ in var value: CGPDFReal = 0; return CGPDFScannerPopNumber(scanner, &value) ? Double(value) : 0 }.reversed())
        }
        /// Whether it can be on a page, the largest of which has 14,400 points: a damaged file has numbers that no whole number holds.
        static func isPlace(_ all: CGFloat...) -> Bool { all.allSatisfy { abs($0) < 100_000 } }
        static func matrix(_ n: [Double]) -> CGAffineTransform { CGAffineTransform(a: n[0], b: n[1], c: n[2], d: n[3], tx: n[4], ty: n[5]) }

        static let calls: [(String, CGPDFOperatorCallback)] = [
            ("q", { _, info in let own = own(info); own.kept.append(own.state) }),
            ("Q", { _, info in let own = own(info); if let last = own.kept.popLast() { own.state = last } }),
            ("cm", { scanner, info in let own = own(info); own.state.matrix = matrix(numbers(scanner, 6)).concatenating(own.state.matrix) }),
            ("w", { scanner, info in own(info).state.width = numbers(scanner, 1)[0] }),
            ("m", { scanner, info in let n = numbers(scanner, 2); own(info).begin(n[0], n[1]) }),
            ("l", { scanner, info in let n = numbers(scanner, 2); own(info).go([(n[0], n[1])], false) }),
            ("c", { scanner, info in let n = numbers(scanner, 6); own(info).go([(n[0], n[1]), (n[2], n[3]), (n[4], n[5])], true) }),
            ("v", { scanner, info in let n = numbers(scanner, 4); own(info).go([(n[0], n[1]), (n[2], n[3])], true) }),
            ("y", { scanner, info in let n = numbers(scanner, 4); own(info).go([(n[0], n[1]), (n[2], n[3])], true) }),
            ("h", { _, info in own(info).close() }),
            ("re", { scanner, info in
                let n = numbers(scanner, 4), own = own(info)
                own.begin(n[0], n[1])
                own.go([(n[0] + n[2], n[1]), (n[0] + n[2], n[1] + n[3]), (n[0], n[1] + n[3])], false)
                own.close()
            }),
            ("S", { _, info in own(info).paint(line: true, area: false) }), ("s", { _, info in own(info).close(); own(info).paint(line: true, area: false) }),
            ("f", { _, info in own(info).paint(line: false, area: true) }), ("F", { _, info in own(info).paint(line: false, area: true) }),
            ("f*", { _, info in own(info).paint(line: false, area: true) }),
            ("B", { _, info in own(info).paint(line: true, area: true) }), ("B*", { _, info in own(info).paint(line: true, area: true) }),
            ("b", { _, info in own(info).close(); own(info).paint(line: true, area: true) }), ("b*", { _, info in own(info).close(); own(info).paint(line: true, area: true) }),
            ("n", { _, info in own(info).paths = [] }),
            ("BT", { _, info in (own(info).text, own(info).line) = (.identity, .identity) }),
            ("Tf", { scanner, info in
                let own = own(info)
                own.state.size = numbers(scanner, 1)[0]
                var name: UnsafePointer<CChar>?
                guard CGPDFScannerPopName(scanner, &name), let name, let object = own.resource("Font", name) else { return }
                var font: CGPDFDictionaryRef?
                guard CGPDFObjectGetValue(object, .dictionary, &font), let font else { return }
                own.state.font = own.font(font)
            }),
            ("Tm", { scanner, info in let own = own(info); own.line = matrix(numbers(scanner, 6)); own.text = own.line }),
            ("Td", { scanner, info in let n = numbers(scanner, 2); own(info).move(n[0], n[1]) }),
            ("TD", { scanner, info in let n = numbers(scanner, 2); own(info).state.leading = -n[1]; own(info).move(n[0], n[1]) }),
            ("T*", { _, info in own(info).move(0, -own(info).state.leading) }),
            ("TL", { scanner, info in own(info).state.leading = numbers(scanner, 1)[0] }), ("Tc", { scanner, info in own(info).state.between = numbers(scanner, 1)[0] }),
            ("Tw", { scanner, info in own(info).state.words = numbers(scanner, 1)[0] }), ("Tz", { scanner, info in own(info).state.wide = numbers(scanner, 1)[0] / 100 }),
            ("Ts", { scanner, info in own(info).state.rise = numbers(scanner, 1)[0] }), ("Tr", { scanner, info in own(info).state.mode = Int(exactly: numbers(scanner, 1)[0]) ?? 0 }),
            ("Tj", { scanner, info in own(info).show(scanner) }),
            ("'", { scanner, info in own(info).move(0, -own(info).state.leading); own(info).show(scanner) }),
            ("\"", { scanner, info in
                var text: CGPDFStringRef?
                guard CGPDFScannerPopString(scanner, &text), let text else { return }
                let own = own(info), n = numbers(scanner, 2)
                (own.state.words, own.state.between) = (n[0], n[1])
                own.move(0, -own.state.leading)
                own.show(text)
            }),
            ("TJ", { scanner, info in
                var array: CGPDFArrayRef?
                guard CGPDFScannerPopArray(scanner, &array), let array else { return }
                let own = own(info)
                for place in 0..<CGPDFArrayGetCount(array) {
                    var text: CGPDFStringRef?, number: CGPDFReal = 0
                    if CGPDFArrayGetString(array, place, &text), let text { own.show(text) } else if CGPDFArrayGetNumber(array, place, &number) { own.advance(-Double(number) / 1000 * own.state.size * own.state.wide) }
                }
            }),
            ("Do", { scanner, info in
                var name: UnsafePointer<CChar>?, stream: CGPDFStreamRef?, kind: UnsafePointer<CChar>?
                let own = own(info)
                guard CGPDFScannerPopName(scanner, &name), let name, let object = own.resource("XObject", name), CGPDFObjectGetValue(object, .stream, &stream), let stream,
                      let about = CGPDFStreamGetDictionary(stream), CGPDFDictionaryGetName(about, "Subtype", &kind), let kind else { return }
                guard String(cString: kind) == "Form" else { let box = CGRect(x: 0, y: 0, width: 1, height: 1).applying(own.state.matrix); return isPlace(box.minX, box.minY, box.maxX, box.maxY) ? own.pictures.append(box) : () }
                let before = (own.state, own.kept, own.text, own.line)
                var array: CGPDFArrayRef?, inside: CGPDFDictionaryRef?
                if CGPDFDictionaryGetArray(about, "Matrix", &array), let array {
                    own.state.matrix = matrix((0..<6).map { var value: CGPDFReal = 0; return CGPDFArrayGetNumber(array, $0, &value) ? Double(value) : 0 }).concatenating(own.state.matrix)
                }
                if !CGPDFDictionaryGetDictionary(about, "Resources", &inside) { inside = nil }
                let form = CGPDFContentStreamCreateWithStream(stream, inside ?? about, CGPDFScannerGetContentStream(scanner))
                own.read(form)
                CGPDFContentStreamRelease(form)   // no fault: gives memory back
                (own.state, own.kept, own.text, own.line) = before
            }),
        ]

        // MARK: Lines and areas

        func begin(_ x: Double, _ y: Double) { paths.append(([CGPoint(x: x, y: y).applying(state.matrix)], false, false)) }
        func go(_ points: [(Double, Double)], _ isCurved: Bool) {
            guard !paths.isEmpty else { return }
            paths[paths.count - 1].points += points.map { CGPoint(x: $0.0, y: $0.1).applying(state.matrix) }
            if isCurved { paths[paths.count - 1].isCurved = true }
        }
        func close() { if !paths.isEmpty { paths[paths.count - 1].isClosed = true } }
        func paint(line: Bool, area: Bool) {
            defer { paths = [] }
            let scale = Double(abs(state.matrix.a * state.matrix.d - state.matrix.b * state.matrix.c)).squareRoot()
            for path in paths where path.points.count > 1 && Self.isPlace(state.width * scale) && path.points.allSatisfy({ Self.isPlace($0.x, $0.y) }) {
                if area { fill(path.points, path.isCurved) } else if line {
                    if path.isCurved { shapes.append(Shape(points: path.points, isCurved: true, isFilled: false)); continue }
                    for (from, to) in zip(path.points, path.points.dropFirst() + (path.isClosed ? [path.points[0]] : [])) { strokes.append(Stroke(from: from, to: to, width: state.width * scale)) }
                }
            }
        }
        /// A thin box is a line: some programs draw stems and lines of the staff so.
        private func fill(_ points: [CGPoint], _ isCurved: Bool) {
            let shape = Shape(points: points, isCurved: isCurved, isFilled: true), box = shape.box
            let corners = points.count == 5 && points[0] == points[4] ? Array(points.dropLast()) : points
            if !isCurved, corners.count == 4, corners.allSatisfy({ point in [box.minX, box.maxX].contains { abs($0 - point.x) < 0.02 } && [box.minY, box.maxY].contains { abs($0 - point.y) < 0.02 } }) {
                if box.width < 1.2, box.height > 3 * box.width { return strokes.append(Stroke(from: CGPoint(x: box.midX, y: box.minY), to: CGPoint(x: box.midX, y: box.maxY), width: box.width)) }
                if box.height < 1.2, box.width > 3 * box.height { return strokes.append(Stroke(from: CGPoint(x: box.minX, y: box.midY), to: CGPoint(x: box.maxX, y: box.midY), width: box.height)) }
            }
            shapes.append(shape)
        }

        // MARK: Signs of fonts

        func move(_ x: Double, _ y: Double) { line = CGAffineTransform(translationX: x, y: y).concatenating(line); text = line }
        func advance(_ by: Double) { text = CGAffineTransform(translationX: by, y: 0).concatenating(text) }
        func show(_ scanner: CGPDFScannerRef) {
            var text: CGPDFStringRef?
            if CGPDFScannerPopString(scanner, &text), let text { show(text) }
        }
        func show(_ string: CGPDFStringRef) {
            guard let font = state.font, let start = CGPDFStringGetBytePtr(string) else { return }
            let bytes = Array(UnsafeBufferPointer(start: start, count: CGPDFStringGetLength(string)))
            for code in font.isWide ? stride(from: 0, to: bytes.count - 1, by: 2).map({ Int(bytes[$0]) << 8 | Int(bytes[$0 + 1]) }) : bytes.map(Int.init) {
                let place = CGAffineTransform(a: state.size * state.wide, b: 0, c: 0, d: state.size, tx: 0, ty: state.rise).concatenating(text).concatenating(state.matrix)
                let own = font.sign(code), high = Double(hypot(place.c, place.d)), wide = font.width(code) / 1000
                let glyph = Glyph(font: font.name, text: own.text, name: own.name, code: code, at: CGPoint(x: place.tx, y: place.ty), size: high, width: wide * Double(hypot(place.a, place.b)), sign: own.sign)
                // Some printers' programs draw each sign twice, its area and its edge.
                if state.mode != 3, Self.isPlace(place.tx, place.ty, high, glyph.width), seen.insert("\(font.name) \(code) \(Int((place.tx * 20).rounded())) \(Int((place.ty * 20).rounded()))").inserted { glyphs.append(glyph) }
                advance((wide * state.size + state.between + (code == 32 && !font.isWide ? state.words : 0)) * state.wide)
            }
        }
        private func font(_ about: CGPDFDictionaryRef) -> Font {
            if let known = fonts[about] { return known }
            let new = Font(about)
            fonts[about] = new   // no fault: spares reading the font again
            return new
        }
    }

    /// What the codes of a font mean, and how wide its signs are.
    private final class Font {
        let name: String, isWide: Bool
        private var widths: [Int: Double] = [:], usual = 500.0, texts: [Int: String] = [:], names: [Int: String] = [:], isMac = false
        private var known: [Int: (text: String, name: String?, sign: EngravedSign?)] = [:]

        init(_ about: CGPDFDictionaryRef) {
            func word(_ from: CGPDFDictionaryRef, _ key: String) -> String? { var own: UnsafePointer<CChar>?; return CGPDFDictionaryGetName(from, key, &own) ? own.map { String(cString: $0) } : nil }
            func number(_ from: CGPDFArrayRef, _ place: Int) -> Double? { var own: CGPDFReal = 0; return CGPDFArrayGetNumber(from, place, &own) ? Double(own) : nil }
            func integer(_ from: CGPDFArrayRef, _ place: Int) -> Int? { number(from, place).flatMap { Int32(exactly: $0.rounded(.towardZero)) }.map(Int.init) }
            let whole = word(about, "BaseFont") ?? "", parts = whole.split(separator: "+")
            name = String(parts.last ?? "")
            isWide = word(about, "Subtype") == "Type0"
            var stream: CGPDFStreamRef?, array: CGPDFArrayRef?, inside: CGPDFDictionaryRef?, first: CGPDFInteger = 0, form = CGPDFDataFormat.raw
            if CGPDFDictionaryGetStream(about, "ToUnicode", &stream), let stream, let data = CGPDFStreamCopyData(stream, &form) { texts = Self.texts(data as Data) }
            if isWide {
                usual = 1000
                if CGPDFDictionaryGetArray(about, "DescendantFonts", &array), let array, CGPDFArrayGetDictionary(array, 0, &inside), let inside {
                    var all: CGPDFArrayRef?, value: CGPDFReal = 0
                    if CGPDFDictionaryGetNumber(inside, "DW", &value) { usual = Double(value) }
                    if CGPDFDictionaryGetArray(inside, "W", &all), let all {
                        var place = 0
                        while place + 1 < CGPDFArrayGetCount(all), let from = integer(all, place) {
                            var list: CGPDFArrayRef?
                            if CGPDFArrayGetArray(all, place + 1, &list), let list {
                                for index in 0..<CGPDFArrayGetCount(list) { widths[from + index] = number(list, index) }
                                place += 2
                            } else if let to = integer(all, place + 1), let wide = number(all, place + 2), to >= from, to - from < 65_536 {
                                for code in from...to { widths[code] = wide }
                                place += 3
                            } else { break }
                        }
                    }
                }
                return
            }
            if CGPDFDictionaryGetInteger(about, "FirstChar", &first), (0..<65_536).contains(first), CGPDFDictionaryGetArray(about, "Widths", &array), let array {
                for index in 0..<CGPDFArrayGetCount(array) { widths[first + index] = number(array, index) }
            }
            isMac = word(about, "Encoding") == "MacRomanEncoding"
            if CGPDFDictionaryGetDictionary(about, "Encoding", &inside), let inside {
                isMac = word(inside, "BaseEncoding") == "MacRomanEncoding"
                if CGPDFDictionaryGetArray(inside, "Differences", &array), let array {
                    var code = 0
                    for index in 0..<CGPDFArrayGetCount(array) {
                        var own: UnsafePointer<CChar>?
                        if let from = integer(array, index) { code = from } else if CGPDFArrayGetName(array, index, &own), let own { names[code] = String(cString: own); code += 1 }
                    }
                }
            }
        }

        func width(_ code: Int) -> Double { widths[code] ?? usual }
        func sign(_ code: Int) -> (text: String, name: String?, sign: EngravedSign?) {
            if let own = known[code] { return own }
            let name = names[code]
            var text = texts[code] ?? ""
            if text.isEmpty, !isWide, name == nil || Self.letters[name!] == nil { text = String(data: Data([UInt8(code)]), encoding: isMac ? .macOSRoman : .windowsCP1252) ?? "" }
            if text.isEmpty, let name { text = Self.letters[name] ?? "" }
            if let name, let better = Self.letters[name], texts[code] == nil { text = better }
            let own = (text, name, EngravedSign(font: self.name, text: text, name: name))
            known[code] = own   // no fault: spares working it out again
            return own
        }
        /// The few names that a table of differences has for signs of a font for notes.
        private static let letters = ["dotaccent": "\u{2D9}", "integral": "\u{222B}", "oe": "œ", "OE": "Œ", "Oacute": "Ó", "perthousand": "‰", "guilsinglleft": "‹", "summation": "∑", "approxequal": "≈", "registered": "®",
                                      "period": ".", "space": " ", "ampersand": "&", "question": "?", "numbersign": "#", "degree": "°", "asterisk": "*"]

        /// The table from codes to letters.
        private static func texts(_ data: Data) -> [Int: String] {
            guard let all = String(data: data, encoding: .isoLatin1) else { return [:] }
            var out: [Int: String] = [:]
            func text(_ hex: Substring) -> String {
                let units = stride(from: 0, to: hex.count - 3, by: 4).compactMap { UInt16(hex.dropFirst($0).prefix(4), radix: 16) }
                return String(decoding: units, as: UTF16.self)
            }
            func words(_ part: Substring) -> [Substring] { part.split(whereSeparator: { "<> \n\r\t".contains($0) }) }
            for part in all.components(separatedBy: "beginbfchar").dropFirst() {
                let own = words(part[..<(part.range(of: "endbfchar")?.lowerBound ?? part.endIndex)])
                for index in stride(from: 0, to: own.count - 1, by: 2) { if let code = Int(own[index], radix: 16) { out[code] = text(own[index + 1]) } }
            }
            for part in all.components(separatedBy: "beginbfrange").dropFirst() {
                let own = words(part[..<(part.range(of: "endbfrange")?.lowerBound ?? part.endIndex)].replacing("[", with: " [ ").replacing("]", with: " ] ")[...])
                var index = 0
                while index + 2 < own.count, let from = Int(own[index], radix: 16), let to = Int(own[index + 1], radix: 16), to >= from, to - from < 65_536 {
                    index += 2
                    if own[index] == "[" {
                        index += 1
                        var code = from
                        while index < own.count, own[index] != "]" { out[code] = text(own[index]); code += 1; index += 1 }
                        index += 1
                    } else {
                        let start = text(own[index])
                        if let last = start.unicodeScalars.last { for code in from...to { out[code] = String(start.unicodeScalars.dropLast().map(Character.init)) + (Unicode.Scalar(last.value + UInt32(code - from)).map { String($0) } ?? "") } }
                        index += 1
                    }
                }
            }
            return out
        }
    }
}

/// What a sign of a font for notes means.
enum EngravedSign: Equatable {
    /// 1 a whole note, 2 a half, 4 all black ones, 0 a double whole note. A rest: 8, 16 ... besides; -1 the rest of a whole bar is a whole rest.
    /// `mark`: its names in MusicXML, with a space between two that are one sign.
    case clef(String), octave(Int), octaveClef, head(Int), rest(Int), flag(Int, isUp: Bool), accidental(Int), dot, fermata(isAbove: Bool), digit(Int), common, cut, mark(String), pedal(isDown: Bool), other

    /// Nothing for a font of letters.
    init?(font: String, text: String, name: String?) {
        let font = font.lowercased()
        // SMuFL: Bravura, Leland, Petaluma, Finale Maestro ... have one table of codes.
        if let own = text.unicodeScalars.first?.value, (0xE000...0xEFFF).contains(own) { self = Self.smufl[Int(own)] ?? .other; return }
        // LilyPond's font says what each sign is.
        if let name, let own = Self.lily(name) { self = own; return }
        // Its digits have a font of their own in older versions.
        if ["feta", "emmentaler"].contains(where: font.contains), text.count == 1, let own = Int(text) { self = .digit(own); return }
        guard Self.fonts.contains(where: font.hasPrefix), !["text", "chords", "metronome", "figured", "function"].contains(where: font.contains) else { return nil }
        // Sonata's table, which Opus, Maestro, Petrucci and most fonts since 1986 keep: by code on Windows, by the letter of that code on a Mac.
        var code = text.unicodeScalars.first.map { Int($0.value) } ?? -1
        if (0xF000...0xF0FF).contains(code) { code -= 0xF000 } else if code > 127, let mac = text.data(using: .macOSRoman), mac.count == 1, Self.sonata[Int(mac[0])] != nil { code = Int(mac[0]) }
        self = Self.sonata[code] ?? .other
    }

    private static let fonts = ["opus", "maestro", "petrucci", "sonata", "helsinki", "inkpen2", "reprise", "engraver", "broadwaycopyist", "jazz", "norfolk", "pori", "ash", "golden age", "goldenage", "susato", "chaconne", "leipzig", "november"]

    private static let sonata: [Int: EngravedSign] = [
        0x26: .clef("G"), 0x3F: .clef("F"), 0x42: .clef("C"), 0x56: .octaveClef, 0x74: .octaveClef, 0x23: .accidental(1), 0x62: .accidental(-1), 0x6E: .accidental(0), 0xDC: .accidental(2), 0xBA: .accidental(-2),
        0x57: .head(0), 0x77: .head(1), 0xFA: .head(2), 0xCF: .head(4), 0xE3: .rest(0), 0xB7: .rest(1), 0xEE: .rest(2), 0xCE: .rest(4), 0xE4: .rest(8), 0xC5: .rest(16), 0xA8: .rest(32), 0xF4: .rest(64),
        0x6A: .flag(1, isUp: true), 0x4A: .flag(1, isUp: false), 0x72: .flag(2, isUp: true), 0x52: .flag(2, isUp: false), 0x2E: .mark("staccato"), 0x6B: .dot, 0xAA: .dot, 0x55: .fermata(isAbove: true), 0x75: .fermata(isAbove: false),
        0x63: .common, 0x43: .cut, 0x3E: .mark("accent"), 0x2D: .mark("tenuto"), 0x5E: .mark("strong-accent"), 0xA1: .pedal(isDown: true), 0x2A: .pedal(isDown: false), 0x54: .mark("turn"), 0x6D: .mark("inverted-mordent"), 0x4D: .mark("mordent"),
        0xD9: .mark("trill-mark"), 0x76: .mark("strong-accent"), 0xAE: .mark("staccatissimo"), 0x27: .mark("staccatissimo"), 0xF8: .mark("detached-legato"), 0x3C: .mark("detached-legato"),
        0xF9: .mark("accent staccato"), 0xDF: .mark("accent staccato"), 0xAC: .mark("strong-accent staccato"), 0xE8: .mark("strong-accent staccato"),
    ].merging((0...9).map { (0x30 + $0, .digit($0)) }) { a, _ in a }

    private static let smufl: [Int: EngravedSign] = {
        var out: [Int: EngravedSign] = [0xE050: .clef("G"), 0xE051: .octaveClef, 0xE052: .octaveClef, 0xE053: .octaveClef, 0xE054: .octaveClef, 0xE05C: .clef("C"), 0xE062: .clef("F"), 0xE063: .octaveClef, 0xE064: .octaveClef, 0xE065: .octaveClef, 0xE066: .octaveClef, 0xE07A: .clef("G"), 0xE07B: .clef("C"), 0xE07C: .clef("F"),
            0xE0A0: .head(0), 0xE0A1: .head(0), 0xE0A2: .head(1), 0xE0A3: .head(2), 0xE0A4: .head(4), 0xE260: .accidental(-1), 0xE261: .accidental(0), 0xE262: .accidental(1), 0xE263: .accidental(2), 0xE264: .accidental(-2),
            0xE1E7: .dot, 0xE4C0: .fermata(isAbove: true), 0xE4C1: .fermata(isAbove: false), 0xE08A: .common, 0xE08B: .cut, 0xE4E2: .rest(0), 0xE650: .pedal(isDown: true), 0xE655: .pedal(isDown: false), 0xE566: .mark("trill-mark"), 0xE567: .mark("turn"), 0xE568: .mark("inverted-turn"), 0xE569: .mark("inverted-turn"), 0xE56C: .mark("inverted-mordent"), 0xE56D: .mark("mordent")]
        for digit in 0...9 { out[0xE080 + digit] = .digit(digit) }
        for code in 0xE510...0xE513 { out[code] = .octave(8) }
        for code in 0xE514...0xE516 { out[code] = .octave(15) }
        for step in 0..<8 { out[0xE4E3 + step] = .rest(1 << step); out[0xE240 + 2 * step] = .flag(step + 1, isUp: true); out[0xE241 + 2 * step] = .flag(step + 1, isUp: false) }
        // Each above and below the note: the stroke is "spiccato" in MusicXML, a line with a dot "detached-legato"; the sign of a tie into nothing, E4BA, is none of them.
        for (step, name) in ["accent", "staccato", "tenuto", "staccatissimo", "staccatissimo", "spiccato", "strong-accent", "strong-accent staccato", "accent staccato", "detached-legato", "accent tenuto", "stress", "unstress", nil, "strong-accent tenuto"].enumerated() {
            if let name { for code in [0xE4A0 + 2 * step, 0xE4A1 + 2 * step] { out[code] = .mark(name) } }
        }
        return out
    }()

    /// "noteheads.s2", "rests.3", "flags.u4", "accidentals.sharp", "clefs.F_change" ...
    private static func lily(_ name: String) -> EngravedSign? {
        let digits = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
        let parts = name.split(separator: ".", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return digits.firstIndex(of: name).map { .digit($0) } }
        switch parts[0] {
        case "noteheads": return ["s0": .head(1), "sM1": .head(0), "s1": .head(2), "s2": .head(4)][parts[1]] ?? .other
        case "rests": return Int(parts[1].prefix { $0.isNumber }).map { .rest(1 << $0) } ?? .rest(0)
        case "flags": return Int(parts[1].dropFirst()).map { .flag($0 - 2, isUp: parts[1].hasPrefix("u")) } ?? .other
        case "accidentals": return ["sharp": .accidental(1), "flat": .accidental(-1), "natural": .accidental(0), "doublesharp": .accidental(2), "flatflat": .accidental(-2),
                                     // Up to version 2.12 in quarters of a tone.
                                     "2": .accidental(1), "M2": .accidental(-1), "0": .accidental(0), "4": .accidental(2), "M4": .accidental(-2)][parts[1]] ?? .other
        case "clefs": return ["G", "F", "C"].first { parts[1].hasPrefix($0) }.map { .clef($0) } ?? .other
        case "timesig": return parts[1] == "C44" ? .common : parts[1] == "C22" ? .cut : .other
        case "dots": return .dot
        case "scripts": return ["ufermata": .fermata(isAbove: true), "dfermata": .fermata(isAbove: false), "staccato": .mark("staccato"), "tenuto": .mark("tenuto"), "sforzato": .mark("accent"), "trill": .mark("trill-mark"), "turn": .mark("turn"),
                                 "prall": .mark("inverted-mordent"), "mordent": .mark("mordent"), "reverseturn": .mark("inverted-turn"), "slashturn": .mark("inverted-turn"), "umarcato": .mark("strong-accent"), "dmarcato": .mark("strong-accent"),
                                 "ustaccatissimo": .mark("staccatissimo"), "dstaccatissimo": .mark("staccatissimo"), "uportato": .mark("detached-legato"), "dportato": .mark("detached-legato")][parts[1]] ?? .other
        default: return .other
        }
    }
}
