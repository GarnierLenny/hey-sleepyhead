import SwiftUI

// Home's one sentence, like cal.com's hero: words and chips in one line of thought. Words are words; the chips are
// the values, and you tap a chip to change it.

/// Wraps its children like words in a paragraph: left to right, then onto the next line, each line centred
/// vertically so words and taller chips sit on the same middle. Two lines are balanced: the break goes where both
/// lines are closest in width, so no word is left alone on the second one.
struct SentenceLayout: Layout {
  var spacing: CGFloat = 9
  var lineSpacing: CGFloat = 6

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
    let sizes = subviews.map { subview in
      let size = subview.sizeThatFits(.unspecified)
      return size.width > width ? subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) : size  // a long chip wraps inside
    }
    let greedy = wrap(sizes, width: width) { _ in false }
    guard greedy.count == 2, let split = Self.balancedSplit(sizes.map(\.width), spacing: spacing, width: width) else { return greedy }
    return wrap(sizes, width: width) { $0 == split }
  }

  /// Where to break two lines so the longer one is as short as possible, both still fitting.
  static func balancedSplit(_ widths: [CGFloat], spacing: CGFloat, width: CGFloat) -> Int? {
    func span(_ range: Range<Int>) -> CGFloat {
      range.isEmpty ? 0 : range.map { widths[$0] }.reduce(0, +) + spacing * CGFloat(range.count - 1)
    }
    return (1..<max(widths.count, 1))
      .filter { span(0..<$0) <= width && span($0..<widths.count) <= width }
      .min { max(span(0..<$0), span($0..<widths.count)) < max(span(0..<$1), span($1..<widths.count)) }
  }

  private func wrap(_ sizes: [CGSize], width: CGFloat, breakBefore: (Int) -> Bool) -> [Line] {
    var lines = [Line()]
    for (index, size) in sizes.enumerated() {
      var line = lines.removeLast()
      if !line.items.isEmpty, breakBefore(index) || line.width + spacing + size.width > width {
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

/// The sentence, arriving piece by piece the first time it shows: each word rises out of a soft blur, 60 ms after
/// the one before. Quick and once: coming back to Home doesn't replay it, a new sentence (a new moment) does.
struct HomeSentence<Content: View>: View {
  @ViewBuilder var content: Content
  static var step: Double { Motion.stagger }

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

/// One piece of the sentence arriving: the app's rise (10 pt, out of a 6 pt blur) with `settle`.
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
        withAnimation(Animation.settle.delay(moves ? delay : 0)) { shown = true }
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

/// One size for the whole sentence: a chip is a word at the sentence's own size, not a smaller badge.
enum SentenceStyle {
  static let words = Font.display
  static let chip = Font.display
}

/// A value inside the sentence: a word you can press. White, a control-coloured edge and lip, 46 pt tall.
struct Chip<Label: View>: View {

  var fill: Color = Palette.surface
  var ink: Color = Palette.violetText
  @ViewBuilder var label: Label

  var body: some View {
    HStack(spacing: 8) { label }
      .font(SentenceStyle.chip)
      .foregroundStyle(ink)
      .padding(.horizontal, 14)
      .frame(minHeight: 46)
      .contentShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
      .lipped(
        RoundedRectangle(cornerRadius: Radius.md, style: .continuous), fill: fill, stroke: Palette.lineControl,
        lip: Palette.lineControl)
  }
}

/// Them, as a chip: their face and first name.
struct FaceChip: View {
  let name: String
  var image: UIImage?

  var body: some View {
    Chip {
      Avatar(name: name, image: image, size: 34)
      Text(name)
    }
    .padding(.leading, -8)  // the face sits close to the chip's edge
  }
}

/// The time left until a moment, ticking every second. Even-width digits keep the sentence from shifting.
struct CountdownChip: View {
  let to: Date
  var fill: Color = Palette.surface

  var body: some View {
    Chip(fill: fill) {
      TimelineView(.periodic(from: .now, by: 1)) { context in
        let left = max(0, Int(to.timeIntervalSince(context.date)))
        Text(Countdown.clock(left))
          .monospacedDigit()
          .contentTransition(.numericText(countsDown: true))
          .animation(.quick, value: left)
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
      Image(systemName: playing ? "waveform" : "play.fill")
        .font(.system(size: 22, weight: .bold))
        .symbolEffect(.variableColor.iterative.dimInactiveLayers, isActive: playing)
        .contentTransition(.symbolEffect(.replace))
        .frame(width: 24)
      Text("your voice")
    }
    .animation(.quick, value: playing)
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
    Chip(fill: Palette.sunriseSoft, ink: Palette.sunriseText) {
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
