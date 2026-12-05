import AVFoundation
import Observation
import SwiftUI

/// Front camera for the reply. The voice that woke you plays out loud while it records, so the clip holds their
/// voice and your face with no editing.
@Observable
final class ReplyCamera: NSObject {
  enum Phase: Equatable { case idle, recording, done(URL), failed(String) }
  private(set) var phase = Phase.idle
  /// When filming started, for the "0:04 of 0:20" counter.
  private(set) var startedAt: Date?
  /// The camera or microphone was refused: the fix is in Settings, not a retry.
  private(set) var permissionDenied = false
  let session = AVCaptureSession()
  private let output = AVCaptureMovieFileOutput()
  private var player: AVAudioPlayer?
  private var configured = false
  static let maxSeconds: Double = 20

  var hasCamera: Bool { AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil }

  func prepare() async {
    guard !configured else { return }
    #if targetEnvironment(simulator)
      return  // no camera here: the screen shows a stand-in so the layout can still be checked
    #else
      guard await AVCaptureDevice.requestAccess(for: .video), await AVAudioApplication.requestRecordPermission() else {
        permissionDenied = true
        phase = .failed("The camera or microphone is off for Hey Sleepyhead. Turn them on in Settings to reply.")
        return
      }
      guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
        let mic = AVCaptureDevice.default(for: .audio)
      else {
        phase = .failed("This device has no front camera.")
        return
      }
      do {
        // Our own audio session, so the voice can play from the speaker while the mic records.
        session.automaticallyConfiguresApplicationAudioSession = false
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker])
        try audio.setActive(true)

        session.beginConfiguration()
        session.sessionPreset = .hd1280x720  // sharp enough to post, a few MB for 20 s
        session.addInput(try AVCaptureDeviceInput(device: camera))
        session.addInput(try AVCaptureDeviceInput(device: mic))
        if session.canAddOutput(output) { session.addOutput(output) }
        output.maxRecordedDuration = CMTime(seconds: Self.maxSeconds, preferredTimescale: 600)
        if let connection = output.connection(with: .video) {
          connection.videoRotationAngle = 90
          connection.isVideoMirrored = true
          if output.availableVideoCodecTypes.contains(.hevc) {
            output.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.hevc], for: connection)
          }
        }
        session.commitConfiguration()
        configured = true
        // ponytail: startRunning blocks for a moment on the main thread; move it off if the screen ever stutters.
        session.startRunning()
      } catch {
        phase = .failed(error.localizedDescription)
      }
    #endif
  }

  /// A mission's alarm: their voice on a loop until the filming ends (stop, or the time limit).
  func ring(_ voice: URL?) {
    guard let voice, player?.isPlaying != true else { return }
    player = try? AVAudioPlayer(contentsOf: voice)
    player?.numberOfLoops = -1
    player?.volume = 1
    player?.play()
  }

  func record(playing voice: URL?, limit: Double = maxSeconds) {
    startedAt = .now
    phase = .recording
    #if !targetEnvironment(simulator)
      // Starting with no live camera connection throws: fail softly, the typing still works without a film.
      guard session.isRunning, output.connection(with: .video)?.isActive == true else {
        startedAt = nil
        phase = .failed("The camera isn't ready.")
        return
      }
      output.maxRecordedDuration = CMTime(seconds: limit, preferredTimescale: 600)
      let file = URL.temporaryDirectory.appending(path: "reply-\(UUID().uuidString.prefix(8)).mov")
      output.startRecording(to: file, recordingDelegate: self)
    #endif
    if let voice {
      player = try? AVAudioPlayer(contentsOf: voice)
      player?.volume = 1
      player?.play()
    }
  }

  func stop() {
    player?.stop()
    startedAt = nil
    #if targetEnvironment(simulator)
      phase = .idle
    #else
      output.stopRecording()
    #endif
  }

  func retake() {
    startedAt = nil
    phase = .idle
  }

  func shutDown() {
    player?.stop()
    if output.isRecording { output.stopRecording() }
    session.stopRunning()
  }

  /// An .mp4 under the server's 10 MB: the clip as filmed, just rewrapped (no re-encoding, near instant), then
  /// re-encoded at 720p and smaller only if it's still too big.
  static func export(_ movie: URL) async throws -> URL {
    let asset = AVURLAsset(url: movie)
    // A long clip never fits at 720p: don't spend the seconds finding that out.
    let long = ((try? await asset.load(.duration).seconds) ?? 0) > 12
    let presets = [AVAssetExportPreset1280x720, AVAssetExportPreset960x540, AVAssetExportPresetMediumQuality]
    for preset in [AVAssetExportPresetPassthrough] + (long ? Array(presets.dropFirst()) : presets) {
      let out = URL.temporaryDirectory.appending(path: "reply-\(UUID().uuidString.prefix(8)).mp4")
      guard let export = AVAssetExportSession(asset: asset, presetName: preset) else { continue }
      try await export.export(to: out, as: .mp4)
      let size = (try? out.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? .max
      if size < 9_500_000 { return out }
    }
    throw ApiError(code: "clip_too_big")
  }
}

extension ReplyCamera: AVCaptureFileOutputRecordingDelegate {
  nonisolated func fileOutput(
    _ output: AVCaptureFileOutput, didFinishRecordingTo url: URL, from connections: [AVCaptureConnection], error: Error?
  ) {
    // Reaching the 20 s limit also "fails" with a finished file: keep it.
    let finished = error == nil || (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true
    Task { @MainActor in
      self.player?.stop()
      self.startedAt = nil
      self.phase = finished ? .done(url) : .failed(error?.localizedDescription ?? "Recording failed.")
    }
  }
}

struct CameraPreview: UIViewRepresentable {
  let session: AVCaptureSession

  func makeUIView(context: Context) -> PreviewView {
    let view = PreviewView()
    view.preview.session = session
    view.preview.videoGravity = .resizeAspectFill
    return view
  }

  func updateUIView(_ view: PreviewView, context: Context) {}

  final class PreviewView: UIView {
    override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
  }
}
