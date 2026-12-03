// Checks AlarmSound.under (a voice over one of the app's sounds) on the Mac. From the repo root:
//   cd design/sounds && cp ../../app/Sleepyhead/Sounds/*.caf . && xcrun swiftc mix_check.swift \
//     ../../app/Sleepyhead/AlarmSound.swift -o mix_check && ./mix_check; rm -f mix_check alarm-*.caf
// (The sounds sit next to the binary because that's where Bundle.main looks for a command-line tool.)

import AVFoundation

struct ApiError: LocalizedError { var code: String }

@main
struct MixCheck {
  static func main() throws {
    for s in AlarmSound.allCases { check(s.url != nil, "\(s.name) found") }
    let (d1, r1, p1) = try read(AlarmSound.classic.under(voice(5, rate: 44_100)))
    check(abs(d1 - 6.8) < 0.05, "5 s voice → \(format(d1)) s: the sound 0.6 s, the voice, the sound 1.2 s")
    check(r1 == 44_100 && p1 <= 1, "44.1 kHz, peak \(format(p1))")
    let (d2, _, _) = try read(AlarmSound.horn.under(voice(29, rate: 44_100)))
    check(d2 <= 29.55, "29 s voice → \(format(d2)) s, under iOS's 30 s")
    let (d4, _, p4) = try read(AlarmSound.airRaid.under(voice(29, rate: 44_100)))
    check(d4 <= 29.55 && p4 <= 1, "29 s voice over the 23.5 s air raid → \(format(d4)) s, peak \(format(p4))")
    let (d3, r3, _) = try read(AlarmSound.chimes.under(voice(4, rate: 48_000)))
    check(r3 == 48_000 && abs(d3 - 5.8) < 0.05, "48 kHz voice → stays 48 kHz, \(format(d3)) s")
    print("all good")
  }

  static func check(_ ok: Bool, _ what: String) {
    print(ok ? "ok  " : "FAIL", what)
    if !ok { exit(1) }
  }

  static func format(_ x: some BinaryFloatingPoint) -> String { String(format: "%.2f", Double(x)) }

  static func read(_ url: URL) throws -> (Double, Double, Float) {
    let file = try AVAudioFile(forReading: url)
    let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: buffer)
    let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
    return (Double(file.length) / file.processingFormat.sampleRate, file.processingFormat.sampleRate, samples.map(abs).max() ?? 0)
  }

  /// A stand-in voice: a 300 Hz tone, written as IMA4 like the recorder writes it.
  static func voice(_ seconds: Double, rate: Double) throws -> URL {
    let out = FileManager.default.temporaryDirectory.appending(path: "voice-\(Int(seconds))-\(Int(rate)).caf")
    let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
    let count = AVAudioFrameCount(seconds * rate)
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count)!
    buffer.frameLength = count
    for i in 0..<Int(count) { buffer.floatChannelData![0][i] = 0.95 * sin(2 * .pi * 300 * Float(i) / Float(rate)) }
    let settings: [String: Any] = [AVFormatIDKey: kAudioFormatAppleIMA4, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1]
    let writer = try AVAudioFile(forWriting: out, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    try writer.write(from: buffer)
    return out
  }
}
