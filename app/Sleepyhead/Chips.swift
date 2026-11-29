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

/// A voice, as a chip: play, and how long it is.
struct VoiceChip: View {
  var duration: TimeInterval?

  var body: some View {
    Chip {
      if let duration {
        Image(systemName: "play.fill").font(.system(size: 14, weight: .bold))
        Text(String(format: "%d:%02d", Int(duration) / 60, Int(duration) % 60)).monospacedDigit()
      } else {
        Image(systemName: "waveform").font(.system(size: 18, weight: .semibold))  // sent before this phone kept it
      }
    }
  }
}

/// The words they'll have to type, as a warm chip.
struct SayChip: View {
  let say: String
  var body: some View {
    Chip(fill: Palette.peach, ink: Palette.peachInk) { Text(say).multilineTextAlignment(.leading) }
  }
}
