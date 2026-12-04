import SwiftUI

/// The sentence your person wrote, typed to end the alarm, while the front camera films the attempt. Filming is
/// always announced in red, and the clip only leaves the phone if you choose to send it. What you type is drawn on
/// the clip afterwards (Captions), typos included. Their sentence fills in as you type; with the keyboard down, the
/// camera takes the room.
struct TypeItView: View {
  let name: String
  let camera: ReplyCamera
  let gate: Gate
  /// The sentence is typed: hands over every keystroke, for the captions.
  let typed: ([Captions.Stroke]) -> Void
  let close: () -> Void

  /// Typing a sentence half asleep takes longer than saying good morning.
  static let maxSeconds: Double = 45

  @State private var text = ""
  @State private var strokes: [Captions.Stroke] = []
  @FocusState private var focused: Bool

  /// How much of their sentence is typed right so far, read loosely (case doesn't matter).
  private var matched: Int {
    zip(text.lowercased(), gate.say.lowercased()).prefix { $0 == $1 }.count
  }

  var body: some View {
    let letters = Array(gate.say)
    VStack(alignment: .leading, spacing: 0) {
      MorningHeader(name: name, camera: camera, done: "Filmed. Keep typing.", close: close)
      preview.padding(.top, Space.s4)
      Eyebrow("Type what \(name) wrote").padding(.top, Space.s6)
      Text("\(String(letters.prefix(matched)))\(Text(String(letters.dropFirst(matched))).foregroundStyle(Palette.inkFaint))")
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
      if !focused {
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
    .padding(.horizontal, Space.gutter)
    .padding(.top, Space.s2)
    .padding(.bottom, Space.s3)
    .background(Palette.surface)
    .animation(.settle, value: focused)
    .onChange(of: text) { _, now in
      strokes.append(Captions.Stroke(at: Date.now.timeIntervalSince(camera.startedAt ?? .now), text: now))
      if Gate.matches(now, gate.say) {
        focused = false
        typed(strokes)
      }
    }
    .task {
      // The cover is still sliding in: asking for the keyboard too early gets ignored.
      try? await Task.sleep(for: .milliseconds(350))
      focused = true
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
        MorningHeader(name: name, camera: camera, done: "Filmed", dark: true, close: close)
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

  /// A sunrise ring filling for 8 seconds, then "I did it". Without a camera, it's on trust from the start.
  private var finish: some View {
    TimelineView(.periodic(from: .now, by: 0.25)) { context in
      let filmed = context.date.timeIntervalSince(camera.startedAt ?? context.date)
      let left = Int((Self.minSeconds - filmed).rounded(.up))
      let counting = camera.phase == .idle || (camera.phase == .recording && left > 0)
      VStack(spacing: Space.s3) {
        if counting {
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
      .accessibilityElement(children: .contain)
    }
  }
}

/// The top of a morning mission: close (it rings again), and whether the camera is filming, always said.
struct MorningHeader: View {
  let name: String
  let camera: ReplyCamera
  var done = "Filmed"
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
          Text("Getting the camera ready…").foregroundStyle(dark ? .white.opacity(0.75) : Palette.inkMuted)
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
