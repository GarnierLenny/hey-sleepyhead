import AVFoundation
import Accelerate
import Observation

/// Records up to 30 seconds, then makes it loud: a phone-mic voice is too quiet to wake anyone (the 1-star review
/// every voice-alarm app gets). Output is a small IMA4 .caf, the format the alarm plays.
@Observable
final class VoiceRecorder {
  private(set) var isRecording = false
  private(set) var recorded: URL?
  private(set) var elapsed: TimeInterval = 0
  /// Length of the finished recording.
  private(set) var duration: TimeInterval = 0
  /// The recording ended with nothing usable.
  private(set) var failed = false
  /// The last few seconds of loudness, 0 to 1, for the live bars.
  private(set) var levels: [CGFloat] = []
  private var recorder: AVAudioRecorder?
  private var player: AVAudioPlayer?
  private let raw = URL.temporaryDirectory.appending(path: "voice-raw.caf")
  static let maxSeconds: TimeInterval = 30

  func start() async throws {
    guard await AVAudioApplication.requestRecordPermission() else { throw ApiError(code: "no_microphone") }
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
    try session.setActive(true)
    let settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1,
      AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
    ]
    let recorder = try AVAudioRecorder(url: raw, settings: settings)
    recorder.isMeteringEnabled = true
    guard recorder.record(forDuration: Self.maxSeconds - 1) else { throw ApiError(code: "recording_failed") }
    self.recorder = recorder
    recorded = nil
    failed = false
    levels = []
    elapsed = 0
    isRecording = true
    Task {
      while self.isRecording, let recorder = self.recorder {
        guard recorder.isRecording else {  // reached the limit on its own, or the microphone gave nothing
          do { try self.stop() } catch { self.failed = true }
          break
        }
        recorder.updateMeters()
        let power = recorder.averagePower(forChannel: 0)  // -160 (silence) to 0 dB
        levels.append(CGFloat(max(0.06, min(1, (power + 50) / 50))))
        if levels.count > 36 { levels.removeFirst() }
        elapsed = recorder.currentTime
        try? await Task.sleep(for: .milliseconds(90))
      }
    }
  }

  func stop() throws {
    duration = max(elapsed, recorder?.currentTime ?? 0)
    recorder?.stop()
    recorder = nil
    isRecording = false
    // Recording mutes haptics: back to plain playback for the listen-and-pick step.
    try? AVAudioSession.sharedInstance().setCategory(.playback)
    recorded = try Self.loud(raw)
  }

  func play() {
    guard let recorded else { return }
    player = try? AVAudioPlayer(contentsOf: recorded)
    player?.play()
  }

  /// Peak-normalizes to just under full scale (at most 8×, so silence doesn't become hiss) and encodes as IMA4.
  static func loud(_ input: URL) throws -> URL {
    let file = try AVAudioFile(forReading: input)
    guard file.length > 0,
      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
    else { throw ApiError(code: "empty_recording") }
    try file.read(into: buffer)
    let count = Int(buffer.frameLength)
    if let channels = buffer.floatChannelData {
      for c in 0..<Int(buffer.format.channelCount) {
        var samples = UnsafeMutableBufferPointer(start: channels[c], count: count)
        let peak = vDSP.maximumMagnitude(samples)
        let gain = peak > 0 ? min(0.95 / peak, 8) : 1
        vDSP.multiply(gain, samples, result: &samples)
      }
    }
    let out = URL.temporaryDirectory.appending(path: "voice-\(UUID().uuidString.prefix(8)).caf")
    let settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatAppleIMA4, AVSampleRateKey: file.processingFormat.sampleRate, AVNumberOfChannelsKey: 1,
    ]
    let writer = try AVAudioFile(forWriting: out, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    try writer.write(from: buffer)
    return out
  }
}
