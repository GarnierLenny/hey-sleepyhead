import SwiftUI

// Home's one sentence, like cal.com's hero: words and chips in one line of thought. Words are words; the chips are
// the values, and you tap a chip to change it.

/// Wraps its children like words in a paragraph: left to right, then onto the next line, each line centred
/// vertically so words and taller chips sit on the same middle.
struct SentenceLayout: Layout {
  var spacing: CGFloat = 8
  var lineSpacing: CGFloat = 8

  private struct Item {
    var index: Int
    var x: CGFloat
    var size: CGSize
  }

  private struct Line {
    var items: [Item] = []
    var y: CGFloat = 0
    var width: CGFloat = 0
    var height: CGFloat = 0
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let lines = arrange(subviews, width: proposal.width ?? .infinity)
    let width = proposal.width ?? lines.map(\.width).max() ?? 0
    return CGSize(width: width, height: lines.last.map { $0.y + $0.height } ?? 0)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for line in arrange(subviews, width: bounds.width) {
      for item in line.items {
        let origin = CGPoint(x: bounds.minX + item.x, y: bounds.minY + line.y + (line.height - item.size.height) / 2)
        subviews[item.index].place(at: origin, proposal: ProposedViewSize(item.size))
      }
    }
  }

  private func arrange(_ subviews: Subviews, width: CGFloat) -> [Line] {
    var lines = [Line()]
    for (index, subview) in subviews.enumerated() {
      var size = subview.sizeThatFits(.unspecified)
      if size.width > width { size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) }  // a long chip wraps inside
      var line = lines.removeLast()
      if !line.items.isEmpty, line.width + spacing + size.width > width {
        let next = Line(y: line.y + line.height + lineSpacing)
        lines.append(line)
        line = next
      }
      let x = line.items.isEmpty ? 0 : line.width + spacing
      line.items.append(Item(index: index, x: x, size: size))
      line.width = x + size.width
      line.height = max(line.height, size.height)
      lines.append(line)
    }
    return lines
  }
}

extension EnvironmentValues {
  /// When this piece of the sentence starts arriving, in seconds after the sentence appears.
  @Entry var revealDelay: Double = 0
}

/// The sentence, arriving piece by piece the first time it shows: each word rises out of a soft blur, 70 ms after
/// the one before. Quick and once: coming back to Home doesn't replay it, a new sentence (a new moment) does.
struct HomeSentence<Content: View>: View {
  @ViewBuilder var content: Content
  static var step: Double { 0.07 }

  var body: some View {
    SentenceLayout {
      Group(subviews: content) { parts in
        ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
          let delay = Double(index) * Self.step
          part.modifier(Reveal(delay: delay)).environment(\.revealDelay, delay)
        }
      }
    }
  }
}

/// One piece of the sentence arriving: fade, rise 10 points, unblur. A long, soft ease-out: quick to start, slow to
/// settle, so the words glide in rather than snap.
private struct Reveal: ViewModifier {
  let delay: Double
  @State private var shown = false

  func body(content: Content) -> some View {
    let moves = !UIAccessibility.isReduceMotionEnabled
    content
      .opacity(shown ? 1 : 0)
      .offset(y: shown || !moves ? 0 : 10)
      .blur(radius: shown || !moves ? 0 : 6)
      .onAppear {
        guard !shown else { return }
        withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: moves ? 0.7 : 0.25).delay(moves ? delay : 0)) { shown = true }
      }
  }
}

/// Plain words of the sentence, one view per word so the line can wrap between them.
struct Words: View {
  let text: String
  init(_ text: String) { self.text = text }

  var body: some View {
    ForEach(Array(text.split(separator: " ").enumerated()), id: \.offset) { _, word in
      Text(word).font(SentenceStyle.words).foregroundStyle(Palette.ink)
    }
  }
}

/// The sentence's two type sizes: the words, and the values inside chips.
enum SentenceStyle {
  static let words = Font.system(size: 30, weight: .semibold, design: .rounded)
  static let chip = Font.system(size: 20, weight: .semibold, design: .rounded)
}

/// A value inside the sentence: a soft pill, 44 points tall so a thumb finds it.
struct Chip<Label: View>: View {

  var fill: Color = Palette.lavender
  var ink: Color = Palette.violetText
  @ViewBuilder var label: Label

  var body: some View {
    HStack(spacing: 8) { label }
      .font(SentenceStyle.chip)
      .foregroundStyle(ink)
      .padding(.horizontal, 14)
      .frame(minHeight: 44)
      .background(fill, in: Capsule())
      .overlay(Capsule().strokeBorder(ink.opacity(0.14)))  // a hairline: a thing you can tap, not a highlight
      .contentShape(Capsule())
  }
}

/// Them, as a chip: their face and first name.
struct FaceChip: View {
  let name: String
  var image: UIImage?

  var body: some View {
    Chip(ink: Palette.ink) {
      Avatar(name: name, image: image, size: 32)
      Text(name)
    }
    .padding(.leading, -8)  // the face sits close to the pill's edge
  }
}

/// The time left until a moment, ticking every second. Even-width digits keep the sentence from shifting.
struct CountdownChip: View {
  let to: Date
  var fill: Color = Palette.lavender

  var body: some View {
    Chip(fill: fill) {
      TimelineView(.periodic(from: .now, by: 1)) { context in
        let left = max(0, Int(to.timeIntervalSince(context.date)))
        Text(Countdown.clock(left))
          .monospacedDigit()
          .contentTransition(.numericText(countsDown: true))
          .animation(.settle, value: left)
          .accessibilityLabel("\(left / 3600) hours \(left % 3600 / 60) minutes")
      }
    }
  }
}

/// A voice, as a chip: play, and how long it is. While it plays, the play sign turns into a moving waveform.
struct VoiceChip: View {
  var duration: TimeInterval?
  var playing = false

  var body: some View {
    Chip {
      Image(systemName: playing || duration == nil ? "waveform" : "play.fill")
        .font(.system(size: playing || duration == nil ? 18 : 14, weight: .bold))
        .symbolEffect(.variableColor.iterative.dimInactiveLayers, isActive: playing)
        .contentTransition(.symbolEffect(.replace))
        .frame(width: 20)
      if let duration {
        Text(String(format: "%d:%02d", Int(duration) / 60, Int(duration) % 60)).monospacedDigit()
      }
    }
    .animation(.settle, value: playing)
    .accessibilityLabel(playing ? "Playing your voice" : "Your voice")
  }
}

/// The words they'll have to type, as a warm chip. The first time it shows (and after you change it), it types
/// itself in, a letter every 55 ms, once the chip has settled.
struct SayChip: View {
  let say: String
  @Environment(\.revealDelay) private var delay
  @State private var typed: Int?
  @State private var typedFor: String?

  var body: some View {
    let letters = Array(say)
    let shown = typed ?? letters.count
    let caret = typed != nil && shown < letters.count
    Chip(fill: Palette.peach, ink: Palette.peachInk) {
      // The whole sentence holds its place, unseen, so nothing around the chip moves while it types.
      Text(say)
        .multilineTextAlignment(.leading)
        .opacity(0)
        .overlay(alignment: .topLeading) {
          Text("\(String(letters.prefix(shown)))\(Text(caret ? "|" : "").foregroundStyle(Palette.peachInk.opacity(0.6)))")
            .multilineTextAlignment(.leading)
        }
    }
    .accessibilityLabel(say)
    .task(id: say) { await typeIn(letters) }
  }

  private func typeIn(_ letters: [Character]) async {
    guard typedFor != say, !letters.isEmpty, !UIAccessibility.isReduceMotionEnabled else {
      typed = nil
      return
    }
    typedFor = say
    typed = 0
    try? await Task.sleep(for: .seconds(delay + 0.35))
    for count in 1...letters.count {
      guard !Task.isCancelled else { break }
      typed = count
      try? await Task.sleep(for: .milliseconds(letters[count - 1] == " " ? 35 : 55))
    }
    typed = nil
  }
}
