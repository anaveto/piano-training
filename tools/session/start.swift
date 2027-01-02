import Foundation

/// How a program of tools/ was started: its words and the files of the app. What is missing or cannot be read is told in words and ends the program with 2: a wrong start is no fault of the app, and no crash.
/// `CommandLine` and `Bundle` go before those of Swift and of Foundation, so `CommandLine.arguments[1]` is written as ever. tools/start_test.py starts every program in each wrong way.
func stop(_ why: String) -> Never {
    print("BAD  wrong start: \(why). How it is started: the first lines of its file in tools/")
    leave(2)
}
/// `cases`: how many were looked at. Where a word chooses the part, one that names none would run nothing, and pass.
func needs(_ cases: Int) { if cases == 0 { stop("no part is named “\(CommandLine.arguments.dropFirst().joined(separator: " "))”") } }
/// The same behind `??`.
func stop<Content>(_ why: String) -> Content { stop(why) as Never }

enum CommandLine {
    static let arguments = Words(all: Swift.CommandLine.arguments)

    struct Words: RandomAccessCollection {
        let all: [String]
        /// How many stand before them.
        var skipped = 0
        var startIndex: Int { 0 }
        var endIndex: Int { all.count }
        subscript(_ place: Int) -> String {
            guard all.indices.contains(place) else { stop("argument \(Swift.max(place, all.count) + skipped) is missing") }
            return all[place]
        }
    }

    /// The place of an argument; one below 0 counts from the last.
    private static func word(_ place: Int) -> String {
        let place = place < 0 ? Swift.max(arguments.count, 1 - place) + place : place
        return arguments[place]
    }
    static func number(_ place: Int) -> Int {
        guard let number = Int(word(place)) else { stop("“\(word(place))” is no number") }
        return number
    }
    /// A file or a folder that has to be there.
    static func file(_ place: Int) -> URL {
        guard FileManager.default.fileExists(atPath: word(place)) else { stop("there is no \(word(place))") }
        return URL(fileURLWithPath: word(place))
    }
    /// A folder to write into; it is made if it is not there.
    static func folder(_ place: Int) -> URL {
        let folder = URL(fileURLWithPath: word(place))
        reading("the folder \(word(place))") { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        return folder
    }
    /// A number above 0.
    static func count(_ place: Int) -> Int {
        let count = number(place)
        return count > 0 ? count : stop("“\(count)” is no number above 0")
    }
    /// PART and PARTS: 0 and 1 are all of it.
    static func part(_ place: Int) -> (Int, Int) {
        let (part, parts) = (number(place), number(place + 1))
        return (0..<Swift.max(0, parts)).contains(part) ? (part, parts) : stop("there is no part \(part) of \(parts): the first one is 0, the last one \(parts - 1)")
    }
    /// FROM-TO, or one number.
    static func numbers(_ place: Int) -> [Int] {
        let numbers = word(place).split(separator: "-").map { Int($0) ?? 0 }
        return !numbers.isEmpty && numbers.allSatisfy { $0 > 0 } && numbers[0] <= numbers.last! ? numbers : stop("“\(word(place))” is not FROM-TO")
    }
    /// The lines of a file, each with at least so many columns, a tab between them. One without lines is told: there would be nothing to check.
    static func rows(_ place: Int, _ columns: Int = 1) -> [[String]] {
        let rows = text(place).split(separator: "\n").map { $0.components(separatedBy: "\t") }
        guard !rows.isEmpty else { stop("\(word(place)) is empty") }
        if let line = rows.firstIndex(where: { $0.count < columns }) { stop("line \(line + 1) of \(word(place)) has \(rows[line].count) columns, not \(columns)") }
        return rows
    }
    /// Repertoire.list.
    static func pieces(_ place: Int) -> PieceList {
        let list = PieceList(file(place))
        return list.works.isEmpty ? stop("\(word(place)) is no list of pieces") : list
    }
    /// Performances.data.
    static func recordings(_ place: Int) -> Performances {
        let all = Performances(file(place))
        return all.all.isEmpty && all.solos.isEmpty ? stop("\(word(place)) has no recordings") : all
    }
    /// A shelf of scores, as Repertoire.pieces.
    static func scores(_ place: Int) -> Scores {
        let file = file(place)
        return Scores(reading(file.path) { try Data(contentsOf: file, options: .mappedIfSafe) }) ?? stop("\(word(place)) is no shelf of scores")
    }
    struct Scores {
        private struct Entry: Decodable { let id: String, offset: Int, length: Int }
        private let file: Data, entries: [String: Entry]
        let names: [String]

        init?(_ file: Data) {
            guard file.count > 8, file.prefix(4) == Data("PCS1".utf8) else { return nil }
            let length = Int(UInt32(littleEndian: file.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }))
            guard 8 + length <= file.count, let all = try? JSONDecoder().decode([Entry].self, from: file[8..<8 + length]) else { return nil }
            (self.file, names, entries) = (file, all.map(\.id), Dictionary(all.map { ($0.id, $0) }) { $1 })
        }
        subscript(_ name: String) -> Sheet? {
            guard let entry = entries[name], entry.offset + entry.length <= file.count, let text = try? (Data(file[entry.offset..<entry.offset + entry.length]) as NSData).decompressed(using: .lzma) as Data else { return nil }
            return try? Sheet(file: text)
        }
    }
    static func text(_ place: Int) -> String {
        let file = file(place)
        return reading(file.path) { try String(contentsOf: file, encoding: .utf8) }
    }
}

/// What was given to the program is read here: a file that is cut off or of another kind is told, too.
@discardableResult func reading<Content>(_ name: String, _ read: () throws -> Content) -> Content {
    do { return try read() } catch { stop("\(name) cannot be read or written: \(error)") }
}

/// An empty folder of its own, which goes with the program's home (steady.swift).
func ownFolder() -> URL { URL(fileURLWithPath: NSHomeDirectory()).appending(path: UUID().uuidString) }

/// The app's files are those of the tree that the program was built in, wherever it lies and is started, or those in the folder APP_FILES.
enum Bundle {
    static let main: Foundation.Bundle = {
        let files = FileManager.default, tree = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let folder = files.temporaryDirectory.appending(path: "steady-files-\(getpid())"), app = ProcessInfo.processInfo.environment["APP_FILES"].map { URL(fileURLWithPath: $0) } ?? tree.appending(path: "PianoTraining")
        try? files.removeItem(at: folder)
        guard let all = try? files.contentsOfDirectory(at: app, includingPropertiesForKeys: nil), (try? files.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else { stop("the tree that it was built in is gone: \(tree.path)") }
        for one in all.filter({ $0.pathExtension != "swift" }) + [tree.appending(path: "Verovio/data")] { try? files.createSymbolicLink(at: folder.appending(path: one.lastPathComponent), withDestinationURL: one) }
        leaving.append { try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory.appending(path: "steady-files-\(getpid())")) }
        let own = Foundation.Bundle(url: folder)!
        guard own.url(forResource: "Bravura", withExtension: "otf") != nil else { stop("the app's files are not in \(app.path)") }
        // The music is not in the public repository: without it the first look at an exercise would end in a crash.
        Log.heard = { if $0.hasPrefix("no exercises"), own.url(forResource: "Bach-2", withExtension: "bank") == nil { stop("the music (PianoTraining/*.bank and more) is not in \(app.path)") } }
        return own
    }()
}

extension Engraver {
    /// With Verovio's fonts of that folder.
    static func at(_ folder: URL) -> Engraver {
        guard FileManager.default.fileExists(atPath: folder.appending(path: "fonts/Bravura_metadata.json").path), let own = Engraver(fonts: folder) else { stop("Verovio's fonts are not in \(folder.path)") }
        return own
    }
    /// With those of the tree.
    static var own: Engraver { at(Bundle.main.bundleURL.appending(path: "data")) }
}
