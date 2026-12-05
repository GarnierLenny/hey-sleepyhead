import SwiftUI

/// The sky behind a sent alarm, on Home. Home opens several times a day, so everything moves slowly: stars drift at two
/// depths, each twinkling with a faint shine at its brightest; a shooting star passes rarely; tonight's real moon sits
/// still while its light breathes. Still with Reduce Motion, paused when Home isn't on screen or the app is away.
struct NightSky: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase
  @State private var opened = Date.now
  @State private var onScreen = false
  /// The first shooting star: 6 to 14 s after Home opens, then one every 2 minutes at most.
  @State private var firstShot = Double.random(in: 6...14)
  @State private var moon = MoonPhase.at(.now)

  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || !onScreen || scenePhase != .active)) { context in
      let t = reduceMotion ? 0 : context.date.timeIntervalSince(opened)
      ZStack(alignment: .trailing) {
        Canvas { canvas, size in
          for star in Star.all { star.draw(in: &canvas, size: size, at: t) }
          ShootingStar.draw(in: &canvas, size: size, since: t - firstShot)
        }
        MoonLight(t: t).frame(width: 44, height: 44).padding(.trailing, Space.s6).offset(y: -8)
      }
    }
    .overlay(alignment: .trailing) {
      Moon(lit: moon.lit, waxing: moon.waxing).frame(width: 44, height: 44).padding(.trailing, Space.s6).offset(y: -8)
    }
    .background(Palette.night)
    .onAppear {
      onScreen = true
      opened = .now
      moon = MoonPhase.at(.now)
    }
    .onDisappear { onScreen = false }
    .accessibilityHidden(true)
  }
}

// MARK: Stars

/// One star: where it sits, how fast its layer drifts, and its own slow twinkle.
private struct Star {
  /// Where it starts, as a share of the band's width and height.
  let x: CGFloat, y: CGFloat
  let size: CGFloat
  /// How bright it is at its brightest.
  let opacity: Double
  /// Seconds from bright to faint (then back), and where in that it starts.
  let period: Double, offset: Double
  /// Seconds to drift one band-width, right to left: far stars slower than near ones.
  let crossing: Double
  /// The shine around it at its brightest, in points.
  let shine: CGFloat

  /// 10 faint far stars and 4 brighter near ones, fixed so the sky looks the same every night.
  static let all: [Star] = {
    let far: [(CGFloat, CGFloat)] = [(34, 72), (96, 128), (212, 118), (318, 150), (60, 196), (356, 232), (120, 240), (186, 176), (20, 150), (170, 220)]
    let near: [(CGFloat, CGFloat)] = [(150, 64), (268, 76), (250, 214), (300, 40)]
    var stars: [Star] = []
    for (i, (x, y)) in far.enumerated() {
      let n = Double(i)
      stars.append(Star(
        x: x / 390, y: y / 300, size: i % 3 == 0 ? 2 : 1.5, opacity: 0.35 + (n * 0.37).truncatingRemainder(dividingBy: 0.25),
        period: 3 + (n * 1.7).truncatingRemainder(dividingBy: 4), offset: (n * 2.3).truncatingRemainder(dividingBy: 7),
        crossing: 240, shine: 3))
    }
    for (i, (x, y)) in near.enumerated() {
      let n = Double(i)
      stars.append(Star(
        x: x / 390, y: y / 300, size: 2.5, opacity: 0.7 + (n * 0.07).truncatingRemainder(dividingBy: 0.2),
        period: 3.5 + (n * 1.3).truncatingRemainder(dividingBy: 3.5), offset: (n * 3.1).truncatingRemainder(dividingBy: 7),
        crossing: 150, shine: 4.5))
    }
    return stars
  }()

  /// 1 at its brightest, 0 at its faintest, easing in and out.
  func brightness(at t: Double) -> Double { 0.5 + 0.5 * cos(.pi * (t + offset) / period) }

  func draw(in canvas: inout GraphicsContext, size: CGSize, at t: Double) {
    let w = size.width
    let dx = (x * w - CGFloat(t / crossing) * w).truncatingRemainder(dividingBy: w)
    let center = CGPoint(x: dx < 0 ? dx + w : dx, y: y * size.height)
    let glow = brightness(at: t)
    let shown = opacity * (0.35 + 0.65 * glow)
    // The shine: full when the star is at its brightest, gone when it's faint.
    if glow > 0.02 {
      let radius = self.size / 2 + shine
      let alpha = 0.45 * glow * shown
      canvas.fill(
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
        with: .radialGradient(
          Gradient(stops: [.init(color: .white.opacity(alpha), location: 0), .init(color: .white.opacity(alpha * 0.27), location: 0.35),
                           .init(color: .white.opacity(0), location: 0.7)]),
          center: center, startRadius: 0, endRadius: radius))
    }
    canvas.fill(
      Path(ellipseIn: CGRect(x: center.x - self.size / 2, y: center.y - self.size / 2, width: self.size, height: self.size)),
      with: .color(.white.opacity(shown)))
  }
}

/// A thin streak, 18° down to the left, 170 pt in 0.9 s: fast, then slowing as it fades.
private enum ShootingStar {
  static let every = 120.0, lasts = 0.9

  static func draw(in canvas: inout GraphicsContext, size: CGSize, since: Double) {
    guard since >= 0 else { return }
    let p = since.truncatingRemainder(dividingBy: every) / lasts
    guard p < 1 else { return }
    let travel = 1 - pow(1 - p, 4)  // a strong ease-out
    let opacity = p < 0.16 ? p / 0.16 : 1 - (p - 0.16) / 0.84
    let start = CGPoint(x: size.width * 0.77, y: size.height * 0.19)
    let head = CGPoint(x: start.x - 170 * travel, y: start.y + 55 * travel)
    // The tail trails up and to the right of the head.
    let tail = CGPoint(x: head.x + 84 * cos(Angle.degrees(18).radians), y: head.y - 84 * sin(Angle.degrees(18).radians))
    var line = Path()
    line.move(to: head)
    line.addLine(to: tail)
    canvas.stroke(
      line,
      with: .linearGradient(
        Gradient(stops: [.init(color: .white.opacity(opacity), location: 0), .init(color: .white.opacity(opacity * 0.5), location: 0.25),
                         .init(color: .white.opacity(0), location: 1)]),
        startPoint: head, endPoint: tail),
      style: StrokeStyle(lineWidth: 2, lineCap: .round))
  }
}

// MARK: The moon

/// Tonight's moon: how much of it is lit (0 new, 1 full) and whether it's growing. Worked out from a known new moon
/// (6 Jan 2000, 18:14 UTC) and the 29.53-day month, so it needs no network; good to a few hours.
nonisolated struct MoonPhase {
  let lit: Double
  let waxing: Bool

  static func at(_ date: Date) -> MoonPhase {
    let days = date.timeIntervalSince(Date(timeIntervalSince1970: 947_182_440)) / 86_400
    let month = 29.530588853
    let age = (days.truncatingRemainder(dividingBy: month) + month).truncatingRemainder(dividingBy: month) / month
    return MoonPhase(lit: (1 - cos(2 * .pi * age)) / 2, waxing: age < 0.5)
  }

  static func check() {
    func day(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }
    assert(at(day("2025-01-13T22:27:00Z")).lit > 0.97, "full moon, 13 Jan 2025")
    assert(at(day("2025-01-29T12:36:00Z")).lit < 0.03, "new moon, 29 Jan 2025")
    let tonight = at(day("2026-12-04T20:00:00Z"))
    assert(abs(tonight.lit - 0.22) < 0.03 && !tonight.waxing, "a waning crescent, 4 Dec 2026")
  }
}

/// The moon at its phase: its dark side faintly lit by the Earth, the light pale at the edge, warmer, then dimmer
/// toward the shadow and fading into it over about a point, with three soft craters. Never thinner than a sliver.
private struct Moon: View {
  let lit: Double
  let waxing: Bool

  var body: some View {
    Canvas { canvas, size in
      let r = min(size.width, size.height) / 2 - 3, c = CGPoint(x: size.width / 2, y: size.height / 2)
      let lit = max(self.lit, 0.08)
      let side: CGFloat = waxing ? 1 : -1  // waxing: lit on the right, as seen from the north
      let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
      let warm = Color(hex: 0xFFE7A3)
      // A solid body: it hides the glow behind it, then its dark side shows faintly, lit by the Earth.
      canvas.fill(disc, with: .color(Palette.night))
      canvas.fill(disc, with: .color(warm.opacity(0.08)))

      // The shadow's edge, top to bottom: an ellipse r tall, bulging toward the light on a crescent, away on a gibbous.
      let half = r * abs(1 - 2 * lit), bulge: CGFloat = lit < 0.5 ? side : -side
      let edge = stride(from: 0, through: 48, by: 1).map { i -> CGPoint in
        let y = -r + 2 * r * CGFloat(i) / 48
        return CGPoint(x: c.x + bulge * half * sqrt(max(0, 1 - (y / r) * (y / r))), y: c.y + y)
      }
      // The light reaches past the rim so the blur softens only the shadow's edge; the disc keeps the rim crisp.
      var light = Path()
      light.addLines(edge)
      light.addLine(to: CGPoint(x: c.x + side * (r + 6), y: c.y + r + 6))
      light.addLine(to: CGPoint(x: c.x + side * (r + 6), y: c.y - r - 6))
      light.closeSubpath()
      let shading = Gradient(stops: [
        .init(color: Color(hex: 0xFFF6D6), location: 0), .init(color: Color(hex: 0xF3CF76), location: 0.7),
        .init(color: Color(hex: 0xE3B55E), location: 1),
      ])
      let limb = CGPoint(x: c.x + side * r, y: c.y), shadow = CGPoint(x: c.x + side * r * (1 - 2 * lit), y: c.y)
      canvas.drawLayer { layer in
        layer.clip(to: disc)
        if lit < 0.97 { layer.addFilter(.blur(radius: 1.1)) }
        layer.fill(light, with: .linearGradient(shading, startPoint: limb, endPoint: shadow))
      }

      // Craters, only where it's lit.
      var lighted = Path()
      lighted.addLines(edge)
      lighted.addLines(stride(from: 0, through: 48, by: 1).map { i -> CGPoint in  // the rim, bottom to top, on the lit side
        let a = Double.pi / 2 - Double.pi * Double(i) / 48
        return CGPoint(x: c.x + side * r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
      })
      lighted.closeSubpath()
      canvas.drawLayer { layer in
        layer.clip(to: lighted)
        for (dx, dy, cr) in [(7.0, -6.0, 2.6), (5.0, 4.0, 3.4), (1.0, 11.0, 1.8)] as [(CGFloat, CGFloat, CGFloat)] {
          let x = c.x + side * dx * r / 19, y = c.y + dy * r / 19, cr = cr * r / 19
          layer.fill(Path(ellipseIn: CGRect(x: x - cr, y: y - cr, width: cr * 2, height: cr * 2)), with: .color(Color(hex: 0xD9B25A).opacity(0.32)))
        }
      }
    }
  }
}

/// The moon's light, two layers breathing out of step: a warm glow hugging it, a wide faint haze.
private struct MoonLight: View {
  let t: Double

  var body: some View {
    let glow = 0.5 + 0.5 * sin(2 * .pi * t / 12), haze = 0.5 + 0.5 * sin(2 * .pi * (t + 3) / 16)
    ZStack {
      Circle()
        .fill(RadialGradient(
          colors: [Color(hex: 0xFFE7A3).opacity(0.5), Color(hex: 0xFFE7A3).opacity(0.12), .clear], center: .center, startRadius: 0, endRadius: 85))
        .frame(width: 170, height: 170)
        .opacity(0.14 + 0.10 * haze)
        .scaleEffect(0.97 + 0.06 * haze)
      Circle()
        .fill(RadialGradient(
          colors: [Color(hex: 0xFFE2A0).opacity(0.85), Color(hex: 0xFFE2A0).opacity(0.3), .clear], center: .center, startRadius: 0, endRadius: 36))
        .frame(width: 72, height: 72)
        .opacity(0.22 + 0.16 * glow)
        .scaleEffect(0.96 + 0.08 * glow)
    }
    .allowsHitTesting(false)
  }
}
