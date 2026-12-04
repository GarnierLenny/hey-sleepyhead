import SwiftUI

// The two sides behind Home's sentence: your week (when you wake up), and theirs (who they are to you this week).

// MARK: Your side: a time per day

struct DayEdit: Identifiable {
  let id: Int  // 0 for Monday
}

struct YouView: View {
  let model: AppModel
  @State private var editing: DayEdit?
  /// The time a day had before it was switched off, to bring it back.
  @State private var remembered: [Window?] = Array(repeating: nil, count: 7)

  static let fallback = Window(start: 390, end: 390)
  private var days: [Window?] { model.state?.me.days ?? Array(repeating: Self.fallback, count: 7) }
  private var zone: TimeZone { model.state?.me.timeZone ?? .current }
  private var partner: String { model.state?.partner?.name ?? "They" }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Text("Wake me at…").font(.display).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
        Lead("You pick when. \(partner) picks how.").padding(.top, Space.s2)
        VStack(spacing: Space.s2) {
          ForEach(0..<7, id: \.self) { row($0) }
        }
        .padding(.top, Space.s6)
        Text("On a day that's off, nothing rings, not even your backup.")
          .font(.detail)
          .foregroundStyle(Palette.inkMuted)
          .padding(.top, Space.s4)
      }
      .padding(.horizontal, Space.gutter)
      .padding(.top, Space.s2)
      .padding(.bottom, Space.s6)
    }
    .background(Palette.surface)
    .navigationBarTitleDisplayMode(.inline)
    .sheet(item: $editing) { edit in DaySheet(model: model, day: edit.id) }
  }

  private func row(_ i: Int) -> some View {
    HStack(spacing: Space.s4) {
      Button {
        editing = DayEdit(id: i)
      } label: {
        HStack {
          Text(Clock.dayNames[i]).font(.bodyStrong).foregroundStyle(Palette.ink)
          Spacer()
          if let window = days[i] {
            Text(Clock.time(minute: window.end, in: zone)).font(.titleText).monospacedDigit().foregroundStyle(Palette.ink)
          } else {
            Text("Off").font(.bodyText).foregroundStyle(Palette.inkFaint)
          }
        }
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityHint("Change \(Clock.dayNames[i])'s time")
      Toggle("Ring on \(Clock.dayNames[i])", isOn: Binding(get: { days[i] != nil }, set: { switchDay(i, on: $0) }))
        .toggleStyle(LipToggleStyle())
    }
    .padding(.leading, Space.s4)
    .padding(.trailing, Space.s3)
    .frame(minHeight: 56)
    .lipped(
      RoundedRectangle(cornerRadius: Radius.md, style: .continuous), fill: Palette.surface, stroke: Palette.lineControl,
      lip: Palette.lineControl)
  }

  private func switchDay(_ i: Int, on: Bool) {
    var new = days
    if on {
      new[i] = remembered[i] ?? days.compactMap { $0 }.first ?? Self.fallback
    } else {
      remembered[i] = new[i]
      new[i] = nil
    }
    Task { await model.setSchedule(new) }
  }
}

/// One day's wake-up time, and the other days that get the same. The days already on that time start picked.
struct DaySheet: View {
  let model: AppModel
  let day: Int
  @State private var time: Date
  @State private var same: Set<Int>
  @Environment(\.dismiss) private var dismiss

  static let letters = ["M", "T", "W", "T", "F", "S", "S"]

  init(model: AppModel, day: Int) {
    self.model = model
    self.day = day
    let days = model.state?.me.days ?? Array(repeating: YouView.fallback, count: 7)
    let window = days[day] ?? days.compactMap { $0 }.first ?? YouView.fallback
    _time = State(initialValue: Clock.date(forMinute: window.end))
    _same = State(initialValue: Set((0..<7).filter { $0 == day || (days[day] != nil && days[$0] == days[day]) }))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ZStack {
        Text(Clock.dayNames[day]).font(.titleText).foregroundStyle(Palette.ink)
        HStack {
          Button("Cancel") { dismiss() }.buttonStyle(QuietStyle()).foregroundStyle(Palette.inkMuted)
          Spacer()
        }
      }
      .padding(.top, Space.s5)
      DatePicker("Wake-up time", selection: $time, displayedComponents: .hourAndMinute)
        .datePickerStyle(.wheel)
        .labelsHidden()
        .frame(maxWidth: .infinity)
        .padding(.top, Space.s2)
      Eyebrow("Same time on").padding(.top, Space.s6)
      HStack(spacing: 0) {
        ForEach(0..<7, id: \.self) { i in
          if i > 0 { Spacer(minLength: 0) }
          dayButton(i)
        }
      }
      .padding(.top, Space.s3)
      Spacer(minLength: Space.s6)
      Button("Save") { save() }.buttonStyle(LipButtonStyle())
    }
    .padding(.horizontal, Space.gutter)
    .padding(.bottom, Space.s3)
    .background(Palette.surface)
    .presentationDetents([.height(560)])
    .presentationDragIndicator(.visible)
    .sensoryFeedback(.tick, trigger: Clock.minute(of: time))
  }

  private func dayButton(_ i: Int) -> some View {
    let current = i == day
    let on = same.contains(i)
    return Button {
      if !current { same.formSymmetricDifference([i]) }
    } label: {
      Text(Self.letters[i])
        .font(.bodyStrong)
        .fontWeight(.heavy)
        .foregroundStyle(current ? Palette.onViolet : on ? Palette.violetText : Palette.ink)
        .frame(width: 44, height: 44)
        .lipped(
          Circle(), fill: current ? Palette.violet : on ? Palette.violetSoft : Palette.surface,
          stroke: on ? Palette.violet : Palette.lineControl, lip: on ? Palette.violetLip : Palette.lineControl)
    }
    .buttonStyle(.plain)
    .sensoryFeedback(.tick, trigger: on)
    .accessibilityLabel(Clock.dayNames[i])
    .accessibilityAddTraits(on ? .isSelected : [])
  }

  private func save() {
    var days = model.state?.me.days ?? Array(repeating: YouView.fallback, count: 7)
    let minute = Clock.minute(of: time)
    for i in same { days[i] = Window(start: minute, end: minute) }
    Task { await model.setSchedule(days) }
    dismiss()
  }
}

// MARK: Their side: who they are to you this week

struct SamView: View {
  let model: AppModel
  let partner: Person
  let open: (ReplyRef) -> Void

  private var name: String { partner.name }
  private var theirs: [ReplyRef] { model.replies.filter { !$0.mine } }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: Space.s4) {
          Avatar(name: name, image: model.replyThumbnail, size: 80)
          VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.display).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            Text(upAt).font(.bodyText).foregroundStyle(Palette.inkMuted)
          }
        }
        HStack(spacing: Space.s2) {
          stat("\(theirs.count)", "Mornings")
          stat("\(theirs.filter { $0.dare == true }.count)", "Dares done")
          stat("🔥\(Streak.count(theirs.map(\.created)))", "In a row")
        }
        .padding(.top, Space.s6)
        Eyebrow("Their week").padding(.top, Space.s8)
        HStack(spacing: 6) {
          ForEach(0..<7, id: \.self) { weekDay($0) }
        }
        .padding(.top, Space.s3)
        if !theirs.isEmpty {
          HStack(alignment: .firstTextBaseline) {
            Eyebrow("Their mornings")
            Spacer()
            NavigationLink("See all", value: HomeView.Side.mornings).buttonStyle(QuietStyle())
          }
          .padding(.top, Space.s8)
          LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s2), count: 3), spacing: Space.s2) {
            ForEach(theirs.prefix(9)) { reply in
              Button {
                open(reply)
              } label: {
                Color.clear
                  .frame(height: 140)
                  .background {
                    if let image = model.thumbnails[reply.id] {
                      Image(uiImage: image).resizable().scaledToFill()
                    } else {
                      CameraStandIn.room
                    }
                  }
                  .clipShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                  .task(id: reply.id) { _ = await model.thumbnail(for: reply) }
              }
              .buttonStyle(Pressable())
              .accessibilityLabel("\(name)'s morning, \(reply.created.formatted(date: .complete, time: .shortened))")
            }
          }
          .padding(.top, Space.s3)
        }
      }
      .padding(.horizontal, Space.gutter)
      .padding(.top, Space.s2)
      .padding(.bottom, Space.s6)
    }
    .background(Palette.surface)
    .navigationBarTitleDisplayMode(.inline)
  }

  private var upAt: String {
    guard let next = partner.nextMorning else { return "Every day off for now" }
    let day = next.name == "Today" || next.name == "Tomorrow" ? next.name.lowercased() : "on \(next.name)"
    return "Up at \(Clock.time(next.end, in: partner.timeZone)) \(day)"
  }

  private func stat(_ value: String, _ label: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(value).font(.titleText).monospacedDigit().foregroundStyle(Palette.ink)
      Text(label).font(.detail).foregroundStyle(Palette.inkMuted)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Space.s4)
    .overlay(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).strokeBorder(Palette.line, lineWidth: 2))
    .accessibilityElement(children: .combine)
  }

  /// One day of their week; their next morning in violet.
  private func weekDay(_ i: Int) -> some View {
    let next = partner.nextMorning?.weekday == i
    let window = partner.days[i]
    return VStack(spacing: 2) {
      Text(DaySheet.letters[i]).foregroundStyle(next ? Palette.violetText : Palette.inkMuted)
      Text(window.map { Clock.time(minute: $0.end, in: partner.timeZone) } ?? "off")
        .foregroundStyle(window == nil ? Palette.inkFaint : Palette.ink)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
    .font(.system(size: 15, weight: .heavy, design: .rounded))
    .frame(maxWidth: .infinity)
    .padding(.vertical, Space.s2)
    .background(next ? Palette.violetSoft : Palette.surface, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).strokeBorder(next ? Palette.violet : Palette.line, lineWidth: 2))
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(Clock.dayNames[i]): \(window.map { Clock.time(minute: $0.end, in: partner.timeZone) } ?? "off")")
  }
}
