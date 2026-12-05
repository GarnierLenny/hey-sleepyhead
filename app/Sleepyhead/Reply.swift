import AVFoundation
import SwiftUI
import UIKit

// The morning reply, in three steps: ready, filming, watch it then send. Then the ending.

/// Plays a clip on a loop, with no controls.
struct LoopingClip: UIViewRepresentable {
  let url: URL
  var muted = false
  /// Off while it isn't on screen: the morning viewer keeps its neighbours ready, paused.
  var playing = true
  /// Seconds into the clip, 20 times a second while it plays: the bubble types along.
  var onTime: (@MainActor (TimeInterval) -> Void)? = nil
  /// Rounded corners, drawn by the video layer itself.
  var cornerRadius: CGFloat = 0
  /// The app may play sound in the background (the alarm needs it): a clip must not, so it pauses when the app leaves
  /// the screen and plays again when it's back.
  @Environment(\.scenePhase) private var scenePhase

  func makeUIView(context: Context) -> PlayerView {
    let view = PlayerView()
    view.layer.cornerRadius = cornerRadius
    view.layer.cornerCurve = .continuous
    view.layer.masksToBounds = cornerRadius > 0
    view.play(url, muted: muted, onTime: onTime)
    view.set(muted: muted, playing: playing && scenePhase != .background)
    return view
  }

  func updateUIView(_ view: PlayerView, context: Context) { view.set(muted: muted, playing: playing && scenePhase != .background) }

  static func dismantleUIView(_ view: PlayerView, coordinator: ()) { view.stop() }

  final class PlayerView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private var clock: Any?

    func play(_ url: URL, muted: Bool, onTime: (@MainActor (TimeInterval) -> Void)? = nil) {
      guard let layer = layer as? AVPlayerLayer else { return }
      layer.player = player
      layer.videoGravity = .resizeAspectFill
      looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
      if let onTime {
        clock = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 20), queue: .main) { time in
          MainActor.assumeIsolated { onTime(time.seconds) }
        }
      }
      player.isMuted = muted
      player.play()
    }

    func stop() {
      player.pause()
      if let clock { player.removeTimeObserver(clock) }
      clock = nil
      looper = nil
    }

    func set(muted: Bool, playing: Bool) {
      player.isMuted = muted
      if playing { player.play() } else { player.pause() }
    }
  }
}

struct ReplyView: View {
  let model: AppModel
  @State private var camera = ReplyCamera()
  @State private var sending = false
  /// Handed to the upload: the screen stays and says how it's going.
  @State private var sent: URL?
  /// Where the preview is in the clip, so the typing replays in step.
  @State private var time: TimeInterval?
  @State private var strength = Scrim.lightest
  @State private var saved = false
  @State private var problem: String?
  @State private var brightnessBefore: CGFloat?
  /// This morning's alarm has a sentence to type: then the camera films the typing instead of a hello.
  @State private var gate: Gate?
  /// Every keystroke, once the sentence is typed.
  @State private var strokes: [Captions.Stroke]?
  /// The clip, made small enough to send while the peak plays, or `failed` (then it's done when sending).
  @State private var captioned: URL?
  @State private var captionFailed = false
  /// The mission is done: for a moment its screen stays, with Complete! and confetti, before the clip.
  @State private var celebrating = false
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
      if let gate, strokes == nil || celebrating {
        Group {
          if gate.isDare {
            DareView(
              name: name, camera: camera, gate: gate,
              start: { camera.record(playing: nil, limit: DareView.maxSeconds) }, done: { typed([]) }, close: close)
          } else {
            TypeItView(
              name: name, camera: camera, gate: gate,
              start: { camera.record(playing: nil, limit: TypeItView.maxSeconds) }, typed: typed, close: close)
          }
        }
        .environment(\.colorScheme, .light)
        .allowsHitTesting(!celebrating)
        .overlay {
          if celebrating { MissionDone(streak: Streak.count(model.replies.map(\.created) + [.now])).transition(.opacity) }
        }
        .transition(.step)
      } else if gate != nil, clip == nil {
        // No clip to show (no camera, or still saving it): the alarm is over all the same.
        upScreen.transition(.step)
      } else {
        // Warm white in both themes: at full brightness this surround is the light for your face.
        cameraScreen.environment(\.colorScheme, .light).transition(.step)
      }
    }
    .animation(.settle, value: strokes)
    .animation(.settle, value: celebrating)
    .animation(.settle, value: clip)
    .task {
      await camera.prepare()
      // A mission: the voice keeps ringing until the filming ends. Filming waits for "I'm ready" (then says so in red).
      if gate != nil, camera.phase == .idle { camera.ring(voice) }
    }
    .task(id: "\(clip?.path ?? "")|\(strokes != nil)") { await caption() }
    .onAppear {
      light(true)
      NightWatch.shared.quiet()
    }
    .onDisappear {
      camera.shutDown()
      light(false)
      NightWatch.shared.resume()  // closed with the mission undone: the morning goes on
    }
  }

  private func close() {
    camera.shutDown()
    light(false)
    dismiss()
  }

  /// Your morning as it shows over the clip: what you typed (and how) or the dare you did.
  private func card(for clip: URL) -> MorningCard {
    MorningCard(
      id: clip.deletingPathExtension().lastPathComponent, say: gate?.say, dare: gate?.isDare == true,
      strokes: gate == nil ? nil : strokes ?? [], reaction: nil, date: .now, zone: .current)
  }

  /// The sentence is typed (or the dare done, with no keystrokes): the alarm is over, whatever happens to the clip.
  private func typed(_ strokes: [Captions.Stroke]) {
    self.strokes = strokes
    celebrating = true
    if camera.phase == .recording { camera.stop() }
    Task { await model.gateTyped() }
    // Its moment, then the clip (it's saved by then; if not, the up screen waits for it).
    Task {
      try? await Task.sleep(for: .seconds(1.6))
      celebrating = false
    }
  }

  /// Gets the clip ready to send once it's filmed and typed. The words travel as keystrokes, not in the picture.
  private func caption() async {
    guard let clip, strokes != nil, gate != nil, captioned == nil, !captionFailed else { return }
    do {
      captioned = try await ReplyCamera.export(clip)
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
    .animation(.settle, value: sent)
    .animation(.settle, value: model.sending)
    .padding(.horizontal, 20)
    .padding(.top, 8)
    .padding(.bottom, 16)
    .background(Palette.surface)
  }

  private var title: String {
    if sent != nil {
      return switch model.sending {
      case .sent: "Sent to \(name)."
      case .failed: "It didn't send."
      default: "Sending to \(name)…"
      }
    }
    return switch camera.phase {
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
      // The whole clip, uncropped: what they will see, with the dare or the typing, the time and the wordmark.
      let clip = captioned ?? movie
      let card = card(for: clip)
      LoopingClip(url: clip, onTime: { time = $0 }, cornerRadius: Radius.lg)
        .id(clip)
        .aspectRatio(9 / 16, contentMode: .fit)
        .overlay { MorningScrim(strength: strength) }
        .overlay(alignment: .bottomLeading) {
          VStack(alignment: .leading, spacing: Space.s2) {
            if let words = card.words {
              MorningWords(say: words, dare: card.dare, typed: card.typed(at: time), final: card.strokes?.last?.text)
            }
            MorningSignature(day: card.time)
          }
          .padding(Space.s4)
        }
        .overlay(alignment: .topTrailing) {
          Button {
            Task { if await SignedMorning.save(clip, card: card) { withAnimation(.settle) { saved = true } } }
          } label: {
            Image(systemName: saved ? "checkmark" : "arrow.down.to.line")
              .font(.system(size: 15, weight: .bold))
              .foregroundStyle(.white)
              .contentTransition(.symbolEffect(.replace))
              .frame(width: 36, height: 36)
              .background(.black.opacity(0.4), in: Circle())
              .frame(width: 44, height: 44)
          }
          .buttonStyle(Pressable())
          .sensoryFeedback(.success, trigger: saved)
          .accessibilityLabel(saved ? "Saved to Photos" : "Save to Photos")
          .padding(Space.s2)
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: clip) { strength = await Scrim.measure(clip) }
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
      let failed: String? = if sent != nil, case .failed(let why) = model.sending { why } else { nil }
      VStack(spacing: 12) {
        if let why = problem.map({ "\($0) Your clip is still here." }) ?? failed {
          ErrorLine(why)
        } else {
          Text(lead)
            .lineLimit(2, reservesSpace: true)  // one line or two, the clip above never moves
            .font(.subheadline)
            .foregroundStyle(Palette.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .contentTransition(.opacity)
        }
        if sent == nil {
          Button {
            send(movie)
          } label: {
            Label(sending ? "Sending…" : problem == nil ? "Send to \(name)" : "Send again", systemImage: "video.fill")
          }
          .buttonStyle(LipButtonStyle(kind: .sunrise))
          .disabled(sending || captioning)
        } else if failed != nil {
          Button(action: model.retrySend) { Label("Send again", systemImage: "video.fill") }
            .buttonStyle(LipButtonStyle(kind: .sunrise))
        } else {
          // Sending goes on without the app: you can go now.
          Button("Done", action: close).buttonStyle(LipButtonStyle())
        }
        Button(gate == nil ? "Retake" : "Don't send") {
          problem = nil
          // A typed sentence can't be retaken: the other way out is not sending it.
          if gate == nil { camera.retake() } else { close() }
        }
        .buttonStyle(LipButtonStyle(kind: .ghost))
        .disabled(sending || sent != nil)
        .opacity(sent == nil ? 1 : 0)  // gone once sent, its room kept so nothing moves
      }
      .sensoryFeedback(.success, trigger: model.sending == .sent)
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

  private var lead: String {
    if sent != nil { return model.sending == .sent ? "Now go be awake." : "You can go: it keeps sending." }
    return gate == nil
      ? "Only \(name) sees it. Nothing is posted unless you post it."
      : "The alarm is over for good. Send \(name) the proof? Only \(name) sees it."
  }

  private func send(_ movie: URL) {
    sending = true
    problem = nil
    Task {
      do {
        let clip: URL
        if let captioned { clip = captioned } else { clip = try await ReplyCamera.export(movie) }
        // Sent at once on screen; the upload carries on behind it, even with the app closed.
        model.sendInBackground(clip: clip, strokes: gate == nil ? nil : strokes ?? [])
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

// MARK: The mission's done

/// Over the mission's own screen for a moment: Complete!, the streak, confetti falling. Then the clip.
private struct MissionDone: View {
  let streak: Int
  @State private var shown = false

  var body: some View {
    ZStack {
      Confetti(colors: [Palette.mint, Palette.yolk, Palette.blush, Palette.sky, Palette.violet]).ignoresSafeArea()
      VStack(spacing: Space.s3) {
        Label("Complete!", systemImage: "checkmark")
          .font(.system(size: 28, weight: .heavy, design: .rounded))
          .foregroundStyle(Palette.onMint)
          .padding(.horizontal, Space.s6)
          .frame(height: 64)
          .lipped(Capsule(), fill: Palette.mint, lip: Palette.mintLip)
          .pop()
        if streak >= 2 {
          HStack(spacing: Space.s1) {
            Image(systemName: "flame.fill").foregroundStyle(Palette.yolk)
            Text("\(streak) mornings in a row")
          }
          .font(.bodyStrong)
          .foregroundStyle(DaySky.ink)
          .padding(.horizontal, Space.s4)
          .frame(height: 40)
          .background(.white, in: Capsule())
          .enter(1)
        }
      }
    }
    .onAppear { shown = true }
    .sensoryFeedback(.success, trigger: shown)
    .accessibilityElement(children: .combine)
  }
}

// MARK: Their reply to you, full screen, then your turn

struct ClipView: View {
  let url: URL
  let partner: Person
  let repliedAt: Date?
  /// My own morning, my face: then the words are about me.
  var mine = false
  /// The morning it is: its words over the clip, and the signed copy.
  var reply: ReplyRef? = nil
  /// Closes the clip and opens the recorder.
  let recordNow: () -> Void
  @State private var saved = false
  @State private var time: TimeInterval?
  @State private var strength = Scrim.lightest
  @State private var reacting = false
  private let model = AppModel.shared

  /// With the reaction as it is now, so Save and Share carry it.
  private var card: MorningCard? {
    guard let reply else { return nil }
    return reply.card(zone: mine ? .current : partner.timeZone, reaction: model.replies.first { $0.id == reply.id }?.reaction)
  }
  /// "tomorrow", "today", "Monday": their next morning with a wake-up time.
  private var nextDay: String? {
    partner.nextMorning.map { $0.name == "Today" || $0.name == "Tomorrow" ? $0.name.lowercased() : $0.name }
  }
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    let name = partner.name
    ZStack {
      Color.black.ignoresSafeArea()
      LoopingClip(url: url) { time = $0 }
        .ignoresSafeArea()
        .accessibilityLabel("\(name)'s reply")
      MorningScrim(strength: strength).ignoresSafeArea()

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
        // Their words with the reaction on the corner (an older clip has its words in the picture already).
        if let reply, let card {
          MorningReactWords(model: model, reply: reply, name: name, card: card, time: time, reacting: $reacting)
            .padding(.bottom, Space.s4)
        }
        HStack(spacing: 10) {
          Button {
            Task { if await SignedMorning.save(url, card: card) { withAnimation(.settle) { saved = true } } }
          } label: {
            Label(saved ? "Saved" : "Save", systemImage: saved ? "checkmark" : "arrow.down.to.line")
              .contentTransition(.symbolEffect(.replace))
              .frame(maxWidth: .infinity, minHeight: 48)
          }
          .sensoryFeedback(.tick, trigger: saved)
          if let card {
            ShareLink(item: SignedMorning(clip: url, card: card), preview: SharePreview("A morning", image: Image("HeyIcon"))) {
              Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 48)
            }
          } else {
            ShareLink(item: url) {
              Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 48)
            }
          }
        }
        .font(.body.weight(.semibold))
        .foregroundStyle(.white)
        .buttonStyle(GlassPill())
        Button(action: recordNow) {
          Label(nextDay.map { "Set \(name)'s alarm for \($0)" } ?? "Set \(name)'s next alarm", systemImage: "alarm.fill")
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
    .task { strength = await Scrim.measure(url) }
  }
}

/// A see-through pill for buttons laid over a video.
struct GlassPill: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .animation(.press) {
        $0.background(.white.opacity(configuration.isPressed ? 0.3 : 0.2), in: Capsule())
          .scaleEffect(configuration.isPressed ? Motion.shrink : 1)
      }
  }
}
