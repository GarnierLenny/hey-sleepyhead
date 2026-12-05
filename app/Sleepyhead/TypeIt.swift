import SwiftUI

/// The sentence your person wrote, typed to end the alarm, while the front camera films the attempt. Filming is
/// always announced in red, and the clip only leaves the phone if you choose to send it. What you type goes with the
/// clip as keystrokes (Captions) and is replayed over it, typos included. Their sentence fills in as you type; with
/// the keyboard down, the camera takes the room.
struct TypeItView: View {
  let name: String
  let camera: ReplyCamera
  let gate: Gate
  /// "I'm ready": filming starts.
  let start: () -> Void
  /// The sentence is typed: hands over every keystroke, for the captions.
  let typed: ([Captions.Stroke]) -> Void
  let close: () -> Void

  /// Typing a sentence half asleep takes longer than saying good morning.
  static let maxSeconds: Double = 45

  @State private var text = ""
  @State private var strokes: [Captions.Stroke] = []
  /// "I'm ready" tapped: the sentence is read, filming and typing start.
  @State private var started = false
  /// Typed right: nothing more to type while its moment plays.
  @State private var complete = false
  @FocusState private var focused: Bool

  /// Their sentence as you type it: each letter lights up when it's right, turns red when it isn't, by the same rules
  /// as the check (capitals, accents, spaces and punctuation don't count), and stays faint until you get there.
  private var sentence: AttributedString {
    var out = AttributedString()
    for (character, mark) in zip(gate.say, Sentence.progress(text, gate.say)) {
      var piece = AttributedString(String(character))
      switch mark {
      case .right, .ignored: piece.foregroundColor = Palette.ink
      case .wrong:
        piece.foregroundColor = Color(hex: 0xC4271D)
        piece.backgroundColor = Color(hex: 0xFDE2E0)
      case nil: piece.foregroundColor = Palette.inkFaint
      }
      out += piece
    }
    return out
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      MorningHeader(name: name, camera: camera, done: complete ? "Filmed" : "Filmed. Keep typing.", idle: "Not filming yet", close: close)
      preview.padding(.top, Space.s4)
      Eyebrow(started ? "Type what \(name) wrote" : "\(name) wants you to type").padding(.top, Space.s6)
      if started {
        typing()
      } else {
        Text(gate.say)
          .font(.titleText)
          .foregroundStyle(Palette.ink)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, Space.s2)
        Button {
          started = true
          start()
        } label: {
          Label("I'm ready", systemImage: "video.fill")
        }
        .buttonStyle(LipButtonStyle(kind: .sunrise))
        .padding(.top, Space.s6)
        Text("Filming starts when you tap.")
          .font(.bodyStrong)
          .foregroundStyle(Palette.inkMuted)
          .frame(maxWidth: .infinity)
          .padding(.top, Space.s3)
      }
    }
    .padding(.horizontal, Space.gutter)
    .padding(.top, Space.s2)
    .padding(.bottom, Space.s3)
    .background(Palette.surface)
    .animation(.settle, value: focused)
    .animation(.settle, value: started)
    .onChange(of: text) { _, now in
      strokes.append(Captions.Stroke(at: Date.now.timeIntervalSince(camera.startedAt ?? .now), text: now))
      if Gate.matches(now, gate.say) {
        complete = true
        focused = false
        typed(strokes)
      }
    }
  }

  /// Their sentence filling in as you type, the field, and Keep typing when the keyboard is down.
  @ViewBuilder private func typing() -> some View {
    Text(sentence)
      .font(.titleText)
      .foregroundStyle(Palette.ink)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.top, Space.s2)
      .accessibilityLabel("Type what \(name) wrote: \(gate.say)")
    TextField("Start typing…", text: $text)
      .focused($focused)
      .autocorrectionDisabled()  // no help from the keyboard: the struggle is the point
      .textInputAutocapitalization(.never)
      .submitLabel(.done)
      .onSubmit { focused = true }
      .field(focused: focused)
      .padding(.top, Space.s4)
      .task {
        // Just appeared: asking for the keyboard in the same moment gets ignored.
        try? await Task.sleep(for: .milliseconds(100))
        focused = true
      }
    if !focused && !complete {
      Button {
        focused = true
      } label: {
        Label("Keep typing", systemImage: "keyboard")
      }
      .buttonStyle(LipButtonStyle())
      .padding(.top, Space.s4)
      .transition(.step)
    }
  }

  private var preview: some View {
    CameraView(camera: camera)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .frame(minHeight: 160)
      .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
      .contentShape(Rectangle())
      .onTapGesture { focused = true }
  }
}

/// The dare your person picked, done to end the alarm while the front camera films it with their voice playing.
/// "I did it" opens up after 8 seconds of filming: long enough to actually do something. Nothing checks the dare
/// itself; they judge it from the clip, if you send it.
struct DareView: View {
  let name: String
  let camera: ReplyCamera
  let gate: Gate
  /// "I'm ready": filming starts.
  let start: () -> Void
  let done: () -> Void
  let close: () -> Void

  /// Filming at least this long before the dare can count.
  static let minSeconds: Double = 8
  static let maxSeconds: Double = 30

  var body: some View {
    ZStack {
      CameraView(camera: camera).ignoresSafeArea()
      VStack(spacing: 0) {
        LinearGradient(colors: [Palette.night.opacity(0.75), .clear], startPoint: .top, endPoint: .bottom).frame(height: 320)
        Spacer()
        LinearGradient(colors: [.clear, Palette.night.opacity(0.8)], startPoint: .top, endPoint: .bottom).frame(height: 300)
      }
      .ignoresSafeArea()
      .allowsHitTesting(false)
      VStack(alignment: .leading, spacing: 0) {
        MorningHeader(name: name, camera: camera, done: "Filmed", idle: "Not filming yet", dark: true, close: close)
        Eyebrow("\(name) dares you to", color: .white.opacity(0.8)).padding(.top, Space.s6)
        Text(gate.say)
          .font(.display)
          .foregroundStyle(.white)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, Space.s2)
          .accessibilityAddTraits(.isHeader)
        Spacer()
        finish.frame(maxWidth: .infinity)
      }
      .padding(.horizontal, Space.gutter)
      .padding(.top, Space.s2)
      .padding(.bottom, Space.s3)
    }
    .environment(\.colorScheme, .dark)
  }

  /// "I'm ready", then a sunrise ring filling for 8 seconds, then "I did it". Without a camera, it's on trust.
  private var finish: some View {
    TimelineView(.periodic(from: .now, by: 0.25)) { context in
      let filmed = context.date.timeIntervalSince(camera.startedAt ?? context.date)
      let left = Int((Self.minSeconds - filmed).rounded(.up))
      let counting = camera.phase == .recording && left > 0
      VStack(spacing: Space.s3) {
        if camera.phase == .idle {
          Button(action: start) {
            Label("I'm ready", systemImage: "video.fill")
          }
          .buttonStyle(LipButtonStyle(kind: .sunrise))
          Text("Filming starts when you tap.").font(.bodyStrong).foregroundStyle(.white.opacity(0.8))
        } else if counting {
          ZStack {
            Circle().stroke(.white.opacity(0.25), lineWidth: 10)
            Circle()
              .trim(from: 0, to: min(1, max(0, filmed / Self.minSeconds)))
              .stroke(Palette.sunrise, style: StrokeStyle(lineWidth: 10, lineCap: .round))
              .rotationEffect(.degrees(-90))
            Text("\(max(left, 0))")
              .font(.numeral())
              .foregroundStyle(.white)
              .contentTransition(.numericText(countsDown: true))
          }
          .frame(width: 120, height: 120)
          .animation(.time(0.25), value: filmed)
          Text("Keep going…").font(.bodyStrong).foregroundStyle(.white)
        } else {
          Button(action: done) {
            Label("I did it", systemImage: "checkmark")
          }
          .buttonStyle(LipButtonStyle(kind: .sunrise))
        }
      }
      .animation(.settle, value: counting)
      .animation(.settle, value: camera.phase)
      .accessibilityElement(children: .contain)
    }
  }
}

/// The top of a morning mission: close (it rings again), and whether the camera is filming, always said.
struct MorningHeader: View {
  let name: String
  let camera: ReplyCamera
  var done = "Filmed"
  var idle = "Getting the camera ready…"
  var dark = false
  let close: () -> Void

  var body: some View {
    HStack {
      Button(action: close) {
        Image(systemName: "xmark")
          .font(.system(size: 20, weight: .bold))
          .foregroundStyle(dark ? .white : Palette.inkMuted)
          .frame(width: 44, height: 44)
      }
      .buttonStyle(Pressable())
      .accessibilityLabel("Close. The alarm will come back.")
      Spacer()
      HStack(spacing: Space.s2) {
        switch camera.phase {
        case .recording:
          LiveDot(size: 10)
          Text("\(Text("Filming").fontWeight(.heavy)) \(Text("· only \(name) sees it").foregroundStyle(dark ? .white.opacity(0.75) : Palette.inkMuted))")
        case .done:
          Text(done).foregroundStyle(dark ? .white.opacity(0.75) : Palette.inkMuted)
        case .failed:
          Text("Not filming").foregroundStyle(dark ? .white.opacity(0.75) : Palette.inkMuted)
        case .idle:
          Text(idle).foregroundStyle(dark ? .white.opacity(0.75) : Palette.inkMuted)
        }
      }
      .font(.detail)
      .foregroundStyle(dark ? .white : Palette.ink)
      .padding(.horizontal, Space.s3)
      .frame(minHeight: 36)
      .background(dark ? AnyShapeStyle(.black.opacity(0.45)) : AnyShapeStyle(Palette.surfaceSunken), in: Capsule())
      .animation(.settle, value: camera.phase)
      Spacer()
      Color.clear.frame(width: 44, height: 44)
    }
  }
}

/// What the front camera sees (or a stand-in where there's none).
struct CameraView: View {
  let camera: ReplyCamera

  var body: some View {
    ZStack(alignment: .topLeading) {
      if case .failed = camera.phase {
        CameraStandIn.room
      } else if camera.hasCamera {
        CameraPreview(session: camera.session)
      } else {
        CameraStandIn()
      }
    }
  }
}
