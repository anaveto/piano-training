// The notes of every score of the app, for tools/performances/match.py: one line for each with its name and ON:KEY in quarter notes.
//   all-notes REPERTOIRE.pieces > notes.tsv     built by: tools/session/build.sh all-notes tools/all-notes.swift -O
import Foundation
import os
let log = Logger(subsystem: "allnotes", category: "allnotes")
let scores = CommandLine.scores(1)
for name in scores.names {
    guard let sheet = scores[name] else { FileHandle.standardError.write("no score \(name)\n".data(using: .utf8)!); continue }
    print(name, Ground(sheet).notes.map { String(format: "%.3f:%d", $0.on, $0.key) }.joined(separator: " "), separator: "\t")
}
