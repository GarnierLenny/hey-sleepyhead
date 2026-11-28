import AVFoundation
import Observation
import SwiftUI

/// Front camera for the reply. The voice that woke you plays out loud while it records, so the clip holds their
/// voice and your face with no editing.
@Observable
final class ReplyCamera: NSObject {
  enum Phase: Equatable { case idle, recording, done(URL), failed(String) }
  private(set) var phase = Phase.idle
  let session = AVCaptureSession()
  private let output = AVCaptureMovieFileOutput()
  private var player: AVAudioPlayer?
  private var configured = false
  static let maxSeconds: Double = 20

  var hasCamera: Bool { AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil }

  func prepare() async {
    guard !configured else { return }
    guard await AVCaptureDevice.requestAccess(for: .video), await AVAudioApplication.requestRecordPermission(),
      let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
      let mic = AVCaptureDevice.default(for: .audio)
    else {
      phase = .failed("Allow the camera and microphone in Settings to reply.")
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
      }
      session.commitConfiguration()
      configured = true
      // ponytail: startRunning blocks for a moment on the main thread; move it off if the screen ever stutters.
      session.startRunning()
    } catch {
      phase = .failed(error.localizedDescription)
    }
  }

  func record(playing voice: URL?) {
    let file = URL.temporaryDirectory.appending(path: "reply-\(UUID().uuidString.prefix(8)).mov")
    output.startRecording(to: file, recordingDelegate: self)
    phase = .recording
    if let voice {
      player = try? AVAudioPlayer(contentsOf: voice)
      player?.volume = 1
      player?.play()
    }
  }

  func stop() {
    player?.stop()
    output.stopRecording()
  }

  func retake() { phase = .idle }

  func shutDown() {
    player?.stop()
    if output.isRecording { output.stopRecording() }
    session.stopRunning()
  }

  /// An .mp4 under the server's 10 MB: 720p first, medium quality if that's still too big.
  static func export(_ movie: URL) async throws -> URL {
    for preset in [AVAssetExportPreset1280x720, AVAssetExportPresetMediumQuality] {
      let out = URL.temporaryDirectory.appending(path: "reply-\(UUID().uuidString.prefix(8)).mp4")
      guard let export = AVAssetExportSession(asset: AVURLAsset(url: movie), presetName: preset) else { continue }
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
