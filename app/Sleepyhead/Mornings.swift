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
  /// On Home the face stands alone; the wall says whose and when.
  var labeled = true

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
      .overlay { if labeled { LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom) } }
      .overlay(alignment: .bottomLeading) { if labeled {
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
      } }
      .clipShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
      .overlay(alignment: .bottomTrailing) { if let emoji = reply.reaction { ReactionBadge(emoji: emoji).offset(x: 6, y: 10) } }
    .task(id: reply.id) { _ = await model.thumbnail(for: reply) }
    .accessibilityElement()
    .accessibilityLabel("\(reply.mine ? "Your" : "\(name)'s") morning, \(reply.created.formatted(date: .complete, time: .shortened))\(reply.reaction.map { ", reacted \($0)" } ?? "")")
  }
}

/// Their next morning, already set: what and when stay a secret.
struct SealedTile: View {
  let time: String
  let day: String
  let name: String

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      VStack(spacing: Space.s2) {
        Text("🤫").font(.system(size: 34))
        Text(time).font(.bodyStrong).fontWeight(.heavy).monospacedDigit()
      }
      .foregroundStyle(Palette.onNight)
      .frame(maxWidth: .infinity)
      .frame(height: 208)
      .background(Palette.night, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
      VStack(alignment: .leading, spacing: 0) {
        Text(day).font(.bodyStrong).foregroundStyle(Palette.ink)
        Text("\(name), sealed").font(.detail).foregroundStyle(Palette.inkMuted)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(day), set for \(time). Sealed.")
  }
}

/// The wall: every face one of you sent, newest first, the reaction beside it. Free keeps the last 7 days on the
/// wall; the older ones are kept behind one card.
struct MorningsView: View {
  let model: AppModel
  let partner: Person
  let open: (ReplyRef) -> Void
  @State private var filter = Filter.all
  @State private var plusSheet = false

  enum Filter: CaseIterable { case all, them, you, dares }

  private var next: AlarmRef? { model.state?.sent.flatMap { $0.fireAt > .now ? $0 : nil } }
  private var shown: [ReplyRef] {
    model.replies.filter { reply in
      switch filter {
      case .all: true
      case .them: !reply.mine
      case .you: reply.mine
      case .dares: reply.dare == true
      }
    }
  }

  var body: some View {
    let free = !model.plus
    let weekAgo = Date.now.addingTimeInterval(-7 * 86400)
    let wall = free ? shown.filter { $0.created > weekAgo } : shown
    let older = free ? shown.filter { $0.created <= weekAgo } : []
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        SentenceLayout {
          Words("Mornings with")
          FaceChip(name: partner.name, image: model.replyThumbnail).padding(.leading, 8)  // undo the chip's pull toward the line's edge
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        Text(free ? "Free keeps your last 7 mornings on the wall." : "Every face one of you sent, newest first.")
          .font(.bodyText)
          .foregroundStyle(Palette.inkMuted)
          .padding(.top, Space.s2)
        ScrollView(.horizontal) {
          HStack(spacing: Space.s2) {
            ForEach(Filter.allCases, id: \.self) { f in
              Button(label(f)) { withAnimation(.settle) { filter = f } }.buttonStyle(PillChipStyle(picked: filter == f))
            }
          }
          .padding(.horizontal, Space.gutter)
          .padding(.bottom, Radius.lip)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Space.gutter)
        .padding(.top, Space.s6)
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Space.s3), GridItem(.flexible())], alignment: .leading, spacing: Space.s6) {
          if let next, filter != .you {
            SealedTile(time: Clock.time(next.fireAt, in: partner.timeZone), day: dayName(next.fireAt, in: partner.timeZone), name: partner.name)
          }
          ForEach(wall) { tile($0) }
        }
        .padding(.top, Space.s6)
        if !older.isEmpty { olderCard(older) }
        if model.replies.isEmpty {
          Text("Every morning one of you answers the other lands here.")
            .font(.bodyText)
            .foregroundStyle(Palette.inkMuted)
            .padding(.top, Space.s4)
        }
      }
      .padding(.horizontal, Space.gutter)
      .padding(.top, Space.s2)
      .padding(.bottom, Space.s6)
    }
    .background(Palette.surface)
    .navigationBarTitleDisplayMode(.inline)
    .sheet(isPresented: $plusSheet) { PlusSheet(model: model) }
    .sensoryFeedback(.tick, trigger: filter)
  }

  private func label(_ f: Filter) -> String {
    switch f {
    case .all: "All"
    case .them: partner.name
    case .you: "You"
    case .dares: "💃 Dares"
    }
  }

  private func tile(_ reply: ReplyRef) -> some View {
    let zone = reply.mine ? TimeZone.current : partner.timeZone
    return Button {
      open(reply)
    } label: {
      VStack(alignment: .leading, spacing: Space.s2) {
        Color.clear
          .frame(height: 208)
          .background {
            if let image = model.thumbnails[reply.id] {
              Image(uiImage: image).resizable().scaledToFill()
            } else {
              CameraStandIn.room
            }
          }
          .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
          .overlay(alignment: .bottomTrailing) {
            if let emoji = reply.reaction { ReactionBadge(emoji: emoji).scaleEffect(32 / 30).offset(x: 6, y: 10) }
          }
        VStack(alignment: .leading, spacing: 0) {
          Text(dayName(reply.created, in: zone, past: true)).font(.bodyStrong).foregroundStyle(Palette.ink)
          Text((reply.mine ? "You" : partner.name) + (reply.dare == true ? " · 💃 dare" : ""))
            .font(.detail)
            .foregroundStyle(Palette.inkMuted)
        }
      }
    }
    .buttonStyle(Pressable())
    .task(id: reply.id) { _ = await model.thumbnail(for: reply) }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      "\(reply.mine ? "Your" : "\(partner.name)'s") morning, \(reply.created.formatted(date: .complete, time: .shortened))"
        + (reply.reaction.map { ", reacted \($0)" } ?? ""))
  }

  /// Free: the mornings older than a week, kept, behind one card.
  private func olderCard(_ older: [ReplyRef]) -> some View {
    VStack(alignment: .leading, spacing: Space.s4) {
      HStack(spacing: Space.s3) {
        HStack(spacing: -12) {
          ForEach(older.prefix(3)) { reply in
            Group {
              if let image = model.thumbnails[reply.id] {
                Image(uiImage: image).resizable().scaledToFill()
              } else {
                CameraStandIn.room
              }
            }
            .frame(width: 32, height: 32)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Palette.surface, lineWidth: 2))
            .task(id: reply.id) { _ = await model.thumbnail(for: reply) }
          }
        }
        Text("\(older.count) older \(older.count == 1 ? "morning" : "mornings")").font(.titleText).foregroundStyle(Palette.ink)
      }
      Text("Kept for you. Plus shows every one.").font(.detail).foregroundStyle(Palette.inkMuted).padding(.top, -Space.s2)
      Button("Try Plus free") { plusSheet = true }.buttonStyle(LipButtonStyle(kind: .yolk))
    }
    .padding(Space.s6)
    .overlay(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).strokeBorder(Palette.yolk, lineWidth: 2))
    .padding(.top, Space.s6)
  }

  /// "This morning", "Yesterday", "Thu 4 Dec"; ahead: "Tomorrow" or the weekday.
  private func dayName(_ date: Date, in zone: TimeZone, past: Bool = false) -> String {
    var calendar = Calendar.current
    calendar.timeZone = zone
    if calendar.isDateInToday(date) { return past && calendar.component(.hour, from: date) < 12 ? "This morning" : "Today" }
    if calendar.isDateInYesterday(date) { return "Yesterday" }
    if calendar.isDateInTomorrow(date) { return "Tomorrow" }
    var style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
    style.timeZone = zone
    return date.formatted(style)
  }
}
