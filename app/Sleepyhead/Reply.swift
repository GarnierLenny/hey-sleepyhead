import AVFoundation
import SwiftUI
import UIKit

// The morning reply, in three steps: ready, filming, watch it then send. Then the ending.

/// Plays a clip on a loop, with no controls.
struct LoopingClip: UIViewRepresentable {
  let url: URL
  var muted = false

  func makeUIView(context: Context) -> PlayerView {
    let view = PlayerView()
    view.play(url, muted: muted)
    return view
  }

  func updateUIView(_ view: PlayerView, context: Context) {}

  static func dismantleUIView(_ view: PlayerView, coordinator: ()) { view.stop() }

  final class PlayerView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?

    func play(_ url: URL, muted: Bool) {
      guard let layer = layer as? AVPlayerLayer else { return }
      layer.player = player
      layer.videoGravity = .resizeAspectFill
      looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
      player.isMuted = muted
      player.play()
    }

    func stop() {
      player.pause()
      looper = nil
    }
  }
}

struct ReplyView: View {
  let model: AppModel
  @State private var camera = ReplyCamera()
  @State private var sending = false
  @State private var sent: URL?
  @State private var problem: String?
  @State private var brightnessBefore: CGFloat?
  /// This morning's alarm has a sentence to type: then the camera films the typing instead of a hello.
  @State private var gate: Gate?
  /// Every keystroke, once the sentence is typed.
  @State private var strokes: [Captions.Stroke]?
  /// The clip with the typing drawn on it, or `failed` when that couldn't be done (then the plain clip is sent).
  @State private var captioned: URL?
  @State private var captionFailed = false
  /// The peak ("You're up.") has had its moment; the clip comes next.
  @State private var seenPeak = false
  /// The you're-up screen showed: one success tap.
  @State private var peaked = false
  @Environment(\.dismiss) private var dismiss

  init(model: AppModel) {
    self.model = model
    _gate = State(initialValue: model.gate)
  }

  private var name: String { model.state?.partner?.name ?? "them" }
  private var voice: URL? {
    UserDefaults.standard.string(forKey: Keys.lastVoice).map { Scheduler.sounds.appending(path: $0) }
  }
  private var clip: URL? { if case .done(let movie) = camera.phase { movie } else { nil } }
  /// The typed clip is still getting its captions.
  private var captioning: Bool { gate != nil && strokes != nil && captioned == nil && !captionFailed }

  var body: some View {
    ZStack {
      if let sent {
        SentView(clip: sent, name: name) { close() }.transition(.step)
      } else if let gate, strokes == nil {
        Group {
          if gate.isDare {
            DareView(name: name, camera: camera, gate: gate, done: { typed([]) }, close: close)
          } else {
            TypeItView(name: name, camera: camera, gate: gate, typed: typed, close: close)
          }
        }
        .environment(\.colorScheme, .light)
        .transition(.step)
      } else if gate != nil, clip == nil || !seenPeak {
        upScreen.transition(.step)
      } else {
        // Warm white in both themes: at full brightness this surround is the light for your face.
        cameraScreen.environment(\.colorScheme, .light).transition(.step)
      }
    }
    .animation(.settle, value: sent)
    .animation(.settle, value: strokes)
    .animation(.settle, value: clip)
    .task {
      await camera.prepare()
      // With a sentence to type or a dare, filming starts by itself. The screen says so in red.
      if let gate, camera.phase == .idle {
        camera.record(playing: voice, limit: gate.isDare ? DareView.maxSeconds : TypeItView.maxSeconds)
      }
    }
    .task(id: "\(clip?.path ?? "")|\(strokes != nil)") { await caption() }
    .onAppear { light(true) }
    .onDisappear {
      camera.shutDown()
      light(false)
    }
  }

  private func close() {
    camera.shutDown()
    light(false)
    dismiss()
  }

  /// The sentence is typed (or the dare done, with no keystrokes): the alarm is over, whatever happens to the clip.
  private func typed(_ strokes: [Captions.Stroke]) {
    self.strokes = strokes
    if camera.phase == .recording { camera.stop() }
    Task { await model.gateTyped() }
  }

  /// Draws what was typed onto the clip, once both exist.
  private func caption() async {
    guard let clip, let strokes, let gate, captioned == nil, !captionFailed else { return }
    do {
      let header = gate.isDare ? "\(name)'s dare: “\(gate.say)”" : "\(name): type “\(gate.say)”"
      captioned = try await ReplyCamera.export(clip, captions: Captions(header: header, strokes: strokes))
    } catch {
      captionFailed = true
    }
  }

  /// Turns the screen up while filming, and puts it back after.
  private func light(_ on: Bool) {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    guard let screen = scene?.screen else { return }
    if on {
      if brightnessBefore == nil { brightnessBefore = screen.brightness }
      screen.brightness = 1
    } else if let before = brightnessBefore {
      screen.brightness = before
      brightnessBefore = nil
    }
  }

  /// The app's biggest peak: the alarm is over, on the one mint screen, confetti falling once. Then your clip.
  private var upScreen: some View {
    let streak = Streak.count(model.replies.map(\.created) + [.now])
    return VStack(spacing: 0) {
      Spacer()
      Text("☀️")
        .font(.system(size: 88))
        .frame(width: 160, height: 160)
        .lipped(Circle(), fill: Palette.surface, lip: Palette.mintLip)
        .pop()
        .accessibilityHidden(true)
      Text("You're up.").font(.display).padding(.top, Space.s8).accessibilityAddTraits(.isHeader).enter(1)
      Text("The alarm is over for good.").font(.bodyText).padding(.top, Space.s2).enter(2)
      if streak >= 2 {
        HStack(spacing: Space.s1) {
          Image(systemName: "flame.fill").foregroundStyle(Palette.yolk)
          Text("\(streak) mornings in a row")
        }
        .font(.bodyStrong)
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, Space.s4)
        .frame(height: 40)
        .background(Palette.surface, in: Capsule())
        .padding(.top, Space.s6)
        .enter(3)
      }
      Spacer()
      if camera.phase == .recording {
        HStack(spacing: Space.s3) {
          ProgressView()
          Text("Saving your clip…").font(.bodyStrong)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
      } else if clip != nil {
        Button("See your clip") { seenPeak = true }.buttonStyle(LipButtonStyle())
      } else {
        Button("Done") { close() }.buttonStyle(LipButtonStyle())
      }
    }
    .foregroundStyle(Palette.onMint)
    .padding(.horizontal, Space.gutter)
    .padding(.bottom, Space.s4)
    .frame(maxWidth: .infinity)
    .background {
      ZStack {
        Palette.mint
        Confetti()
      }
      .ignoresSafeArea()
    }
    .onAppear { peaked = true }
    .sensoryFeedback(.thump, trigger: peaked)
  }

  private var cameraScreen: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Button { close() } label: {
          Image(systemName: "xmark").font(.system(size: 20, weight: .bold)).foregroundStyle(Palette.inkMuted).frame(width: 44, height: 44)
        }
        .buttonStyle(Pressable())
        .accessibilityLabel("Close without sending")
        Spacer()
        status
        Spacer()
        Color.clear.frame(width: 44, height: 44)
      }
      Display(title, size: 30).contentTransition(.opacity).padding(.top, 10)
      preview.padding(.top, 14)
      controls.padding(.top, 14)
    }
    .animation(.settle, value: camera.phase)
    .padding(.horizontal, 20)
    .padding(.top, 8)
    .padding(.bottom, 16)
    .background(Palette.surface)
  }

  private var title: String {
    switch camera.phase {
    case .done: "Send it to \(name)?"
    case .failed: "Can't film right now."
    default: "Say good morning to \(name)."
    }
  }

  @ViewBuilder private var status: some View {
    switch camera.phase {
    case .idle:
      Text("Up to \(Int(ReplyCamera.maxSeconds)) seconds").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary)
    case .recording:
      TimelineView(.periodic(from: .now, by: 0.5)) { context in
        let seconds = Int(context.date.timeIntervalSince(camera.startedAt ?? context.date))
        HStack(spacing: 8) {
          LiveDot(size: 9)
          Text(String(format: "0:%02d", min(seconds, Int(ReplyCamera.maxSeconds)))).font(.subheadline.weight(.bold)).monospacedDigit()
          Text("of 0:\(Int(ReplyCamera.maxSeconds))").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary)
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
        .background(Palette.surfaceSunken, in: Capsule())
      }
    case .done:
      HStack(spacing: 8) {
        if captioning { ProgressView() }
        Text(captioning ? (gate?.isDare == true ? "Adding the dare…" : "Adding what you typed…") : "Playing on a loop")
      }
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(Palette.secondary)
    case .failed:
      EmptyView()
    }
  }

  @ViewBuilder private var preview: some View {
    if case .done(let movie) = camera.phase {
      // The whole clip, uncropped: what they will see, captions included.
      LoopingClip(url: captioned ?? movie)
        .id(captioned ?? movie)
        .aspectRatio(9 / 16, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      ZStack(alignment: .topLeading) {
        if camera.hasCamera { CameraPreview(session: camera.session) } else { CameraStandIn() }
        switch camera.phase {
        case .idle, .recording:
          // One card for both: its bars light up when the voice starts.
          let playing = camera.phase == .recording
          VoiceCard(name: name, caption: playing ? "Playing" : "Plays when you start", played: playing ? nil : 0).padding(12)
        default: EmptyView()
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .clipShape(RoundedRectangle(cornerRadius: 30))
    }
  }

  @ViewBuilder private var controls: some View {
    switch camera.phase {
    case .idle, .recording:
      // One ball for both: the camera turns into the stop square under your thumb.
      let filming = camera.phase == .recording
      VStack(spacing: 10) {
        Button {
          if filming { camera.stop() } else { camera.record(playing: voice) }
        } label: {
          Ball(size: 88, symbol: "video.fill", stop: filming)
        }
        .buttonStyle(Pressable())
        .accessibilityLabel(filming ? "Stop filming" : "Start filming your reply")
        Text(filming ? "Tap to stop. You'll see it before it's sent." : "Tap to film. Nothing records until you do.")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Palette.ink)
          .contentTransition(.opacity)
      }
      .frame(maxWidth: .infinity)
    case .done(let movie):
      VStack(spacing: 12) {
        if let problem {
          ErrorLine("\(problem) Your clip is still here.")
        } else {
          Text(
            gate == nil
              ? "Only \(name) sees it. Nothing is posted unless you post it."
              : "The alarm is over for good. Send \(name) the proof? Only \(name) sees it."
          )
          .font(.subheadline)
          .foregroundStyle(Palette.secondary)
          .multilineTextAlignment(.center)
          .frame(maxWidth: .infinity)
        }
        Button {
          send(movie)
        } label: {
          Label(sending ? "Sending…" : problem == nil ? "Send to \(name)" : "Send again", systemImage: "video.fill")
        }
        .buttonStyle(LipButtonStyle(kind: .sunrise))
        .disabled(sending || captioning)
        Button(gate == nil ? "Retake" : "Don't send") {
          problem = nil
          // A typed sentence can't be retaken: the other way out is not sending it.
          if gate == nil { camera.retake() } else { close() }
        }
        .buttonStyle(LipButtonStyle(kind: .ghost))
        .disabled(sending)
      }
    case .failed(let message):
      VStack(spacing: 12) {
        ErrorLine(message)
        if camera.permissionDenied {
          Button("Open Settings") { AppModel.openSettings() }.buttonStyle(PillStyle())
        } else {
          Button("Try again") { camera.retake() }.buttonStyle(PillStyle())
        }
      }
    }
  }

  private func send(_ movie: URL) {
    sending = true
    problem = nil
    Task {
      do {
        let clip: URL
        if let captioned { clip = captioned } else { clip = try await ReplyCamera.export(movie) }
        try await model.sendReply(clip: clip)
        // The camera is done: letting go of the microphone lets the "sent" tap be felt.
        camera.shutDown()
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        light(false)
        sent = clip
      } catch {
        problem = error.localizedDescription
      }
      sending = false
    }
  }
}

// MARK: The ending: done first, posting second

struct SentView: View {
  let clip: URL
  let name: String
  let done: () -> Void
  @State private var saved = false

  var body: some View {
    Screen {
      HStack(spacing: 12) {
        CheckBadge(size: 40).accessibilityHidden(true)
        Display("Sent to \(name).", size: 34)
      }
      .padding(.top, 20)
      Lead("Now go be awake.").padding(.top, 8)

      LoopingClip(url: clip, muted: true)
        .aspectRatio(9 / 16, contentMode: .fit)
        .frame(maxHeight: 400)
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .frame(maxWidth: .infinity)
        .padding(.top, 18)
        .accessibilityLabel("Your reply")

      HStack(spacing: 10) {
        Button {
          UISaveVideoAtPathToSavedPhotosAlbum(clip.path, nil, nil, nil)
          withAnimation(.settle) { saved = true }
        } label: {
          Label(saved ? "Saved" : "Save", systemImage: saved ? "checkmark" : "arrow.down.to.line")
            .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PillStyle(prominent: false))
        .sensoryFeedback(.tick, trigger: saved)
        ShareLink(item: clip) { Label("Post", systemImage: "square.and.arrow.up") }
          .buttonStyle(PillStyle(prominent: false))
      }
      .padding(.top, 16)
    } footer: {
      Button("Done", action: done).buttonStyle(PillStyle())
    }
  }
}

// MARK: Their reply to you, full screen, then your turn

struct ClipView: View {
  let url: URL
  let partner: Person
  let repliedAt: Date?
  /// My own morning, my face: then the words are about me.
  var mine = false
  /// Closes the clip and opens the recorder.
  let recordNow: () -> Void
  @State private var saved = false
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    let name = partner.name
    ZStack {
      Color.black.ignoresSafeArea()
      LoopingClip(url: url)
        .ignoresSafeArea()
        .accessibilityLabel("\(name)'s reply")
      LinearGradient(
        stops: [.init(color: .black.opacity(0.5), location: 0), .init(color: .clear, location: 0.28),
                .init(color: .clear, location: 0.6), .init(color: .black.opacity(0.7), location: 1)],
        startPoint: .top, endPoint: .bottom
      )
      .ignoresSafeArea()
      .allowsHitTesting(false)

      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 12) {
          Button {
            dismiss()
          } label: {
            Image(systemName: "xmark")
              .font(.system(size: 16, weight: .bold))
              .foregroundStyle(.white)
              .frame(width: 44, height: 44)
              .background(.white.opacity(0.2), in: Circle())
          }
          .buttonStyle(Pressable())
          .accessibilityLabel("Close")
          VStack(alignment: .leading, spacing: 1) {
            Text(mine ? "You, waking up to \(name)" : "\(name) is up ☀️").font(.system(size: 22, weight: .semibold, design: .rounded))
            if let repliedAt {
              Text(
                mine || Clock.sameClock(as: partner.timeZone)
                  ? repliedAt.formatted(.dateTime.weekday(.wide).hour().minute())
                  : "\(repliedAt.formatted(.dateTime.weekday(.wide))) \(Clock.time(repliedAt, in: partner.timeZone)) their time"
              )
              .font(.footnote)
              .opacity(0.85)
            }
          }
          .foregroundStyle(.white)
          Spacer()
        }
        Spacer()
        HStack(spacing: 10) {
          Button {
            UISaveVideoAtPathToSavedPhotosAlbum(url.path, nil, nil, nil)
            withAnimation(.settle) { saved = true }
          } label: {
            Label(saved ? "Saved" : "Save", systemImage: saved ? "checkmark" : "arrow.down.to.line")
              .contentTransition(.symbolEffect(.replace))
              .frame(maxWidth: .infinity, minHeight: 48)
          }
          .sensoryFeedback(.tick, trigger: saved)
          ShareLink(item: url) {
            Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 48)
          }
        }
        .font(.body.weight(.semibold))
        .foregroundStyle(.white)
        .buttonStyle(GlassPill())
        Button(action: recordNow) {
          Label("Your turn: wake \(name) tomorrow", systemImage: "mic.fill")
            .font(.body.weight(.semibold))
            .foregroundStyle(Color(hex: 0x17132A))
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(.white, in: Capsule())
        }
        .buttonStyle(Pressable())
        .padding(.top, 10)
      }
      .padding(.horizontal, 20)
      .padding(.top, 8)
      .padding(.bottom, 12)
    }
    .preferredColorScheme(.dark)
  }
}

/// A see-through pill for buttons laid over a video.
struct GlassPill: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .background(.white.opacity(configuration.isPressed ? 0.3 : 0.2), in: Capsule())
      .scaleEffect(configuration.isPressed ? Motion.shrink : 1)
      .animation(.press, value: configuration.isPressed)
  }
}
