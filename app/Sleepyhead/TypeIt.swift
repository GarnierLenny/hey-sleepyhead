import SwiftUI

/// The sentence your person wrote, typed to end the alarm, while the front camera films the attempt. Filming is
/// always announced in red, and the clip only leaves the phone if you choose to send it. What you type is drawn on
/// the clip afterwards (Captions), typos included.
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

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        CircleIcon(symbol: "xmark", label: "Close. The alarm will come back.", fill: .white) { close() }
        Spacer()
        status
        Spacer()
        Color.clear.frame(width: 44, height: 44)
      }
      Text("Type what \(name) wrote to end the alarm")
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Palette.secondary)
        .padding(.top, 12)
      Display(gate.say, size: 28).padding(.top, 2)
      preview.padding(.top, 12)
    }
    .padding(.horizontal, 20)
    .padding(.top, 8)
    .padding(.bottom, 12)
    .background(Palette.warm)
    .background {
      // The real field: it takes the typing, the captions on the picture show it.
      TextField("", text: $text)
        .focused($focused)
        .autocorrectionDisabled()  // no help from the keyboard: the struggle is the point
        .submitLabel(.done)
        .onSubmit { focused = true }
        .opacity(0.01)
        .accessibilityLabel("Type what \(name) wrote: \(gate.say)")
    }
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

  @ViewBuilder private var status: some View {
    HStack(spacing: 8) {
      switch camera.phase {
      case .recording:
        LiveDot(size: 9)
        Text("\(Text("Filming").fontWeight(.bold)) \(Text("· only \(name) sees it").foregroundStyle(Palette.secondary))")
      case .done:
        Text("Filmed. Keep typing.").foregroundStyle(Palette.secondary)
      case .failed:
        Text("Not filming, typing only").foregroundStyle(Palette.secondary)
      case .idle:
        Text("Getting the camera ready…").foregroundStyle(Palette.secondary)
      }
    }
    .font(.subheadline.weight(.semibold))
    .foregroundStyle(Palette.ink)
    .padding(.horizontal, 14)
    .frame(minHeight: 36)
    .background(.white, in: Capsule())
    .animation(.settle, value: camera.phase)
  }

  private var preview: some View {
    ZStack(alignment: .topLeading) {
      if case .failed = camera.phase {
        CameraStandIn.room
      } else if camera.hasCamera {
        CameraPreview(session: camera.session)
      } else {
        CameraStandIn()
      }
      if camera.phase == .recording {
        // Their voice, playing while you type.
        HStack(spacing: 8) {
          Bars(levels: Array(Bars.sample.prefix(8)), maxHeight: 22, width: 3)
          Text(name).font(.footnote.weight(.bold)).foregroundStyle(Color(hex: 0x17132A))
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(.white, in: Capsule())
        .shadow(color: .black.opacity(0.3), radius: 10, y: 6)
        .padding(12)
        .accessibilityHidden(true)
      }
      // What you've typed so far, the way it will be drawn on the clip.
      Text(text.isEmpty ? "Start typing…" : text)
        .font(.system(size: 34, weight: .semibold, design: .rounded))
        .foregroundStyle(.white.opacity(text.isEmpty ? 0.6 : 1))
        .shadow(color: .black.opacity(0.8), radius: 6, y: 2)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .accessibilityHidden(true)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .clipShape(RoundedRectangle(cornerRadius: 30))
    .contentShape(Rectangle())
    .onTapGesture { focused = true }
  }
}

/// The dare your person picked, done to end the alarm while the front camera films it with their voice playing.
/// "I did it" opens up after a few seconds of filming: long enough to actually do something. Nothing checks the
/// dare itself; they judge it from the clip, if you send it.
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
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        CircleIcon(symbol: "xmark", label: "Close. The alarm will come back.", fill: .white) { close() }
        Spacer()
        status
        Spacer()
        Color.clear.frame(width: 44, height: 44)
      }
      Text("\(name) dares you to")
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Palette.secondary)
        .padding(.top, 12)
      Display(gate.say, size: 28).padding(.top, 2)
      preview.padding(.top, 12)
      finish.padding(.top, 12)
    }
    .padding(.horizontal, 20)
    .padding(.top, 8)
    .padding(.bottom, 12)
    .background(Palette.warm)
  }

  @ViewBuilder private var status: some View {
    HStack(spacing: 8) {
      switch camera.phase {
      case .recording:
        LiveDot(size: 9)
        Text("\(Text("Filming").fontWeight(.bold)) \(Text("· only \(name) sees it").foregroundStyle(Palette.secondary))")
      case .done:
        Text("Filmed").foregroundStyle(Palette.secondary)
      case .failed:
        Text("Not filming").foregroundStyle(Palette.secondary)
      case .idle:
        Text("Getting the camera ready…").foregroundStyle(Palette.secondary)
      }
    }
    .font(.subheadline.weight(.semibold))
    .foregroundStyle(Palette.ink)
    .padding(.horizontal, 14)
    .frame(minHeight: 36)
    .background(.white, in: Capsule())
    .animation(.settle, value: camera.phase)
  }

  private var preview: some View {
    ZStack(alignment: .topLeading) {
      if case .failed = camera.phase {
        CameraStandIn.room
      } else if camera.hasCamera {
        CameraPreview(session: camera.session)
      } else {
        CameraStandIn()
      }
      if camera.phase == .recording {
        // Their voice, playing while you do it.
        HStack(spacing: 8) {
          Bars(levels: Array(Bars.sample.prefix(8)), maxHeight: 22, width: 3)
          Text(name).font(.footnote.weight(.bold)).foregroundStyle(Color(hex: 0x17132A))
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(.white, in: Capsule())
        .shadow(color: .black.opacity(0.3), radius: 10, y: 6)
        .padding(12)
        .accessibilityHidden(true)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .clipShape(RoundedRectangle(cornerRadius: 30))
  }

  /// "Keep going" with the seconds left, then "I did it". Without a camera, it's on trust from the start.
  private var finish: some View {
    TimelineView(.periodic(from: .now, by: 0.5)) { context in
      let filmed = context.date.timeIntervalSince(camera.startedAt ?? context.date)
      let left = Int((Self.minSeconds - filmed).rounded(.up))
      let waiting = camera.phase == .idle || (camera.phase == .recording && left > 0)
      Button(action: done) {
        Text(camera.phase == .recording && left > 0 ? "Keep going… \(left)" : "I did it")
          .contentTransition(.numericText(countsDown: true))
      }
      .buttonStyle(PillStyle())
      .disabled(waiting)
      .animation(.settle, value: left)
    }
  }
}
