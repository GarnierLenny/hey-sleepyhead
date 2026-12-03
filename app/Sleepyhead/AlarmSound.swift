import AVFoundation
import Accelerate

/// The sounds that come with the app, real CC0 recordings cut by design/sounds/cut_sounds.py: for a night without a
/// recording, or under one.
nonisolated enum AlarmSound: String, CaseIterable, Identifiable, Codable {
  case birds, chimes, melody
  case classic, beeps, rooster, reveille
  case horn, airRaid = "airraid", redAlert = "redalert", fireBell = "firebell", smoke, evacuation, meltdown, referee

  /// The sound menu's groups, gentlest first, the way Alarmy sorts its sounds.
  enum Kind: String, CaseIterable {
    case gentle = "Gentle", classic = "Classic", hardcore = "Hardcore"
  }

  var kind: Kind {
    switch self {
    case .birds, .chimes, .melody: .gentle
    case .classic, .beeps, .rooster, .reveille: .classic
    case .horn, .airRaid, .redAlert, .fireBell, .smoke, .evacuation, .meltdown, .referee: .hardcore
    }
  }

  var id: String { rawValue }
  var name: String {
    switch self {
    case .horn: "Air horn"
    case .airRaid: "Air raid"
    case .redAlert: "Red alert"
    case .fireBell: "Fire bell"
    case .smoke: "Smoke alarm"
    default: rawValue.capitalized
    }
  }
  var emoji: String {
    switch self {
    case .classic: "🔔"
    case .beeps: "📟"
    case .rooster: "🐓"
    case .horn: "📯"
    case .reveille: "🎺"
    case .birds: "🐦"
    case .chimes: "🎐"
    case .melody: "🎶"
    case .airRaid: "🚨"
    case .redAlert: "🔴"
    case .fireBell: "🧯"
    case .smoke: "💨"
    case .evacuation: "🏃"
    case .meltdown: "☢️"
    case .referee: "🟨"
    }
  }
  var url: URL? {
    Bundle.main.url(forResource: "alarm-\(rawValue)", withExtension: "caf")
      ?? Bundle.main.url(forResource: "alarm-\(rawValue)", withExtension: "caf", subdirectory: "Sounds")
  }

  /// Your voice over this sound: the sound alone for a beat, then quieter under your words, then alone again.
  /// Kept under 30 seconds: past that, iOS swaps an alarm's sound for its default tone.
  func under(_ voice: URL) throws -> URL {
    guard let url else { throw ApiError(code: "no_sound") }
    let voiceFile = try AVAudioFile(forReading: voice)
    let rate = voiceFile.processingFormat.sampleRate
    let words = try Self.samples(voiceFile)
    let bedFile = try AVAudioFile(forReading: url)
    var bed = try Self.samples(bedFile)
    if bedFile.processingFormat.sampleRate != rate { bed = Self.resample(bed, by: rate / bedFile.processingFormat.sampleRate) }
    guard !words.isEmpty, !bed.isEmpty else { throw ApiError(code: "empty_recording") }

    let spoken = Double(words.count) / rate
    let tail = min(1.2, max(0, 29.5 - spoken))
    let lead = min(0.6, max(0, 29.5 - spoken - tail))
    let start = Int(lead * rate)
    let fade = Int(0.05 * rate)
    var out = [Float](repeating: 0, count: start + words.count + Int(tail * rate))
    for i in out.indices {
      // 1 outside the words, 0.3 under them, with 50 ms slopes so the sound doesn't jump.
      let into = min(i - start, start + words.count - i)
      let duck: Float = into <= 0 ? 1 : into >= fade ? 0.3 : 1 - 0.7 * Float(into) / Float(fade)
      let spokenSample = i >= start && i < start + words.count ? words[i - start] : 0
      out[i] = bed[i % bed.count] * duck + spokenSample
    }
    let peak = vDSP.maximumMagnitude(out)
    if peak > 0 { vDSP.multiply(0.95 / peak, out, result: &out) }

    guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(out.count)),
      let channel = buffer.floatChannelData?[0]
    else { throw ApiError(code: "empty_recording") }
    buffer.frameLength = AVAudioFrameCount(out.count)
    out.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: out.count) }
    let file = URL.temporaryDirectory.appending(path: "mix-\(UUID().uuidString.prefix(8)).caf")
    let settings: [String: Any] = [AVFormatIDKey: kAudioFormatAppleIMA4, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1]
    let writer = try AVAudioFile(forWriting: file, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    try writer.write(from: buffer)
    return file
  }

  /// The first channel of a file, as floats.
  private static func samples(_ file: AVAudioFile) throws -> [Float] {
    guard file.length > 0,
      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
    else { return [] }
    try file.read(into: buffer)
    guard let channel = buffer.floatChannelData?[0] else { return [] }
    return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
  }

  /// Linear resampling: fine for these sounds, in the rare case the voice wasn't 44.1 kHz.
  private static func resample(_ input: [Float], by ratio: Double) -> [Float] {
    let count = Int(Double(input.count) * ratio)
    return (0..<count).map { i in
      let x = Double(i) / ratio
      let j = min(Int(x), input.count - 1)
      let k = min(j + 1, input.count - 1)
      return input[j] + Float(x - Double(j)) * (input[k] - input[j])
    }
  }
}
