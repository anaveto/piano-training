import Foundation

/// What words mean, as numbers: a table made from a model of sentences (tools/make-meaning.py), in which words that are used alike lie close together. It is looked up, nothing is run and nothing asked of the system.
struct Meaning: Sendable {
    /// The table of the app; nil where the file is missing: the search then finds by letters alone.
    static let table = Bundle.main.url(forResource: "Meaning", withExtension: "vectors").flatMap { try? Data(contentsOf: $0) }.flatMap(Meaning.init)

    /// Searches that people typed for a setting, by its name; two settings may have the same.
    struct Searches: Sendable { let about: String, words: [String] }
    static let searches: [String: [Searches]] = Bundle.main.url(forResource: "Meaning", withExtension: "words").flatMap { try? String(contentsOf: $0, encoding: .utf8) }.map(searches) ?? [:]
    static func searches(_ text: String) -> [String: [Searches]] {
        text.split(separator: "\n").reduce(into: [:]) { all, line in
            let parts = line.components(separatedBy: " | ").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count > 2 else { return }
            all[parts[0], default: []].append(Searches(about: parts[1], words: Array(parts.dropFirst(2))))
        }
    }

    let size: Int
    private let count: Int, text: [UInt8], starts: [Int32], ranks: [UInt16], scales: [Float], numbers: [Int8]
    /// Every whole word of the table, and its place by how frequent it is.
    private(set) var words: [(Letters, Int)] = []

    init?(_ data: Data) {
        guard data.count > 12 else { return nil }
        let head = data.withUnsafeBytes { raw in (0..<3).map { Int(raw.loadUnaligned(fromByteOffset: 4 * $0, as: UInt32.self)) } }
        (count, size) = (head[0], head[1])
        let ranked = 12 + head[2], scaled = ranked + (2 * count + 3) / 4 * 4, numbered = scaled + 4 * count
        guard data.count == numbered + count * size else { return nil }
        let all = [UInt8](data)
        text = Array(all[12..<ranked])
        let count = count
        (ranks, scales, numbers) = all.withUnsafeBytes { raw in
            (Array(raw[ranked..<(ranked + 2 * count)].bindMemory(to: UInt16.self)), Array(raw[scaled..<numbered].bindMemory(to: Float.self)), Array(raw[numbered...].bindMemory(to: Int8.self)))
        }
        var starts: [Int32] = [0]
        starts.reserveCapacity(count + 1)
        for (at, sign) in text.enumerated() where sign == 10 && starts.count <= count { starts.append(Int32(at + 1)) }
        guard starts.count == count + 1 else { return nil }
        self.starts = starts
        for at in 0..<count {
            let word = text[Int(starts[at])..<(Int(starts[at + 1]) - 1)]
            if word.count > 2, word.allSatisfy({ $0 > 96 && $0 < 123 }) { words.append((Letters(String(decoding: word, as: UTF8.self)), Int(ranks[at]))) }
        }
    }

    /// The place of a part of a word in the table; one that goes on a word is written with ## before it.
    private func place(_ part: ArraySlice<UInt8>, goesOn: Bool) -> Int? {
        let mark = goesOn ? 2 : 0, length = part.count + mark
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2, start = Int(starts[middle]), end = Int(starts[middle + 1]) - 1
            var order = 0, at = 0
            while order == 0, at < length, start + at < end {
                order = Int(text[start + at]) - Int(at < mark ? 35 : part[part.startIndex + at - mark])
                at += 1
            }
            if order == 0 { order = end - start - length }
            if order == 0 { return middle }
            if order < 0 { low = middle + 1 } else { high = middle }
        }
        return nil
    }

    /// The parts of a word, each as long as the table has it.
    private func parts(_ word: String) -> [Int] {
        let letters = Array(word.utf8)
        var parts: [Int] = [], at = 0
        while at < letters.count {
            var end = letters.count, found: Int?
            while end > at, found == nil { found = place(letters[at..<end], goesOn: at > 0); if found == nil { end -= 1 } }
            guard let found else { return [] }
            parts.append(found); at = end
        }
        return parts
    }

    /// The sum of the parts of some words, of length 1; nothing where the table has none of them.
    func vector(_ words: [String]) -> [Float]? {
        var sum = [Float](repeating: 0, count: size), isEmpty = true
        for word in words { for part in parts(word) {
            isEmpty = false
            let scale = scales[part], start = part * size
            numbers.withUnsafeBufferPointer { from in sum.withUnsafeMutableBufferPointer { to in for at in 0..<to.count { to[at] += scale * Float(from[start + at]) } } }
        } }
        let length = sum.reduce(0) { $0 + $1 * $1 }.squareRoot()
        return isEmpty || length == 0 ? nil : sum.map { $0 / length }
    }

    /// The place of a whole word by how frequent it is; nil where the table does not have it.
    func rank(_ word: String) -> Int? { place(Array(word.utf8)[...], goesOn: false).map { Int(ranks[$0]) } }
}
