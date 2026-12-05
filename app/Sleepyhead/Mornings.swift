import SwiftUI

// The mornings you've had together, in their own tab: every face, by month or on a calendar. The reason to open
// the app.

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

/// A month of mornings, newest first.
struct MonthOfMornings: Identifiable {
  let start: Date
  var replies: [ReplyRef]
  var id: Date { start }

  /// Newest-first mornings, cut into their months.
  static func group(_ replies: [ReplyRef], calendar: Calendar = .current) -> [MonthOfMornings] {
    var months: [MonthOfMornings] = []
    for reply in replies {
      let start = calendar.dateInterval(of: .month, for: reply.created)!.start
      if months.last?.start == start { months[months.count - 1].replies.append(reply) } else { months.append(.init(start: start, replies: [reply])) }
    }
    return months
  }

  static func check() {
    let day = { (d: Int) in ReplyRef(id: "\(d)", alarmId: "", created: Date(timeIntervalSince1970: Double(d) * 86400)) }
    let months = group([day(40), day(35), day(20), day(3)])  // February, then January
    assert(months.count == 2 && months[0].replies.count == 2 && months[1].replies.map(\.id) == ["20", "3"])
  }
}

/// The wall: every face one of you sent, by month, newest first, or on a calendar. Whose: both, theirs, yours, or
/// the dares. Free keeps the last 7 days; the older ones stay kept, behind Plus.
struct MorningsView: View {
  let model: AppModel
  let partner: Person
  @State private var filter = Filter.all
  /// List or Calendar: the last one picked, kept across launches. List to start: the newest morning shows big.
  @AppStorage("morningsCalendar") private var calendar = false
  @State private var plusSheet = false
  @State private var viewing: Viewing?
  @State private var picking = false

  /// One at a time; a reaction too: picking 🔥 shows the mornings with a 🔥, whoever's they are.
  enum Filter: Equatable { case all, them, you, dares, reaction(String) }

  /// Tonight's sealed alarm is theirs, with no reaction yet: it shows under All and their chip only.
  private var showsSealed: Bool { filter == .all || filter == .them }

  private var next: AlarmRef? { model.state?.sent.flatMap { $0.fireAt > .now ? $0 : nil } }
  private var shown: [ReplyRef] {
    model.replies.filter { reply in
      switch filter {
      case .all: true
      case .them: !reply.mine
      case .you: reply.mine
      case .dares: reply.dare == true
      case .reaction(let emoji): reply.reaction == emoji
      }
    }
  }

  var body: some View {
    let free = !model.plus
    let weekAgo = Date.now.addingTimeInterval(-7 * 86400)
    let wall = free ? shown.filter { $0.created > weekAgo } : shown
    let older = free ? shown.filter { $0.created <= weekAgo } : []
    Group {
      if calendar {
        // A month per page, anchored under the chips, its faces filling down to the tab bar: nothing to scroll.
        VStack(alignment: .leading, spacing: 0) {
          top
          MorningsCalendar(
            model: model, partner: partner, shown: shown, next: showsSealed ? next : nil, free: free,
            open: { viewing = Viewing(id: $0.id) }, plus: { plusSheet = true })
          .padding(.top, Space.s6)
          .padding(.bottom, Space.s4)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.s2)
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            top
            list(wall, free: free).padding(.top, Space.s2)
            if !older.isEmpty { olderCard(older) }
          }
          .padding(.horizontal, Space.gutter)
          .padding(.top, Space.s2)
          .padding(.bottom, Space.s6)
        }
      }
    }
    .background(Palette.surface)
    .navigationBarTitleDisplayMode(.inline)
    .sheet(isPresented: $plusSheet) { PlusSheet(model: model) }
    .fullScreenCover(item: $viewing) { start in
      MorningViewer(model: model, partner: partner, mornings: wall, current: start.id)
    }
    .sensoryFeedback(.tick, trigger: filter)
    .sensoryFeedback(.tick, trigger: calendar)
  }

  // MARK: The top: one row, then whose mornings

  /// "Mornings" on one line (their face is in the chips below), the view switch beside it, the chips under it.
  private var top: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text("Mornings").font(.display).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
        Spacer()
        HStack(spacing: 2) {
          viewButton("square.grid.2x2.fill", "List", on: !calendar) { calendar = false }
          viewButton("calendar", "Calendar", on: calendar) { calendar = true }
        }
        .padding(2)
        .background(Palette.surfaceSunken, in: Capsule())
      }
      .frame(height: 44)
      chips.padding(.top, Space.s3)
    }
  }

  private func viewButton(_ icon: String, _ label: String, on: Bool, action: @escaping () -> Void) -> some View {
    Button { withAnimation(.quick, action) } label: {
      Image(systemName: icon)
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(on ? Palette.violetText : Palette.inkMuted)
        .frame(width: 40, height: 36)
        .background {
          if on { Capsule().fill(Palette.surface).shadow(color: Color(hex: 0x28145A).opacity(0.14), radius: 2, y: 1) }
        }
    }
    .buttonStyle(Pressable())
    .accessibilityLabel(label)
    .accessibilityAddTraits(on ? .isSelected : [])
  }


  /// Two lines, 12 apart: the people, then dares and reactions.
  private var chips: some View {
    VStack(alignment: .leading, spacing: Space.s3) {
      HStack(spacing: Space.s2) { pick(.all); pick(.them); pick(.you) }
      HStack(spacing: Space.s2) { pick(.dares); reactionChip }
    }
    .padding(.bottom, Radius.lip)
  }

  private func pick(_ f: Filter) -> some View {
    Button { withAnimation(.settle) { filter = f } } label: { chip(f) }.buttonStyle(PillChipStyle(picked: filter == f))
  }

  /// "🙂 Reactions ⌄" opens the emojis these mornings carry; once one is picked it reads "🔥 Fire ✕" and a tap clears it.
  private var reactionChip: some View {
    let picked: String? = if case .reaction(let emoji) = filter { emoji } else { nil }
    return Button {
      if picked != nil { withAnimation(.settle) { filter = .all } } else { picking = true }
    } label: {
      HStack(spacing: 4) {
        Text(picked.map { emoji in Reaction.name(emoji).count <= 10 ? "\(emoji) \(Reaction.name(emoji))" : emoji } ?? "🙂 Reactions")
        Image(systemName: picked == nil ? "chevron.down" : "xmark").font(.system(size: 11, weight: .heavy))
      }
    }
    .buttonStyle(PillChipStyle(picked: picked != nil))
    .accessibilityLabel(picked.map { "Only \(Reaction.name($0)) mornings. Clear" } ?? "Filter by a reaction")
    .popover(isPresented: $picking, arrowEdge: .top) { reactionPicker.presentationCompactAdaptation(.popover) }
  }

  /// The emojis on these mornings, most used first, with how many: one to pick.
  private var reactionPicker: some View {
    let all = model.replies.compactMap { $0.reaction }.filter { !$0.isEmpty }
    let counts = Dictionary(grouping: all) { $0 }.map { (emoji: $0.key, count: $0.value.count) }
      .sorted { $0.count != $1.count ? $0.count > $1.count : $0.emoji < $1.emoji }
    return VStack(alignment: .leading, spacing: Space.s2) {
      Text("Show mornings with").font(.label).textCase(.uppercase).tracking(0.6).foregroundStyle(Palette.inkMuted)
      if counts.isEmpty {
        Text("No reactions yet").font(.detail).foregroundStyle(Palette.inkMuted)
      } else {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(52), spacing: 6), count: min(5, counts.count)), spacing: 6) {
          ForEach(counts, id: \.emoji) { item in
            Button {
              picking = false
              withAnimation(.settle) { filter = .reaction(item.emoji) }
            } label: {
              VStack(spacing: 2) {
                Text(item.emoji).font(.system(size: 28))
                Text("\(item.count)").font(.note).foregroundStyle(Palette.inkMuted)
              }
              .frame(width: 52, height: 60)
            }
            .buttonStyle(Pressable())
            .accessibilityLabel("\(Reaction.name(item.emoji)), \(item.count) \(item.count == 1 ? "morning" : "mornings")")
          }
        }
      }
    }
    .padding(Space.s3)
  }

  /// The people get their faces: the row reads as "us, them, me".
  @ViewBuilder private func chip(_ f: Filter) -> some View {
    switch f {
    case .all: Text("All")
    case .them:
      HStack(spacing: 6) {
        Avatar(name: partner.name, face: model.partnerFace, size: 26)
        Text(partner.name)
      }
      .padding(.leading, -8)
    case .you:
      HStack(spacing: 6) {
        Avatar(name: model.state?.me.name ?? "You", face: model.myFace, size: 26)
        Text("You")
      }
      .padding(.leading, -8)
    case .dares: Text("💃 Dares")
    case .reaction(let emoji): Text(emoji)
    }
  }

  // MARK: The list, by month

  @ViewBuilder private func list(_ wall: [ReplyRef], free: Bool) -> some View {
    let thisMonth = Calendar.current.dateInterval(of: .month, for: .now)!.start
    let sealed = next != nil && showsSealed
    let empty = model.replies.isEmpty
    let grouped = MonthOfMornings.group(wall)
    let months = (sealed || empty) && grouped.first?.start != thisMonth ? [MonthOfMornings(start: thisMonth, replies: [])] + grouped : grouped
    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
      ForEach(months) { month in
        let first = month.start == thisMonth
        let lead = first ? (sealed ? 1 : 0) + (empty ? 1 : 0) : 0
        Section {
          LazyVGrid(columns: [GridItem(.flexible(), spacing: Space.s3), GridItem(.flexible())], alignment: .leading, spacing: Space.s6) {
            if first, sealed, let next {
              SealedTile(time: Clock.time(next.fireAt, in: partner.timeZone), day: dayName(next.fireAt, in: partner.timeZone), name: partner.name)
            }
            if first, empty { placeholder }
            ForEach(Array(month.replies.enumerated()), id: \.element.id) { i, reply in
              tile(reply, flip: (i + lead) % 2 == 1)
                .onAppear {
                  // The end of what's here: the next 60 (free keeps a week, so it never needs them).
                  if !free, reply.id == wall.last?.id { Task { await model.loadOlderReplies() } }
                }
            }
          }
          .padding(.top, Space.s3)  // room for the first row's stickers, under the pinned month
          .padding(.bottom, Space.s2)
        } header: {
          monthHeader(month.start, count: month.replies.count)
        }
      }
    }
  }

  private func monthHeader(_ start: Date, count: Int) -> some View {
    HStack(alignment: .firstTextBaseline) {
      Text(start.formatted(.dateTime.month(.wide).year())).font(.titleText).foregroundStyle(Palette.ink)
      Spacer()
      if count > 0 { Text("\(count) \(count == 1 ? "morning" : "mornings")").font(.detail).foregroundStyle(Palette.inkMuted) }
    }
    .padding(.top, Space.s6)
    .padding(.bottom, Space.s1)
    .background(Palette.surface)
    .accessibilityAddTraits(.isHeader)
  }

  /// The first night: where their face will land.
  private var placeholder: some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      Image(systemName: "video")
        .font(.system(size: 26, weight: .semibold))
        .foregroundStyle(Palette.inkFaint)
        .frame(maxWidth: .infinity)
        .frame(height: 208)
        .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).strokeBorder(Palette.lineControl, style: StrokeStyle(lineWidth: 2, dash: [6, 5])))
      Text("\(partner.name)'s face lands here when they wake up.").font(.detail).foregroundStyle(Palette.inkMuted)
    }
    .accessibilityElement(children: .combine)
  }

  private func tile(_ reply: ReplyRef, flip: Bool) -> some View {
    let zone = reply.mine ? TimeZone.current : partner.timeZone
    return Button {
      viewing = Viewing(id: reply.id)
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
          .overlay(alignment: .topTrailing) {
            if let emoji = reply.reaction {
              ReactionSticker(emoji: emoji, size: 30, angle: ReactionSticker.tilt(reply.id, flip: flip)).offset(x: 6, y: -10)
            }
          }
        VStack(alignment: .leading, spacing: 0) {
          Text(dayName(reply.created, in: zone, past: true)).font(.bodyStrong).foregroundStyle(Palette.ink)
          Text((reply.mine ? "You" : partner.name) + (reply.dare == true ? " · 💃 dare" : " · typed it"))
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

// MARK: The calendar

/// A month of faces per block, Monday first: each day with a morning shows its face (theirs first), its date and
/// its reaction; their next morning, set and sealed, is a night square. Free: past a week, faces are blurred.
struct MorningsCalendar: View {
  let model: AppModel
  let partner: Person
  let shown: [ReplyRef]
  let next: AlarmRef?
  let free: Bool
  let open: (ReplyRef) -> Void
  let plus: () -> Void
  /// The month on screen; the newest to start, on the right: swipe right for older ones.
  @State private var page = Calendar.current.dateInterval(of: .month, for: .now)!.start
  /// The height it's given: the faces grow to fill it.
  @State private var room: CGFloat = 0

  /// A row of faces in a month of `weeks` weeks: whatever fills the page under its header, 40 to 96 pt.
  private func rowHeight(weeks: Int) -> CGFloat {
    guard room > 0 else { return 64 }
    return min(96, max(40, ((room - 44 - 12 - 16 - 6 - CGFloat(weeks - 1) * 6) / CGFloat(weeks)).rounded(.down)))
  }

  private var calendar: Calendar {
    var c = Calendar.current
    c.firstWeekday = 2
    return c
  }

  var body: some View {
    let cal = calendar
    let thisMonth = cal.dateInterval(of: .month, for: .now)!.start
    let oldest = cal.dateInterval(of: .month, for: shown.last?.created ?? .now)!.start
    let months = stride(from: 0, through: max(0, cal.dateComponents([.month], from: oldest, to: thisMonth).month ?? 0), by: 1)
      .compactMap { cal.date(byAdding: .month, value: -$0, to: thisMonth) }
    // A day's mornings, theirs first: its face is theirs, else yours; a second one stacks behind.
    let byDay = Dictionary(grouping: shown) { cal.startOfDay(for: $0.created) }.mapValues { day in day.filter { !$0.mine } + day.filter(\.mine) }
    let ascending = Array(months.reversed())
    TabView(selection: $page) {
      ForEach(ascending, id: \.self) { month in
        monthPage(month, months: ascending, byDay: byDay, cal: cal).padding(.horizontal, Space.gutter).tag(month)
      }
    }
    .tabViewStyle(.page(indexDisplayMode: .never))
    .padding(.horizontal, -Space.gutter)
    .frame(maxHeight: .infinity)
    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
    .onChange(of: page) {
      // The oldest month loaded: the next 60 (free keeps a week, so it never needs them).
      if !free, page == ascending.first { Task { await model.loadOlderReplies() } }
    }
    .sensoryFeedback(.selection, trigger: page)
  }

  /// One month: its name (and, with faces locked, the way to Plus), arrows to its neighbours, and its weeks of faces,
  /// grown to fill the page.
  private func monthPage(_ month: Date, months: [Date], byDay: [Date: [ReplyRef]], cal: Calendar) -> some View {
    let days = cal.range(of: .day, in: .month, for: month)!.count
    let blanks = (cal.component(.weekday, from: month) - cal.firstWeekday + 7) % 7
    let dates = (0..<days).compactMap { cal.date(byAdding: .day, value: $0, to: month) }
    let height = rowHeight(weeks: (blanks + days + 6) / 7)
    let weekAgo = Date.now.addingTimeInterval(-7 * 86400)
    let locked = free && dates.contains { byDay[$0]?.first.map { $0.created <= weekAgo } ?? false }
    let index = months.firstIndex(of: month) ?? 0
    let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
    return VStack(alignment: .leading, spacing: 0) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(month.formatted(.dateTime.month(.wide).year())).font(.titleText).foregroundStyle(Palette.ink)
          if locked {
            Button(action: plus) {
              Label("Plus keeps every morning", systemImage: "lock.fill")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.onYolk)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Palette.yolk, in: Capsule())
            }
            .buttonStyle(Pressable())
          }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        Spacer()
        arrow("chevron.left", "Earlier month", to: index > 0 ? months[index - 1] : nil)
        arrow("chevron.right", "Later month", to: index < months.count - 1 ? months[index + 1] : nil)
      }
      .frame(minHeight: 44)
      LazyVGrid(columns: columns, spacing: 6) {
        ForEach(["M", "T", "W", "T", "F", "S", "S"].indices, id: \.self) { i in
          Text(["M", "T", "W", "T", "F", "S", "S"][i]).font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(Palette.inkMuted)
        }
      }
      .frame(height: 16)
      .padding(.top, 12)
      .accessibilityHidden(true)
      LazyVGrid(columns: columns, spacing: 6) {
        ForEach(0..<blanks, id: \.self) { _ in Color.clear.frame(height: height) }
        ForEach(dates, id: \.self) { date in
          cell(date, reply: byDay[date]?.first, under: byDay[date]?.dropFirst().first, height: height, weekAgo: weekAgo, cal: cal)
        }
      }
      .padding(.top, 6)
    }
    .frame(maxHeight: .infinity, alignment: .top)
  }

  private func arrow(_ icon: String, _ label: String, to month: Date?) -> some View {
    Button { if let month { withAnimation(.move) { page = month } } } label: {
      Image(systemName: icon)
        .font(.system(size: 14, weight: .heavy))
        .foregroundStyle(Palette.ink)
        .frame(width: 36, height: 36)
        .lipped(Circle(), fill: Palette.surface, stroke: Palette.lineControl, lip: Palette.lineControl)
    }
    .buttonStyle(Pressable())
    .disabled(month == nil)
    .opacity(month == nil ? 0.35 : 1)
    .frame(width: 44, height: 44)
    .accessibilityLabel(label)
  }

  @ViewBuilder private func cell(_ date: Date, reply: ReplyRef?, under: ReplyRef?, height: CGFloat, weekAgo: Date, cal: Calendar) -> some View {
    let day = cal.component(.day, from: date)
    let today = cal.isDateInToday(date)
    if let reply {
      let locked = free && reply.created <= weekAgo
      Button { locked ? plus() : open(reply) } label: {
        Color.clear
          .frame(height: height)
          .background {
            Group {
              if let image = model.thumbnails[reply.id] { Image(uiImage: image).resizable().scaledToFill() } else { CameraStandIn.room }
            }
            .blur(radius: locked ? 6 : 0)
          }
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          .overlay(alignment: .bottomLeading) {
            Text("\(day)").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(.white)
              .shadow(color: .black.opacity(0.6), radius: 3).padding(.leading, 5).padding(.bottom, 3)
          }
          .overlay(alignment: .topTrailing) {
            if !locked, let emoji = reply.reaction {
              ReactionSticker(emoji: emoji, size: 18, angle: ReactionSticker.tilt(reply.id, flip: day % 2 == 0)).padding(2)
            }
          }
          .overlay { if today { ring } }
          // You both woke that day: the other morning peeks out behind, like a second photo in a little stack.
          .background { if let under { stacked(under, locked: locked) } }
      }
      .buttonStyle(Pressable())
      .task(id: reply.id) { _ = await model.thumbnail(for: reply) }
      .task(id: under?.id) { if let under { _ = await model.thumbnail(for: under) } }
      .accessibilityLabel(
        "\(date.formatted(date: .complete, time: .omitted)), \(reply.mine ? "your" : "\(partner.name)'s") morning"
          + (under == nil ? "" : " and yours") + (locked ? ", Plus" : ""))
    } else if let next, cal.isDate(next.fireAt, inSameDayAs: date) {
      VStack(spacing: 2) {
        Text("🤫").font(.system(size: 16))
        Text("\(day)").font(.system(size: 11, weight: .heavy, design: .rounded))
      }
      .foregroundStyle(Palette.onNight)
      .frame(maxWidth: .infinity)
      .frame(height: height)
      .background(Palette.night, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("\(date.formatted(date: .complete, time: .omitted)), \(partner.name)'s alarm, sealed")
    } else {
      Text("\(day)")
        .font(.system(size: 15, weight: .heavy, design: .rounded))
        .foregroundStyle(date > .now ? Palette.inkFaint : Palette.inkMuted)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .overlay { if today { ring } }
    }
  }

  /// The second morning of a day, behind the first: nudged up and right, turned 6°, a thin edge of the page between.
  private func stacked(_ under: ReplyRef, locked: Bool) -> some View {
    let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    return ZStack {
      // Held to the cell's size: a photo filling it would otherwise grow past it.
      Color.clear
        .background {
          Group {
            if let image = model.thumbnails[under.id] { Image(uiImage: image).resizable().scaledToFill() } else { CameraStandIn.room }
          }
          .blur(radius: locked ? 6 : 0)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Palette.surface, lineWidth: 1.5))
        .shadow(color: Color(hex: 0x140A32).opacity(0.18), radius: 3, y: 2)
        .rotationEffect(.degrees(6))
        .offset(x: 3, y: -3)
      RoundedRectangle(cornerRadius: 13.5, style: .continuous).fill(Palette.surface).padding(-1.5)
    }
    .accessibilityHidden(true)
  }

  private var ring: some View {
    RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Palette.violet, lineWidth: 2).padding(-3)
  }
}
