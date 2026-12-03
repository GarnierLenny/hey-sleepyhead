import AVFoundation
import SwiftUI

// The two sides behind Home's two cards: when you wake up, and what wakes them up.

// MARK: Your side: a range per day

struct DayEdit: Identifiable {
  let id: Int  // 0 for Monday
}

struct YouView: View {
  let model: AppModel
  @State private var editing: DayEdit?
  /// The range a day had before it was switched off, to bring it back.
  @State private var remembered: [Window?] = Array(repeating: nil, count: 7)

  static let fallback = Window(start: 360, end: 390)
  private var days: [Window?] { model.state?.me.days ?? Array(repeating: Self.fallback, count: 7) }
  private var zone: TimeZone { model.state?.me.timeZone ?? .current }
  private var partner: String { model.state?.partner?.name ?? "They" }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Display("Wake me between…", size: 30)
        Lead("\(partner) picks the exact minute. You never know which.").padding(.top, 6)
        VStack(spacing: 0) {
          ForEach(0..<7, id: \.self) { i in
            row(i)
            if i < 6 { Divider().overlay(Palette.border) }
          }
        }
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Palette.border))
        .padding(.top, 16)
        Text("On a day that's off, nothing rings, not even your backup.")
          .font(.footnote)
          .foregroundStyle(Palette.secondary)
          .padding(.top, 12)
          .padding(.horizontal, 4)
      }
      .padding(.horizontal, 20)
      .padding(.top, 8)
      .padding(.bottom, 24)
    }
    .background(Palette.ground)
    .navigationTitle("Your mornings")
    .navigationBarTitleDisplayMode(.inline)
    .sheet(item: $editing) { edit in
      DaySheet(model: model, day: edit.id)
        .presentationDetents([.fraction(0.78), .large])
    }
  }

  private func row(_ i: Int) -> some View {
    HStack(spacing: 12) {
      Button {
        editing = DayEdit(id: i)
      } label: {
        VStack(alignment: .leading, spacing: 2) {
          Text(Clock.dayNames[i]).font(.footnote.weight(.semibold)).foregroundStyle(Palette.secondary)
          if let window = days[i] {
            RangeText(window: window, zone: zone, size: 26)
          } else {
            Text("Off").font(.system(size: 26, weight: .semibold, design: .rounded)).foregroundStyle(Palette.secondary.opacity(0.45))
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .buttonStyle(Pressable(scale: 0.98))
      .accessibilityHint("Change \(Clock.dayNames[i])'s range")
      Toggle("Ring on \(Clock.dayNames[i])", isOn: Binding(get: { days[i] != nil }, set: { switchDay(i, on: $0) }))
        .labelsHidden()
        .tint(Palette.violet)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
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

/// One day's range: from, to, and which other days get the same.
struct DaySheet: View {
  let model: AppModel
  let day: Int
  @State private var from: Date
  @State private var to: Date
  @State private var editingTo = false
  @State private var scope = Scope.day
  @Environment(\.dismiss) private var dismiss

  enum Scope { case day, weekdays, everyDay }

  init(model: AppModel, day: Int) {
    self.model = model
    self.day = day
    let window = model.state?.me.days[day] ?? model.state?.me.days.compactMap { $0 }.first ?? YouView.fallback
    _from = State(initialValue: Clock.date(forMinute: window.start))
    _to = State(initialValue: Clock.date(forMinute: window.end))
  }

  private var minutes: Int { Clock.minute(of: to) - Clock.minute(of: from) }
  /// Past an hour, a secret minute starts costing sleep: a regular wake time is what the body clock runs on.
  private var valid: Bool { (15...60).contains(minutes) }
  private var partner: String { model.state?.partner?.name ?? "They" }

  var body: some View {
    NavigationStack {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 10) {
          field("From", from, selected: !editingTo) { editingTo = false }
          field("To", to, selected: editingTo) { editingTo = true }
        }
        DatePicker(editingTo ? "To" : "From", selection: editingTo ? $to : $from, displayedComponents: .hourAndMinute)
          .datePickerStyle(.wheel)
          .labelsHidden()
          .frame(maxWidth: .infinity)
          .frame(height: 170)
          .clipped()
        Text(
          valid
            ? "\(Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))). \(partner) picks the minute inside it."
            : "A range lasts 15 minutes to 1 hour, on the same day."
        )
        .font(.subheadline)
        .foregroundStyle(valid ? Palette.secondary : Palette.liveText)
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .contentTransition(.opacity)
        .animation(.settle, value: valid)

        Overline("Same on").padding(.top, 20)
        HStack(spacing: 8) {
          chip("Only \(Clock.dayNames[day])", .day)
          chip("Weekdays", .weekdays)
          chip("Every day", .everyDay)
        }
        .padding(.top, 8)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 20)
      .padding(.top, 8)
      .background(Palette.ground)
      .navigationTitle(Clock.dayNames[day])
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) { Button("Done") { save() }.fontWeight(.bold).disabled(!valid) }
      }
      .sensoryFeedback(.selection, trigger: Clock.minute(of: editingTo ? to : from))
    }
  }

  private func field(_ title: String, _ date: Date, selected: Bool, pick: @escaping () -> Void) -> some View {
    Button(action: pick) {
      VStack(alignment: .leading, spacing: 2) {
        Overline(title)
        Text(Clock.time(date)).font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(Palette.ink)
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(selected ? Palette.lavender : Palette.ground, in: RoundedRectangle(cornerRadius: 18))
      .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(selected ? Palette.violet : Palette.border, lineWidth: selected ? 2 : 1))
      .animation(.press, value: selected)
    }
    .buttonStyle(Pressable(scale: 0.98))
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func chip(_ title: String, _ value: Scope) -> some View {
    Button(title) { scope = value }
      .buttonStyle(ChipStyle(selected: scope == value))
  }

  private func save() {
    var days = model.state?.me.days ?? Array(repeating: YouView.fallback, count: 7)
    let window = Window(start: Clock.minute(of: from), end: Clock.minute(of: to))
    let targets: [Int] =
      switch scope {
      case .day: [day]
      case .weekdays: Array(0...4)
      case .everyDay: Array(0...6)
      }
    for i in targets { days[i] = window }
    Task { await model.setSchedule(days) }
    dismiss()
  }
}

/// A choice among a few: violet when picked.
struct ChipStyle: ButtonStyle {
  var selected = false
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.subheadline.weight(.semibold))
      .lineLimit(1)
      .padding(.horizontal, 12)
      .frame(minHeight: 36)
      .foregroundStyle(selected ? Palette.onViolet : Palette.ink)
      .background(selected ? Palette.violet : Palette.ground, in: Capsule())
      .overlay(Capsule().strokeBorder(selected ? .clear : Palette.border))
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .animation(.press, value: configuration.isPressed)
      .animation(.press, value: selected)
  }
}

// MARK: Their side: their next morning, and your saved alarms

struct SamView: View {
  let model: AppModel
  let partner: Person
  @State private var recording: RecordRequest?
  @State private var saved = SavedAlarms.shared
  @State private var player: AVAudioPlayer?
  @State private var playing: UUID?

  private var name: String { partner.name }
  private var sent: AlarmRef? { model.state?.sent.flatMap { $0.fireAt > .now ? $0 : nil } }

  var body: some View {
    List {
      Section {
        nextCard
        Button {
          recording = RecordRequest()
        } label: {
          Label("Record a new one", systemImage: "mic.fill")
        }
        .buttonStyle(PillStyle())
        .disabled(partner.nextMorning == nil)
      }
      .listRowSeparator(.hidden)
      .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
      .listRowBackground(Palette.ground)

      Section {
        if saved.all.isEmpty {
          Text("Every alarm you send is kept here, so you can send it again on a night you don't have time.")
            .font(.subheadline)
            .foregroundStyle(Palette.secondary)
            .listRowSeparator(.hidden)
        } else {
          ForEach(saved.all) { row($0) }
            .onDelete { offsets in offsets.map { saved.all[$0] }.forEach(saved.delete) }
        }
      } header: {
        HStack {
          Overline("Saved on this phone")
          Spacer()
          if !saved.all.isEmpty { Text("Swipe to delete").font(.caption).foregroundStyle(Palette.secondary.opacity(0.7)) }
        }
      }
      .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20))
      .listRowBackground(Palette.ground)
    }
    .listStyle(.plain)
    .scrollContentBackground(.hidden)
    .background(Palette.ground)
    .navigationTitle("\(name)'s mornings")
    .navigationBarTitleDisplayMode(.inline)
    .sheet(item: $recording) { request in
      RecordSheet(model: model, partner: partner, saved: request.saved, startMinute: request.minute, focusSay: request.focusSay)
    }
    .onDisappear { player?.stop() }
  }

  @ViewBuilder private var nextCard: some View {
    if let morning = partner.nextMorning {
      let zone = partner.timeZone
      VStack(alignment: .leading, spacing: 0) {
        HStack {
          Overline("Next · \(morning.name)" + (Clock.sameClock(as: zone) ? "" : ", their time"))
          Spacer()
          if sent != nil { Tag(text: "Set", symbol: "checkmark", onTint: true) } else { Tag(text: "Not set", muted: true, onTint: true) }
        }
        RangeText(window: morning.window, zone: zone, size: 46).padding(.top, 10)
        if !Clock.sameClock(as: zone) {
          Text("\(Clock.time(morning.start)) to \(Clock.time(morning.end)) for you").font(.subheadline).foregroundStyle(Palette.secondary).padding(.top, 6)
        }
        DayDots(days: partner.days).padding(.top, 12)
        if let sent {
          VStack(alignment: .leading, spacing: 3) {
            let what = model.sentSound.map { model.sentVoice == nil ? "\($0.emoji) \($0.name)" : "your voice over \($0.name)" } ?? "your voice"
            Text("Rings at \(Clock.time(sent.fireAt, in: zone)) with \(what)").font(.subheadline.weight(.bold)).foregroundStyle(Palette.violetText)
            if let say = sent.say, !say.isEmpty {
              Text(sent.dare == true ? "Dare: “\(say)”" : "Type it: “\(say)”").font(.footnote).foregroundStyle(Palette.secondary)
            }
          }
          .padding(12)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Palette.ground, in: RoundedRectangle(cornerRadius: 16))
          .padding(.top, 12)
        }
      }
      .card(Palette.lavender, border: .clear)
    } else {
      Text("\(name) has every day off for now.")
        .font(.headline)
        .foregroundStyle(Palette.ink)
        .card(Palette.lavender, border: .clear)
    }
  }

  private func row(_ alarm: SavedAlarm) -> some View {
    HStack(spacing: 12) {
      Button {
        play(alarm)
      } label: {
        Image(systemName: playing == alarm.id ? "stop.fill" : "play.fill")
          .font(.subheadline)
          .foregroundStyle(Palette.violetText)
          .frame(width: 44, height: 44)
          .background(Palette.lavender, in: Circle())
          .contentTransition(.symbolEffect(.replace))
      }
      .buttonStyle(Pressable(scale: 0.92))
      .accessibilityLabel(playing == alarm.id ? "Stop" : "Listen")
      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 8) {
          Text(alarm.created.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))).font(.subheadline.weight(.bold)).foregroundStyle(Palette.ink)
          Text(Duration.seconds(alarm.duration.rounded()).formatted(.time(pattern: .minuteSecond))).font(.footnote).monospacedDigit().foregroundStyle(Palette.secondary)
        }
        Text(alarm.say.isEmpty ? "No mission" : alarm.dare == true ? "Dare: “\(alarm.say)”" : "“\(alarm.say)”")
          .font(.footnote)
          .foregroundStyle(alarm.say.isEmpty ? Palette.secondary.opacity(0.7) : Palette.secondary)
          .lineLimit(1)
      }
      Spacer(minLength: 0)
      Button("Use") {
        player?.stop()
        playing = nil
        recording = RecordRequest(saved: alarm)
      }
      .buttonStyle(SmallPillStyle())
      .disabled(partner.nextMorning == nil)
    }
    .buttonStyle(.borderless)  // two buttons in one list row: each keeps its own tap
  }

  private func play(_ alarm: SavedAlarm) {
    if playing == alarm.id {
      player?.stop()
      playing = nil
      return
    }
    try? AVAudioSession.sharedInstance().setCategory(.playback)
    try? AVAudioSession.sharedInstance().setActive(true)
    player = try? AVAudioPlayer(contentsOf: saved.url(of: alarm))
    player?.play()
    playing = alarm.id
    let length = alarm.duration
    Task {
      try? await Task.sleep(for: .seconds(length + 0.3))
      if playing == alarm.id { playing = nil }
    }
  }
}
