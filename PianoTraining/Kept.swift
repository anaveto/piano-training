import Foundation
import os

/// Files with progress. One that cannot be read is kept beside the others, and the state of the day before takes its place.
///
/// What an earlier version wrote has to be read by every later one: a new property is optional, or takes its first value in `init(from:)` as in `Course.Item`; a new form reads the old one, as in
/// `Speeds.join`. `tools/check-kept.swift` begins from what each version wrote.
enum Kept {
    /// What was not read since the app started, for the home screen: what it is, in the words of the app, and what takes its place.
    static var lost: [String] { missed.withLock { $0 } }
    private static let missed = OSAllocatedUnfairLock<[String]>(initialState: [])
    static func miss(_ name: String, _ then: String) { missed.withLock { $0.append("Could not be read: \(name). \(then)") } }

    /// `name`: goes on after "Could not be read:".
    static func read<Value: Decodable>(_ type: Value.Type, _ file: URL, _ name: String) -> Value? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        do { return try JSONDecoder().decode(type, from: Data(contentsOf: file)) } catch {
            log.error("\(name, privacy: .public) not read: \(error, privacy: .public)")
        }
        let old = older(file)
        do { try FileManager.default.moveItem(at: file, to: file.appendingPathExtension("unread-\(Int(Date.now.timeIntervalSince1970))")) } catch { log.error("\(name, privacy: .public): what was not read is not kept: \(error, privacy: .public)") }
        let value = (try? Data(contentsOf: old)).flatMap { try? JSONDecoder().decode(type, from: $0) }
        log.notice("\(name, privacy: .public): \(value != nil ? "the state of the day before took its place" : "it begins anew, no older state was read", privacy: .public)")
        miss(name, value != nil ? "The state of the day before takes its place." : "It begins anew; the old state is kept.")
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
    static func defaults<Value: Decodable>(_ type: Value.Type, _ key: String, _ name: String) -> Value? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        do { return try JSONDecoder().decode(type, from: data) } catch {
            log.error("\(key, privacy: .public) not read: \(error, privacy: .public)")
            putAside(data, key)
            miss(name, "It begins anew; the old state is kept.")
            return nil
        }
    }

    private static func putAside(_ data: Data, _ key: String) {
        UserDefaults.standard.set(data, forKey: "\(key).unread-\(Int(Date.now.timeIntervalSince1970))")
        UserDefaults.standard.removeObject(forKey: key)
    }

    /// A list there, entry by entry. One that cannot be read is put aside and leaves the others as they are; the version that reads it takes it back, unless there is a newer one by then.
    /// `older`: takes an entry that an earlier version kept in another form.
    static func list<Value: Codable>(_ key: String, _ name: String, older: (String, Data) -> Bool = { _, _ in false }) -> [String: Value] {
        let aside = key + ".unread", now = UserDefaults.standard.data(forKey: key), before = UserDefaults.standard.data(forKey: aside)
        if before == nil, let all = now.flatMap({ try? JSONDecoder().decode([String: Value].self, from: $0) }) { return all }
        var all: [String: Value] = [:], left: [String: Any] = [:], new = 0, count = 0
        for (data, isNow) in [(before, false), (now, true)] {
            guard let data else { continue }
            guard let saved = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                log.error("\(key, privacy: .public) not read: it is no list")
                putAside(data, key)
                miss(name, "It begins anew; the old state is kept.")
                continue
            }
            if isNow { count = saved.count }
            for (id, own) in saved {
                do {
                    let data = try JSONSerialization.data(withJSONObject: own, options: .fragmentsAllowed)
                    do { (all[id], left[id]) = (try JSONDecoder().decode(Value.self, from: data), nil) } catch {
                        if older(id, data) { left[id] = nil; continue }
                        left[id] = own
                        if isNow { new += 1 }
                        log.error("\(key, privacy: .public): \(id, privacy: .public) not read, put aside: \(error, privacy: .public)")
                    }
                } catch { log.error("\(key, privacy: .public): \(id, privacy: .public) \(error, privacy: .public)") }
            }
        }
        guard now != nil || before != nil else { return [:] }
        // First what is put aside: broken off between the two, nothing is lost.
        if left.isEmpty { UserDefaults.standard.removeObject(forKey: aside) } else if let data = try? JSONSerialization.data(withJSONObject: left) { UserDefaults.standard.set(data, forKey: aside) }
        set(all, key)
        if new > 0 { miss("\(new) of \(count) \(name)", "What is missing begins anew; the old state is kept.") }
        return all
    }

    /// What cannot be written leaves the old value there.
    static func set(_ value: some Encodable, _ key: String) {
        do { UserDefaults.standard.set(try JSONEncoder().encode(value), forKey: key) } catch {
            log.error("\(key, privacy: .public) not written, the old value stays: \(error, privacy: .public)")
        }
    }
}
