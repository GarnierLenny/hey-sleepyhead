import SwiftUI

// The Hey Sleepyhead design system in code (https://claude.ai/artifact/Bbw4m7pScDLnAhR4XMTVsq), drawn screen by screen
// on the canvas (https://claude.ai/artifact/2LkRonX6yy3LN1nDeon5Mn). Duolingo's play, adapted: lips mean "you can press
// this". A pressable thing has a solid 4 pt edge in its darker shade; pressed, it sinks onto it. No soft shadows.

enum Space {
  static let s1: CGFloat = 4, s2: CGFloat = 8, s3: CGFloat = 12, s4: CGFloat = 16, s5: CGFloat = 20, s6: CGFloat = 24
  static let s8: CGFloat = 32, s10: CGFloat = 40, s12: CGFloat = 48
  /// The screen's side margin.
  static let gutter: CGFloat = 20
}

enum Radius {
  static let sm: CGFloat = 12, md: CGFloat = 16, lg: CGFloat = 24
  static let lip: CGFloat = 4
}

/// Six styles, two weights (600 to read, 800 to shout), Apple's rounded face. Each follows the reader's text size.
extension Font {
  static let display = Font.system(.largeTitle, design: .rounded, weight: .heavy)  // 34
  static let titleText = Font.system(.title2, design: .rounded, weight: .heavy)  // 22
  static let bodyText = Font.system(.body, design: .rounded, weight: .semibold)  // 17
  static let bodyStrong = Font.system(.body, design: .rounded, weight: .heavy)  // 17
  static let label = Font.system(.subheadline, design: .rounded, weight: .heavy)  // 15, uppercase
  static let detail = Font.system(.subheadline, design: .rounded, weight: .semibold)  // 15
  static let note = Font.system(.footnote, design: .rounded, weight: .semibold)  // 13
  static func numeral(_ size: CGFloat = 56) -> Font { .system(size: size, weight: .heavy, design: .rounded) }
}

/// A section's small capitalised name.
struct Eyebrow: View {
  let text: String
  var color: Color = Palette.inkMuted
  init(_ text: String, color: Color = Palette.inkMuted) {
    self.text = text
    self.color = color
  }
  var body: some View {
    Text(text.uppercased()).font(.label).tracking(0.6).foregroundStyle(color)
  }
}

// MARK: The lip

/// The pressable look on any shape: a face that sinks onto its lip while pressed.
private struct Lipped<S: InsettableShape>: ViewModifier {
  let shape: S
  let fill: Color
  let stroke: Color?
  let lip: Color?
  let pressed: Bool

  func body(content: Content) -> some View {
    content
      .background(fill, in: shape)
      .overlay { if let stroke { shape.strokeBorder(stroke, lineWidth: 2) } }
      // The face sinks; `offset` moves only the drawing, so the lip behind keeps the face's own size and place. The
      // press animates the sink alone: scoped, so a layout change released on the same frame doesn't ride along.
      .animation(.press) { $0.offset(y: pressed && lip != nil ? Radius.lip : 0) }
      .background { if let lip { shape.fill(lip).offset(y: Radius.lip) } }
      .padding(.bottom, lip == nil ? 0 : Radius.lip)
  }
}

extension View {
  func lipped<S: InsettableShape>(_ shape: S, fill: Color, stroke: Color? = nil, lip: Color?, pressed: Bool = false) -> some View {
    modifier(Lipped(shape: shape, fill: fill, stroke: stroke, lip: lip, pressed: pressed))
  }
}

/// The app's buttons: a slab with a lip, 56 pt (40 small), uppercase. Ghost has no lip: it's the quiet one.
struct LipButtonStyle: ButtonStyle {
  enum Kind { case primary, sunrise, mint, yolk, alarm, secondary, ghost }
  var kind: Kind = .primary
  var small = false
  var block = true
  @Environment(\.isEnabled) private var enabled

  private var colors: (fill: Color, text: Color, stroke: Color?, lip: Color?) {
    switch kind {
    case .primary: (Palette.violet, Palette.onViolet, nil, Palette.violetLip)
    case .sunrise: (Palette.sunrise, Palette.onSunrise, nil, Palette.sunriseLip)
    case .mint: (Palette.mint, Palette.onMint, nil, Palette.mintLip)
    case .yolk: (Palette.yolk, Palette.onYolk, nil, Palette.yolkLip)
    case .alarm: (Palette.alarm, Palette.onAlarm, nil, Palette.alarmLip)
    case .secondary: (Palette.surface, Palette.violetText, Palette.lineControl, Palette.lineControl)
    case .ghost: (.clear, Palette.violetText, nil, nil)
    }
  }

  func makeBody(configuration: Configuration) -> some View {
    let pressed = configuration.isPressed
    let c = colors
    let shape = RoundedRectangle(cornerRadius: small ? Radius.sm : Radius.md, style: .continuous)
    configuration.label
      .font(small ? .system(.footnote, design: .rounded, weight: .heavy) : .label)
      .textCase(.uppercase)
      .tracking(0.6)
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .padding(.horizontal, small ? Space.s4 : Space.s6)
      .frame(maxWidth: block ? .infinity : nil, minHeight: small ? 40 : kind == .ghost ? 44 : 56)
      .foregroundStyle(enabled ? c.text : Palette.inkFaint)
      .contentShape(shape)
      .lipped(
        shape, fill: enabled ? c.fill : (kind == .ghost ? .clear : Palette.surfaceSunken),
        stroke: enabled ? c.stroke : nil, lip: enabled ? c.lip : nil, pressed: pressed
      )
      .animation(.press) { $0.scaleEffect(kind == .ghost && pressed ? Motion.shrink : 1) }  // no lip: it shrinks
      .sensoryFeedback(.tap, trigger: pressed) { _, now in now && enabled && kind != .ghost }
  }
}

/// A card or a row you can press: white with a control-coloured edge and lip; picked, it turns violet.
/// The picked one also turns its words bold, so it isn't shown by colour alone.
struct LipCardStyle: ButtonStyle {
  var picked = false
  var radius: CGFloat = Radius.md
  var fill: Color = Palette.surface

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(Palette.ink)
      .fontWeight(picked ? .heavy : nil)
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
      .lipped(
        RoundedRectangle(cornerRadius: radius, style: .continuous), fill: picked ? Palette.violetSoft : fill,
        stroke: picked ? Palette.violet : Palette.lineControl, lip: picked ? Palette.violetLip : Palette.lineControl,
        pressed: configuration.isPressed)
  }
}

/// A value inside a sentence, pressable: white, a control edge and lip, the value in violet.
struct WordChipStyle: ButtonStyle {
  var ink: Color = Palette.violetText
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(ink)
      .lipped(
        RoundedRectangle(cornerRadius: Radius.md, style: .continuous), fill: Palette.surface, stroke: Palette.lineControl,
        lip: Palette.lineControl, pressed: configuration.isPressed)
  }
}

/// A small filter pill: sections, filters. Violet-soft when it's the one picked.
struct PillChipStyle: ButtonStyle {
  var picked = false
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 15, weight: .heavy, design: .rounded))
      .foregroundStyle(picked ? Palette.violetText : Palette.ink)
      .padding(.horizontal, 14)
      .frame(minHeight: 36)
      .lipped(
        Capsule(), fill: picked ? Palette.violetSoft : Palette.surface, stroke: picked ? Palette.violet : Palette.lineControl,
        lip: picked ? Palette.violetLip : Palette.lineControl, pressed: configuration.isPressed)
  }
}

/// A switch with a lip-free track: violet when on.
struct LipToggleStyle: ToggleStyle {
  func makeBody(configuration: Configuration) -> some View {
    Button {
      configuration.isOn.toggle()
    } label: {
      Capsule()
        .fill(configuration.isOn ? Palette.violet : Palette.line)
        .frame(width: 52, height: 32)
        .overlay(alignment: configuration.isOn ? .trailing : .leading) {
          Circle().fill(Palette.surface).frame(width: 26, height: 26).padding(3)
        }
        .animation(.move, value: configuration.isOn)  // the knob travels
    }
    .buttonStyle(.plain)
    .sensoryFeedback(.tick, trigger: configuration.isOn)
    .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
  }
}

// MARK: Pieces

/// A chunky bar for how far along: a step of the night, a countdown.
struct ProgressBar: View {
  var value: Double
  var color: Color = Palette.violet
  var height: CGFloat = 16

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .leading) {
        Capsule().fill(Palette.line)
        Capsule()
          .fill(color)
          .frame(width: max(value > 0 ? height : 0, geo.size.width * min(max(value, 0), 1)))
          .overlay(alignment: .top) {
            Capsule().fill(.white.opacity(0.3)).frame(height: height / 4).padding(.horizontal, Space.s2).padding(.top, height / 4)
          }
      }
    }
    .frame(height: height)
    .animation(.move, value: value)
    .accessibilityElement()
    .accessibilityValue(Text("\(Int(value * 100)) percent"))
  }
}

/// The top of a step-by-step screen: close, and how far along.
struct LessonHeader: View {
  var progress: Double
  let close: () -> Void

  var body: some View {
    HStack(spacing: Space.s4) {
      Button(action: close) {
        Image(systemName: "xmark").font(.system(size: 20, weight: .bold)).foregroundStyle(Palette.inkMuted).frame(width: 44, height: 44)
      }
      .buttonStyle(Pressable())
      .accessibilityLabel("Close")
      ProgressBar(value: progress)
    }
    .frame(height: 44)
  }
}

/// Where an alarm is, like a parcel: recorded, rings, woke up. `step` is the current stop; 3 is all done, -1 is
/// can't start yet.
struct Track: View {
  let step: Int
  let labels: [String]
  /// On the night band: white, the step to come in yolk.
  var onNight = false

  private var done: Color { onNight ? .white : Palette.violet }
  private var now: Color { onNight ? Palette.yolk : Palette.violet }

  var body: some View {
    VStack(spacing: Space.s2) {
      HStack(spacing: Space.s1) {
        ForEach(0..<3, id: \.self) { i in
          dot(i)
          if i < 2 { Capsule().fill(step >= 0 && i < step ? done : onNight ? .white.opacity(0.22) : Palette.line).frame(height: 4) }
        }
      }
      HStack {
        ForEach(0..<3, id: \.self) { i in
          Text(labels[i])
            .font(i == step ? .label.leading(.tight) : .detail)
            .foregroundStyle(i == step ? (onNight ? Palette.yolk : Palette.violetText) : onNight ? .white.opacity(0.72) : Palette.inkMuted)
            .frame(maxWidth: .infinity, alignment: i == 0 ? .leading : i == 1 ? .center : .trailing)
        }
      }
    }
    .accessibilityElement()
    .accessibilityLabel(labels.enumerated().map { $0.offset < step ? "\($0.element), done" : $0.element }.joined(separator: ", "))
  }

  @ViewBuilder private func dot(_ i: Int) -> some View {
    if step >= 0, i < step {
      Image(systemName: "checkmark")
        .font(.system(size: 11, weight: .black))
        .foregroundStyle(onNight ? Palette.night : Palette.onViolet)
        .frame(width: 24, height: 24)
        .background(done, in: Circle())
    } else if i == step {
      Circle().strokeBorder(now, lineWidth: 3).background(Circle().fill(onNight ? .clear : Palette.surface))
        .overlay(Circle().fill(now).frame(width: 8, height: 8))
        .frame(width: 24, height: 24)
    } else {
      Circle().strokeBorder(onNight ? .white.opacity(0.35) : Palette.lineControl, lineWidth: 2).frame(width: 24, height: 24)
    }
  }
}

/// Plus: the yellow lock on anything the free tier doesn't include.
struct PlusLock: View {
  var size: CGFloat = 36
  var body: some View {
    Image(systemName: "lock.fill")
      .font(.system(size: size * 0.42, weight: .bold))
      .foregroundStyle(Palette.onYolk)
      .frame(width: size, height: size)
      .background(Palette.yolk, in: Circle())
      .accessibilityLabel("Plus")
  }
}

/// A sound to hear first, as a round button's face: ▶, then while it plays a stop square with a ring filling for its
/// length, the way a song preview works in Music. Tapping again stops it (and the next play starts over).
struct PlayStop: View {
  let playing: Bool
  /// How long it plays, for the ring. None: no ring.
  var length: Double? = nil
  var size: CGFloat = 36
  var ink: Color = Palette.violetText
  var ring: Color = Palette.violet

  var body: some View {
    Image(systemName: playing ? "stop.fill" : "play.fill")
      .font(.system(size: size * 0.36, weight: .bold))
      .foregroundStyle(ink)
      .contentTransition(.symbolEffect(.replace))
      .frame(width: size, height: size)
      .overlay { if playing, let length, length > 0 { Ring(length: length, color: ring) } }
      .animation(.quick, value: playing)
  }

  private struct Ring: View {
    let length: Double
    let color: Color
    @State private var full = false

    var body: some View {
      Circle()
        .trim(from: 0, to: full ? 1 : 0)
        .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        .rotationEffect(.degrees(-90))
        .padding(1.25)
        .onAppear { withAnimation(.time(length)) { full = true } }
    }
  }
}

/// "PLUS", in yellow: a group of things behind Plus.
struct PlusTag: View {
  var body: some View {
    Text("Plus")
      .font(.label)
      .textCase(.uppercase)
      .foregroundStyle(Palette.onYolk)
      .padding(.horizontal, Space.s2)
      .frame(height: 24)
      .background(Palette.yolk, in: Capsule())
  }
}

/// A fat input: sunken fill, violet edge while you type.
struct FieldStyle: ViewModifier {
  var focused = false
  func body(content: Content) -> some View {
    content
      .font(.bodyText)
      .foregroundStyle(Palette.ink)
      .padding(.horizontal, Space.s4)
      .frame(minHeight: 56)
      .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
          .strokeBorder(focused ? Palette.violet : Palette.lineControl, lineWidth: 2))
  }
}

extension View {
  func field(focused: Bool = false) -> some View { modifier(FieldStyle(focused: focused)) }
}

/// The two peaks' confetti (you're up, Plus is on): bits in the bright colours, falling once. Still with Reduce Motion.
struct Confetti: View {
  var colors: [Color] = [Palette.yolk, Palette.blush, Palette.sky, .white]
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var start = Date.now
  /// Every piece has left the screen: nothing left to draw.
  @State private var over = false

  private struct Bit {
    let x, delay, fall, sway, swaySpeed, phase, spin, flipSpeed, angle, w, h: Double
    let round: Bool
    let color: Int
  }

  /// The same burst every time: they start just above the top, a few at a time, tumble and sway on the way down.
  private static let bits: [Bit] = {
    var g = SeededGenerator(seed: 5)
    return (0..<56).map { i in
      let round = Bool.random(using: &g)
      let w = Double.random(in: 6...10, using: &g)
      return Bit(
        x: .random(in: 0...1, using: &g), delay: .random(in: 0...0.7, using: &g), fall: .random(in: 2.2...3, using: &g),
        sway: .random(in: 8...26, using: &g), swaySpeed: .random(in: 2...4, using: &g), phase: .random(in: 0...(2 * .pi), using: &g),
        spin: .random(in: -4...4, using: &g), flipSpeed: .random(in: 4...9, using: &g), angle: .random(in: 0...(2 * .pi), using: &g),
        w: w, h: round ? w : .random(in: 12...16, using: &g), round: round, color: i)
    }
  }()
  private static let duration = bits.map { $0.delay + $0.fall }.max() ?? 3.7

  var body: some View {
    Group {
      if reduceMotion {
        still
      } else if !over {
        TimelineView(.animation) { context in
          let t = context.date.timeIntervalSince(start)
          Canvas { ctx, size in
            for bit in Self.bits {
              let p = (t - bit.delay) / bit.fall
              guard p > 0, p < 1 else { continue }
              let local = t - bit.delay
              // A little faster as they go, like paper catching up to its own speed.
              let y = -20 + (size.height + 40) * (0.7 * p + 0.3 * p * p)
              let x = bit.x * size.width + sin(local * bit.swaySpeed + bit.phase) * bit.sway
              var piece = ctx
              piece.translateBy(x: x, y: y)
              piece.rotate(by: .radians(bit.angle + bit.spin * local))
              piece.scaleBy(x: cos(local * bit.flipSpeed), y: 1)  // the tumble: it turns edge-on and back
              let rect = CGRect(x: -bit.w / 2, y: -bit.h / 2, width: bit.w, height: bit.h)
              piece.fill(Path(roundedRect: rect, cornerRadius: bit.round ? bit.w / 2 : 2), with: .color(colors[bit.color % colors.count]))
            }
          }
        }
        .task {
          try? await Task.sleep(for: .seconds(Self.duration))
          over = true
        }
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  /// Reduce Motion: the pieces scattered and still.
  private var still: some View {
    GeometryReader { geo in
      ForEach(Array(Self.bits.prefix(34).enumerated()), id: \.offset) { i, bit in
        RoundedRectangle(cornerRadius: bit.round ? bit.w / 2 : 2)
          .fill(colors[i % colors.count])
          .frame(width: bit.w, height: bit.h)
          .rotationEffect(.radians(bit.angle))
          .position(x: bit.x * geo.size.width, y: (0.05 + bit.delay / 0.7 * 0.55) * geo.size.height)
      }
    }
  }
}

/// A few faint stars for the night's end.
struct Stars: View {
  private static let points: [(CGFloat, CGFloat, CGFloat, Double)] = [
    (0.12, 0.15, 2, 0.5), (0.34, 0.1, 3, 0.35), (0.55, 0.17, 2, 0.6), (0.77, 0.11, 2, 0.4), (0.9, 0.2, 3, 0.3),
    (0.23, 0.25, 2, 0.3), (0.67, 0.27, 2, 0.45), (0.85, 0.31, 2, 0.25),
  ]
  var body: some View {
    GeometryReader { geo in
      ForEach(Array(Self.points.enumerated()), id: \.offset) { _, p in
        Circle().fill(Palette.onNight.opacity(p.3)).frame(width: p.2, height: p.2)
          .position(x: p.0 * geo.size.width, y: p.1 * geo.size.height)
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// The same scattered pieces every time: a tiny seeded random generator.
struct SeededGenerator: RandomNumberGenerator {
  private var state: UInt64
  init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}
