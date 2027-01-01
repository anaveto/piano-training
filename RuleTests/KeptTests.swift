import Foundation
import Testing

/// After an update everything that the version before kept is still there.
@MainActor struct KeptTests {
    init() { begin() }

    private func keep(_ key: String, _ text: String) { UserDefaults.standard.set(Data(text.utf8), forKey: key) }
    /// What the home screen tells as lost.
    private func told(_ run: () throws -> Void) rethrows -> [String] {
        let before = Kept.lost.count
        try run()
        return Array(Kept.lost.dropFirst(before))
    }

    /// The exercises of a day as a version wrote them until 35.5, all keys of a scale together: G was clean at 60, A flat failed at 51, F did not have its turn yet.
    struct Form: Sendable, CustomTestStringConvertible {
        let version: String, text: String
        var testDescription: String { "version \(version)" }
        func on(_ day: Int, isOver: Bool = false) -> String { "{\"major:run\":\(text.replacingOccurrences(of: "DAY", with: "\(day)").replacingOccurrences(of: "OVER", with: "\(isOver)"))}" }
    }
    nonisolated static let forms = [
        Form(version: "19", text: #"{"before":{},"day":DAY,"failed":[3],"isDoubtful":false,"isOver":OVER,"keys":[8,3,6],"left":0,"limit":51,"queue":[6],"reached":{"8":60},"tempo":51,"walls":{}}"#),
        Form(version: "21", text: #"{"before":{},"day":DAY,"failed":[3],"isDoubtful":false,"isOver":OVER,"keys":[8,3,6],"left":0,"limit":51,"most":288,"per":1,"queue":[6],"reached":{"8":60},"tempo":51,"walls":{}}"#),
        Form(version: "31", text: #"{"before":{},"day":DAY,"failed":[],"fallen":51,"isOver":OVER,"keys":[8,3,6],"left":5,"limit":60,"limits":{},"missed":{"3":51},"most":288,"needs":5,"per":1,"queue":[3,6],"reached":{"8":60},"tempo":48,"top":48,"walls":{}}"#),
        Form(version: "32", text: #"{"before":{},"day":DAY,"failed":[],"fallen":51,"fastest":{"8":60},"isOver":OVER,"keys":[8,3,6],"left":5,"limit":60,"limits":{},"missed":{"3":51},"most":288,"needs":5,"per":1,"queue":[3,6],"reached":{"8":48},"tempo":48,"top":48,"walls":{}}"#),
        Form(version: "35", text: #"{"before":{},"day":DAY,"failed":[],"fallen":51,"fastest":{"8":60},"isOver":OVER,"keys":[8,3,6],"left":5,"limit":60,"limits":{},"missed":{"3":51},"most":400,"needs":5,"per":1,"queue":[3,6],"reached":{"8":48},"slips":{},"tempo":48,"top":48,"walls":{}}"#),
        Form(version: "35.5", text: #"{"before":{},"day":DAY,"failed":[],"fallen":51,"fastest":{"8":60},"isOver":OVER,"keys":[8,3,6],"left":5,"limit":60,"limits":{},"missed":{"3":51},"most":400,"needs":5,"per":1,"queue":[3,6],"reached":{"8":48},"slips":{},"slipsMost":6,"tempo":48,"top":48,"walls":{}}"#),
    ]

    /// "Could not be read. It begins anew": after an update the tempos of the day before were gone. Each key goes on at 60% of what was clean, and a key that failed goes on slower than it failed.
    @Test(arguments: forms) func theNextDayGoesOnWhereTheOldVersionStopped(_ form: Form) throws {
        let today = Speeds(isKept: false).today()
        keep("climbs", form.on(today - 1))
        #expect(told { _ = Speeds() } == [])
        // Also when the app is opened once more.
        let speeds = Speeds()
        #expect(speeds.last["major:run:8"]?.tempo == 60)
        #expect(try #require(speeds.climb("major:run", [8], start: 20, Push())).tempo == 36)
        #expect(try #require(speeds.climb("major:run", [3], start: 60, Push())).tempo < 51)
        #expect(speeds.last["major:run:6"] == nil)
        // The one that failed comes first.
        #expect(speeds.climb("major:run", [8, 3], start: 60, Push())?.key == 3)
    }

    /// The update came between two exercises: what was put away today rests until tomorrow.
    @Test(arguments: forms) func whatWasPutAwayTodayRests(_ form: Form) {
        keep("climbs", form.on(Speeds(isKept: false).today(), isOver: true))
        #expect(told { _ = Speeds() } == [])
        let speeds = Speeds()
        #expect(speeds.rests("major:run", 8) && speeds.rests("major:run", 3) && !speeds.rests("major:run", 6))
        #expect(speeds.climbs(today: "major:run").map(\.key).sorted() == [3, 8])
    }

    /// A piece that was deleted begins from the start if it comes again, also after the app was opened anew; the others stay.
    @Test func whatWasDeletedIsForgottenForGood() {
        Kept.set(["gone": Speeds.Record(isDone: true, due: 5), "stays": Speeds.Record(isDone: true, due: 5)], "records")
        Speeds().forget { $0 == "gone" }
        #expect(Speeds().records.keys.sorted() == ["stays"])
    }

    /// Keys that failed stood in a list of their own.
    @Test func keysThatFailedComeSlower() throws {
        keep("walls", #"{"major:run":{"3":51},"M:broken":{"7":42}}"#)
        #expect(told { _ = Speeds() } == [])
        let speeds = Speeds()
        #expect(try #require(speeds.climb("major:run", [3], start: 60, Push())).tempo < 51)
        #expect(try #require(speeds.climb("M:broken", [7], start: 60, Push())).tempo < 42)
    }

    /// What was played since the update stays; the older state fills in only what is missing.
    @Test(arguments: forms) func whatWasPlayedSinceStays(_ form: Form) {
        keep("climbs", form.on(3))
        keep("walls", #"{"major:run":{"8":45,"9":45}}"#)
        keep("lastSpeeds", #"{"major:run:8":{"tempo":81,"day":5,"isOver":false}}"#)
        _ = Speeds()
        let last = Speeds().last
        #expect(last["major:run:8"]?.tempo == 81)
        #expect(Set(last.keys) == ["major:run:8", "major:run:3", "major:run:9"])
    }

    /// A list of which one entry cannot be read, and what of it is there.
    struct List: Sendable, CustomTestStringConvertible {
        let key: String, entry: String, read: @MainActor @Sendable (Speeds) -> [String]
        var testDescription: String { key }
    }
    nonisolated static let lists = [
        List(key: "speeds", entry: #"{"tempo":60,"at":820246487.1}"#) { Array($0.best.keys) },
        List(key: "lastSpeeds", entry: #"{"tempo":61,"day":3,"isOver":true}"#) { Array($0.last.keys) },
        List(key: "climbs", entry: #"{"clean":[],"day":301,"ends":true,"failures":3,"first":60,"frees":4,"isOver":false,"key":7,"missed":20,"most":400,"per":1,"played":2,"seconds":0,"slips":[],"slipsMost":6,"tempo":20,"tried":20}"#) { Array($0.climbs.keys) },
        List(key: "records", entry: #"{"count":1,"due":302,"gap":0,"isDone":false,"turns":[66]}"#) { Array($0.records.keys) },
        List(key: "spots", entry: "[[3,0],[4,1]]") { Array($0.spots.keys) },
        List(key: "numbers", entry: "1") { Array($0.numbers.keys) },
        List(key: "hands", entry: "0") { Array($0.hands.keys) },
    ]

    /// One entry that no version reads took the whole list with it. It alone begins anew, the home screen says so once, and it is not thrown away.
    @Test(arguments: lists) func oneBadEntryLosesOnlyItself(_ list: List) throws {
        keep(list.key, "{\"major:run:7\":\(list.entry),\"major:run:8\":{\"tempo\":\"fast\"},\"major:run:9\":\(list.entry)}")
        var read: [[String]] = []
        let first = told { read.append(list.read(Speeds())) }, second = told { read.append(list.read(Speeds())) }
        #expect(read.map(Set.init) == [["major:run:7", "major:run:9"], ["major:run:7", "major:run:9"]])
        #expect(first.count == 1 && first[0].hasPrefix("Could not be read: 1 of 3 ") && first[0].hasSuffix("What is missing begins anew; the old state is kept."), "\(first)")
        #expect(second == [])
        let aside = try #require(UserDefaults.standard.data(forKey: list.key + ".unread"))
        #expect(String(decoding: aside, as: UTF8.self) == #"{"major:run:8":{"tempo":"fast"}}"#)
    }

    /// The levels of a training that cannot be read: those of the day before take their place, the home screen says so, and the broken file is kept.
    @Test func aBrokenFileGivesWayToTheDayBefore() throws {
        let folder = scratch.appending(path: UUID().uuidString), file = folder.appending(path: "chords.json"), before = file.appendingPathExtension("before")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let item = try #require(Course(.chords, Settings(), folder.appending(path: "other")).path.first)
        try Data("{\"version\":3,\"items\":{\"\(item)\":{\"stage\":\"known\",\"steps\":7,\"due\":9000,\"gap\":30}},\"asked\":40,\"times\":[],\"seen\":[]}".utf8).write(to: before)
        try Data(#"{"version":3,"items":{"#.utf8).write(to: file)
        var course: Course?
        #expect(told { course = Course(.chords, Settings(), folder) } == ["Could not be read: the progress in Chord notation. The state of the day before takes its place."])
        #expect(course?[item].stage == .known)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).contains { $0.hasPrefix("chords.json.unread-") })
    }
}
