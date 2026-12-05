import SwiftUI

/// The sky behind Home while no alarm is set for the next morning, on both sides: light blue, the sun's light breathing
/// slowly, two soft clouds crossing on their own and each gone a third of the time. Night falls once an alarm is sealed
/// (NightSky). The clouds are images, drawn once from soft shapes roughened by fractal noise (CSS-Tricks' realistic
/// clouds). Still with Reduce Motion, paused when Home isn't on screen or the app is away.
struct DaySky: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase
  @State private var opened = Date.now
  @State private var onScreen = false

  /// The top of the sky, also above the band for the pull to refresh.
  static let top = Color(hex: 0x6EC3F7)
  /// Text on the sky: the sky is light in both themes, so it's always dark.
  static let ink = Color(hex: 0x17132A)

  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || !onScreen || scenePhase != .active)) { context in
      let t = reduceMotion ? 0 : context.date.timeIntervalSince(opened)
      GeometryReader { geo in
        ZStack(alignment: .topLeading) {
          Cloud.far.view(at: t, in: geo.size)
          // Beside "No alarm yet", as on the canvas.
          Sun(t: t).position(x: geo.size.width - Space.s6 - 22, y: geo.size.height - 52)
          Cloud.near.view(at: t, in: geo.size)
        }
      }
    }
    .background(
      LinearGradient(
        stops: [.init(color: Self.top, location: 0), .init(color: Color(hex: 0x9AD6FA), location: 0.55), .init(color: Color(hex: 0xCDEBFD), location: 1)],
        startPoint: .top, endPoint: .bottom))
    .onAppear {
      onScreen = true
      opened = .now
    }
    .onDisappear { onScreen = false }
    .accessibilityHidden(true)
  }
}

/// One cloud: right to left across the band in two thirds of its period, then off screen for the rest.
private struct Cloud {
  let image: String
  /// Where its top sits, as a share of the band's height.
  let top: CGFloat
  let period: Double
  /// Seconds into its period when Home opens: both are already partway across.
  let start: Double
  let opacity: Double

  static let far = Cloud(image: "CloudFar", top: 0.14, period: 140, start: 50, opacity: 0.55)
  static let near = Cloud(image: "CloudNear", top: 0.36, period: 110, start: 45, opacity: 0.95)

  /// Its left edge at `t`, or nil while it's off screen.
  func x(at t: Double, band: CGFloat, width: CGFloat) -> CGFloat? {
    let phase = (t + start).truncatingRemainder(dividingBy: period) / period
    guard phase < 2.0 / 3 else { return nil }
    return band - (band + width) * phase * 1.5
  }

  @ViewBuilder func view(at t: Double, in size: CGSize) -> some View {
    let picture = Image(image)
    let width: CGFloat = image == "CloudNear" ? 192 : 107
    if let x = x(at: t, band: size.width, width: width) {
      picture.opacity(opacity).offset(x: x, y: top * size.height)
    }
  }
}

/// The sun, still, and its light breathing slowly around it, like the moon's at night.
private struct Sun: View {
  let t: Double

  var body: some View {
    let breath = 0.5 + 0.5 * sin(2 * .pi * t / 14)
    ZStack {
      Circle()
        .fill(RadialGradient(
          colors: [Color(hex: 0xFFF4C8).opacity(0.95), Color(hex: 0xFFF4C8).opacity(0.4), .clear], center: .center, startRadius: 0, endRadius: 80))
        .frame(width: 160, height: 160)
        .opacity(0.6 + 0.3 * breath)
        .scaleEffect(0.96 + 0.08 * breath)
      Circle()
        .fill(Color(hex: 0xFFECA0).opacity(0.45))
        .frame(width: 54, height: 54)
      Circle()
        .fill(RadialGradient(
          stops: [.init(color: Color(hex: 0xFFF6D2), location: 0), .init(color: Color(hex: 0xFFD866), location: 0.48), .init(color: Color(hex: 0xFFBE38), location: 1)],
          center: UnitPoint(x: 0.38, y: 0.35), startRadius: 0, endRadius: 30))
        .frame(width: 44, height: 44)
    }
    .frame(width: 44, height: 44)
    .allowsHitTesting(false)
  }
}

#if DEBUG
  extension DaySky {
    static func check() {
      let cloud = Cloud(image: "CloudFar", top: 0, period: 90, start: 0, opacity: 1)
      assert(cloud.x(at: 0, band: 400, width: 100) == 400)  // starts just off the right edge
      assert(cloud.x(at: 59.999, band: 400, width: 100)! < -99)  // gone off the left edge by two thirds
      assert(cloud.x(at: 70, band: 400, width: 100) == nil)  // then away until its next pass
      assert(cloud.x(at: 90, band: 400, width: 100) == 400)
    }
  }
#endif
