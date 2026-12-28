import Foundation

/// Files with progress. One that cannot be read is kept beside the others, and the state of the day before takes its place.
enum Kept {
    /// What was not read since the app started, and whether an older state was there.
    nonisolated(unsafe) private(set) static var lost: [(name: String, hasOlder: Bool)] = []

    static func read<Value: Decodable>(_ type: Value.Type, _ file: URL, _ name: String) -> Value? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        do { return try JSONDecoder().decode(type, from: Data(contentsOf: file)) } catch {
            log.error("\(name, privacy: .public) not read: \(error, privacy: .public)")
        }
        let old = older(file)
        do { try FileManager.default.moveItem(at: file, to: file.appendingPathExtension("unread-\(Int(Date.now.timeIntervalSince1970))")) } catch { log.error("\(name, privacy: .public): what was not read is not kept: \(error, privacy: .public)") }
        let value = (try? Data(contentsOf: old)).flatMap { try? JSONDecoder().decode(type, from: $0) }
        log.notice("\(name, privacy: .public): \(value != nil ? "the state of the day before took its place" : "it begins anew, no older state was read", privacy: .public)")
        lost.append((name, value != nil))
        return value
    }

    /// The first time on a day the state before it is put aside.
    static func write(_ data: Data, to file: URL) throws {
        let old = older(file), made = (try? old.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        if FileManager.default.fileExists(atPath: file.path), made.map({ !Calendar.current.isDate($0.ofPractice, inSameDayAs: .practice) }) ?? true {
            try? FileManager.default.removeItem(at: old)
            do { try FileManager.default.copyItem(at: file, to: old) } catch { log.error("no copy of the day before: \(file.lastPathComponent, privacy: .public) \(error, privacy: .public)") }
            try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: old.path)
        }
        try data.write(to: file, options: .atomic)
    }

    private static func older(_ file: URL) -> URL { file.appendingPathExtension("before") }

    /// The same for what stands in the app's settings.
    static func defaults<Value: Decodable>(_ type: Value.Type, _ key: String) -> Value? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        do { return try JSONDecoder().decode(type, from: data) } catch {
            log.error("\(key, privacy: .public) not read: \(error, privacy: .public)")
            UserDefaults.standard.set(data, forKey: key + ".unread")
            lost.append((key, false))
            return nil
        }
    }

    /// What cannot be written leaves the old value there.
    static func set(_ value: some Encodable, _ key: String) {
        do { UserDefaults.standard.set(try JSONEncoder().encode(value), forKey: key) } catch {
            log.error("\(key, privacy: .public) not written, the old value stays: \(error, privacy: .public)")
        }
    }
}
