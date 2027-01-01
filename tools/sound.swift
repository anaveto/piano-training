// A sound file of notes, played by the app's own sampler, with nothing heard on the Mac.
//   swiftc tools/sound.swift -o sound; sound Piano.sf2 NOTES.txt OUT.wav     NOTES.txt: a line "seconds key velocity length" for each note
import AVFoundation

let paths = CommandLine.arguments.dropFirst().map { URL(fileURLWithPath: $0) }, engine = AVAudioEngine(), sampler = AVAudioUnitSampler(), format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!, step: AVAudioFrameCount = 64
let notes = try String(contentsOf: paths[1], encoding: .utf8).split(separator: "\n").map { $0.split(separator: " ").compactMap { Double($0) } }
var events = notes.flatMap { [(time: $0[0], key: UInt8($0[1]), velocity: UInt8($0[2])), (time: $0[0] + $0[3], key: UInt8($0[1]), velocity: UInt8(0))] }.sorted { ($0.time, $0.velocity) < ($1.time, $1.velocity) }[...]
let end = events.last!.time + 2
try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: step)
engine.attach(sampler)
try engine.connectNode(sampler, to: engine.mainMixerNode, format: nil)
try sampler.loadSoundBankInstrument(at: paths[0], program: 0, bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: 0)
try engine.start()
let file = try AVAudioFile(forWriting: paths[2], settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16]), buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: step)!
while Double(engine.manualRenderingSampleTime) / 44100 < end {
    while let next = events.first, next.time <= Double(engine.manualRenderingSampleTime) / 44100 {
        if next.velocity > 0 { sampler.startNote(next.key, withVelocity: next.velocity, onChannel: 0) } else { sampler.stopNote(next.key, onChannel: 0) }
        events.removeFirst()
    }
    guard try engine.renderOffline(step, to: buffer) == .success else { fatalError("not rendered") }
    try file.write(from: buffer)
}
file.close()
