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

/// The design system's tokens (tokens.json), light and dark. 60/30/10: surfaces carry the screen, ink the words, violet
/// what you press. Each bright hue has one job: sunrise for morning moments (the dare, the sentence, your clip), yolk for
/// Plus and celebration, mint for success, alarm for live and destroying, night for the one dark card.
enum Palette {
  static let surface = Color(light: 0xFFFFFF, dark: 0x0E0B17)
  static let surfaceSunken = Color(light: 0xF5F0FD, dark: 0x1D1830)
  static let line = Color(light: 0xE7DFFB, dark: 0x2E2747)
  static let lineControl = Color(light: 0x8A80AD, dark: 0x6F6794)
  static let ink = Color(light: 0x17132A, dark: 0xEDE9F7)
  static let inkMuted = Color(light: 0x625C7A, dark: 0xA9A2C2)
  static let inkFaint = Color(light: 0xA39DB8, dark: 0x6A6385)

  static let violet = Color(light: 0x6A31E1, dark: 0x8B6BFF)
  static let violetLip = Color(light: 0x4E1DB8, dark: 0x6646E0)
  static let violetSoft = Color(light: 0xEFE7FF, dark: 0x251D44)
  static let violetText = Color(light: 0x5B24CF, dark: 0xB9A6FF)
  static let onViolet = Color(light: 0xFFFFFF, dark: 0x0E0B17)

  static let sunrise = Color(light: 0xFF9A3D, dark: 0xFFA24F)
  static let sunriseLip = Color(light: 0xDB7417, dark: 0xD97C26)
  static let sunriseSoft = Color(light: 0xFFF1E4, dark: 0x2A1D16)
  static let sunriseText = Color(light: 0x8A4B22, dark: 0xFFC9A3)
  static let onSunrise = Color(hex: 0x2B1605)

  static let yolk = Color(light: 0xFFC93C, dark: 0xFFD25C)
  static let yolkLip = Color(light: 0xDBA30D, dark: 0xD9A82A)
  static let onYolk = Color(hex: 0x2B2002)

  static let blush = Color(light: 0xFF6FA8, dark: 0xFF85B6)
  static let sky = Color(light: 0x2FA8F5, dark: 0x57BAFF)
  // Soft grounds for an emoji face.
  static let blushSoft = Color(light: 0xFFE6F0, dark: 0x2E1624)
  static let skySoft = Color(light: 0xE2F3FE, dark: 0x0F2233)
  static let yolkSoft = Color(light: 0xFFF6D6, dark: 0x2A2410)

  static let mint = Color(light: 0x1FC46F, dark: 0x3DD68A)
  static let mintLip = Color(light: 0x129A54, dark: 0x22A867)
  static let mintSoft = Color(light: 0xE3F8EC, dark: 0x10291C)
  static let mintText = Color(light: 0x0E7A43, dark: 0x6FE3A6)
  static let onMint = Color(hex: 0x032514)

  static let alarm = Color(light: 0xDC2238, dark: 0xFF5C6C)
  static let alarmLip = Color(light: 0xB0152A, dark: 0xCC3A4A)
  static let alarmText = Color(light: 0xC4271D, dark: 0xFF7A72)
  static let onAlarm = Color(light: 0xFFFFFF, dark: 0x2A0509)

  static let night = Color(light: 0x17132A, dark: 0x2A2346)
  static let onNight = Color(light: 0xFFFFFF, dark: 0xEDE9F7)

  // The names the app used before the design system, kept while screens move over.
  static let ground = surface
  static let secondary = inkMuted
  static let lavender = surfaceSunken
  static let border = line
  static let live = alarm
  static let liveText = alarmText
  /// The "alarms are off" card: dark in both themes so it never blends in.
  static let alertCard = night
  /// The alarm's tint on the lock screen, which is always dark: sunrise, the morning's colour.
  static let ringTint = Color(hex: 0xFF9A3D)
  /// The reply screen's surround: warm white in both themes, it is the light for your face.
  static let warm = Color(hex: 0xFFF6EC)
  static let peach = sunriseSoft
  static let peachInk = sunriseText
}

// MARK: Motion
// The design system's motion page (claude.ai/artifact/6S27M6AqGnwFcrqamvyAAj): seven tokens, two press rules, four
// peaks. Calm everywhere, the one bounce kept for the peaks. Screens pick from these; none writes its own curve or
// duration. With Reduce Motion on, movement becomes a fade and the bounce goes; presses, colours and haptics stay.

extension Animation {
  /// A finger on a control: a lip sinks 4 pt, anything else shrinks to 0.96. Letting go uses it too.
  static let press = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.14)
  /// A change in place: a pick, a chip, a colour, a number. Also every exit: leaving is quicker than arriving.
  static let quick = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.2)
  /// Something arriving: a card, a line, Home's words (`Motion.stagger` apart).
  static let settle = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.3)
  /// Something travelling: the night steps sideways, a switch's knob, the progress bar. A spring, so it turns around
  /// smoothly when interrupted.
  static let move = Animation.spring(duration: 0.35, bounce: 0)
  /// The four peaks, and only them: you're up, Sent, Plus is on, a reaction. The app's one bounce.
  static let peak = Animation.spring(duration: 0.5, bounce: 0.45)
  /// Tied to a clock: the dare's ring, the recording meter. Time doesn't speed up or slow down.
  static func time(_ seconds: Double) -> Animation { .linear(duration: seconds) }
  /// Half a breath: the Filming dot goes there and back with it, only while the app films or waits.
  static let ambient = Animation.easeInOut(duration: Motion.breath / 2)
}

enum Motion {
  /// Between pieces arriving together.
  static let stagger = 0.06
  /// A press on anything without a lip.
  static let shrink: CGFloat = 0.96
  /// One breath of a loop, in seconds.
  static let breath = 1.6
  static var moves: Bool { !UIAccessibility.isReduceMotionEnabled }
}

/// The four haptics, each tied to a token so the hand learns the app the way the eye does.
extension SensoryFeedback {
  /// Picking anything: a row, a chip, an emoji, a day, a switch, the time wheel.
  static let tick = SensoryFeedback.selection
  /// A lip button as the finger lands; recording starting and stopping.
  static let tap = SensoryFeedback.impact(flexibility: .soft, intensity: 0.6)
  /// The four peaks, with the pop. Nowhere else.
  static let thump = SensoryFeedback.success
  /// Something didn't work, with the line that says why.
  static let buzz = SensoryFeedback.error
}

/// Arriving: 10 pt up, out of a 6 pt blur. With Reduce Motion, a fade.
struct Rise: Transition {
  func body(content: Content, phase: TransitionPhase) -> some View {
    let moves = Motion.moves && phase == .willAppear
    content
      .opacity(phase.isIdentity ? 1 : 0)
      .blur(radius: moves ? 6 : 0)
      .offset(y: moves ? 10 : 0)
  }
}

extension AnyTransition {
  /// One state giving way to the next: the new one rises (with the animation in effect, `settle`), the old one fades
  /// out with `quick`.
  static var step: AnyTransition { .asymmetric(insertion: AnyTransition(Rise()), removal: .opacity.animation(.quick)) }
}

/// One icon turning into another inside a control.
struct IconSwap: Transition {
  func body(content: Content, phase: TransitionPhase) -> some View {
    content
      .opacity(phase.isIdentity ? 1 : 0)
      .scaleEffect(phase.isIdentity ? 1 : 0.9)
      .blur(radius: phase.isIdentity ? 0 : 4)
  }
}

/// A piece arriving on its own: the same rise, `order` beats of `Motion.stagger` after the first one.
private struct Enter: ViewModifier {
  let order: Int
  @State private var shown = false

  func body(content: Content) -> some View {
    content
      .opacity(shown ? 1 : 0)
      .blur(radius: shown || !Motion.moves ? 0 : 6)
      .offset(y: shown || !Motion.moves ? 0 : 10)
      .onAppear {
        guard !shown else { return }
        withAnimation(Animation.settle.delay(Double(order) * Motion.stagger)) { shown = true }
      }
  }
}

/// A peak's centrepiece arriving: from 0.7, with the one bounce. With Reduce Motion, a fade.
private struct Pop: ViewModifier {
  let delay: Double
  @State private var shown = false

  func body(content: Content) -> some View {
    content
      .scaleEffect(shown || !Motion.moves ? 1 : 0.7)
      .opacity(shown ? 1 : 0)
      .onAppear {
        guard !shown else { return }
        withAnimation((Motion.moves ? Animation.peak : .settle).delay(delay)) { shown = true }
      }
  }
}

extension View {
  func enter(_ order: Int = 0) -> some View { modifier(Enter(order: order)) }
  func pop(after delay: Double = 0) -> some View { modifier(Pop(delay: delay)) }
}

/// Anything pressable without a lip (a face, an emoji, a thumbnail, the close X) shrinks to 0.96 under the finger.
struct Pressable: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .contentShape(Rectangle())  // the whole surface answers, gaps included
      .animation(.press) { $0.scaleEffect(configuration.isPressed ? Motion.shrink : 1) }
  }
}

/// A text-only button: quiet, but a full 44 pt target that answers the press. The design system's ghost.
struct QuietStyle: ButtonStyle {
  var muted = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.label)
      .textCase(.uppercase)
      .tracking(0.6)
      .foregroundStyle(muted ? Palette.inkMuted : Palette.violetText)
      .frame(minWidth: 44, minHeight: 44)
      .contentShape(Rectangle())
      .animation(.press) { $0.scaleEffect(configuration.isPressed ? Motion.shrink : 1) }
  }
}

/// The red dot of something live. It breathes, like a camera's.
struct LiveDot: View {
  var size: CGFloat = 10

  var body: some View {
    Circle()
      .fill(Palette.live)
      .frame(width: size, height: size)
      .phaseAnimator(Motion.moves ? [1.0, 0.3] : [1.0]) { dot, opacity in dot.opacity(opacity) } animation: { _ in .ambient }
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
      .onAppear { withAnimation(.settle.delay(Motion.stagger * 2)) { shown = true } }
  }
}

/// The one screen title: the design system's display style, 34 pt heavy rounded, scaling with the reader's text size.
/// `size` is ignored: every title is the same size now.
struct Display: View {
  private let text: Text

  init(_ text: Text, size: CGFloat = 34) { self.text = text }
  init(_ string: String, size: CGFloat = 34) { self.init(Text(string), size: size) }

  var body: some View {
    text
      .font(.display)
      .tracking(-0.4)
      .foregroundStyle(Palette.ink)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityAddTraits(.isHeader)
  }
}

/// The app's name, in the icon's own glossy material, on a dreamy wave (design/hey-wordmark-wave.png, transparent).
struct Wordmark: View {
  var body: some View {
    Image("HeyWordmark")
      .resizable()
      .scaledToFit()
      .frame(height: 41)
      .accessibilityLabel("Hey Sleepyhead")
  }
}


/// The full-width button of a screen: the design system's primary (or secondary) slab with its lip.
struct PillStyle: ButtonStyle {
  var prominent = true
  var kind: LipButtonStyle.Kind? = nil

  func makeBody(configuration: Configuration) -> some View {
    LipButtonStyle(kind: kind ?? (prominent ? .primary : .secondary)).makeBody(configuration: configuration)
  }
}

/// A compact button for a card or a row: the small slab.
struct SmallPillStyle: ButtonStyle {
  var prominent = true
  func makeBody(configuration: Configuration) -> some View {
    LipButtonStyle(kind: prominent ? .primary : .secondary, small: true, block: false).makeBody(configuration: configuration)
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
    .buttonStyle(Pressable())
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
    .animation(.quick, value: stop)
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
    .animation(.time(0.09), value: levels)  // flows between two readings of the microphone
    .accessibilityHidden(true)
  }

  /// A still voice shape for places with no live audio.
  static let sample: [CGFloat] = [
    0.27, 0.5, 0.77, 0.41, 0.91, 0.64, 0.32, 0.82, 1, 0.55, 0.36, 0.86, 0.68, 0.27, 0.5, 0.77, 0.45, 0.23, 0.59, 0.91, 0.41, 0.27,
  ]
}

/// A sleepy selfie standing in for the camera where there is none (the simulator); `room` is the warm backdrop
/// behind a face that hasn't loaded yet.
struct CameraStandIn: View {
  static let room = LinearGradient(
    colors: [Color(hex: 0xA39486), Color(hex: 0x6E6158), Color(hex: 0x2E2824)],
    startPoint: .topLeading, endPoint: .bottomTrailing)

  var body: some View {
    Color.clear
      .overlay(Image("WakingFace").resizable().scaledToFill())
      .clipped()
      .accessibilityHidden(true)
  }
}

/// The small white card that stands for their voice, pinned on a face.
struct VoiceCard: View {
  var name: String
  var caption: String
  var played: Int? = nil  // bars already played, when their voice is playing
  /// One line under the bars ("Sam · 0:12"), the card only as tall as that: where it sits on a face.
  var compact = false

  var body: some View {
    VStack(alignment: .leading, spacing: compact ? 8 : 6) {
      HStack(alignment: .center, spacing: 3) {
        ForEach(Array(Bars.sample.prefix(12).enumerated()), id: \.offset) { index, level in
          Capsule()
            .fill(played.map { index < $0 } ?? true ? Color(hex: 0x6A31E1) : Color(hex: 0xC9BDF3))
            .frame(width: 4, height: max(4, level * 44))
        }
      }
      .frame(height: 46)
      .animation(.time(0.12), value: played)
      .accessibilityHidden(true)
      if compact {
        Text("\(Text(name).bold().foregroundStyle(Color(hex: 0x17132A))) \(Text("· \(caption)").foregroundStyle(Color(hex: 0x625C7A)))")
          .font(.subheadline)
          .lineLimit(1)
      } else {
        Spacer(minLength: 0)
        Text(name).font(.subheadline.weight(.bold)).foregroundStyle(Color(hex: 0x17132A))
        Text(caption).font(.caption).foregroundStyle(Color(hex: 0x625C7A)).fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(12)
    .frame(width: 112, height: compact ? nil : 146, alignment: .leading)
    .background(.white, in: RoundedRectangle(cornerRadius: 20))
    .shadow(color: .black.opacity(0.3), radius: 12, y: 8)
    .accessibilityElement(children: .combine)
  }
}

// MARK: Alarm pieces

/// A day's wake-up time written like a clock: "6:30". Since 1.0.1 a window is one time; its end is the one shown.
struct RangeText: View {
  let window: Window
  let zone: TimeZone
  var size: CGFloat = 50
  var color: Color = Palette.ink

  var body: some View {
    let to = Clock.time(minute: window.end, in: zone)
    Text(to)
      .font(.system(size: size, weight: .semibold, design: .rounded))
      .tracking(-0.5)
      .monospacedDigit()
      .foregroundStyle(color)
      .lineLimit(1)
      .minimumScaleFactor(0.6)
      .accessibilityLabel(to)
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

/// The small capitalised line naming a card or a section (the design system's label).
struct Overline: View {
  let text: String
  init(_ text: String) { self.text = text }
  var body: some View { Eyebrow(text) }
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

/// What someone looks like: a photo, or an emoji on its soft colour. None: their initial.
enum Face: Equatable {
  case photo(UIImage)
  case emoji(String)

  /// The first-run picks, each on a colour that isn't its own (a green frog on green turns to mud).
  static let quick = ["🐻", "🐸", "🦊", "🐼", "🐱", "🦄", "🌞"]
  private static let grounds: [String: Color] = [
    "🐻": Palette.sunriseSoft, "🐸": Palette.blushSoft, "🦊": Palette.skySoft, "🐼": Palette.mintSoft,
    "🐱": Palette.violetSoft, "🦄": Palette.yolkSoft, "🌞": Palette.skySoft,
  ]
  private static let others = [Palette.sunriseSoft, Palette.blushSoft, Palette.skySoft, Palette.mintSoft, Palette.violetSoft, Palette.yolkSoft]

  /// An emoji's colour: curated for the quick picks, else always the same one of the six, on both phones.
  static func ground(_ emoji: String) -> Color {
    grounds[emoji] ?? others[Int(emoji.unicodeScalars.reduce(0) { $0 &+ $1.value } % UInt32(others.count))]
  }

  /// A photo, cut to the middle square: what the server keeps and the partner sees.
  static func square(_ image: UIImage, side: CGFloat = 512) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let scale = side / min(image.size.width, image.size.height)
    let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
      image.draw(in: CGRect(origin: CGPoint(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2), size: drawn))
    }
  }

  static func check() {
    assert(ground("🐸") == Palette.blushSoft)  // curated
    assert(ground("🦀") == ground("🦀"))  // the same on both phones
    let photo = square(UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200)).image { _ in }, side: 64)
    assert(photo.size == CGSize(width: 64, height: 64))
  }
}

/// Their face: their photo or emoji, or their initial on a warm room until they pick one.
struct Avatar: View {
  let name: String
  var face: Face?
  var size: CGFloat = 64
  /// A violet ring: your voice is waiting for them.
  var ring = false

  var body: some View {
    ZStack {
      switch face {
      case .photo(let image):
        Image(uiImage: image).resizable().scaledToFill()
      case .emoji(let emoji):
        Face.ground(emoji)
        Text(emoji).font(.system(size: size * 0.56))
      case nil:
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
        .init(color: Color(light: 0xEAE3FD, dark: 0x231A40), location: 0),
        .init(color: Color(light: 0xEAE3FD, dark: 0x231A40), location: 0.35),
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
    case .system: "Auto"
    case .light: "Light"
    case .dark: "Night"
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
