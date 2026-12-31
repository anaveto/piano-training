// Goes into every program that build.sh makes: what a program was given and cannot read ends it with a line and exit code 1. Swift by itself ends in a trap, and the Mac reports a crash.
import Foundation

func refuse(_ why: String) -> Never {
    print("BAD  not run: \(why)")
    exit(1)
}

/// What was read has to be there, in the form that is wanted: `given(try Data(contentsOf: file))`, `given(json as? [String: Any], "settings.plist is no dictionary")`.
func given<Value>(_ value: @autoclosure () throws -> Value?, _ what: String = "something is missing in what was given") -> Value {
    do {
        if let own = try value() { return own }
        refuse(what)
    } catch { refuse("\(error)") }
}

/// A whole program: what it throws ends it in the same way.
@MainActor func carryOut(_ go: @MainActor () throws -> Void) { do { try go() } catch { refuse("\(error)") } }

/// The words after the name of the program, which is the first.
enum CommandLine { static let arguments = Words(all: Swift.CommandLine.arguments) }
struct Words: RandomAccessCollection {
    let all: [String]
    var startIndex: Int { 0 }
    var endIndex: Int { all.count }
    subscript(_ place: Int) -> String {
        guard all.indices.contains(place) else { refuse("word \(place) after the name is missing, the first lines of the program say what stands there") }
        return all[place]
    }
}
