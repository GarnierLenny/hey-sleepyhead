import SwiftUI

// The mornings you've had together: their faces, the moment they replied. The reason to open the app.

/// One morning: their face, the day, the time they replied in their own clock.
struct MorningTile: View {
  let model: AppModel
  let reply: ReplyRef
  /// Their name: the tile says whose face it is.
  let name: String
  let zone: TimeZone
  var width: CGFloat = 104

  var body: some View {
    // The picture fills a fixed frame and is cut to it; the label sits on top, inside the same frame.
    Color.clear
      .frame(width: width, height: width * 1.33)
      .background {
        if let image = model.thumbnails[reply.id] {
          Image(uiImage: image).resizable().scaledToFill()
        } else {
          CameraStandIn.room
        }
      }
      .overlay(LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom))
      .overlay(alignment: .bottomLeading) {
        VStack(alignment: .leading, spacing: 0) {
          Text(reply.mine ? "You" : name).font(.footnote.weight(.semibold))
          // Each face in its own clock: theirs in their time zone, yours in yours.
          Text("\(reply.created.formatted(.dateTime.weekday(.abbreviated).day())) · \(Clock.time(reply.created, in: reply.mine ? .current : zone))")
            .font(.footnote)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .opacity(0.85)
        }
        .foregroundStyle(.white)
        .padding(10)
      }
      .clipShape(RoundedRectangle(cornerRadius: 20))
    .task(id: reply.id) { _ = await model.thumbnail(for: reply) }
    .accessibilityElement()
    .accessibilityLabel("\(reply.mine ? "Your" : "\(name)'s") morning, \(reply.created.formatted(date: .complete, time: .shortened))")
  }
}

/// Their next morning, already set: what and when stay a secret.
struct SealedTile: View {
  let time: String
  var width: CGFloat = 104

  var body: some View {
    VStack(spacing: 4) {
      Text("🤫").font(.title2)
      Text("Tomorrow").font(.footnote.weight(.semibold)).foregroundStyle(Palette.ink)
      Text(time).font(.footnote).foregroundStyle(Palette.secondary)
    }
    .frame(width: width, height: width * 1.33)
    .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 20))
    .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Palette.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 2, dash: [6, 5])))
    .accessibilityElement()
    .accessibilityLabel("Tomorrow, set for \(time)")
  }
}

/// All of them, in a grid.
struct MorningsView: View {
  let model: AppModel
  let partner: Person
  let open: (ReplyRef) -> Void

  private var next: String? {
    model.state?.sent.flatMap { $0.fireAt > .now ? Clock.time($0.fireAt, in: partner.timeZone) : nil }
  }

  /// How fast they answered the alarm at their best, when the server says when it rang.
  private var fastest: String? {
    let seconds = model.replies.filter { !$0.mine }.compactMap { reply in reply.fireAt.map { reply.created.timeIntervalSince($0) } }
      .filter { $0 > 0 }.min()
    guard let seconds else { return nil }
    return seconds < 120 ? "\(Int(seconds)) s" : "\(Int(seconds / 60)) min"
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Display("Mornings with \(partner.name)", size: 34)
        Text(
          "\(model.replies.count) \(model.replies.count == 1 ? "morning" : "mornings")"
            + (fastest.map { " · \(partner.name)'s fastest: \($0) after the alarm" } ?? "")
        )
        .font(.body)
        .foregroundStyle(Palette.secondary)
        .padding(.top, 6)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
          if let next { SealedTile(time: next, width: 110) }
          ForEach(model.replies) { reply in
            Button {
              open(reply)
            } label: {
              MorningTile(model: model, reply: reply, name: partner.name, zone: partner.timeZone, width: 110)
            }
            .buttonStyle(Pressable(scale: 0.96))
          }
        }
        .padding(.top, 20)
        if model.replies.isEmpty {
          Text("Every morning one of you answers the other lands here.")
            .font(.body)
            .foregroundStyle(Palette.secondary)
            .padding(.top, 16)
        }
      }
      .padding(.horizontal, 20)
      .padding(.top, 8)
      .padding(.bottom, 24)
    }
    .background(Palette.ground)
    .navigationBarTitleDisplayMode(.inline)
  }
}
