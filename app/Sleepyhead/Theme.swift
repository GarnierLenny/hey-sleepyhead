import SwiftUI
import UIKit

// The look from the design canvas (https://claude.ai/artifact/2LkRonX6yy3LN1nDeon5Mn): white ground, violet-tinted ink,
// lavender fills, one violet accent, red only while something is live. Every colour has a dark value; iOS switches
// with the phone.

extension UIColor {
  nonisolated convenience init(hex: UInt32) {
    self.init(
      red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
      blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
  }
}

extension Color {
  nonisolated init(hex: UInt32) { self = Color(UIColor(hex: hex)) }
  /// nonisolated on purpose: SwiftUI resolves colours on its render thread while animating, and a closure tied to
  /// the main actor traps there.
  nonisolated init(light: UInt32, dark: UInt32) {
    self = Color(UIColor { @Sendable traits in traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
  }
}

enum Palette {
  static let ground = Color(light: 0xFFFFFF, dark: 0x0E0B17)
  static let ink = Color(light: 0x17132A, dark: 0xEDE9F7)
  static let secondary = Color(light: 0x625C7A, dark: 0xA9A2C2)
  static let lavender = Color(light: 0xF5F0FD, dark: 0x1D1830)
  static let border = Color(light: 0xE7DFFB, dark: 0x2E2747)
  static let violet = Color(light: 0x6A31E1, dark: 0x8B6BFF)
  static let violetText = Color(light: 0x5B24CF, dark: 0xB9A6FF)
  /// Text and icons on a violet fill: white in light, near-black on the lighter dark-mode violet.
  static let onViolet = Color(light: 0xFFFFFF, dark: 0x0E0B17)
  static let live = Color(light: 0xFF3B30, dark: 0xFF453A)
  static let liveText = Color(light: 0xC4271D, dark: 0xFF7A72)
  /// The "alarms are off" card: dark in both themes so it never blends in.
  static let alertCard = Color(light: 0x17132A, dark: 0x2A2346)
  /// The alarm's tint on the lock screen, which is always dark.
  static let ringTint = Color(hex: 0x7C55F2)
  /// The reply screen's surround: warm white in both themes, it is the light for your face.
  static let warm = Color(hex: 0xFFF6EC)
  /// The warm second colour, for what's felt rather than done: their sentence, their voice again.
  static let peach = Color(light: 0xFFF1E4, dark: 0x2A1D16)
  static let peachInk = Color(light: 0x8A4B22, dark: 0xFFC9A3)
}

// MARK: Motion
// One vocabulary for the whole app. Whatever answers a touch or arrives on screen starts fast and settles soft:
// nothing eases in, nothing lasts longer than 0.3 s. With Reduce Motion on, movement goes and fades stay.

extension Animation {
  /// A control answering the finger.
  static let press = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.14)
  /// A step, a card or a line arriving.
  static let settle = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.3)
}

/// One step giving way to the next: the new one rises a little out of a soft blur, the old one fades into it.
/// It has no direction, so Back uses it too.
struct StepTransition: Transition {
  func body(content: Content, phase: TransitionPhase) -> some View {
    let moves = !UIAccessibility.isReduceMotionEnabled
    content
      .opacity(phase.isIdentity ? 1 : 0)
      .blur(radius: phase.isIdentity || !moves ? 0 : 8)
      .offset(y: phase == .willAppear && moves ? 12 : 0)
  }
}

extension Transition where Self == StepTransition {
  static var step: StepTransition { StepTransition() }
}

/// One icon turning into another inside a control.
struct IconSwap: Transition {
  func body(content: Content, phase: TransitionPhase) -> some View {
    content
      .opacity(phase.isIdentity ? 1 : 0)
      .scaleEffect(phase.isIdentity ? 1 : 0.5)
      .blur(radius: phase.isIdentity ? 0 : 4)
  }
}

/// A piece arriving on its own: a short rise and fade, `order` beats of 60 ms after the first one.
private struct Enter: ViewModifier {
  let order: Int
  @State private var shown = false

  func body(content: Content) -> some View {
    content
      .opacity(shown ? 1 : 0)
      .offset(y: shown || UIAccessibility.isReduceMotionEnabled ? 0 : 10)
      .onAppear { withAnimation(Animation.settle.delay(Double(order) * 0.06)) { shown = true } }
  }
}

extension View {
  func enter(_ order: Int = 0) -> some View { modifier(Enter(order: order)) }
}

/// Anything pressable that isn't a pill gives a little under the finger, so the tap feels heard. The ball springs
/// back: it's inflated.
struct Pressable: ButtonStyle {
  var scale: CGFloat = 0.97
  var bouncy = false

  func makeBody(configuration: Configuration) -> some View {
    let pressed = configuration.isPressed
    configuration.label
      .contentShape(Rectangle())  // the whole surface answers, gaps included
      .scaleEffect(pressed ? scale : 1)
      .animation(pressed || !bouncy ? .press : .spring(duration: 0.4, bounce: 0.4), value: pressed)
  }
}

/// A text-only button: quiet, but a full 44 pt target that answers the press.
struct QuietStyle: ButtonStyle {
  var muted = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(muted ? .subheadline.weight(.semibold) : .body.weight(.semibold))
      .foregroundStyle(muted ? Palette.secondary : Palette.violetText)
      .frame(minWidth: 44, minHeight: 44)
      .contentShape(Rectangle())
      .opacity(configuration.isPressed ? 0.5 : 1)
      .animation(.press, value: configuration.isPressed)
  }
}

/// The red dot of something live. It breathes, like a camera's.
struct LiveDot: View {
  var size: CGFloat = 10

  var body: some View {
    Circle()
      .fill(Palette.live)
      .frame(width: size, height: size)
      .phaseAnimator([1.0, 0.3]) { dot, opacity in dot.opacity(opacity) } animation: { _ in .easeInOut(duration: 0.7) }
      .accessibilityHidden(true)
  }
}

/// The "it worked" mark of the two endings: the circle pops, the check draws itself.
struct CheckBadge: View {
  var size: CGFloat = 72
  @State private var shown = false

  var body: some View {
    Image(systemName: "checkmark")
      .font(.system(size: size * 0.38, weight: .bold))
      .symbolEffect(.drawOff, isActive: !shown)
      .foregroundStyle(Palette.violet)
      .frame(width: size, height: size)
      .background(Palette.lavender, in: Circle())
      .scaleEffect(shown || UIAccessibility.isReduceMotionEnabled ? 1 : 0.8)
      .opacity(shown ? 1 : 0)
      .onAppear { withAnimation(.spring(duration: 0.45, bounce: 0.3).delay(0.12)) { shown = true } }
  }
}

/// Titles, rounded like the icon's letters, scaling with the reader's text size.
// ponytail: SF Pro Rounded stands in for Fredoka (the canvas face) until the font file is added to the app.
struct Display: View {
  private let text: Text
  @ScaledMetric private var size: CGFloat

  init(_ text: Text, size: CGFloat = 42) {
    self.text = text
    _size = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
  }
  init(_ string: String, size: CGFloat = 42) { self.init(Text(string), size: size) }

  var body: some View {
    text
      .font(.system(size: size, weight: .semibold, design: .rounded))
      .tracking(-0.4)
      .foregroundStyle(Palette.ink)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityAddTraits(.isHeader)
  }
}

/// The app's name, in the icon's own glossy material (design/hey-wordmark.png, transparent).
struct Wordmark: View {
  var body: some View {
    Image("HeyWordmark")
      .resizable()
      .scaledToFit()
      .frame(height: 58)
      .accessibilityLabel("Hey Sleepyhead")
  }
}


/// Full-width pill: violet, or lavender with violet text.
struct PillStyle: ButtonStyle {
  var prominent = true
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    let pressed = configuration.isPressed
    configuration.label
      .font(.headline)
      .frame(maxWidth: .infinity, minHeight: 56)
      .foregroundStyle(prominent ? Palette.onViolet : Palette.violetText)
      .background(prominent ? Palette.violet : Palette.lavender, in: Capsule())
      // Pressed, it sits closer to the page: its shadow tightens with it.
      .shadow(
        color: prominent && enabled ? Palette.violet.opacity(pressed ? 0.18 : 0.25) : .clear, radius: pressed ? 4 : 9,
        y: pressed ? 3 : 8
      )
      .opacity(!enabled ? 0.45 : pressed ? 0.9 : 1)
      .scaleEffect(pressed ? 0.97 : 1)
      .animation(.press, value: pressed)
      .animation(.settle, value: enabled)
  }
}

/// A compact pill for a card or a row.
struct SmallPillStyle: ButtonStyle {
  var prominent = true
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.subheadline.weight(.bold))
      .padding(.horizontal, 18)
      .frame(minHeight: 44)
      .foregroundStyle(prominent ? Palette.onViolet : Palette.violetText)
      .background(prominent ? Palette.violet : Palette.lavender, in: Capsule())
      .opacity(configuration.isPressed ? 0.9 : 1)
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .animation(.press, value: configuration.isPressed)
  }
}

/// Small round icon button (close, settings).
struct CircleIcon: View {
  let symbol: String
  let label: String
  var fill = Palette.lavender
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(Palette.ink)
        .frame(width: 44, height: 44)
        .background(fill, in: Circle())
    }
    .buttonStyle(Pressable(scale: 0.92))
    .accessibilityLabel(label)
  }
}

/// The record control: a glossy inflated violet ball, the icon's material. It only ever means record (or stop).
struct Ball: View {
  var size: CGFloat = 104
  var symbol = "mic.fill"
  var stop = false

  var body: some View {
    ZStack {
      Circle().fill(
        RadialGradient(
          colors: [Color(light: 0x8A6CFC, dark: 0xA48CFF), Palette.violet, Color(light: 0x4E1DB8, dark: 0x5B2FD6)],
          center: UnitPoint(x: 0.5, y: 0.62), startRadius: 0, endRadius: size * 0.62))
      Circle().fill(
        RadialGradient(
          colors: [.white.opacity(0.95), .white.opacity(0)], center: UnitPoint(x: 0.34, y: 0.26),
          startRadius: 0, endRadius: size * 0.17))
      Circle().fill(
        LinearGradient(
          colors: [.white.opacity(0.16), .clear, .black.opacity(0.2)], startPoint: .top, endPoint: .bottom))
      if stop {
        RoundedRectangle(cornerRadius: size * 0.09)
          .fill(Palette.live)
          .frame(width: size * 0.32, height: size * 0.32)
          .overlay(RoundedRectangle(cornerRadius: size * 0.09).stroke(.white.opacity(0.9), lineWidth: 4))
          .transition(IconSwap())
      } else {
        Image(systemName: symbol)
          .font(.system(size: size * 0.31, weight: .semibold))
          .foregroundStyle(Palette.onViolet)
          .transition(IconSwap())
      }
    }
    .animation(.settle, value: stop)
    .frame(width: size, height: size)
    .shadow(color: Palette.violet.opacity(0.35), radius: 15, y: 14)
  }
}

/// Voice bars, from levels between 0 and 1.
struct Bars: View {
  var levels: [CGFloat] = Bars.sample
  var color: Color = Palette.violet
  var maxHeight: CGFloat = 44
  var width: CGFloat = 4

  var body: some View {
    HStack(alignment: .center, spacing: width * 0.85) {
      ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
        Capsule().fill(color).frame(width: width, height: max(width, level * maxHeight))
      }
    }
    .frame(height: maxHeight)
    .animation(.linear(duration: 0.09), value: levels)  // flows between two readings of the microphone
    .accessibilityHidden(true)
  }

  /// A still voice shape for places with no live audio.
  static let sample: [CGFloat] = [
    0.27, 0.5, 0.77, 0.41, 0.91, 0.64, 0.32, 0.82, 1, 0.55, 0.36, 0.86, 0.68, 0.27, 0.5, 0.77, 0.45, 0.23, 0.59, 0.91, 0.41, 0.27,
  ]
}

/// A line drawing of a sleepy face, standing in for a camera frame where there is none (onboarding, the simulator).
struct SleepyFace: Shape {
  func path(in rect: CGRect) -> Path {
    let scale = min(rect.width / 200, rect.height / 260)
    let dx = rect.midX - 100 * scale, dy = rect.midY - 130 * scale
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: dx + x * scale, y: dy + y * scale) }
    var path = Path()
    path.move(to: p(40, 112))
    path.addCurve(to: p(162, 108), control1: p(46, 52), control2: p(154, 48))
    path.move(to: p(60, 70))
    path.addCurve(to: p(86, 54), control1: p(72, 58), control2: p(80, 64))
    path.move(to: p(104, 52))
    path.addCurve(to: p(132, 66), control1: p(112, 62), control2: p(124, 58))
    path.addEllipse(in: CGRect(origin: p(39, 66), size: CGSize(width: 124 * scale, height: 148 * scale)))
    path.move(to: p(70, 136))
    path.addQuadCurve(to: p(94, 136), control: p(82, 147))
    path.move(to: p(108, 136))
    path.addQuadCurve(to: p(132, 136), control: p(120, 147))
    path.addEllipse(in: CGRect(origin: p(94, 169), size: CGSize(width: 14 * scale, height: 18 * scale)))
    path.move(to: p(0, 255))
    path.addCurve(to: p(200, 255), control1: p(40, 226), control2: p(160, 226))
    return path
  }
}

/// A warm room, standing in for the camera where there is no camera frame.
struct CameraStandIn: View {
  static let room = LinearGradient(
    colors: [Color(hex: 0xA39486), Color(hex: 0x6E6158), Color(hex: 0x2E2824)],
    startPoint: .topLeading, endPoint: .bottomTrailing)

  var body: some View {
    Self.room
      .overlay(SleepyFace().stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 3.5, lineCap: .round)).padding(8))
      .accessibilityHidden(true)
  }
}

/// The small white card that stands for their voice, pinned on a face.
struct VoiceCard: View {
  var name: String
  var caption: String
  var played: Int? = nil  // bars already played, when their voice is playing

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(alignment: .center, spacing: 3) {
        ForEach(Array(Bars.sample.prefix(12).enumerated()), id: \.offset) { index, level in
          Capsule()
            .fill(played.map { index < $0 } ?? true ? Color(hex: 0x6A31E1) : Color(hex: 0xC9BDF3))
            .frame(width: 4, height: max(4, level * 44))
        }
      }
      .frame(height: 46)
      .animation(.linear(duration: 0.12), value: played)
      .accessibilityHidden(true)
      Spacer(minLength: 0)
      Text(name).font(.subheadline.weight(.bold)).foregroundStyle(Color(hex: 0x17132A))
      Text(caption).font(.caption).foregroundStyle(Color(hex: 0x625C7A)).fixedSize(horizontal: false, vertical: true)
    }
    .padding(12)
    .frame(width: 112, height: 146, alignment: .leading)
    .background(.white, in: RoundedRectangle(cornerRadius: 20))
    .shadow(color: .black.opacity(0.3), radius: 12, y: 8)
    .accessibilityElement(children: .combine)
  }
}

// MARK: Alarm pieces

/// A wake range written like a clock: "6:00 to 6:30", the times big, the "to" small.
struct RangeText: View {
  let window: Window
  let zone: TimeZone
  var size: CGFloat = 50
  var color: Color = Palette.ink

  var body: some View {
    let from = Clock.time(minute: window.start, in: zone), to = Clock.time(minute: window.end, in: zone)
    Text("\(from)\(Text(" to ").font(.system(size: size * 0.42, weight: .regular, design: .rounded)).foregroundStyle(Palette.secondary.opacity(0.7)))\(to)")
      .font(.system(size: size, weight: .semibold, design: .rounded))
      .tracking(-0.5)
      .monospacedDigit()
      .foregroundStyle(color)
      .lineLimit(1)
      .minimumScaleFactor(0.6)
      .accessibilityLabel("\(from) to \(to)")
  }
}

/// The seven days, Monday first, lit when they ring.
struct DayDots: View {
  let days: [Window?]

  var body: some View {
    HStack(spacing: 4) {
      ForEach(0..<7, id: \.self) { i in
        let on = days.indices.contains(i) && days[i] != nil
        Text(String(Clock.dayNames[i].prefix(1)))
          .font(.caption2.weight(.bold))
          .foregroundStyle(on ? Palette.onViolet : Palette.secondary.opacity(0.6))
          .frame(width: 24, height: 24)
          .background(on ? Palette.violet : Palette.lavender, in: Circle())
      }
    }
    .accessibilityElement()
    .accessibilityLabel(
      "Rings on " + (0..<7).filter { days.indices.contains($0) && days[$0] != nil }.map { Clock.dayNames[$0] }.formatted())
  }
}

/// A small status label on a card.
struct Tag: View {
  let text: String
  var symbol: String?
  var muted = false
  /// On a lavender card: a white chip, so it still reads as one.
  var onTint = false

  var body: some View {
    Label {
      Text(text)
    } icon: {
      if let symbol { Image(systemName: symbol) }
    }
    .labelStyle(.titleAndIcon)
    .font(.caption.weight(.bold))
    .foregroundStyle(muted ? Palette.secondary : Palette.violetText)
    .padding(.horizontal, 10)
    .frame(minHeight: 26)
    .background(onTint ? Palette.ground : muted ? Palette.border.opacity(0.6) : Palette.lavender, in: Capsule())
    .fixedSize()
  }
}

/// The small capitalised line naming a card or a section.
struct Overline: View {
  let text: String
  init(_ text: String) { self.text = text }
  var body: some View {
    Text(text.uppercased()).font(.caption.weight(.bold)).tracking(0.8).foregroundStyle(Palette.secondary)
  }
}

/// A card: white with a hairline, or tinted.
extension View {
  func card(_ fill: Color = Palette.ground, border: Color = Palette.border, width: CGFloat = 1) -> some View {
    padding(.horizontal, 18)
      .padding(.top, 16)
      .padding(.bottom, 18)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(fill, in: RoundedRectangle(cornerRadius: 26))
      .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(border, lineWidth: width))
  }
}

// MARK: Faces

/// Their face: the first frame of their latest reply, or their initial on a warm room before the first one.
struct Avatar: View {
  let name: String
  var image: UIImage?
  var size: CGFloat = 64
  /// A violet ring: your voice is waiting for them.
  var ring = false

  var body: some View {
    ZStack {
      if let image {
        Image(uiImage: image).resizable().scaledToFill()
      } else {
        CameraStandIn.room
        Text(String(name.prefix(1)).uppercased())
          .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
          .foregroundStyle(.white)
      }
    }
    .frame(width: size, height: size)
    .clipShape(Circle())
    .padding(ring ? 6 : 0)  // a see-through gap inside the ring, so it reads on any background
    .overlay { if ring { Circle().strokeBorder(Palette.violet, lineWidth: 3) } }
    .accessibilityHidden(true)
  }
}

/// The icon's lavender at the top of Home, fading to the page: the logo sits on its own colour. At night, a faint
/// violet glow fading into the dark.
struct MorningWash: View {
  var body: some View {
    LinearGradient(
      stops: [
        .init(color: Color(light: 0xF4F1FE, dark: 0x231A40), location: 0),
        .init(color: Color(light: 0xF4F1FE, dark: 0x231A40), location: 0.35),
        .init(color: Palette.ground, location: 1),
      ],
      startPoint: .top, endPoint: .bottom
    )
    .accessibilityHidden(true)
  }
}

// MARK: Appearance

/// Light, dark, or the phone's setting. Stored on this phone.
enum Appearance: String, CaseIterable, Identifiable {
  case system, light, dark
  static let key = "appearance"
  var id: String { rawValue }
  var label: String {
    switch self {
    case .system: "Phone"
    case .light: "Light"
    case .dark: "Dark"
    }
  }

  var style: UIUserInterfaceStyle {
    switch self {
    case .system: .unspecified
    case .light: .light
    case .dark: .dark
    }
  }

  /// On the whole window, so every sheet and full-screen view follows it, not just one screen.
  static func apply(_ raw: String) {
    let style = (Appearance(rawValue: raw) ?? .system).style
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
      for window in scene.windows { window.overrideUserInterfaceStyle = style }
    }
  }
}
